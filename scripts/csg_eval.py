#!/usr/bin/env python3
"""Evaluate the boolean tree in a CSG STEP file into a flat B-Rep STEP.

``Design::to_csg_step()`` writes real STEP booleans (``CSG_SOLID`` /
``BOOLEAN_RESULT``), which OCCT's STEP reader cannot consume directly. This
development-time tool works around the reader: it extracts each leaf
``MANIFOLD_SOLID_BREP`` as a standalone flat STEP document, loads the leaves
into OCCT, folds the tree with ``bfuse``/``bcut``/``bcommon``, and writes the
resulting B-Rep.

OCCT (``DRAWEXE`` or ``occt-draw``) must be installed. The library itself
stays kernel-free; nothing here is a runtime dependency.

Usage:
    python3 scripts/csg_eval.py <input-csg.step> -o <output.step>
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

def split_statements(text: str) -> list[str]:
    """Split on semicolons outside strings and comments."""
    statements: list[str] = []
    start = 0
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c == "'":
            i += 1
            while i < n:
                if text[i] == "'":
                    if i + 1 < n and text[i + 1] == "'":
                        i += 2
                        continue
                    i += 1
                    break
                i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i < n:
                if text[i] == "*" and i + 1 < n and text[i + 1] == "/":
                    i += 2
                    break
                i += 1
        elif c == ";":
            statements.append(text[start:i])
            i += 1
            start = i
        else:
            i += 1
    tail = text[start:]
    if tail.strip():
        statements.append(tail)
    return statements

DRAW_OP = {
    ".UNION.": "bfuse",
    ".DIFFERENCE.": "bcut",
    ".INTERSECTION.": "bcommon",
}

SC_OP = {
    ".UNION.": "join",
    ".DIFFERENCE.": "cut",
    ".INTERSECTION.": "intersect",
}

SOLID_TYPES = {"MANIFOLD_SOLID_BREP", "BREP_WITH_VOIDS"}

ENTITY_RE = re.compile(r"^\s*#(\d+)\s*=\s*(.*)$", re.S)
TYPE_RE = re.compile(r"^\s*([A-Z_][A-Z0-9_]*)\s*\(")
DEFAULT_SCHEMA = "('AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }')"


class CsgEvalError(Exception):
    """A malformed or unsupported CSG document."""


def _topods_cast(kind: str, shape):
    """Downcasts a ``TopoDS_Shape`` using the installed OCP's spelling.

    OCP 7.x exposes these as ``TopoDS.Edge_s`` / ``TopoDS.Solid_s``; OCP 8
    renamed the static casts to ``TopoDS.Edge`` / ``TopoDS.Solid``.
    """
    from OCP.TopoDS import TopoDS

    cast = getattr(TopoDS, f"{kind}_s", None) or getattr(TopoDS, kind)
    return cast(shape)


@dataclass
class Entity:
    id: int
    type: str
    text: str  # "#id=TYPE(...)"; no trailing semicolon


@dataclass(frozen=True)
class Step:
    """One evaluation step; leaves load, booleans combine two operands."""

    kind: str
    ref: int
    op: str = ""
    first: int = 0
    second: int = 0
    operand: int = 0
    payload: dict | None = None


def parse_records(text: str) -> dict[int, Entity]:
    """Parses the ``#id=ENTITY(...)`` records of a STEP data section."""
    records: dict[int, Entity] = {}
    for stmt in split_statements(text):
        m = ENTITY_RE.match(stmt)
        if not m:
            continue
        eid = int(m.group(1))
        body = m.group(2).strip()
        tm = TYPE_RE.match(body)
        records[eid] = Entity(eid, tm.group(1) if tm else "", f"#{eid}={body}")
    return records


def split_top_level(s: str) -> list[str]:
    """Splits on commas that are not inside parentheses or strings."""
    parts: list[str] = []
    depth = 0
    in_string = False
    start = 0
    i = 0
    while i < len(s):
        ch = s[i]
        if in_string:
            if ch == "'":
                if i + 1 < len(s) and s[i + 1] == "'":
                    i += 2
                    continue
                in_string = False
            i += 1
            continue
        if ch == "'":
            in_string = True
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        elif ch == "," and depth == 0:
            parts.append(s[start:i])
            start = i + 1
        i += 1
    parts.append(s[start:])
    return parts


def entity_args(entity: Entity) -> list[str]:
    i = entity.text.find("(")
    j = entity.text.rfind(")")
    if i < 0 or j < i:
        raise CsgEvalError(f"cannot parse the arguments of #{entity.id}")
    return split_top_level(entity.text[i + 1 : j])


def ref_of(arg: str) -> int:
    arg = arg.strip()
    if not arg.startswith("#"):
        raise CsgEvalError(f"expected an entity reference, got {arg!r}")
    return int(arg[1:])


def boolean_operands(entity: Entity) -> tuple[str, int, int]:
    args = entity_args(entity)
    if len(args) != 4:
        raise CsgEvalError(
            f"BOOLEAN_RESULT #{entity.id} has {len(args)} arguments, expected 4"
        )
    return args[1].strip(), ref_of(args[2]), ref_of(args[3])


def csg_roots(records: dict[int, Entity]) -> list[int]:
    """Returns the boolean-tree root of each CSG_SOLID, in file order."""
    roots: list[int] = []
    for eid in sorted(records):
        entity = records[eid]
        if entity.type != "CSG_SOLID":
            continue
        args = entity_args(entity)
        if len(args) != 2:
            raise CsgEvalError(
                f"CSG_SOLID #{entity.id} has {len(args)} arguments, expected 2"
            )
        roots.append(ref_of(args[1]))
    return roots


def string_arg(arg: str) -> str:
    """Returns a STEP string argument without its quotes."""
    value = arg.strip()
    if len(value) >= 2 and value[0] == "'" and value[-1] == "'":
        value = value[1:-1].replace("''", "'")
    return value


def csg_root_names(records: dict[int, Entity]) -> dict[int, str]:
    """Maps each CSG_SOLID root ref to the design name it carries.

    The evaluated result is named after the root instead of ``leaf_<ref>``, so
    the baked STEP keeps the design's body names.
    """
    names: dict[int, str] = {}
    for eid in sorted(records):
        entity = records[eid]
        if entity.type != "CSG_SOLID":
            continue
        args = entity_args(entity)
        if len(args) != 2:
            continue
        name = string_arg(args[0]).strip()
        if name:
            names[ref_of(args[1])] = name
    return names


def preferred_root_names(
    records: dict[int, Entity],
    roots: list[int],
    root_names: dict[int, str],
    extra_names: dict[int, str],
) -> dict[int, str]:
    """Maps the target leaf of every root to the root's design name.

    The first leaf in an evaluation plan is the base operand the boolean tree
    modifies; that is the body SolidCraft/OCCT names after the combine. Flat
    standalone solids take their name from their shape representation.
    """
    preferred: dict[int, str] = {}
    for root in roots:
        name = root_names.get(root) or extra_names.get(root)
        if not name:
            continue
        for step in evaluation_plan(records, root):
            if step.kind == "leaf":
                preferred[step.ref] = name.replace("'", "_")
                break
    return preferred


def shape_representation_names(records: dict[int, Entity]) -> dict[int, str]:
    """Maps each solid in a flat ADVANCED_BREP_SHAPE_REPRESENTATION to its name."""
    names: dict[int, str] = {}
    for eid in sorted(records):
        entity = records[eid]
        if entity.type != "ADVANCED_BREP_SHAPE_REPRESENTATION":
            continue
        args = entity_args(entity)
        if not args:
            continue
        name = string_arg(args[0]).strip()
        if name.endswith("-None"):
            name = name[: -len("-None")]
        if not name:
            continue
        for ref in _refs(entity.text):
            names.setdefault(ref, name)
    return names


def standalone_solid_roots(
    records: dict[int, Entity], csg_root_ids: list[int]
) -> list[int]:
    """Returns top-level non-CSG solid leaves (referenced by
    ADVANCED_BREP_SHAPE_REPRESENTATION and not already inside a CSG tree)."""
    used_in_csg: set[int] = set()
    for root in csg_root_ids:
        for step in evaluation_plan(records, root):
            used_in_csg.add(step.ref)
    roots: list[int] = []
    seen: set[int] = set()
    for eid in sorted(records):
        entity = records[eid]
        if entity.type != "ADVANCED_BREP_SHAPE_REPRESENTATION":
            continue
        for ref in _refs(entity.text):
            target = records.get(ref)
            if (
                target is not None
                and target.type in SOLID_TYPES
                and ref not in used_in_csg
                and ref not in seen
            ):
                seen.add(ref)
                roots.append(ref)
    return roots


