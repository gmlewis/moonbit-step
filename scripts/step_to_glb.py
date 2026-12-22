#!/usr/bin/env python3
"""Convert an OCCT-readable STEP assembly (and optional exploded.step) into a
high-quality binary glTF (.glb) plus per-node explode animation metadata.

Unlike MoonBit's flat `to_gltf()` writer (which approximates imported vendor
STEPs as bounding boxes and skips smooth curves), this script reads the real
STEP B-Rep with OpenCASCADE (`OCP.STEPCAFControl`), tessellates every solid at
crisp visual quality, preserves part names and colors, and writes a compact
`.glb` via `OCP.RWGltf.RWGltf_CafWriter`.

When `exploded.step` is also present alongside `assembly.step`, it computes the
exact per-part `(dx, dy, dz)` displacement vector (in glTF meters) and optional
role-coded exploded color for every node, writing `explode.json` so
`START-HERE.html`'s Three.js viewer can smoothly animate between Assembled and
Exploded views without duplicating geometry. The same offsets are embedded in
`assembly.glb` as a standard glTF `animations` track named `Assemble / Explode`,
so any glTF viewer can play the motion; `--no-animation` skips it and
`--animate-only` updates an existing GLB in place.

Usage:
    python3 scripts/step_to_glb.py build/02
    python3 scripts/step_to_glb.py assembly.step --exploded exploded.step -o assembly.glb
"""

from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

from OCP.Bnd import Bnd_Box
from OCP.BRepBndLib import BRepBndLib
from OCP.BRepMesh import BRepMesh_IncrementalMesh
from OCP.BRepTools import BRepTools
from OCP.IFSelect import IFSelect_RetDone
from OCP.Message import Message_ProgressRange
from OCP.Quantity import Quantity_Color, Quantity_TOC_RGB
from OCP.RWGltf import RWGltf_CafWriter
from OCP.STEPCAFControl import STEPCAFControl_Reader
try:  # OCP <= 7.8
    from OCP.TColStd import TColStd_IndexedDataMapOfStringString
except ImportError:  # OCP >= 8
    from OCP.collections import (
        IndexedDataMap_TCollection_AsciiString_TCollection_AsciiString
        as TColStd_IndexedDataMapOfStringString,
    )
from OCP.TCollection import TCollection_AsciiString, TCollection_ExtendedString
from OCP.TDataStd import TDataStd_Name
from OCP.TDF import TDF_Label

try:  # OCP <= 7.8
    from OCP.TDF import TDF_LabelSequence
except ImportError:  # OCP >= 8
    from OCP.collections import Sequence_TDF_Label as TDF_LabelSequence
from OCP.TDocStd import TDocStd_Document
from OCP.TopAbs import TopAbs_COMPOUND, TopAbs_SOLID
from OCP.TopExp import TopExp_Explorer
from OCP.TopLoc import TopLoc_Location
from OCP.XCAFApp import XCAFApp_Application
from OCP.XCAFDoc import XCAFDoc_ColorGen, XCAFDoc_ColorSurf, XCAFDoc_DocumentTool


def _box_bounds(box) -> tuple[float, float, float, float, float, float]:
    """Returns (xmin, ymin, zmin, xmax, ymax, zmax).

    OCP 8 returns an opaque ``Limits`` object from ``Bnd_Box.Get()``; the
    corner accessors work with both OCP 7.x and 8.x.
    """
    lo = box.CornerMin()
    hi = box.CornerMax()
    return (lo.X(), lo.Y(), lo.Z(), hi.X(), hi.Y(), hi.Z())


def _mesh_shape(shape, lin: float, ang: float) -> None:
    try:  # OCP <= 7.8
        BRepMesh_IncrementalMesh(shape, lin, False, ang, True)
    except TypeError:  # OCP >= 8 takes an IMeshTools_Parameters object
        from OCP.IMeshTools import IMeshTools_Parameters

        params = IMeshTools_Parameters()
        params.Deflection = lin
        params.Angle = ang
        params.Relative = False
        params.InParallel = True
        BRepMesh_IncrementalMesh(shape, params)


def _label_name(label: TDF_Label) -> str:
    attr = TDataStd_Name()
    if label.FindAttribute(TDataStd_Name.GetID_s(), attr):
        return attr.Get().ToExtString()
    return ""


