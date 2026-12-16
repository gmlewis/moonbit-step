# Architecture boundaries

This repository is one tier of a three-tier CAD stack. The boundary is
deliberate: keeping the kernel out of this repository keeps the geometry
builders deterministic, portable, and testable.

## Tier 1 — this repository (`gmlewis/step`)

- Kernel-free parametric hardware, geometry primitives, mechanism envelopes,
  and structural features.
- Named `MateConnector` metadata (`CylindricalBore`, `CylindricalShaft`,
  `PlaneFace`, `ProfileSlot`, `Threaded`, `Datum`) and `MatePair` relationships.
- Deterministic STEP (ISO 10303-21) authoring. The flat writer represents
  `difference()`/`union_all()` nominally: child faces are concatenated and a
  real trim is the engine's job.
- Analytic tests, catalogs, and validation tooling (`scripts/validate-step`,
  `scripts/compare-golden`, `scripts/golden-matrix`, each run as
  `moon run scripts/<name> -- ...`).
- The `@cad` intent DSL, `Component`, `Assembly`, collision/contact checks, and
  the additive `ParamSpec`/`ParamSet`/`DesignFamily` design API.

The nominal boolean representation is the architectural contract, not a
limitation. A component that needs a blind socket, a radial hole, or a real
trim is built as one closed solid with explicit faces, or is exported through
the evaluated path (`Component::write_step_evaluated`, which uses OCCT).

## STEP schema and PMI scope

Generated STEP files use the AP214 (`AUTOMOTIVE_DESIGN`) schema. Tolerancing
entities (`GEOMETRIC_TOLERANCE`, `DATUM`, `DATUM_FEATURE`, `DIMENSIONAL_SIZE`)
are parsed and re-emitted losslessly when present, but the DSL does not author
semantic PMI or GD&T and no AP242 schema is emitted. Revisit AP242 semantic PMI
only when a downstream CAM, metrology, or inspection consumer needs it and a
validation method exists for the PMI graph. Nominal dimensions and component
parameters — including modeled print-in-place clearances such as `tolerance_mm`
— belong in the drawing/JSON path, not in STEP semantic PMI.

## Engine — SolidCore / SolidCraft

SolidCore / SolidCraft is the required CAD engine:

- boolean trimming, fillets and chamfers;
- tessellation and mesh output;
- interactive import, positioning, and repair of vendor STEP parts;
- interactive edits and assembly inspection;
- the `--view` preview loop.

Open a generated STEP in SolidCraft when real boolean or edge-feature geometry
is required. Do not make a kernel a library dependency; the optional evaluated
export path (`scripts/csg_eval.py`, OCCT) is a development tool, not part of the
library's build.

## Tier 2/3 — `moonbit-19-cad`

`moonbit-19-cad` is the higher-level assembly, robotics, BOM, and control
layer: assemblies and joints/URDF, `PartMeta` and BOM generation, actuators,
sensors, PCBs, harness routing, control code, and system examples. It imports
this repository's components and connectors; it does not replace them. This
repository does not duplicate those layers.

## The `--view` iteration loop

The loop is author → export STEP → open in SolidCraft → resolve booleans,
fillets, and imports → iterate.

```bash
# Agents: generate only, never touch the GUI.
./run-example.sh --headless mechanism_design --length 140 -o /tmp/linkage.step

# Owner: write to /tmp and open the part in SolidCraft.
./run-example.sh mechanism_design --length 140 --view

# Direct component export (all dimensions in millimeters, Z is up).
moon run components/examples/mechanism_kit -- --part hinge -o hinge.step
STEP_CONNECTOR_SIDECAR=1 moon run components/examples/mechanism_kit -- \
  --part oldham -o oldham.step     # also writes oldham.step.connectors.tsv
```

In SolidCraft, resolve the parts' nominal boolean intent (the flat STEP
concatenates faces), apply fillets/chamfers, and import vendor parts. Export
the resolved model from SolidCraft if downstream work needs a trimmed
manifold.

Connector joint origins are metadata only. `compare-golden.sh` reads the
`.connectors.tsv` sidecar and adds a named `joint.origin` for every connector
in the SolidCraft session. Those frames never change the STEP file, its
volume, bounding box, or layer count, and a missing sidecar or GUI is a note,
never a failure. Use `--no-connectors` to skip them or `--headless` for
generation-only runs.

## Imported vendor parts

Placement and repository-level queries/edits of a static vendor B-Rep are part
of this tier; topology repair is not. `@cad.ImportedStep` parses a STEP file
(`ImportedStep::from_string`, returning a `Result`), and `Design::compile()`
seeds its repository with the imported entity graph — entity ids and internal
references intact, and every entity the library does not model preserved
verbatim — then bakes the node's rigid transform into the imported
`CARTESIAN_POINT`/`DIRECTION` entities and resets the file's
shape-representation placements to the identity. Add the parsed part to a design
with `.as_shape().with_name(...).translate(...)`; several imports per design are
supported, and `ImportedStep::bounding_box()` is available as a fallback.

The query layer (`cad/step-query.mbt`) inspects the parsed entity graph:
`ImportedStep::summary()`, `products()`, `colors()`, `entity_ids_of_type(...)`,
`entity_type_name(...)`, `references_from(...)`, `referrers_of(...)`,
`dangling_references()`, `planar_faces()`, and the `Repository` graph helpers
(`type_name`, `references`, `references_from`, `referrers_of`,
`dangling_references`, `max_id`). `ImportedStep::to_step_file()` serializes the
current repository, including its header and unknown entities.

The edit layer (`cad/step-edit.mbt`) replaces, adds, or removes entities at the
repository level: `with_entity`, `with_cartesian_point`, `with_direction`,
`with_color_rgb`, `with_product_name`, `with_added_entity`, and
`without_entity`. Every edit refuses to introduce a dangling reference,
recomputes the bounding box, and leaves the receiver unchanged; removing an
entity that is still referenced is refused with the referencing ids. Edits keep
entity ids intact so untouched references continue to resolve.

Placement and entity edits are not a kernel. Repair, healing, trimming, and
re-authoring of imported topology are explicitly **not** offered: there is no
sewing, no tolerance cleanup, no boolean operation on imported bodies, no
re-tessellation, and no re-authoring of vendor features. Coordinate-level edits
are not certified as geometrically valid B-Reps; `scripts/validate-step` and the
engine remain the checks. A file that needs sewing, tolerance cleanup, trimming,
or feature re-authoring is imported, positioned, and repaired interactively in
SolidCraft.

One export path cannot carry an imported solid: the Blender exporter re-creates
DSL bodies only, so a design containing an `ImportedStep` node (or a
fillet/chamfer) is refused. `Design::to_blender_python_result()` returns that
refusal as `Err(message)`, and the message names the node it could not
re-create; `Design::to_blender_python()` keeps its `String` return and aborts
with the same message. A caller that only wants a script should use the
`Result` entry point, and import the source STEP directly in Blender rather than
expecting the script to rebuild it.

The interface contract in this repository is still the named connector (origin,
axis, kind, gender, diameter, depth) and the `MatePair` that resolves two
connectors. A builder may therefore reference a vendor interface (for example an
LM8UU seat or an MGN rail) without redistributing vendor geometry.