def require_single_root(records: dict[int, Entity]) -> int:
    roots = csg_roots(records)
    if not roots:
        raise CsgEvalError(
            "no CSG_SOLID found; generate the file with Design::to_csg_step()"
        )
    if len(roots) > 1:
        raise CsgEvalError(f"expected one CSG_SOLID, found {len(roots)}")
    return roots[0]


def _step_string(arg: str) -> str:
    """Unquotes a STEP string argument and undoubles escaped quotes."""
    arg = arg.strip()
    if len(arg) >= 2 and arg[0] == "'" and arg[-1] == "'":
        arg = arg[1:-1]
    return arg.replace("''", "'")


def edge_feature_operand(entity: Entity) -> tuple[int, dict]:
    args = entity_args(entity)
    if len(args) != 3:
        raise CsgEvalError(
            f"MOONBIT_EDGE_FEATURE #{entity.id} has {len(args)} arguments, "
            "expected 3"
        )
    base_ref = ref_of(args[1])
    try:
        payload = json.loads(_step_string(args[2]))
    except json.JSONDecodeError as exc:
        raise CsgEvalError(
            f"MOONBIT_EDGE_FEATURE #{entity.id} has an invalid payload: {exc}"
        ) from exc
    return base_ref, payload


def evaluation_plan(records: dict[int, Entity], root: int) -> list[Step]:
    """Returns the post-order evaluation steps for one boolean tree."""
    plan: list[Step] = []
    visiting: set[int] = set()

    def visit(ref: int) -> None:
        if ref in visiting:
            raise CsgEvalError(f"cyclic boolean tree at #{ref}")
        entity = records.get(ref)
        if entity is None:
            raise CsgEvalError(f"CSG operand #{ref} is not defined")
        if entity.type == "BOOLEAN_RESULT":
            op, first, second = boolean_operands(entity)
            if op not in DRAW_OP:
                raise CsgEvalError(
                    f"unsupported boolean operator {op} on #{ref}"
                )
            visiting.add(ref)
            visit(first)
            visit(second)
            visiting.discard(ref)
            plan.append(Step("boolean", ref, op, first, second))
        elif entity.type == "MOONBIT_EDGE_FEATURE":
            base_ref, payload = edge_feature_operand(entity)
            visiting.add(ref)
            visit(base_ref)
            visiting.discard(ref)
            plan.append(Step("edge", ref, operand=base_ref, payload=payload))
        elif entity.type in SOLID_TYPES:
            plan.append(Step("leaf", ref))
        else:
            kind = entity.type or "complex entity"
            raise CsgEvalError(f"unsupported CSG operand #{ref} ({kind})")

    visit(root)
    return plan


def _refs(text: str) -> list[int]:
    return [int(x) for x in re.findall(r"#(\d+)", text)]


def _closure(records: dict[int, Entity], seeds: list[int]) -> set[int]:
    seen: set[int] = set()
    stack = list(seeds)
    while stack:
        eid = stack.pop()
        if eid in seen:
            continue
        entity = records.get(eid)
        if entity is None:
            raise CsgEvalError(f"reference to undefined entity #{eid}")
        seen.add(eid)
        stack.extend(_refs(entity.text))
    return seen


def _find_context(records: dict[int, Entity]) -> int:
    candidates = [
        e
        for e in records.values()
        if "GEOMETRIC_REPRESENTATION_CONTEXT" in e.text
    ]
    if not candidates:
        raise CsgEvalError("no GEOMETRIC_REPRESENTATION_CONTEXT found")
    for e in candidates:
        if "GLOBAL_UNIT_ASSIGNED_CONTEXT" in e.text:
            return e.id
    return candidates[0].id


def file_schema(text: str) -> str:
    """Returns the schema argument list, e.g. ``('AUTOMOTIVE_DESIGN {...}')``."""
    for stmt in split_statements(text):
        if stmt.strip().upper().startswith("FILE_SCHEMA"):
            i = stmt.find("(")
            j = stmt.rfind(")")
            if i >= 0 and j > i:
                return stmt[i + 1 : j].strip()
    return DEFAULT_SCHEMA


def header_section(text: str) -> str | None:
    """Returns the ``HEADER;`` ... ``ENDSEC;`` block, or ``None``."""
    start = text.find("HEADER;")
    if start < 0:
        return None
    end = text.find("ENDSEC;", start)
    if end < 0:
        return None
    return text[start : end + len("ENDSEC;")]


def preserve_input_header(input_text: str, output_path: Path) -> None:
    """Replaces OCCT's synthetic header with the source design's header.

    ``Design::to_csg_step`` writes the component description and the
    machine-readable feature record into the header (as comment and
    ``FILE_DESCRIPTION`` strings). OCCT's ``testwritestep`` replaces them with
    its own translator strings, so the evaluated artifact would otherwise lose
    the component documentation. The input header is self-contained (its
    strings carry no entity references), so it can be spliced into the
    evaluated file unchanged; the data section is not touched.
    """
    input_header = header_section(input_text)
    if input_header is None:
        return
    output_text = output_path.read_text()
    output_header = header_section(output_text)
    if output_header is None:
        return
    output_path.write_text(output_text.replace(output_header, input_header, 1))


# The largest per-coordinate bounding-box difference accepted when matching an
# evaluated solid to its source layer. A disjoint layer's evaluated bbox equals
# its nominal bbox to within the boolean tolerance; a fused solid matches no
# single layer and is therefore left uncolored.
COLOR_MATCH_TOL_MM = 2.0


def _shape_bbox(shape) -> list[float] | None:
    """Returns [x0, x1, y0, y1, z0, z1] for a shape, or None when empty.

    ``AddOptimal`` is required for color matching: smooth B-spline walls can
    inflate the conservative ``Add`` box by millimeters, so a valid one-solid-
    per-layer compound would otherwise fail the 0.5 mm match and lose colors.
    """
    from OCP.Bnd import Bnd_Box
    from OCP.BRepBndLib import BRepBndLib

    box = Bnd_Box()
    BRepBndLib.AddOptimal_s(shape, box)
    if box.IsVoid():
        return None
    lo = box.CornerMin()
    hi = box.CornerMax()
    return [lo.X(), hi.X(), lo.Y(), hi.Y(), lo.Z(), hi.Z()]


def _solid_count(shape) -> int:
    from OCP.TopAbs import TopAbs_SOLID
    from OCP.TopExp import TopExp_Explorer

    explorer = TopExp_Explorer(shape, TopAbs_SOLID)
    count = 0
    while explorer.More():
        count += 1
        explorer.Next()
    return count