def _label_color(color_tool, label: TDF_Label, shape) -> list[float] | None:
    col = Quantity_Color()
    if shape is not None and not shape.IsNull():
        for ctype in (XCAFDoc_ColorSurf, XCAFDoc_ColorGen):
            if color_tool.GetColor(shape, ctype, col):
                return [round(col.Red(), 4), round(col.Green(), 4), round(col.Blue(), 4)]
    return None


def _shape_bounds_mm(shape) -> tuple[float, float, float, float, float, float] | None:
    if shape is None or shape.IsNull():
        return None
    box = Bnd_Box()
    BRepBndLib.Add_s(shape, box)
    if box.IsVoid():
        return None
    return _box_bounds(box)


def _shape_center_mm(shape) -> tuple[float, float, float] | None:
    bounds = _shape_bounds_mm(shape)
    if bounds is None:
        return None
    xmin, ymin, zmin, xmax, ymax, zmax = bounds
    return (0.5 * (xmin + xmax), 0.5 * (ymin + ymax), 0.5 * (zmin + zmax))


def _ensure_evaluated_step(step_path: Path) -> tuple[Path, tempfile.TemporaryDirectory | None]:
    """If a STEP file contains raw CSG BOOLEAN_RESULT trees, evaluate them
    through scripts/csg_eval.py into a flat B-Rep STEP before OCCT reads it."""
    try:
        text = step_path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return step_path, None
    if "BOOLEAN_RESULT(" not in text:
        return step_path, None
    csg_eval = Path(__file__).resolve().parent / "csg_eval.py"
    if not csg_eval.is_file():
        raise RuntimeError(
            f"{step_path} contains unevaluated CSG BOOLEAN_RESULT nodes, but {csg_eval} was not found"
        )
    tmp = tempfile.TemporaryDirectory(prefix="step-to-glb-csg-", dir="/tmp")
    eval_path = Path(tmp.name) / "evaluated.step"
    r = subprocess.run(
        [sys.executable, str(csg_eval), str(step_path), "-o", str(eval_path)],
        capture_output=True,
        text=True,
    )
    if r.returncode != 0 or not eval_path.is_file():
        tmp.cleanup()
        raise RuntimeError(
            f"csg_eval.py failed for {step_path}: {(r.stderr or r.stdout).strip()}"
        )
    return eval_path, tmp


def _unpack_compound_doc(doc: TDocStd_Document) -> TDocStd_Document:
    """When a STEP file (such as csg_eval.py output) wraps multiple solids into
    a single flat TopAbs_COMPOUND free shape, unpack each solid into its own
    named XCAF free shape so glTF export and explode.json preserve per-part
    identity and independent motion."""
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    color_tool = XCAFDoc_DocumentTool.ColorTool_s(doc.Main())
    roots = TDF_LabelSequence()
    shape_tool.GetFreeShapes(roots)
    if roots.Length() != 1:
        return doc
    root = roots.Value(1)
    if shape_tool.IsAssembly_s(root) or shape_tool.IsReference_s(root):
        return doc
    shape = shape_tool.GetShape_s(root)
    if shape is None or shape.IsNull() or shape.ShapeType() != TopAbs_COMPOUND:
        return doc

    solids = []
    exp = TopExp_Explorer(shape, TopAbs_SOLID)
    while exp.More():
        solids.append(exp.Current())
        exp.Next()
    if len(solids) <= 1:
        return doc

    base_name = _label_name(root) or "part"
    root_col = _label_color(color_tool, root, shape)
    app = XCAFApp_Application.GetApplication_s()
    new_doc = TDocStd_Document(TCollection_ExtendedString("MDTV-XCAF"))
    app.NewDocument(TCollection_ExtendedString("MDTV-XCAF"), new_doc)
    new_st = XCAFDoc_DocumentTool.ShapeTool_s(new_doc.Main())
    new_ct = XCAFDoc_DocumentTool.ColorTool_s(new_doc.Main())
    for idx, solid in enumerate(solids, start=1):
        lbl = new_st.AddShape(solid, False)
        TDataStd_Name.Set_s(lbl, TCollection_ExtendedString(f"{base_name}_{idx}"))
        col = _label_color(color_tool, root, solid) or root_col
        if col is not None:
            qcol = Quantity_Color(col[0], col[1], col[2], Quantity_TOC_RGB)
            new_ct.SetColor(lbl, qcol, XCAFDoc_ColorGen)
    return new_doc


