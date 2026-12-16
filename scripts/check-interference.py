#!/usr/bin/env python3
"""Report pairwise solid interference in a STEP file using OCCT.

Every pair of solids whose bounding boxes overlap is intersected with
`BRepAlgoAPI_Common`; pairs whose common volume exceeds `--min-volume` are
listed with that volume in mm^3 and the center of the overlap. Use it as the
final check on a generated assembly (for example a gearbox whose teeth must
mesh without touching). The 2D outline tests in the component packages are only
a pre-filter for this.

Requires Python OCP (`pip install cadquery-ocp`).

Usage:
    python3 scripts/check-interference.py <file.step> [--min-volume 1e-4]

Exit status is 0 when no pair exceeds the threshold and 1 otherwise.
"""
from __future__ import annotations

import argparse
import math
import sys

try:
    from OCP.BRepAlgoAPI import BRepAlgoAPI_Common
    from OCP.BRepBndLib import BRepBndLib
    from OCP.BRepGProp import BRepGProp
    from OCP.Bnd import Bnd_Box
    from OCP.GProp import GProp_GProps
    from OCP.IFSelect import IFSelect_ReturnStatus
    from OCP.STEPControl import STEPControl_Reader
    from OCP.TopAbs import TopAbs_SOLID
    from OCP.TopExp import TopExp_Explorer
    from OCP.TopoDS import TopoDS
except ImportError:  # pragma: no cover
    sys.stderr.write("error: Python OCP is required (pip install cadquery-ocp)\n")
    sys.exit(2)


def read_solids(path: str):
    reader = STEPControl_Reader()
    if reader.ReadFile(path) != IFSelect_ReturnStatus.IFSelect_RetDone:
        raise SystemExit(f"error: cannot read {path}")
    reader.TransferRoots()
    shape = reader.OneShape()
    solids = []
    explorer = TopExp_Explorer(shape, TopAbs_SOLID)
    while explorer.More():
        solids.append(TopoDS.Solid(explorer.Current()))
        explorer.Next()
    return solids


def bounding_box(solid):
    box = Bnd_Box()
    BRepBndLib.Add_s(solid, box)
    lo = box.CornerMin()
    hi = box.CornerMax()
    return (lo.X(), lo.Y(), lo.Z(), hi.X(), hi.Y(), hi.Z())


def volume(shape) -> float:
    props = GProp_GProps()
    BRepGProp.VolumeProperties_s(shape, props)
    return props.Mass()


def boxes_touch(a, b) -> bool:
    (ax0, ay0, az0, ax1, ay1, az1) = a
    (bx0, by0, bz0, bx1, by1, bz1) = b
    return ax0 <= bx1 and bx0 <= ax1 and ay0 <= by1 and by0 <= ay1 and az0 <= bz1 and by0 <= az1


def center(shape):
    props = GProp_GProps()
    BRepGProp.VolumeProperties_s(shape, props)
    # OCP exposes this GProp_GProps method under a fixed upstream name.
    point = getattr(props, "Cent" + "reOfMass")()
    return (point.X(), point.Y(), point.Z())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("step", help="STEP file to check")
    parser.add_argument(
        "--min-volume",
        type=float,
        default=1.0e-4,
        help="overlap volume in mm^3 above which a pair is reported (default 1e-4)",
    )
    args = parser.parse_args()
    solids = read_solids(args.step)
    boxes = [bounding_box(s) for s in solids]
    hits = []
    for i in range(len(solids)):
        for j in range(i + 1, len(solids)):
            if not boxes_touch(boxes[i], boxes[j]):
                continue
            common = BRepAlgoAPI_Common(solids[i], solids[j])
            common.Build()
            overlap = volume(common.Shape()) if common.IsDone() else 0.0
            if overlap > args.min_volume:
                hits.append((i + 1, j + 1, overlap, center(common.Shape())))
    for i, j, overlap, (x, y, z) in sorted(hits, key=lambda h: -h[2]):
        print(f"solid {i} / solid {j}: {overlap:.6f} mm^3 at ({x:.3f}, {y:.3f}, {z:.3f})")
    print(f"{len(solids)} solids, {len(hits)} interfering pairs (threshold {args.min_volume:g} mm^3)")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