def colorize_output(output_path: Path, layers_path: Path) -> bool:
    """Restores per-solid presentation colors from the layer records.

    ``testwritestep`` drops presentation styles. When the evaluated result is a
    disjoint compound with one solid per source layer, the layer records let us
    match each solid by bounding box and re-emit the STEP with XCAF colors.
    Returns True when the file was recolored. Missing OCP, a solid/layer count
    mismatch, or an ambiguous match leaves the uncolored file unchanged.
    """
    try:
        from OCP.BRepBndLib import BRepBndLib  # noqa: F401
        from OCP.IFSelect import IFSelect_RetDone
        from OCP.Quantity import Quantity_Color, Quantity_TOC_RGB
        from OCP.STEPCAFControl import (
            STEPCAFControl_Reader,
            STEPCAFControl_Writer,
        )
        from OCP.TCollection import TCollection_ExtendedString
        from OCP.TDataStd import TDataStd_Name
        try:  # OCP <= 7.8
            from OCP.TDF import TDF_Label, TDF_LabelSequence
        except ImportError:  # OCP >= 8
            from OCP.TDF import TDF_Label
            from OCP.collections import Sequence_TDF_Label as TDF_LabelSequence
        from OCP.TDocStd import TDocStd_Document
        from OCP.XCAFApp import XCAFApp_Application
        from OCP.XCAFDoc import XCAFDoc_ColorGen, XCAFDoc_DocumentTool
    except Exception:
        return False
    try:
        layers = json.loads(layers_path.read_text())
    except (OSError, json.JSONDecodeError):
        return False
    if not layers:
        return False

    app = XCAFApp_Application.GetApplication_s()
    doc = TDocStd_Document(TCollection_ExtendedString("XmlXCAF"))
    app.NewDocument(TCollection_ExtendedString("XmlXCAF"), doc)
    reader = STEPCAFControl_Reader()
    reader.SetColorMode(True)
    if reader.ReadFile(str(output_path)) != IFSelect_RetDone or not reader.Transfer(doc):
        return False
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    color_tool = XCAFDoc_DocumentTool.ColorTool_s(doc.Main())

    labels = TDF_LabelSequence()
    shape_tool.GetFreeShapes(labels)
    out_doc = doc
    out_color_tool = color_tool
    targets: list[tuple[object, list[float]]] = []
    compound_solids = []
    has_non_compound = False
    for i in range(1, labels.Length() + 1):
        label = labels.Value(i)
        if shape_tool.IsAssembly_s(label):
            has_non_compound = True
            comps = TDF_LabelSequence()
            shape_tool.GetComponents_s(label, comps)
            for j in range(1, comps.Length() + 1):
                component = comps.Value(j)
                referred = TDF_Label()
                use = component
                if shape_tool.GetReferredShape_s(component, referred):
                    use = referred
                shape = shape_tool.GetShape_s(use)
                bbox = _shape_bbox(shape)
                if bbox is not None and _solid_count(shape) == 1:
                    targets.append((use, bbox))
        else:
            shape = shape_tool.GetShape_s(label)
            count = _solid_count(shape)
            bbox = _shape_bbox(shape)
            if count == 1 and bbox is not None:
                has_non_compound = True
                targets.append((label, bbox))
            elif count > 1:
                from OCP.TopAbs import TopAbs_SOLID
                from OCP.TopExp import TopExp_Explorer

                exp = TopExp_Explorer(shape, TopAbs_SOLID)
                while exp.More():
                    compound_solids.append(exp.Current())
                    exp.Next()
    if compound_solids and not has_non_compound:
        out_doc = TDocStd_Document(TCollection_ExtendedString("XmlXCAF"))
        app.NewDocument(TCollection_ExtendedString("XmlXCAF"), out_doc)
        st2 = XCAFDoc_DocumentTool.ShapeTool_s(out_doc.Main())
        out_color_tool = XCAFDoc_DocumentTool.ColorTool_s(out_doc.Main())
        for solid in compound_solids:
            bbox = _shape_bbox(solid)
            if bbox is not None:
                targets.append((st2.AddShape(solid, False), bbox))
    if len(targets) != len(layers):
        return False

    pairs: list[tuple[float, float, int, int]] = []
    for target_index, (_label, bbox) in enumerate(targets):
        cx = 0.5 * (bbox[0] + bbox[1])
        cy = 0.5 * (bbox[2] + bbox[3])
        cz = 0.5 * (bbox[4] + bbox[5])
        wx = bbox[1] - bbox[0]
        wy = bbox[3] - bbox[2]
        for layer_index, layer in enumerate(layers):
            layer_bbox = layer.get("bbox") or []
            if len(layer_bbox) != 6:
                return False
            lb = [float(layer_bbox[k]) for k in range(6)]
            lcx = 0.5 * (lb[0] + lb[1])
            lcy = 0.5 * (lb[2] + lb[3])
            lcz = 0.5 * (lb[4] + lb[5])
            lwx = lb[1] - lb[0]
            lwy = lb[3] - lb[2]
            # Match by 3D center + axial Z bounds (invariant to XY rotation
            # of AABBs on circular gears), breaking concentric ties by XY span.
            center_dist = max(
                abs(cx - lcx),
                abs(cy - lcy),
                abs(cz - lcz),
                abs(bbox[4] - lb[4]),
                abs(bbox[5] - lb[5]),
            )
            size_diff = max(abs(wx - lwx), abs(wy - lwy))
            score = center_dist + 0.05 * size_diff
            pairs.append((score, center_dist, target_index, layer_index))
    pairs.sort()
    matched_targets: set[int] = set()
    matched_layers: set[int] = set()
    chosen: dict[int, int] = {}
    for _score, center_dist, target_index, layer_index in pairs:
        if target_index in matched_targets or layer_index in matched_layers:
            continue
        if center_dist > COLOR_MATCH_TOL_MM:
            continue
        matched_targets.add(target_index)
        matched_layers.add(layer_index)
        chosen[target_index] = layer_index
    if len(chosen) != len(targets):
        return False

    for target_index, (label, _bbox) in enumerate(targets):
        layer = layers[chosen[target_index]]
        name = layer.get("name")
        if name:
            TDataStd_Name.Set_s(label, TCollection_ExtendedString(str(name)))
        color = layer.get("color") or [0.5, 0.5, 0.5]
        quantity = Quantity_Color(
            float(color[0]), float(color[1]), float(color[2]), Quantity_TOC_RGB
        )
        out_color_tool.SetColor(label, quantity, XCAFDoc_ColorGen)

    writer = STEPCAFControl_Writer()
    writer.SetColorMode(True)
    writer.SetNameMode(True)
    if not writer.Transfer(out_doc):
        return False
    if writer.Write(str(output_path)) != IFSelect_RetDone:
        return False
    return True


@contextlib.contextmanager
def _quiet_stdout():
    """Silences the OCCT writers' `Write Done` banner on file descriptor 1."""
    with open(os.devnull, "w", encoding="utf-8") as devnull:
        old = os.dup(1)
        os.dup2(devnull.fileno(), 1)
        try:
            yield
        finally:
            os.dup2(old, 1)
            os.close(old)


def source_colors(records: dict[int, Entity]) -> dict[str, list[float]]:
    """Returns `COLOUR_RGB` colors by the design name they carry."""
    colors: dict[str, list[float]] = {}
    for eid in sorted(records):
        entity = records[eid]
        if entity.type != "COLOUR_RGB":
            continue
        args = entity_args(entity)
        if len(args) < 4:
            continue
        name = string_arg(args[0]).strip()
        if not name:
            continue
        try:
            colors[name] = [float(args[1]), float(args[2]), float(args[3])]
        except ValueError:
            continue
    return colors


def colorize_by_name(
    output_path: Path, colors: dict[str, list[float]]
) -> bool:
    """Restores the source design's per-body colors in a flat STEP by name.

    The evaluated bodies keep their design names, so a name match is exact and
    does not need the layer bounding boxes. Missing OCP or no matching names
    leave the file unchanged.
    """
    if not colors:
        return False
    try:
        from OCP.IFSelect import IFSelect_RetDone
        from OCP.Quantity import Quantity_Color, Quantity_TOC_RGB
        from OCP.STEPCAFControl import (
            STEPCAFControl_Reader,
            STEPCAFControl_Writer,
        )
        from OCP.TCollection import TCollection_ExtendedString
        from OCP.TDataStd import TDataStd_Name
        from OCP.TDocStd import TDocStd_Document
        from OCP.XCAFApp import XCAFApp_Application
        from OCP.XCAFDoc import XCAFDoc_ColorGen, XCAFDoc_DocumentTool
        try:  # OCP <= 7.8
            from OCP.TDF import TDF_Label, TDF_LabelSequence
        except ImportError:  # OCP >= 8
            from OCP.TDF import TDF_Label
            from OCP.collections import Sequence_TDF_Label as TDF_LabelSequence
    except Exception:
        return False

    def label_name(label) -> str:
        attr = TDataStd_Name()
        if label.FindAttribute(TDataStd_Name.GetID_s(), attr):
            return attr.Get().ToExtString()
        return ""

    app = XCAFApp_Application.GetApplication_s()
    doc = TDocStd_Document(TCollection_ExtendedString("XmlXCAF"))
    app.NewDocument(TCollection_ExtendedString("XmlXCAF"), doc)
    reader = STEPCAFControl_Reader()
    reader.SetColorMode(True)
    if reader.ReadFile(str(output_path)) != IFSelect_RetDone or not reader.Transfer(doc):
        return False
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    color_tool = XCAFDoc_DocumentTool.ColorTool_s(doc.Main())

    labels = TDF_LabelSequence()
    shape_tool.GetFreeShapes(labels)
    text = output_path.read_text(encoding="utf-8", errors="ignore")
    solid_names = [
        match.replace("''", "'")
        for match in re.findall(r"MANIFOLD_SOLID_BREP\('((?:[^']|'')*)'", text)
    ]
    from OCP.TopAbs import TopAbs_SOLID
    from OCP.TopExp import TopExp_Explorer

    targets: list[tuple[object, str]] = []
    for i in range(1, labels.Length() + 1):
        label = labels.Value(i)
        if shape_tool.IsAssembly_s(label):
            comps = TDF_LabelSequence()
            shape_tool.GetComponents_s(label, comps)
            for j in range(1, comps.Length() + 1):
                component = comps.Value(j)
                referred = TDF_Label()
                use = component
                if shape_tool.GetReferredShape_s(component, referred):
                    use = referred
                targets.append((shape_tool.GetShape_s(use), label_name(use)))
        else:
            shape = shape_tool.GetShape_s(label)
            solid_count = 0
            exp = TopExp_Explorer(shape, TopAbs_SOLID)
            while exp.More():
                solid_count += 1
                exp.Next()
            if solid_count <= 1:
                targets.append((shape, label_name(label)))
            else:
                exp = TopExp_Explorer(shape, TopAbs_SOLID)
                index = 0
                while exp.More():
                    name = solid_names[index] if index < len(solid_names) else ""
                    targets.append((exp.Current(), name))
                    index += 1
                    exp.Next()

    layers = []
    only_color = next(iter(colors.values())) if len(colors) == 1 else None
    for shape, name in targets:
        bbox = _shape_bbox(shape)
        if bbox is None:
            return False
        color = colors.get(name)
        if color is None and len(targets) == 1 and only_color is not None:
            color = only_color
        if color is None:
            color = [0.5, 0.5, 0.5]
        layers.append({"name": name or "body", "color": color, "bbox": bbox})
    if not layers:
        return False
    with tempfile.NamedTemporaryFile(
        "w", suffix=".json", delete=False, encoding="utf-8", dir="/tmp"
    ) as handle:
        json.dump(layers, handle)
        layers_path = Path(handle.name)
    try:
        with _quiet_stdout():
            return colorize_output(output_path, layers_path)
    finally:
        layers_path.unlink(missing_ok=True)