def _read_step_doc(step_path: Path) -> TDocStd_Document:
    eval_path, tmp = _ensure_evaluated_step(step_path)
    try:
        app = XCAFApp_Application.GetApplication_s()
        doc = TDocStd_Document(TCollection_ExtendedString("MDTV-XCAF"))
        app.NewDocument(TCollection_ExtendedString("MDTV-XCAF"), doc)

        reader = STEPCAFControl_Reader()
        reader.SetColorMode(True)
        reader.SetNameMode(True)
        reader.SetLayerMode(True)

        status = reader.ReadFile(str(eval_path))
        if status != IFSelect_RetDone:
            raise RuntimeError(f"Failed to read STEP file: {eval_path}")
        if not reader.Transfer(doc):
            raise RuntimeError(f"Failed to transfer STEP document: {eval_path}")
        return _unpack_compound_doc(doc)
    finally:
        if tmp is not None:
            tmp.cleanup()


def _collect_leaf_instances(doc: TDocStd_Document) -> list[dict[str, Any]]:
    """Walk the XCAF assembly tree and collect each leaf part's name, world
    bounding-box center (mm), and color in deterministic traversal order."""
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    color_tool = XCAFDoc_DocumentTool.ColorTool_s(doc.Main())
    leaves: list[dict[str, Any]] = []

    def visit(label: TDF_Label, loc: TopLoc_Location, inherited_name: str, inherited_color):
        own_name = _label_name(label)
        cur_name = own_name or inherited_name

        if shape_tool.IsReference_s(label):
            ref_label = TDF_Label()
            if shape_tool.GetReferredShape_s(label, ref_label):
                inst_loc = loc.Multiplied(shape_tool.GetLocation_s(label))
                ref_shape = shape_tool.GetShape_s(ref_label)
                col = _label_color(color_tool, label, None) or _label_color(color_tool, ref_label, ref_shape) or inherited_color
                visit(ref_label, inst_loc, cur_name, col)
            return

        if shape_tool.IsAssembly_s(label):
            comps = TDF_LabelSequence()
            shape_tool.GetComponents_s(label, comps)
            for idx in range(1, comps.Length() + 1):
                visit(comps.Value(idx), loc, cur_name, inherited_color)
            return

        shape = shape_tool.GetShape_s(label)
        if shape is None or shape.IsNull():
            return
        located = shape.Located(loc)
        bounds = _shape_bounds_mm(located)
        center = (
            (
                0.5 * (bounds[0] + bounds[3]),
                0.5 * (bounds[1] + bounds[4]),
                0.5 * (bounds[2] + bounds[5]),
            )
            if bounds is not None
            else None
        )
        col = _label_color(color_tool, label, shape) or inherited_color
        leaves.append({
            "name": cur_name,
            "center_mm": center,
            "bounds_mm": bounds,
            "color": col,
        })

    roots = TDF_LabelSequence()
    shape_tool.GetFreeShapes(roots)
    for idx in range(1, roots.Length() + 1):
        visit(roots.Value(idx), TopLoc_Location(), "", None)
    return leaves


def _auto_tessellation(shapes: list) -> tuple[float, float]:
    """Choose scale-aware (lin_deflection_mm, ang_deflection_rad) so small parts
    like bearings and fasteners render silky smooth without bloating huge assemblies."""
    box = Bnd_Box()
    for shape in shapes:
        BRepBndLib.Add_s(shape, box)
    if box.IsVoid():
        return (0.05, 0.15)
    xmin, ymin, zmin, xmax, ymax, zmax = _box_bounds(box)
    diag = math.sqrt((xmax - xmin) ** 2 + (ymax - ymin) ** 2 + (zmax - zmin) ** 2)
    lin = max(0.01, min(0.25, diag * 0.0006))
    if diag <= 80.0:
        ang = 0.12  # ~6.9 deg (~52 segments/circle) for bearings, screws, small gears
    elif diag <= 250.0:
        ang = 0.18  # ~10.3 deg (~35 segments/circle) for medium parts & assemblies
    else:
        ang = 0.25  # ~14.3 deg (~25 segments/circle) for large assemblies
    return (lin, ang)


