# Analysis tools

Three pure-MoonBit executables inspect and design the library's own models
without Python, OCCT, or STEP re-import. Python/OCCT remain development-time
oracles for imported golden geometry; see `scripts/README.md` for those.

Start here when checking geometry. `tools/inspect` answers "what did the
builder make" (layers, sizes, volumes, sections), and `tools/step-stats`
answers "what is in this STEP file". Neither needs to export, re-import or
tessellate first. The third executable, `tools/gearbox-studio`, is the
interactive gearbox designer described in
[`README.md`](../README.md#interactive-gearbox-studio); it renders in a window
and is not part of the command-line checks below. It also regenerates the README
GIFs with `./tools/gearbox-studio/run.sh --export-gifs`.

## `tools/inspect`

Builds a component with the same builders the examples use and reports the
in-memory scene graph.

```bash
moon run tools/inspect -- --help
moon run tools/inspect -- \
  --standard iso4762 --size M4 --length 20 --detail detailed --json
moon run tools/inspect -- --bearing 608 --shielded --json
moon run tools/inspect -- --module 2 --teeth 40 --bore 10 --json
moon run tools/inspect -- \
  --bearing 608 --section z=3.3 --volume
moon run tools/inspect -- --standard iso4762 --mesh part.obj
moon run tools/inspect -- --self-test
```

Families: fasteners (`--standard`, `--size`, `--length`, `--detail`,
`--threads`), bearings (`--bearing`, `--rollers`, `--shielded`), a single spur
gear (`--module`, `--teeth`, `--bore`, `--faceWidth`), motion
(`--shaft`/`--filleted-shaft`/`--keyed-shaft`), T-slot extrusions
(`--profile`, `--length`), and rectangular frames (`--frame WxDxH`); see [Gearboxes](#gearboxes) for
the gearbox stages.
Output: component name, layer count, per-layer shape/bbox/surface inventory,
exact sections (`--section`, repeatable, accepts `5` or `z=5`), volumes and
centroids, a stable `--json` schema, an OBJ mesh (`--mesh`), and a STEP writer
for cross-checks (`--step`).

### Analytic coverage

Exact sections and volume/centroid:

- `Cylinder`, `Cuboid`.
- `RevolvedProfile` (line and arc bands; caps; open-on-axis and annular
  profiles).
- `ExtrudedProfile` (polygonal holes and an analytic round bore).
- `ExtrudedArcProfile` (line and minor-arc outer and inner loops; analytic
  cylindrical side faces; optional round bore).
- `ChamferedPrism` (outer level stack, hole levels, and round bore), with
  prismatoid band integration.
- `SocketedSolid` (revolved body with a blind hexagonal pocket; area and
  first moments are exact, the socket section uses the exact hexagon area).
- `CalibrationChamferBlock`.

Surface inventories mirror the compilers for every shape, including
`ExtrudedBezierProfile` (planes plus `SURFACE_OF_LINEAR_EXTRUSION`) and
`SweptProfile` (its planar triangle split; with `smooth_sides` the split is
replaced by ruled `B_SPLINE_SURFACE_WITH_KNOTS` side surfaces, with
`sharp_creases` keeping piecewise-linear elbows sharp).

### Typed limitations

- `ExtrudedBezierProfile`, `SweptProfile`: sections/volume are
  `NotAnalytic("... requires tessellation")`; the inventory is still exact.
- `Fillet`, `Chamfer`, `Difference`: no trimmed Boolean semantics; volume and
  sections are `NotAnalytic` and the inventory is nominal.
- `Union` volumes are the nominal sum of children; layered components report
  `nominal_union: true` and are never presented as trimmed solids.
- World-z sections are exact only for translations and pure Z rotations;
  otherwise the tool reports `UnsupportedTransform: <layer>` and skips that
  layer. It never silently approximates.
- Empty planes return `EmptySection`; an ambiguous profile returns a typed
  `DegenerateProfile`/`NotAnalytic` error.

## `tools/step-stats`

Parse-only structure inspection for this repository's STEP and downloaded
goldens (including entities the typed parser does not model, preserved as
`RawEntity`).

```bash
moon run tools/step-stats -- \
  components/testdata/golden/external/iso4762_socket_head_cap_screw_m4x20.step --json
moon run tools/step-stats -- \
  target/golden-compare/parametric-bearing_608zz.step --json
moon run tools/step-stats -- --self-test
```

Reports file size, entity counts (`ADVANCED_FACE`, `CLOSED_SHELL`,
`MANIFOLD_SOLID_BREP`, `CARTESIAN_POINT`, `EDGE_CURVE`, `CIRCLE`, `LINE`, ...),
surface counts (plane/cylinder/cone/sphere/torus/bspline/revolution/extrusion),
solid and shell counts, and `bbox_from_points_mm`.

Limitation: it does not tessellate, trim, or compute true sections.
`bbox_from_points_mm` spans every `CARTESIAN_POINT`, so it is not a
trimmed-geometry bounding box. For imported golden files use
`moon run scripts/measure-step-occt -- file.step` (bounding box, volume and
solids), `moon run scripts/measure-step-features -- file.step` (analytic
feature inventory) and `moon run scripts/measure-step-mesh -- file.step`
(tessellated sections and deviation).

## Gearboxes

`tools/inspect` and `scripts/gear-clearance` build the planetary, stepped
planetary and Wolfrom stages with the same builders the library exports, so
what they report matches the STEP file.

```bash
# Layers, bounding boxes, volumes and exact sections of a straight stage.
moon run tools/inspect -- --gearbox stepped --section z=13
# Write the STEP file of a herringbone stage for an OCCT check.
moon run tools/inspect -- --gearbox stepped --num-elbows 4 --step /tmp/stepped.step
# Clearance between every pair of gears, in seconds and without OCCT.
moon run scripts/gear-clearance -- --gearbox wolfrom --num-elbows 4
```

Tooth counts and planet count: `--sun-teeth`, `--planet-teeth` (the small
planet tier for the stepped stage) and `--planet-count`. A herringbone stage
is a sweep, so `tools/inspect` reports its volume and sections as not
analytic; `scripts/gear-clearance` cuts it into polygonal slices instead and
works for both.

## Cross-check

```bash
moon run scripts/analysis-crosscheck
```

The matrix builds each representative part with `tools/inspect`, writes STEP,
and compares against `measure-step-occt`, `measure-step-features`, and
tessellated interior sections from `measure-step-mesh`. Tolerances: bbox
0.01 mm, volume 0.5 % (2 % for layered unions), surface counts exact, section
area/perimeter/extent 2 %. Every check prints PASS/FAIL/SKIP; a SKIP always
carries its typed reason (swept thread, rotated assembly member, or an extent
that needs a 2D outline).

`scripts/compare-golden.sh --inspect` additionally prints the
`tools/inspect --json` summary for each generated counterpart.