def write_leaf(
    records: dict[int, Entity],
    leaf_ref: int,
    context_ref: int,
    out_path: Path,
    schema: str,
    leaf_name: str = "operand",
) -> None:
    """Writes one leaf solid as a standalone, readable flat STEP document."""
    selected = _closure(records, [leaf_ref, context_ref])
    next_id = max(records) + 1
    fresh: list[str] = []

    def new(text: str) -> int:
        nonlocal next_id
        eid = next_id
        next_id += 1
        fresh.append(f"#{eid}={text};")
        return eid

    origin = new("CARTESIAN_POINT('',(0.0,0.0,0.0))")
    axis = new("DIRECTION('',(0.0,0.0,1.0))")
    ref_direction = new("DIRECTION('',(1.0,0.0,0.0))")
    placement = new(
        f"AXIS2_PLACEMENT_3D('',#{origin},#{axis},#{ref_direction})"
    )
    application = new(
        "APPLICATION_CONTEXT('core data for automotive mechanical design processes')"
    )
    product_context = new(f"PRODUCT_CONTEXT('',#{application},'mechanical')")
    product = new(
        f"PRODUCT('{leaf_name}','{leaf_name}','',(#{product_context}))"
    )
    formation = new(f"PRODUCT_DEFINITION_FORMATION('','',#{product})")
    definition_context = new(
        f"PRODUCT_DEFINITION_CONTEXT('part definition',#{application},'design')"
    )
    definition = new(f"PRODUCT_DEFINITION('','',#{formation},#{definition_context})")
    definition_shape = new(f"PRODUCT_DEFINITION_SHAPE('','',#{definition})")
    representation = new(
        "ADVANCED_BREP_SHAPE_REPRESENTATION("
        f"'{leaf_name}',(#{placement},#{leaf_ref}),#{context_ref})"
    )
    new(f"SHAPE_DEFINITION_REPRESENTATION(#{definition_shape},#{representation})")

    lines = [
        "ISO-10303-21;",
        "HEADER;",
        "FILE_DESCRIPTION(('CSG operand'),'2;1');",
        "FILE_NAME('operand.step','1970-01-01T00:00:00',('gmlewis'),"
        "('gmlewis/step'),'gmlewis/step','moonbit','none');",
        f"FILE_SCHEMA({schema});",
        "ENDSEC;",
        "DATA;",
    ]
    for eid in sorted(selected):
        text = records[eid].text
        if eid == leaf_ref and leaf_name != "operand":
            text = re.sub(
                r"^(#\d+\s*=\s*(?:MANIFOLD_SOLID_BREP|BREP_WITH_VOIDS)\s*\(\s*)'[^']*'",
                rf"\1'{leaf_name}'",
                text,
                count=1,
            )
        lines.append(f"{text};")
    lines.extend(fresh)
    lines.extend(["ENDSEC;", "END-ISO-10303-21;"])
    out_path.write_text("\n".join(lines) + "\n")


def write_operands(
    records: dict[int, Entity],
    leaves: list[tuple[int, str]],
    context_ref: int,
    out_path: Path,
    schema: str,
) -> None:
    """Writes several leaf solids into one STEP document as separate products.

    One file with one product per leaf lets the evaluator import every CSG
    operand in a single call instead of one call per leaf. Source entities
    shared between leaves are written once.
    """
    selected: set[int] = set()
    for leaf_ref, _ in leaves:
        selected |= _closure(records, [leaf_ref, context_ref])
    next_id = max(records) + 1
    fresh: list[str] = []

    def new(text: str) -> int:
        nonlocal next_id
        eid = next_id
        next_id += 1
        fresh.append(f"#{eid}={text};")
        return eid

    origin = new("CARTESIAN_POINT('',(0.0,0.0,0.0))")
    axis = new("DIRECTION('',(0.0,0.0,1.0))")
    ref_direction = new("DIRECTION('',(1.0,0.0,0.0))")
    placement = new(
        f"AXIS2_PLACEMENT_3D('',#{origin},#{axis},#{ref_direction})"
    )
    application = new(
        "APPLICATION_CONTEXT('core data for automotive mechanical design processes')"
    )
    definition_context = new(
        f"PRODUCT_DEFINITION_CONTEXT('part definition',#{application},'design')"
    )
    for leaf_ref, leaf_name in leaves:
        name = leaf_name.replace("'", "''")
        product_context = new(f"PRODUCT_CONTEXT('',#{application},'mechanical')")
        product = new(
            f"PRODUCT('{name}','{name}','',(#{product_context}))"
        )
        formation = new(f"PRODUCT_DEFINITION_FORMATION('','',#{product})")
        definition = new(
            f"PRODUCT_DEFINITION('','',#{formation},#{definition_context})"
        )
        definition_shape = new(f"PRODUCT_DEFINITION_SHAPE('','',#{definition})")
        representation = new(
            "ADVANCED_BREP_SHAPE_REPRESENTATION("
            f"'{name}',(#{placement},#{leaf_ref}),#{context_ref})"
        )
        new(
            f"SHAPE_DEFINITION_REPRESENTATION"
            f"(#{definition_shape},#{representation})"
        )

    lines = [
        "ISO-10303-21;",
        "HEADER;",
        "FILE_DESCRIPTION(('CSG operands'),'2;1');",
        "FILE_NAME('operands.step','1970-01-01T00:00:00',('gmlewis'),"
        "('gmlewis/step'),'gmlewis/step','moonbit','none');",
        f"FILE_SCHEMA({schema});",
        "ENDSEC;",
        "DATA;",
    ]
    quoted = {ref: name.replace("'", "''") for ref, name in leaves}
    for eid in sorted(selected):
        text = records[eid].text
        if eid in quoted:
            text = re.sub(
                r"^(#\d+\s*=\s*(?:MANIFOLD_SOLID_BREP|"
                r"BREP_WITH_VOIDS)\s*\(\s*)'[^']*'",
                rf"\1'{quoted[eid]}'",
                text,
                count=1,
            )
        lines.append(f"{text};")
    lines.extend(fresh)
    lines.extend(["ENDSEC;", "END-ISO-10303-21;"])
    out_path.write_text("\n".join(lines) + "\n")


def _solidcraft_tool() -> str | None:
    if os.environ.get("CSG_EVAL_BACKEND", "").lower() == "occt":
        return None
    home_bin = Path.home() / "tools" / "bin" / "solidcraft-cli"
    if home_bin.is_file() and os.access(home_bin, os.X_OK):
        return str(home_bin)
    return shutil.which("solidcraft-cli")