def _tessellate_doc(
    doc: TDocStd_Document,
    lin_deflection: float | None,
    ang_deflection: float | None,
    clean: bool = False,
) -> tuple[float, float]:
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    roots = TDF_LabelSequence()
    shape_tool.GetFreeShapes(roots)
    shapes = []
    for idx in range(1, roots.Length() + 1):
        shape = shape_tool.GetShape_s(roots.Value(idx))
        if shape is not None and not shape.IsNull():
            shapes.append(shape)
    if not shapes:
        return (0.05, 0.15)
    auto_lin, auto_ang = _auto_tessellation(shapes)
    lin = auto_lin if lin_deflection is None else lin_deflection
    ang = auto_ang if ang_deflection is None else ang_deflection
    for shape in shapes:
        if clean:
            BRepTools.Clean_s(shape)
        _mesh_shape(shape, lin, ang)
    return (lin, ang)


def _read_glb_json(glb_path: Path) -> dict[str, Any]:
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise RuntimeError(f"Invalid GLB header in {glb_path}")
    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != 0x4E4F534A:  # JSON
        raise RuntimeError(f"Expected JSON chunk first in {glb_path}")
    return json.loads(data[20 : 20 + chunk_len].decode("utf-8"))


def _read_glb_chunks(glb_path: Path) -> tuple[dict[str, Any], bytearray]:
    """Reads the JSON and BIN chunks of a GLB."""
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise RuntimeError(f"Invalid GLB header in {glb_path}")
    total = struct.unpack_from("<I", data, 8)[0]
    offset = 12
    gltf: dict[str, Any] | None = None
    binary = bytearray()
    while offset + 8 <= total:
        chunk_len, chunk_type = struct.unpack_from("<II", data, offset)
        payload = data[offset + 8 : offset + 8 + chunk_len]
        if chunk_type == 0x4E4F534A:  # JSON
            gltf = json.loads(payload.decode("utf-8").rstrip(" \x00"))
        elif chunk_type == 0x004E4942:  # BIN
            binary = bytearray(payload)
        offset += 8 + chunk_len
    if gltf is None:
        raise RuntimeError(f"No JSON chunk in {glb_path}")
    buffers = gltf.get("buffers") or []
    if buffers:
        declared = int(buffers[0].get("byteLength", len(binary)))
        if declared <= len(binary):
            binary = binary[:declared]
    return gltf, binary


def _write_glb_chunks(glb_path: Path, gltf: dict[str, Any], binary: bytearray) -> None:
    """Writes a GLB with one JSON chunk and one BIN chunk (both 4-byte padded)."""
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_bytes = bytes(binary)
    bin_bytes += b"\x00" * ((4 - len(bin_bytes) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + 8 + len(bin_bytes)
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, total)
    out += struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
    out += struct.pack("<II", len(bin_bytes), 0x004E4942) + bin_bytes
    glb_path.write_bytes(out)


def _add_accessor(
    gltf: dict[str, Any],
    binary: bytearray,
    values: list[float],
    count: int,
    accessor_type: str,
    minimum: list[float] | None = None,
    maximum: list[float] | None = None,
) -> int:
    """Appends float data to the BIN chunk and returns a new accessor index."""
    while len(binary) % 4:
        binary.append(0)
    byte_offset = len(binary)
    binary.extend(struct.pack(f"<{len(values)}f", *values))
    buffer_views = gltf.setdefault("bufferViews", [])
    buffer_views.append(
        {
            "buffer": 0,
            "byteOffset": byte_offset,
            "byteLength": len(values) * 4,
        }
    )
    accessor = {
        "bufferView": len(buffer_views) - 1,
        "componentType": 5126,  # FLOAT
        "count": count,
        "type": accessor_type,
    }
    if minimum is not None:
        accessor["min"] = minimum
    if maximum is not None:
        accessor["max"] = maximum
    accessors = gltf.setdefault("accessors", [])
    accessors.append(accessor)
    return len(accessors) - 1


def embed_explode_animation(glb_path: Path, explode_json: Path) -> int:
    """Embeds the assembled <-> exploded translation animation in a GLB.

    `explode.json` carries per-node offsets (glTF meters) and staged windows;
    this writes standard glTF `animations` so any glTF viewer can play the
    assemble/explode motion without the custom Three.js viewer. Returns the
    number of animated nodes.
    """
    if not glb_path.is_file() or not explode_json.is_file():
        return 0
    gltf, binary = _read_glb_chunks(glb_path)
    explode = json.loads(explode_json.read_text(encoding="utf-8"))
    parts = explode.get("parts") or {}
    nodes = gltf.get("nodes") or []
    node_index: dict[str, int] = {}
    for index, node in enumerate(nodes):
        name = node.get("name")
        if name and name not in node_index:
            node_index[name] = index

    samplers: list[dict[str, Any]] = []
    channels: list[dict[str, Any]] = []
    for name, entries in parts.items():
        index = node_index.get(name)
        if index is None:
            continue
        node = nodes[index]
        if "matrix" in node:
            # glTF forbids TRS animation on a node that carries a matrix.
            continue
        entry = next(
            (
                e
                for e in entries
                if any(abs(v) > 1e-12 for v in e.get("offset", []))
            ),
            None,
        )
        if entry is None:
            continue
        offset = [float(v) for v in entry.get("offset", [0.0, 0.0, 0.0])]
        base = [float(v) for v in node.get("translation", [0.0, 0.0, 0.0])]
        window = entry.get("window") or [0.0, 1.0]
        start = max(0.0, min(1.0, float(window[0])))
        end = max(start, min(1.0, float(window[1])))
        exploded = [
            base[0] + offset[0],
            base[1] + offset[1],
            base[2] + offset[2],
        ]
        if start <= 0.0 and end >= 1.0:
            times = [0.0, 1.0]
            values = [*base, *exploded]
        else:
            times = [0.0, start, end, 1.0]
            values = [*base, *base, *exploded, *exploded]
        input_accessor = _add_accessor(
            gltf, binary, times, len(times), "SCALAR", [0.0], [1.0]
        )
        output_accessor = _add_accessor(gltf, binary, values, len(times), "VEC3")
        samplers.append(
            {
                "input": input_accessor,
                "output": output_accessor,
                "interpolation": "LINEAR",
            }
        )
        channels.append(
            {
                "sampler": len(samplers) - 1,
                "target": {"node": index, "path": "translation"},
            }
        )

    if not channels:
        return 0
    animations = [
        a
        for a in gltf.get("animations", [])
        if a.get("name") != "Assemble / Explode"
    ]
    animations.append(
        {
            "name": "Assemble / Explode",
            "samplers": samplers,
            "channels": channels,
        }
    )
    gltf["animations"] = animations
    buffers = gltf.setdefault("buffers", [{}])
    if not buffers:
        buffers.append({})
    buffers[0]["byteLength"] = len(binary)
    _write_glb_chunks(glb_path, gltf, binary)
    return len(channels)


def _build_explode_metadata(
    asm_leaves: list[dict[str, Any]],
    exp_leaves: list[dict[str, Any]],
    glb_json: dict[str, Any],
) -> dict[str, Any]:
    """Match assembly leaves to exploded leaves 1-to-1 by exact name and emit
    per-node explode vectors (in glTF meters, STEP Z-up frame) plus staged
    animation windows [t0, t1] so outer parts separate first.

    Raises ValueError if assembly.step and exploded.step have mismatched part
    counts or unmatched names (e.g. built with different --detail levels) or
    if sub-parts of a rigid bearing diverge in their explode displacement."""
    # Extract synthetic dashed explode trace-line solids (emitted only in
    # exploded.step) into explicit `traces` metadata, then exclude them from
    # the 1-to-1 assembly/exploded part matching.
    explicit_traces: list[dict[str, Any]] = []
    filtered_exp_leaves: list[dict[str, Any]] = []
    for leaf in exp_leaves:
        if leaf["name"].startswith("trace_") or leaf["name"].startswith("explode_trace_"):
            b = leaf.get("bounds_mm")
            if b is not None:
                xmin, ymin, zmin, xmax, ymax, zmax = b
                cx = 0.5 * (xmin + xmax) * 0.001
                cy = 0.5 * (ymin + ymax) * 0.001
                z0 = zmin * 0.001
                dz = (zmax - zmin) * 0.001
                explicit_traces.append({
                    "name": leaf["name"],
                    "start": [round(cx, 6), round(cy, 6), round(z0, 6)],
                    "offset": [0.0, 0.0, round(dz, 6)],
                    "window": [0.0, 1.0],
                })
        else:
            filtered_exp_leaves.append(leaf)
    exp_leaves = filtered_exp_leaves

    if len(asm_leaves) != len(exp_leaves):
        raise ValueError(
            f"assembly.step ({len(asm_leaves)} parts) and exploded.step "
            f"({len(exp_leaves)} parts) do not match — rebuild both with the "
            "same --detail level"
        )

    # Map by exact name occurrence index so duplicate names match 1-to-1.
    exp_by_name: dict[str, list[dict[str, Any]]] = {}
    for leaf in exp_leaves:
        exp_by_name.setdefault(leaf["name"], []).append(leaf)

    name_counts: dict[str, int] = {}
    entries: list[dict[str, Any]] = []
    max_dist = 0.0

    for a_leaf in asm_leaves:
        nm = a_leaf["name"]
        occ = name_counts.get(nm, 0)
        name_counts[nm] = occ + 1

        if nm not in exp_by_name or occ >= len(exp_by_name[nm]):
            raise ValueError(
                f"Part {nm!r} (occurrence {occ}) in assembly.step has no "
                "matching part in exploded.step — rebuild both with the same "
                "--detail level"
            )
        e_leaf = exp_by_name[nm][occ]

        dx = dy = dz = 0.0
        exp_color = None
        if a_leaf["center_mm"] and e_leaf["center_mm"]:
            ac = a_leaf["center_mm"]
            ec = e_leaf["center_mm"]
            dx = (ec[0] - ac[0]) / 1000.0
            dy = (ec[1] - ac[1]) / 1000.0
            dz = (ec[2] - ac[2]) / 1000.0
            exp_color = e_leaf.get("color")

        dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        if dist > max_dist:
            max_dist = dist

        ac_m = (
            [round(a_leaf["center_mm"][0] / 1000.0, 6), round(a_leaf["center_mm"][1] / 1000.0, 6), round(a_leaf["center_mm"][2] / 1000.0, 6)]
            if a_leaf["center_mm"]
            else [0.0, 0.0, 0.0]
        )
        entries.append({
            "name": nm,
            "occurrence": occ,
            "center_gltf": ac_m,
            # RWGltf_CafWriter preserves the STEP Z-up frame (converted from mm to meters).
            "offset_gltf": [round(dx, 6), round(dy, 6), round(dz, 6)],
            "offset_step_mm": [round(dx * 1000.0, 3), round(dy * 1000.0, 3), round(dz * 1000.0, 3)],
            "dist_m": round(dist, 6),
            "explode_color": exp_color,
        })

    # Rigid-bearing invariant: all sub-parts of a bearing (outer-ring,
    # inner-ring, ball-*) sharing the same bearing prefix and occurrence must
    # translate identically so a purchased bearing never breaks apart.
    bearing_groups: dict[tuple[str, int], list[tuple[str, list[float]]]] = {}
    for entry in entries:
        nm = entry["name"]
        if "bearing-" in nm and "/" in nm:
            prefix = nm.rsplit("/", 1)[0]
            bearing_groups.setdefault((prefix, entry["occurrence"]), []).append(
                (nm, entry["offset_gltf"])
            )
    for (prefix, occ), members in bearing_groups.items():
        ref_nm, ref_off = members[0]
        for mem_nm, mem_off in members[1:]:
            delta = max(abs(a - b) for a, b in zip(ref_off, mem_off))
            if delta > 1e-4:
                raise ValueError(
                    f"Rigid bearing {prefix!r} (occ {occ}) broke apart during "
                    f"explode: {ref_nm} offset={ref_off} vs {mem_nm} offset={mem_off}"
                )

    # Compute staged animation windows [start, end] in [0, 1]:
    # Farther parts start moving immediately (t0 ≈ 0.0) and finish around 0.85–1.0;
    # inner parts start slightly later (up to t0 ≈ 0.25) so covers/screws clear
    # before inner gears slide out, and reverse cleanly on Assemble.
    for entry in entries:
        if max_dist > 1e-6 and entry["dist_m"] > 1e-6:
            frac = entry["dist_m"] / max_dist  # 0 = inner, 1 = outermost
            t0 = round(0.28 * (1.0 - frac), 3)
            t1 = round(min(1.0, t0 + 0.72), 3)
        else:
            t0, t1 = 0.0, 1.0
        entry["window"] = [t0, t1]

    # Build quick lookup by name -> list of entries (with assembled center for exact spatial matching)
    by_name: dict[str, list[dict[str, Any]]] = {}
    for entry in entries:
        by_name.setdefault(entry["name"], []).append({
            "center": entry["center_gltf"],
            "offset": entry["offset_gltf"],
            "window": entry["window"],
            "color": entry["explode_color"],
        })

    meta: dict[str, Any] = {
        "version": 1,
        "node_count": len(glb_json.get("nodes", [])),
        "leaf_count": len(entries),
        "max_offset_mm": round(max_dist * 1000.0, 2),
        "parts": by_name,
    }
    if explicit_traces:
        # Synchronize trace growth with the outermost moving part's window so
        # dashed alignment lines track the lifting part 1-to-1.
        trace_win = [0.0, 0.72] if max_dist > 1e-6 else [0.0, 1.0]
        for tr in explicit_traces:
            tr["window"] = trace_win
        meta["traces"] = explicit_traces
    return meta


def _write_glb(asm_doc: TDocStd_Document, assembly_step: Path, out_glb: Path) -> int:
    out_glb.parent.mkdir(parents=True, exist_ok=True)
    writer = RWGltf_CafWriter(TCollection_AsciiString(str(out_glb)), True)
    writer.SetMergeFaces(True)
    writer.SetParallel(True)
    writer.SetSplitIndices16(True)
    file_info = TColStd_IndexedDataMapOfStringString()
    ok = writer.Perform(asm_doc, file_info, Message_ProgressRange())
    if not ok or not out_glb.exists():
        raise RuntimeError(f"RWGltf_CafWriter failed for {assembly_step}")
    return out_glb.stat().st_size


def _try_draco_compress(glb_path: Path) -> int:
    """Compress `glb_path` in-place with Draco via `@gltf-transform/cli` when
    available. Preserves all node names/transforms and shrinks merged OCCT
    meshes by ~6-10x. Returns the resulting file size in bytes."""
    orig_size = glb_path.stat().st_size
    if orig_size < 2 * 1024 * 1024:
        return orig_size
    cli = shutil.which("gltf-transform")
    cmd_prefix = [cli] if cli else (["npx", "-y", "@gltf-transform/cli"] if shutil.which("npx") else None)
    if not cmd_prefix:
        return orig_size
    tmp_out = glb_path.with_suffix(".draco.glb")
    try:
        proc = subprocess.run(
            [*cmd_prefix, "draco", str(glb_path), str(tmp_out)],
            capture_output=True,
            text=True,
            timeout=180,
        )
        if proc.returncode == 0 and tmp_out.is_file() and 0 < tmp_out.stat().st_size < orig_size:
            new_size = tmp_out.stat().st_size
            tmp_out.replace(glb_path)
            print(
                f"  draco: {glb_path.name} ({orig_size / (1024 * 1024):.1f} MiB -> "
                f"{new_size / (1024 * 1024):.1f} MiB)",
                file=sys.stderr,
            )
            return new_size
    except Exception:
        pass
    finally:
        if tmp_out.exists():
            tmp_out.unlink()
    return orig_size


def export_step_to_glb(
    assembly_step: Path,
    out_glb: Path,
    exploded_step: Path | None = None,
    explode_json: Path | None = None,
    lin_deflection: float | None = None,
    ang_deflection: float | None = None,
    max_mb: float = 30.0,
    embed_animation: bool = True,
) -> tuple[int, int]:
    """Export `assembly_step` to `out_glb` (and optional `explode_json`).
    Uses OCCT merged-face export + Draco compression (when available), and if
    still above `max_mb` under auto tessellation, re-tessellates slightly
    coarser so every GLB stays well below GitHub's 50 MB warning.
    Returns (glb_bytes, part_count)."""
    asm_doc = _read_step_doc(assembly_step)
    base_lin, base_ang = _tessellate_doc(asm_doc, lin_deflection, ang_deflection)
    _write_glb(asm_doc, assembly_step, out_glb)
    size = _try_draco_compress(out_glb)

    max_bytes = int(max_mb * 1024 * 1024) if max_mb > 0 else 0
    if max_bytes and lin_deflection is None and ang_deflection is None and size > max_bytes:
        orig_mb = size / (1024 * 1024)
        for lin_mult, ang_mult in ((2.2, 1.6), (4.5, 2.4), (8.0, 3.2)):
            lin = base_lin * lin_mult
            ang = min(0.85, base_ang * ang_mult)
            _tessellate_doc(asm_doc, lin, ang, clean=True)
            _write_glb(asm_doc, assembly_step, out_glb)
            size = _try_draco_compress(out_glb)
            if size <= max_bytes:
                break
        print(
            f"  note: re-tessellated {out_glb.name} to stay under {max_mb:.0f} MiB "
            f"({orig_mb:.1f} MiB -> {size / (1024 * 1024):.1f} MiB)",
            file=sys.stderr,
        )

    part_count = 0
    if exploded_step is not None and exploded_step.exists() and explode_json is not None:
        asm_leaves = _collect_leaf_instances(asm_doc)
        exp_doc = _read_step_doc(exploded_step)
        exp_leaves = _collect_leaf_instances(exp_doc)
        glb_json = _read_glb_json(out_glb)
        meta = _build_explode_metadata(asm_leaves, exp_leaves, glb_json)
        part_count = meta["leaf_count"]
        explode_json.write_text(json.dumps(meta, separators=(",", ":")), encoding="utf-8")
        if embed_animation:
            embed_explode_animation(out_glb, explode_json)

    return out_glb.stat().st_size, part_count


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Convert STEP assembly to high-quality GLB + explode metadata.")
    parser.add_argument("input", help="Build package directory (containing assembly.step) or a .step file")
    parser.add_argument("-o", "--out", help="Output .glb path (default: <dir>/assembly.glb)")
    parser.add_argument("--exploded", help="Optional exploded.step path (default: <dir>/exploded.step if present)")
    parser.add_argument("--explode-json", help="Output explode.json path (default: <dir>/explode.json)")
    parser.add_argument("--lin-deflection", type=float, default=None, help="Linear tessellation deflection in mm (default: auto by part size)")
    parser.add_argument("--ang-deflection", type=float, default=None, help="Angular tessellation deflection in radians (default: auto by part size)")
    parser.add_argument("--max-mb", type=float, default=30.0, help="Target max GLB size in MiB for auto tessellation (0 disables; default: 30)")
    parser.add_argument("--no-animation", action="store_true", help="Do not embed the assembled/exploded animation in the GLB")
    parser.add_argument("--animate-only", action="store_true", help="Embed the animation in the existing GLB and exit")
    args = parser.parse_args(argv)

    inp = Path(args.input)
    if inp.is_dir():
        asm_path = inp / "assembly.step"
        out_glb = Path(args.out) if args.out else (inp / "assembly.glb")
        exp_path = Path(args.exploded) if args.exploded else (inp / "exploded.step")
        exp_json = Path(args.explode_json) if args.explode_json else (inp / "explode.json")
    else:
        asm_path = inp
        out_glb = Path(args.out) if args.out else inp.with_suffix(".glb")
        exp_path = Path(args.exploded) if args.exploded else None
        exp_json = Path(args.explode_json) if args.explode_json else (out_glb.parent / "explode.json")

    if args.animate_only:
        if not out_glb.is_file() or not exp_json.is_file():
            print(
                f"error: --animate-only needs an existing GLB and explode.json "
                f"({out_glb}, {exp_json})",
                file=sys.stderr,
            )
            return 1
        count = embed_explode_animation(out_glb, exp_json)
        print(f"  {out_glb} ({count} animated nodes)")
        return 0

    if not asm_path.exists():
        print(f"error: assembly STEP not found: {asm_path}", file=sys.stderr)
        return 1

    size, parts = export_step_to_glb(
        asm_path,
        out_glb,
        exploded_step=exp_path if (exp_path and exp_path.exists()) else None,
        explode_json=exp_json,
        lin_deflection=args.lin_deflection,
        ang_deflection=args.ang_deflection,
        max_mb=args.max_mb,
        embed_animation=not args.no_animation,
    )
    print(f"  {out_glb} ({size / 1024:.1f} KiB, {parts} animated parts)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