def _draw_tool() -> str | None:
    return shutil.which("occt-draw") or shutil.which("DRAWEXE")


CSG_CACHE_VERSION = "1"


def _tool_fingerprint() -> str:
    """A short fingerprint of the chosen evaluator and its binary."""
    parts = [os.environ.get("CSG_EVAL_BACKEND", "")]
    for tool in (_solidcraft_tool(), _draw_tool()):
        if not tool:
            continue
        try:
            stat = os.stat(tool)
            parts.append(f"{tool}:{stat.st_size}:{stat.st_mtime_ns}")
        except OSError:
            parts.append(tool)
    return "|".join(parts)


def _cache_root(explicit: str | Path | None) -> Path | None:
    if explicit is not None:
        base = Path(explicit)
    else:
        base = Path(
            os.environ.get(
                "XDG_CACHE_HOME", str(Path.home() / ".cache")
            )
        ) / "gmlewis-step-csg"
    try:
        base.mkdir(parents=True, exist_ok=True)
    except OSError:
        return None
    return base


def _cache_key(text: str, layers_bytes: bytes) -> str:
    """Content key for an evaluated result: source, layers, script, kernel."""
    digest = hashlib.sha256()
    try:
        script = Path(__file__).read_bytes()
    except OSError:
        script = b""
    for part in (
        CSG_CACHE_VERSION.encode(),
        script,
        text.encode("utf-8"),
        layers_bytes,
        _tool_fingerprint().encode(),
    ):
        digest.update(part)
        digest.update(b"\0")
    return digest.hexdigest()


def _cache_store(cache_path: Path | None, output_path: Path) -> None:
    if cache_path is None:
        return
    try:
        tmp = cache_path.with_name(
            f"{cache_path.name}.{os.getpid()}.tmp"
        )
        shutil.copy2(output_path, tmp)
        os.replace(tmp, cache_path)
    except OSError:
        return


def _tcl_path(path: Path) -> str:
    return str(path).replace("\\", "\\\\").replace('"', '\\"')


def _shape_name(records: dict[int, Entity], ref: int) -> str:
    if records[ref].type in ("BOOLEAN_RESULT", "MOONBIT_EDGE_FEATURE"):
        return f"r{ref}"
    return f"s{ref}"


def _vec3(v: list[float]) -> tuple[float, float, float]:
    return (float(v[0]), float(v[1]), float(v[2]))


def _length(v: tuple[float, ...]) -> float:
    return math.sqrt(sum(c * c for c in v))


def _norm(v: tuple[float, ...]) -> tuple[float, ...]:
    length = _length(v)
    if length < 1.0e-12:
        return tuple(0.0 for _ in v)
    return tuple(c / length for c in v)


def _dot(a: tuple[float, ...], b: tuple[float, ...]) -> float:
    return sum(x * y for x, y in zip(a, b))


def _bbox_distance(point: tuple[float, float, float], bb) -> float:
    xmin, ymin, zmin, xmax, ymax, zmax = bb
    dx = max(xmin - point[0], 0.0, point[0] - xmax)
    dy = max(ymin - point[1], 0.0, point[1] - ymax)
    dz = max(zmin - point[2], 0.0, point[2] - zmax)
    return math.sqrt(dx * dx + dy * dy + dz * dz)


def edge_bounds(tool: str, leaf_path: Path, timeout: int) -> list[tuple]:
    """Returns ``(index, xmin, ymin, zmin, xmax, ymax, zmax)`` for each edge."""
    with tempfile.TemporaryDirectory(prefix="edge-bounds-", dir="/tmp") as tmp:
        csv_path = Path(tmp) / "edges.csv"
        script = "\n".join(
            [
                "pload ALL",
                f'testreadstep "{_tcl_path(leaf_path)}" s',
                "set els [explode s E]",
                f'set f [open "{_tcl_path(csv_path)}" w]',
                "set i 0",
                'foreach e $els { incr i; puts $f "$i [bounding $e]" }',
                "close $f",
            ]
        )
        proc = subprocess.run(
            [tool, "-b"],
            input=script + "\n",
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        if not csv_path.exists() or not csv_path.read_text().strip():
            raise CsgEvalError(
                "OCCT could not explode the edge-feature base into edges:\n"
                + _tail(proc.stdout + proc.stderr)
            )
        rows: list[tuple] = []
        for line in csv_path.read_text().splitlines():
            parts = line.split()
            if len(parts) != 7:
                continue
            try:
                index = int(parts[0])
                nums = [float(x) for x in parts[1:]]
            except ValueError:
                continue
            rows.append((index, *nums))
        return rows


def select_edges(
    tool: str,
    leaf_path: Path,
    payload: dict,
    timeout: int,
) -> list[int]:
    """Resolves an `EdgeSelector` JSON payload into 1-based edge indices."""
    selector = payload.get("selector") or {"kind": "all"}
    rows = edge_bounds(tool, leaf_path, timeout)
    if not rows:
        raise CsgEvalError("edge selection found no edges")
    kind = selector.get("kind", "all")
    if kind == "all":
        return [row[0] for row in rows]
    if kind == "indices":
        out: list[int] = []
        for raw in selector.get("indices", []):
            index = int(raw)
            if index < 1 or index > len(rows):
                raise CsgEvalError(
                    f"edge index {index} is out of range 1..{len(rows)}"
                )
            out.append(index)
        return out
    if kind == "direction":
        direction = _norm(_vec3(selector["dir"]))
        tol = math.cos(math.radians(float(selector.get("tol_deg", 1.0))))
        out = []
        for row in rows:
            _index, xmin, ymin, zmin, xmax, ymax, zmax = row
            diag = (xmax - xmin, ymax - ymin, zmax - zmin)
            if _length(diag) < 1.0e-9:
                continue
            if abs(_dot(_norm(diag), direction)) >= tol:
                out.append(row[0])
        return out
    if kind == "perpendicular":
        direction = _norm(_vec3(selector["dir"]))
        tol = math.sin(math.radians(float(selector.get("tol_deg", 1.0))))
        out = []
        for row in rows:
            _index, xmin, ymin, zmin, xmax, ymax, zmax = row
            diag = (xmax - xmin, ymax - ymin, zmax - zmin)
            if _length(diag) < 1.0e-9:
                continue
            if abs(_dot(_norm(diag), direction)) <= tol:
                out.append(row[0])
        return out
    if kind == "near_point":
        point = _vec3(selector["point"])
        radius = float(selector["radius"])
        return [
            row[0] for row in rows if _bbox_distance(point, row[1:]) <= radius
        ]
    if kind == "plane_z":
        z_target = float(selector.get("z", 0.0))
        tol = float(selector.get("tol", 0.05))
        return [
            row[0]
            for row in rows
            if abs(row[3] - z_target) <= tol and abs(row[6] - z_target) <= tol
        ]
    raise CsgEvalError(f"unsupported edge selector kind {kind!r}")


def ocp_multi_chamfer(
    base_path: Path,
    selector: dict,
    size: float,
    output_path: Path,
) -> None:
    """Chamfers several edges in one OCCT operation.

    DRAW's ``chamf`` exposes one edge per call. A cap-boundary chamfer needs
    every top/bottom boundary edge at once, so use OCP's MakeChamfer directly.
    OCP must select its own edges: DRAW and OCP number the same STEP edges
    differently, so DRAW indices cannot be reused here.
    """
    try:
        from OCP.BRepAdaptor import BRepAdaptor_Curve
        from OCP.BRepCheck import BRepCheck_Analyzer
        from OCP.BRepFilletAPI import BRepFilletAPI_MakeChamfer
        from OCP.IFSelect import IFSelect_RetDone
        from OCP.STEPControl import (
            STEPControl_AsIs,
            STEPControl_Reader,
            STEPControl_Writer,
        )
        from OCP.TopAbs import TopAbs_EDGE
        from OCP.TopExp import TopExp_Explorer
    except Exception as exc:  # noqa: BLE001
        raise CsgEvalError(
            f"multi-edge chamfer requires OCP: {exc}"
        ) from exc
    reader = STEPControl_Reader()
    if reader.ReadFile(str(base_path)) != IFSelect_RetDone:
        raise CsgEvalError(f"cannot read chamfer base {base_path}")
    reader.TransferRoots()
    shape = reader.OneShape()
    kind = selector.get("kind", "all")
    radii = [float(value) for value in (selector.get("radii") or [])]
    z_filter = selector.get("z")
    radial_tol = float(selector.get("tol", 1.0e-3))
    direction = (
        _norm(_vec3(selector["dir"]))
        if kind in ("direction", "perpendicular")
        else None
    )
    limit = (
        math.sin(math.radians(float(selector.get("tol_deg", 1.0))))
        if kind == "perpendicular"
        else math.cos(math.radians(float(selector.get("tol_deg", 1.0))))
        if kind == "direction"
        else 0.0
    )
    explorer = TopExp_Explorer(shape, TopAbs_EDGE)
    selected_edges = []
    while explorer.More():
        edge = _topods_cast("Edge", explorer.Current())
        curve = BRepAdaptor_Curve(edge)
        keep = kind == "all"
        if kind in ("direction", "perpendicular"):
            first = curve.FirstParameter()
            last = curve.LastParameter()
            dirs = []
            for sample in range(8):
                a = first + (last - first) * sample / 8.0
                b = first + (last - first) * (sample + 1) / 8.0
                p = curve.Value(a)
                q = curve.Value(b)
                tangent = _norm((q.X() - p.X(), q.Y() - p.Y(), q.Z() - p.Z()))
                dirs.append(abs(_dot(tangent, direction)))
            keep = (
                all(value <= limit for value in dirs)
                if kind == "perpendicular"
                else all(value >= limit for value in dirs)
            )
        elif kind == "radii":
            first = curve.FirstParameter()
            last = curve.LastParameter()
            keep = True
            for sample in range(9):
                p = curve.Value(first + (last - first) * sample / 8.0)
                radius = math.hypot(p.X(), p.Y())
                if not any(abs(radius - value) <= radial_tol for value in radii):
                    keep = False
                    break
                if z_filter is not None and abs(p.Z() - float(z_filter)) > radial_tol:
                    keep = False
                    break
        elif kind == "plane_z":
            z_target = float(z_filter) if z_filter is not None else 0.0
            first = curve.FirstParameter()
            last = curve.LastParameter()
            keep = True
            for sample in range(9):
                p = curve.Value(first + (last - first) * sample / 8.0)
                if abs(p.Z() - z_target) > radial_tol:
                    keep = False
                    break
        if keep:
            selected_edges.append(edge)
        explorer.Next()
    if not selected_edges:
        raise CsgEvalError("multi-edge chamfer selector matched no edges")
    maker = BRepFilletAPI_MakeChamfer(shape)
    for edge in selected_edges:
        maker.Add(size, edge)
    maker.Build()
    if not maker.IsDone():
        raise CsgEvalError("OCCT could not build the multi-edge chamfer")
    result = maker.Shape()
    if not BRepCheck_Analyzer(result).IsValid():
        raise CsgEvalError("OCCT multi-edge chamfer produced an invalid shape")
    writer = STEPControl_Writer()
    if writer.Transfer(result, STEPControl_AsIs) != IFSelect_RetDone:
        raise CsgEvalError("cannot transfer the multi-edge chamfer result")
    if not writer.Write(str(output_path)):
        raise CsgEvalError("cannot write the multi-edge chamfer result")


def _verify_solidcraft_output(output_path: Path, expected_roots: int) -> bool:
    """Reject degenerate/sliver or invalid STEP output from solidcraft-cli so
    ``evaluate`` falls back to Python OCP instead of caching a collapsed solid."""
    try:
        from OCP.BRepCheck import BRepCheck_Analyzer
        from OCP.BRepGProp import BRepGProp
        from OCP.GProp import GProp_GProps
        from OCP.IFSelect import IFSelect_RetDone
        from OCP.STEPControl import STEPControl_Reader
        from OCP.TopAbs import TopAbs_SOLID
        from OCP.TopExp import TopExp_Explorer
    except Exception:
        return True

    reader = STEPControl_Reader()
    if reader.ReadFile(str(output_path)) != IFSelect_RetDone:
        return False
    reader.TransferRoots()
    shape = reader.OneShape()
    if shape.IsNull() or not BRepCheck_Analyzer(shape).IsValid():
        print(
            f"warning: solidcraft-cli produced invalid B-Rep for {output_path.name}; falling back to OCP",
            file=sys.stderr,
        )
        return False
    exp = TopExp_Explorer(shape, TopAbs_SOLID)
    solid_count = 0
    min_vol = float("inf")
    while exp.More():
        solid_count += 1
        props = GProp_GProps()
        BRepGProp.VolumeProperties_s(exp.Current(), props)
        vol = abs(props.Mass())
        if vol < min_vol:
            min_vol = vol
        exp.Next()
    if solid_count < expected_roots or min_vol < 1.0e-2:
        print(
            f"warning: solidcraft-cli produced degenerate output for {output_path.name} "
            f"(solids={solid_count}/{expected_roots}, min_vol={min_vol:.6g} mm3); falling back to OCP",
            file=sys.stderr,
        )
        return False
    return True


def evaluate_with_solidcraft(
    text: str,
    records: dict[int, Entity],
    roots: list[int],
    preferred: dict[int, str],
    context_ref: int,
    schema: str,
    output_path: Path,
    timeout: int,
    layers_path: Path | None,
) -> str | None:
    """Evaluates pure boolean CSG trees via ``solidcraft-cli`` (SMLib)."""
    sc_tool = _solidcraft_tool()
    if sc_tool is None:
        return None
    all_steps: list[Step] = []
    for root in roots:
        all_steps.extend(evaluation_plan(records, root))
    if any(step.kind == "edge" for step in all_steps):
        return None
    first_uses: dict[int, int] = {}
    tool_uses: dict[int, int] = {}
    for step in all_steps:
        if step.kind == "boolean":
            first_uses[step.first] = first_uses.get(step.first, 0) + 1
            tool_uses[step.second] = tool_uses.get(step.second, 0) + 1
    for root in roots:
        first_uses[root] = first_uses.get(root, 0) + 1
    if any(cnt > 1 for cnt in first_uses.values()):
        return None
    if any(ref in tool_uses for ref in first_uses):
        return None

    with tempfile.TemporaryDirectory(prefix="csg-sc-", dir="/tmp") as tmp:
        tmpdir = Path(tmp)
        leaves: list[tuple[int, str]] = []
        inserted: set[int] = set()
        used_names: set[str] = set()
        for step in all_steps:
            if step.kind != "leaf" or step.ref in inserted:
                continue
            inserted.add(step.ref)
            base = preferred.get(step.ref, f"leaf_{step.ref}")
            bname = base
            suffix = 2
            while bname in used_names:
                bname = f"{base}_{suffix}"
                suffix += 1
            used_names.add(bname)
            leaves.append((step.ref, bname))
        leaf_bodies = {ref: name for ref, name in leaves}

        def build_script(inserts: list[dict]) -> list[dict]:
            script = list(inserts)
            body_of = dict(leaf_bodies)
            uses = dict(tool_uses)

            pending_op: str | None = None
            pending_target_ref: int | None = None
            pending_out_ref: int | None = None
            pending_tools: list[int] = []

            def flush_pending() -> None:
                nonlocal pending_op, pending_target_ref
                nonlocal pending_out_ref, pending_tools
                if (
                    pending_op is None
                    or pending_target_ref is None
                    or pending_out_ref is None
                ):
                    return
                target_body = body_of[pending_target_ref]
                keep = any(uses.get(t, 0) > 1 for t in pending_tools)
                params: dict = {
                    "target": target_body,
                    "tools": [body_of[t] for t in pending_tools],
                    "operation": SC_OP[pending_op],
                }
                if keep:
                    params["keep_tools"] = True
                script.append({"command": "solid.combine", "params": params})
                for t in pending_tools:
                    if t in uses:
                        uses[t] -= 1
                body_of[pending_out_ref] = target_body
                pending_op = None
                pending_target_ref = None
                pending_out_ref = None
                pending_tools = []

            for step in all_steps:
                if step.kind != "boolean":
                    continue
                if (
                    step.op in (".DIFFERENCE.", ".UNION.")
                    and pending_op == step.op
                    and pending_out_ref == step.first
                ):
                    pending_out_ref = step.ref
                    pending_tools.append(step.second)
                else:
                    flush_pending()
                    pending_op = step.op
                    pending_target_ref = step.first
                    pending_out_ref = step.ref
                    pending_tools = [step.second]
            flush_pending()

            script.append(
                {
                    "command": "file.export_step",
                    "params": {
                        "path": str(output_path),
                        "bodies": [body_of[r] for r in roots],
                    },
                }
            )
            return script

        def run_script(script: list[dict], tag: str) -> str | None:
            output_path.unlink(missing_ok=True)
            script_path = tmpdir / f"script-{tag}.json"
            script_path.write_text(json.dumps(script))
            try:
                proc = subprocess.run(
                    [
                        sc_tool,
                        "run",
                        str(script_path),
                        "--validation",
                        "off",
                        "--quiet",
                    ],
                    capture_output=True,
                    text=True,
                    timeout=timeout,
                )
            except subprocess.TimeoutExpired:
                return None
            if (
                proc.returncode != 0
                or not output_path.exists()
                or output_path.stat().st_size == 0
            ):
                return None
            return proc.stdout + proc.stderr

        log: str | None = None
        if len(leaves) > 1:
            operands_path = tmpdir / "operands.step"
            write_operands(records, leaves, context_ref, operands_path, schema)
            log = run_script(
                build_script(
                    [
                        {
                            "command": "file.insert_step",
                            "params": {
                                "path": str(operands_path),
                                "flatten": True,
                                "names": "product",
                            },
                        }
                    ]
                ),
                "operands",
            )
        if log is None:
            inserts: list[dict] = []
            for leaf_ref, bname in leaves:
                leaf_path = tmpdir / f"leaf-{leaf_ref}.step"
                write_leaf(
                    records,
                    leaf_ref,
                    context_ref,
                    leaf_path,
                    schema,
                    leaf_name=bname,
                )
                inserts.append(
                    {
                        "command": "file.insert_step",
                        "params": {"path": str(leaf_path)},
                    }
                )
            log = run_script(build_script(inserts), "leaves")
        if log is None:
            return None
        if not _verify_solidcraft_output(output_path, len(roots)):
            output_path.unlink(missing_ok=True)
            return None

    colored = layers_path is not None and colorize_output(output_path, layers_path)
    if not colored:
        colorize_by_name(output_path, source_colors(records))
    preserve_input_header(text, output_path)
    return log


def evaluate(
    input_path: Path,
    output_path: Path,
    timeout: int = 1800,
    layers_path: Path | None = None,
    cache_dir: str | Path | None = None,
    use_cache: bool = True,
) -> str:
    """Evaluates the CSG tree and writes a flat B-Rep STEP file.

    Prefers ``solidcraft-cli`` (SMLib) for fast boolean evaluation and falls
    back to OCCT (``DRAWEXE`` / ``occt-draw``) when unavailable or when edge
    features are present. Raises ``CsgEvalError`` on failure.
    """
    text = input_path.read_text()
    records = parse_records(text)
    roots = csg_roots(records)
    if not roots:
        # A design with no booleans has nothing to evaluate: to_csg_step()
        # already emitted ordinary flat B-Reps for its leaves. Pass the design's
        # own STEP through unchanged so --eval works for every design, not only
        # those containing a boolean tree. No kernel is needed in this case.
        shutil.copy2(input_path, output_path)
        return "no CSG_SOLID: design has no booleans; passed through the flat B-Rep unchanged\n"
    all_roots = roots + standalone_solid_roots(records, roots)
    root_names = csg_root_names(records)
    preferred = preferred_root_names(
        records, all_roots, root_names, shape_representation_names(records)
    )
    context_ref = _find_context(records)
    schema = file_schema(text)

    cache_path: Path | None = None
    if use_cache:
        layers_bytes = (
            layers_path.read_bytes()
            if layers_path is not None and layers_path.is_file()
            else b""
        )
        cache_root = _cache_root(cache_dir)
        if cache_root is not None:
            cache_path = cache_root / (_cache_key(text, layers_bytes) + ".step")
            if cache_path.is_file() and cache_path.stat().st_size > 0:
                shutil.copy2(cache_path, output_path)
                return f"CSG cache hit: {cache_path}\n"

    sc_out = evaluate_with_solidcraft(
        text,
        records,
        all_roots,
        preferred,
        context_ref,
        schema,
        output_path,
        timeout,
        layers_path,
    )
    if sc_out is not None:
        _cache_store(cache_path, output_path)
        return sc_out

    tool = _draw_tool()
    if tool is None:
        raise CsgEvalError(
            "neither solidcraft-cli nor occt-draw / DRAWEXE is on PATH"
        )
    roots = all_roots

    with tempfile.TemporaryDirectory(prefix="csg-eval-", dir="/tmp") as tmp:
        tmpdir = Path(tmp)
        commands = ["pload ALL"]
        for root in roots:
            for step in evaluation_plan(records, root):
                if step.kind == "leaf":
                    leaf_path = tmpdir / f"leaf-{step.ref}.step"
                    write_leaf(
                        records,
                        step.ref,
                        context_ref,
                        leaf_path,
                        schema,
                        leaf_name=preferred.get(step.ref, "operand"),
                    )
                    commands.append(
                        f'testreadstep "{_tcl_path(leaf_path)}" s{step.ref}'
                    )
                elif step.kind == "boolean":
                    first = _shape_name(records, step.first)
                    second = _shape_name(records, step.second)
                    commands.append(
                        f"{DRAW_OP[step.op]} r{step.ref} {first} {second}"
                    )
                elif step.kind == "edge":
                    base = _shape_name(records, step.operand)
                    if records[step.operand].type not in SOLID_TYPES:
                        raise CsgEvalError(
                            "edge feature base must be a single solid, "
                            "not a boolean result"
                        )
                    leaf_path = tmpdir / f"leaf-{step.operand}.step"
                    payload = step.payload or {}
                    op = payload.get("op")
                    size = float(payload.get("size", 0.0))
                    selector = payload.get("selector") or {"kind": "all"}
                    # A radial selector depends on the actual curve geometry,
                    # not on DRAW's bounding boxes, so it always uses the OCP
                    # multi-edge chamfer path.
                    if op == "chamfer" and selector.get("kind") in (
                        "radii",
                        "plane_z",
                    ):
                        angle = payload.get("angle")
                        if angle is not None and abs(float(angle) - 45.0) > 1e-6:
                            raise CsgEvalError(
                                "angled chamfer needs a reference face; only "
                                "equal-distance (45 degree) chamfers are "
                                "supported"
                            )
                        chamfer_path = tmpdir / f"chamfer-{step.ref}.step"
                        ocp_multi_chamfer(
                            leaf_path, selector, size, chamfer_path
                        )
                        commands.append(
                            f'testreadstep "{_tcl_path(chamfer_path)}" '
                            f"r{step.ref}"
                        )
                        continue
                    selected = select_edges(tool, leaf_path, payload, timeout)
                    if op == "fillet":
                        if not selected:
                            raise CsgEvalError(
                                "fillet selector matched no edges"
                            )
                        commands.append(f"explode {base} E")
                        pairs = " ".join(
                            f"{size} {base}_{index}" for index in selected
                        )
                        commands.append(f"blend r{step.ref} {base} {pairs}")
                    elif op == "chamfer":
                        if not selected:
                            raise CsgEvalError(
                                "chamfer selector matched no edges"
                            )
                        angle = payload.get("angle")
                        if angle is not None and abs(float(angle) - 45.0) > 1e-6:
                            raise CsgEvalError(
                                "angled chamfer needs a reference face; only "
                                "equal-distance (45 degree) chamfers are "
                                "supported"
                            )
                        if len(selected) == 1:
                            commands.append(f"explode {base} E")
                            commands.append(
                                f"chamf r{step.ref} {base} "
                                f"{base}_{selected[0]} {size}"
                            )
                        else:
                            chamfer_path = tmpdir / f"chamfer-{step.ref}.step"
                            ocp_multi_chamfer(
                                leaf_path,
                                payload.get("selector") or {"kind": "all"},
                                size,
                                chamfer_path,
                            )
                            commands.append(
                                f'testreadstep "{_tcl_path(chamfer_path)}" '
                                f"r{step.ref}"
                            )
                    else:
                        raise CsgEvalError(
                            f"unsupported edge operation {op!r}"
                        )
                else:
                    raise CsgEvalError(f"unsupported step kind {step.kind!r}")
        result = _shape_name(records, roots[0])
        for index, root in enumerate(roots[1:]):
            name = f"fused-{index}"
            commands.append(f"bfuse {name} {result} {_shape_name(records, root)}")
            result = name
        commands.append(f"checkshape {result}")
        commands.append(f'testwritestep "{_tcl_path(output_path)}" {result}')

        if os.environ.get("CSG_EVAL_DEBUG"):
            print("COMMANDS:\n" + "\n".join(commands), file=sys.stderr)

        try:
            proc = subprocess.run(
                [tool, "-b"],
                input="\n".join(commands) + "\n",
                capture_output=True,
                text=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired as exc:
            raise CsgEvalError(f"OCCT timed out after {timeout} s") from exc

    output = proc.stdout + proc.stderr
    if "is not a topological shape" in output:
        raise CsgEvalError(
            "OCCT could not load an operand as a topological shape:\n"
            + _tail(output)
        )
    if "This shape seems to be valid" not in output:
        raise CsgEvalError(
            "OCCT checkshape did not report a valid shape:\n" + _tail(output)
        )
    if not output_path.exists() or output_path.stat().st_size == 0:
        raise CsgEvalError("OCCT did not write an output file:\n" + _tail(output))
    colored = layers_path is not None and colorize_output(output_path, layers_path)
    if not colored:
        colorize_by_name(output_path, source_colors(records))
    preserve_input_header(text, output_path)
    _cache_store(cache_path, output_path)
    return output


def _tail(text: str, lines: int = 8) -> str:
    return "\n".join(
        line.strip() for line in text.strip().splitlines()[-lines:] if line.strip()
    )


def chamfer_bottom_step(
    input_path: Path,
    output_path: Path,
    size: float = 0.35,
    z_mm: float = 0.0,
    tol_mm: float = 0.05,
) -> tuple[int, int]:
    """Applies a 45-degree bottom-face elephant-foot chamfer to every solid in
    a STEP file whose edges touch ``z = z_mm`` within ``tol_mm``.

    Each solid is chamfered independently so multi-body print-in-place
    assemblies (such as planetary gear cartridges) keep separate solids. If
    ``size`` is too large for a particular solid's smallest bottom feature,
    smaller fallback sizes are tried before leaving that solid untouched.

    Returns ``(chamfered_solids, total_solids)``.
    """
    if size <= 0.0:
        if input_path.resolve() != output_path.resolve():
            shutil.copy2(input_path, output_path)
        return (0, 0)
    try:
        from OCP.BRep import BRep_Builder
        from OCP.BRepAdaptor import BRepAdaptor_Curve
        from OCP.BRepCheck import BRepCheck_Analyzer
        from OCP.BRepFilletAPI import BRepFilletAPI_MakeChamfer
        from OCP.IFSelect import IFSelect_RetDone
        from OCP.STEPControl import (
            STEPControl_AsIs,
            STEPControl_Reader,
            STEPControl_Writer,
        )
        from OCP.TopAbs import TopAbs_EDGE, TopAbs_SOLID
        from OCP.TopExp import TopExp_Explorer
        from OCP.TopoDS import TopoDS_Compound
    except Exception as exc:  # noqa: BLE001
        raise CsgEvalError(f"bottom chamfer requires OCP: {exc}") from exc

    orig_text = input_path.read_text(encoding="utf-8", errors="replace")
    reader = STEPControl_Reader()
    if reader.ReadFile(str(input_path)) != IFSelect_RetDone:
        raise CsgEvalError(f"cannot read STEP {input_path}")
    reader.TransferRoots()
    root_shape = reader.OneShape()

    def bottom_edges_of(solid) -> list:
        edges = []
        exp = TopExp_Explorer(solid, TopAbs_EDGE)
        while exp.More():
            edge = _topods_cast("Edge", exp.Current())
            try:
                curve = BRepAdaptor_Curve(edge)
                first = curve.FirstParameter()
                last = curve.LastParameter()
                on_plane = True
                for sample in range(5):
                    p = curve.Value(first + (last - first) * sample / 4.0)
                    if abs(p.Z() - z_mm) > tol_mm:
                        on_plane = False
                        break
                if on_plane:
                    edges.append(edge)
            except Exception:  # noqa: BLE001
                pass
            exp.Next()
        return edges

    fallback_sizes = [size]
    for cand in (0.25, 0.20, 0.15):
        if cand < size - 1e-6:
            fallback_sizes.append(cand)

    def chamfer_one_solid(solid):
        edges = bottom_edges_of(solid)
        if not edges:
            return solid, False
        for d in fallback_sizes:
            try:
                maker = BRepFilletAPI_MakeChamfer(solid)
                for edge in edges:
                    maker.Add(d, edge)
                maker.Build()
                if maker.IsDone():
                    res = maker.Shape()
                    if BRepCheck_Analyzer(res).IsValid():
                        return res, True
            except Exception:  # noqa: BLE001
                continue
        return solid, False

    solids = []
    sexp = TopExp_Explorer(root_shape, TopAbs_SOLID)
    while sexp.More():
        solids.append(_topods_cast("Solid", sexp.Current()))
        sexp.Next()

    if not solids:
        if input_path.resolve() != output_path.resolve():
            shutil.copy2(input_path, output_path)
        return (0, 0)

    out_solids = []
    chamfered = 0
    for solid in solids:
        res, ok = chamfer_one_solid(solid)
        if ok:
            chamfered += 1
        out_solids.append(res)

    if chamfered == 0:
        if input_path.resolve() != output_path.resolve():
            shutil.copy2(input_path, output_path)
        return (0, len(solids))

    if len(out_solids) == 1:
        final_shape = out_solids[0]
    else:
        builder = BRep_Builder()
        comp = TopoDS_Compound()
        builder.MakeCompound(comp)
        for s in out_solids:
            builder.Add(comp, s)
        final_shape = comp

    writer = STEPControl_Writer()
    if writer.Transfer(final_shape, STEPControl_AsIs) != IFSelect_RetDone:
        raise CsgEvalError("cannot transfer bottom-chamfered shape to STEP")
    if not writer.Write(str(output_path)):
        raise CsgEvalError(f"cannot write bottom-chamfered STEP {output_path}")
    preserve_input_header(orig_text, output_path)
    return (chamfered, len(solids))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Evaluate a CSG STEP boolean tree into a flat B-Rep."
    )
    parser.add_argument("input", type=Path, help="input CSG STEP file")
    parser.add_argument(
        "-o", "--output", required=True, type=Path, help="output B-Rep STEP file"
    )
    parser.add_argument(
        "--timeout", type=int, default=1800, help="OCCT timeout in seconds"
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=None,
        help=(
            "cache evaluated results here (default: $XDG_CACHE_HOME or "
            "~/.cache/gmlewis-step-csg); keyed by source, layers, script and "
            "kernel binary"
        ),
    )
    parser.add_argument(
        "--no-cache", action="store_true", help="bypass the evaluated-result cache"
    )
    parser.add_argument(
        "--layers",
        type=Path,
        default=None,
        help=(
            "JSON records of the source layers (name, color, bounding box); "
            "restores per-solid colors when the result is a disjoint compound"
        ),
    )
    parser.add_argument(
        "--chamfer-bottom",
        type=float,
        default=None,
        help=(
            "apply a 45-degree bottom-face elephant-foot chamfer (mm) to every "
            "solid touching z=0 instead of running CSG evaluation"
        ),
    )
    parser.add_argument(
        "--chamfer-z",
        type=float,
        default=0.0,
        help="Z plane (mm) for --chamfer-bottom (default: 0.0)",
    )
    parser.add_argument(
        "--chamfer-tol",
        type=float,
        default=0.05,
        help="Z tolerance (mm) for --chamfer-bottom (default: 0.05)",
    )
    args = parser.parse_args(argv)

    if not args.input.exists():
        print(f"error: input not found: {args.input}", file=sys.stderr)
        return 2
    input_path = Path(os.path.abspath(args.input))
    output = Path(os.path.abspath(args.output))
    output.parent.mkdir(parents=True, exist_ok=True)
    try:
        if args.chamfer_bottom is not None:
            chamfered, total = chamfer_bottom_step(
                input_path,
                output,
                size=args.chamfer_bottom,
                z_mm=args.chamfer_z,
                tol_mm=args.chamfer_tol,
            )
            print(
                f"Wrote {output} (bottom chamfer {args.chamfer_bottom:g} mm: "
                f"{chamfered}/{total} solids)"
            )
            return 0
        message = evaluate(
            input_path,
            output,
            timeout=args.timeout,
            layers_path=args.layers,
            cache_dir=args.cache_dir,
            use_cache=not args.no_cache,
        )
        if message.startswith("CSG cache hit"):
            print(message.strip(), file=sys.stderr)
    except CsgEvalError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"Wrote {output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
