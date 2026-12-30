# gmlewis/step (MoonBit)

![moonbit step mascot](assets/moonbit-step-mascot.png)

A 3D modeling DSL and lossless STEP (ISO 10303-21) parser/serializer in
MoonBit. Describe parametric parts and assemblies with a fluent API, write exact
B-Rep STEP files that open in CAD viewers and slicers, and parse or rewrite
existing STEP files without losing entities the library does not model.

- **Pure MoonBit.** Authoring models needs no external CAD kernel,
  OpenCASCADE, or Python dependency.
- **Deterministic.** With the header timestamp and the provenance line both
  pinned, every export emits the same bytes, so generated parts are diffable and
  versionable.
- **Units and axes.** Millimeters for lengths, degrees for rotations, Z up.
- Many components have been 3D-printed and appear at:
  https://thangs.com/designer/gmlewis

## Install

Requires the [MoonBit toolchain](https://docs.moonbitlang.com); the module's
preferred target is `native`. It is published on mooncakes.io as
`gmlewis/step`:

```bash
moon add gmlewis/step
```

`moon add` records the resolved version in your `moon.mod` `import { ... }`
block (for example `"gmlewis/step@0.2.24"`); edit that entry to change or pin a
release. Add the packages you use to `moon.pkg`; aliases come from the last
path component, so `gmlewis/step/cad` is `@cad`:

| Package | Contents |
| --- | --- |
| `gmlewis/step` | STEP entity core: `Entity`, `RawEntity`, `EntityId`, `Ref`, `fmt_num`, `step_str`. |
| `gmlewis/step/cad` | Modeling DSL, STEP/assembly/CSG writers, glTF and Blender backends, face queries. |
| `gmlewis/step/parse` | Part 21 tokenizer and parser. |
| `gmlewis/step/repository`, `header`, `entities/*` | Entity repository, HEADER section, typed entity families. |
| `gmlewis/step/components/*` | Parametric mechanical parts, mechanisms, and design families. |
| `gmlewis/step/cli` | Argument parsing and error-reporting helpers for programs. |

## External tools

Consuming or authoring models with the library needs only the MoonBit
toolchain. The repository's own tests, validators, example generation, and
previews use these system tools.

**Required** for `./test-all.sh`, `moon test`, and STEP validation:

| Tool | Used for |
| --- | --- |
| MoonBit toolchain (`moon`, `moonc`, `moonrun`) | Building, testing, and generating docs. |
| Rust toolchain and SolidCraft checkout | Builds `native/solidcore_bridge` (staticlib linked through `tools/mooncc-solidcore.sh`), which evaluates boolean, fillet and chamfer CSG trees locally in-process through SolidCore. The crate expects SolidCraft at `../../storytold/solidcraft` relative to this repository. |
| Python 3 (3.11–3.14 with current `cadquery-ocp` wheels) | `scripts/step_to_glb.py` and the test harnesses. |
| Open CASCADE (`occt-draw` on Debian/Ubuntu, `DRAWEXE` on macOS) | OCCT `checkshape` and tessellation in `scripts/validate-step`, STL/PNG preview paths. |
| Python OCP (`cadquery-ocp`) | Multi-edge and bottom-face chamfer helpers and `scripts/step_to_glb.py`. |

```bash
# Open CASCADE
brew install opencascade              # macOS: provides DRAWEXE
sudo apt-get install occt-draw        # Debian/Ubuntu

# Python OCP (a virtual environment avoids PEP 668 restrictions)
python3 -m venv ~/.venvs/ocp
~/.venvs/ocp/bin/pip install cadquery-ocp
export PATH="$HOME/.venvs/ocp/bin:$PATH"  # `moon test` shells out to `python3`

# SolidCore CSG evaluator bridge (once; also built on demand by the cc wrapper)
cargo build --release --manifest-path native/solidcore_bridge/Cargo.toml
```

The SolidCore bridge evaluates `BOOLEAN_RESULT`, `CSG_SOLID` and
`MOONBIT_EDGE_FEATURE` trees in-process through `gmlewis/step/solidcore`; no
Python, OCCT or SolidCraft process is spawned for boolean/fillet/chamfer
evaluation. `scripts/validate-step` still needs OCCT/OCP for external checks.
`moon test` and `scripts/validate-step` fail when their required tools are
missing; the checked work is never skipped. CI checks out SolidCraft, builds
the bridge, installs OCCT/OCP on its Ubuntu runners and pins
`cadquery-ocp==8.0.1.1.0`.

**Optional**, needed only for the listed feature:

| Tool | Used for |
| --- | --- |
| `gmsh` | `scripts/validate-step --gmsh` second mesher. |
| `solidcraft-cli` + `vectorcraft-cli` | Fast headless four-view PNG previews. |
| Inkscape | Composites four-view PNGs when `vectorcraft-cli` is absent. |
| Blender | `--bpy` scripts and `.blend` exports. |
| `sips` (macOS) | Converts OCCT `.ppm` previews to PNG. |
| Node.js (`npx`) + `@gltf-transform/cli` | Draco compression of glTF exports. |
| `git`, `curl` | Golden-reference fetch and comparison harnesses. |

## Quick start

`moon.pkg`:

```
import {
  "gmlewis/step/cad",
}

pkgtype(kind: "executable")
```

`main.mbt`:

```moonbit nocheck
///|
async fn main {
  let design = @cad.Design::new(name="my-model")
    .add(
      @cad.Cuboid::new(20, 20, 20)
      .with_name("base")
      .with_color(@cad.Rgb::orange()),
    )
    .add(
      @cad.CalibrationChamferBlock::new(10, 10, 5, chamfer_size_mm=1.0)
      .with_name("top-part")
      .translate(z=20),
    )

  design.write_step(Some("model.step"), checked=true)
}
```

```bash
moon run .
```

A small piece of the root package, exercised by `moon test` itself:

```mbt check
///|
test "fmt_num emits ISO 10303-21 reals" {
  inspect(@step.fmt_num(2.0), content="2.0")
  inspect(@step.fmt_num(0.25), content="0.25")
}
```

Exporters are unchecked by default; `checked=true` refuses designs with error
diagnostics. For runnable programs and a larger API tour see
[`examples/README.md`](examples/README.md); for the parts library see
[`components/README.md`](components/README.md).

## Modeling

A `Design` holds a scene graph of `SceneNode`s: each node pairs a `Shape` with a
name, color, and placement. Models are authored as intent (a cuboid at
(10, 0, 0)) and compiled to STEP entities only when exported. Every builder
returns a new value; nothing mutates a B-Rep.

Available shapes include boxes and primitives (`Cuboid`, `Cylinder`,
`RevolvedProfile`, `ToroidalBend`, `ExtrudedArcProfile`, `PipeJunction`),
profile-based solids (`ExtrudedProfile`, `ConicalExtrusion`,
`ExtrudedBezierProfile`, `SweptProfile`, `ChamferedPrism`, `SocketedSolid`),
hardware forms (`ConicalNut`, `SlitTube`, `AcornNut`, `SquareNut`,
`SquareHoleWasher`, `TabWasher`, `HexHeadWasherFace`,
`CalibrationChamferBlock`, `BevelGearBody`), edge features (`Fillet`,
`Chamfer`), booleans (`Union`, `Difference`), and `ImportedStep`. Prefer
analytic primitives and seamless sweeps over polygon-sampled circles so the
exported B-Rep stays exact.

- Chain `.with_name()`, `.with_color()`, `.translate(x=, y=, z=)`, and
  `.rotate_x/y/z()` to place a shape. A `SceneNode` evaluates rotations
  (`Rz * Ry * Rx`) before translation, regardless of call order.
- `Design::planar_faces()` and `@cad.cut_on_face(...)` support face queries and
  sketch-on-face placement.
- Programmatic text and vector artwork use `@cad.load_font("baloo")`; the font
  is vendored at `assets/fonts/baloo.json.gz`. Set `MOONBIT_STEP_ROOT` when the
  font is not in the working directory.

### Profile helpers and fits

`Profile2D` computes exact coordinates, so output depends only on your numbers:

```moonbit nocheck
@cad.bolt_circle(6, 22.0)                 // 6 centers at radius 22.0
@cad.grid_of_holes(3, 2, 20.0, 15.0)      // centered, row-major centers
@cad.point_on_circle(10.0, 90.0)          // one point at an angle

let profile = @cad.Profile2D::new(@cad.Profile2D::centered_circle(60.0))
  .with_hole_at(0.0, 0.0, 20.0)                       // central bore
  .with_bolt_circle(6, 22.0, 5.0, fit=@cad.Fit::Free) // radius 22, bore dia 5
let plate = @cad.ExtrudedProfile::new(profile.outer, 8.0, holes=profile.holes)
```

`centered_circle(60.0)` takes a diameter; `bolt_circle`,
`point_on_circle`, and `with_bolt_circle` take a radius.

`Fit` is the per-face clearance of a printed hole: `Nominal` (0.00 mm),
`Close` (0.10), `Free` (0.25), and `Press` (-0.05, interference). A hole's
diameter grows by `2 * per_face_mm`. A fit changes the modeled void; it is not
a printer compensation layer.

### Components, assemblies, and mate connectors

`components/` supplies dimensioned fasteners, bearings, gears, T-slot profiles,
motors, linear guides, mechanism envelopes, and a typed
`ParamSpec`/`ParamSet`/`DesignFamily` API. Components expose named
`MateConnector`s (bore, shaft, plane face, slot, thread, datum) placed on the exact
contact plane, and `MatePair`s assemble two parts without manual offsets.
Use `Design::to_assembly_step()` for an AP214 product structure or
`Design::to_instanced_step_string()` to share one part definition across
repeated instances. The full catalog and command-line builders are in
[`components/README.md`](components/README.md).

## Export

Every format a design can be written to, with both the library API and the
`./run-example.sh` flag:

| Format | Extension | `run-example.sh` | Library API | Contents |
| --- | --- | --- | --- | --- |
| STEP (flat) | `.step`, `.stp` | default, `-o part.step`, `--step part.step` | `write_step()`, `to_step_file()` | Exact B-Rep; opens in CAD viewers and slicers. |
| STEP (assembly) | `.step` | — | `to_assembly_step()`, `to_instanced_step_string()` | AP214 product structure; instanced form shares one part definition. |
| STEP (CSG) | `.step` | — | `to_csg_step()`, `write_csg_step()` | Real `CSG_SOLID` / `BOOLEAN_RESULT` tree; evaluate it before opening in SolidCraft (see below). |
| STEP (evaluated) | `.step` | `--eval [path]` | `to_step_evaluated()`, `write_step_evaluated()` | SolidCore-trimmed B-Rep when the design has booleans or edge features; otherwise the flat B-Rep. |
| STL | `.stl` | `-stl [path]`, `-o part.stl` | — | Binary triangulated mesh for printers; derived from STEP. |
| 3MF | `.3mf` | `--3mf [path]`, `-o part.3mf` | — | OrcaSlicer-ready package derived from STEP. |
| PNG | `.png` | `--png [path]`, `-o part.png` | — | Four-view preview (iso/top/front/side) derived from STEP. |
| glTF | `.gltf` | `--gltf [path]`, `-o scene.gltf` | `to_gltf()`, `to_gltf_file()` | Z-up preview mesh for web viewers. |
| Blender scene | `.blend` | `--blend [path]`, `-o scene.blend` | `create_blender_file()` | Editable scene with real boolean differences (`Union` joins meshes via `bpy.ops.object.join`). |
| Blender Python | `.py` | `--bpy [path]`, `-o scene.py` | `to_blender_python()`, `to_blender_python_result()`, `write_blender_python()` | Blender Python script. |

`to_blender_python()` returns the script and aborts when a scene node cannot be
re-created (an imported STEP solid, or an edge fillet/chamfer);
`to_blender_python_result()` returns the same script as `Ok`, or the message
naming that node as `Err`.

### Animated glTF

`scripts/step_to_glb.py` writes a build package's `assembly.glb` with a standard
glTF `Assemble / Explode` animation track (translation keyframes honoring the
per-part explode windows) and the matching `explode.json`. The Three.js viewer
also offers a 0–100% explode slider, camera fit transitions and a Real/Role
color toggle; the embedded track lets any glTF viewer play the same motion.
`--no-animation` skips the track and `--animate-only` updates an existing GLB.

### CSG STEP and SolidCraft

SolidCraft's headless STEP reader does not evaluate a `CSG_SOLID` /
`BOOLEAN_RESULT` tree, so a CSG-only STEP imports with no solid bodies and a
mixed file imports only its flat leaves. `./run-example.sh` therefore writes
the **baked** geometry at `.step`: every boolean/edge feature is evaluated
locally by the linked SolidCore bridge (`gmlewis/step/solidcore`), the bodies
keep their design names and colors, and the raw CSG tree is kept beside it as
`<name>-csg.step`.

Evaluation runs in-process through the native staticlib
`native/solidcore_bridge/target/release/libsolidcore_bridge.a`; no Python,
SolidCraft or OCCT process is spawned. `Design::to_step_evaluated`,
`Component::to_step_evaluated`, the step-to-3MF tool and Gearbox Studio all use
this local path.

`--view` opens that baked `.step` directly. The `--scScript` live path (39, 40,
stepped, wolfrom) still streams native SolidCraft commands, and examples with
an `--evaluated` switch (e.g. `brushless_motor`) use it. `--3mf` tessellates the
baked geometry, so the mesh is the trimmed part.

`./run-example.sh <example> [options]` (a symlink to
`examples/run-example.sh`) writes STEP by default, to stdout when no `-o` is
given:

```bash
./run-example.sh --list                         # numbered and component examples
./run-example.sh 12 -o coil.step
./run-example.sh 12 -o coil.step -stl            # no path: derives coil.stl
./run-example.sh 12 -o coil.step -stl mesh.stl   # explicit STL path
./run-example.sh 12 --gltf                       # writes 12-bifilar-electromagnet.gltf
./run-example.sh 12 --help                       # example-specific parameters
```

Every output flag takes an optional path, given as the next argument or after
`=`. With no path, `-stl`, `--3mf`, and `--png` derive `<step-basename>.<ext>`
beside the STEP file; `--eval`, `--gltf`, `--blend`, and `--bpy` write
`<example-name>.<ext>` in the current directory. When no `-o` path is given,
all of them use `<example-name>.<ext>`. `-o`/`--out` and `--step` need a path.

All example programs — the numbered examples and the parametric component
builders — register these flags through the shared `examples/common` output
layer. Numbered examples use `with_output_args` plus one `write_output_for` (or
`write_output_evaluated_for`) call; component builders use `add_output_args`
plus `write_alternate_output`, which leaves their own STEP writer in place so
`.connectors.tsv` sidecars and checked diagnostics are preserved. A new
example needs only those two calls.

`-o`/`--out` picks the format from the extension; `--step` is the explicit STEP
spelling. Repeat `-o` for several outputs of different kinds; a STEP or derived
output cannot be combined with `.gltf`/`.blend`/`.py`, because an example
writes one output format per run. `--eval` needs `solidcraft-cli` or OCCT
(`occt-draw` / `DRAWEXE`) only when the design contains booleans; a design
without a boolean tree passes its flat B-Rep straight through.
`STL_DEFLECTION=<mm>` sets the OCCT tessellation tolerance (default `0.05`).
STL and PNG previews use `solidcraft-cli` when available, otherwise OCCT
(`occt-draw` / `DRAWEXE`); PNG compositing uses `vectorcraft-cli` or Inkscape.
The glTF writer tessellates PLANE, CYLINDRICAL_SURFACE, CONICAL_SURFACE,
SPHERICAL_SURFACE, TOROIDAL_SURFACE, and SURFACE_OF_LINEAR_EXTRUSION faces,
including trimmed patches and SURFACE_CURVE/TRIMMED_CURVE edges; designs with
unsupported surfaces (such as raw B-spline surfaces) report a clear export
error. The Blender writers likewise reject unsupported shape families with a
clear message. `--view` opens the model in SolidCraft
(streaming a native script for examples that support `--scScript`), while
`--headless` generates to `/tmp` (or the `-o` path) and prints the paths
without opening a window. Component examples write a `<step>.connectors.tsv` sidecar with named
mate connectors by default; suppress it with `--no-connectors`.
`./run-example.sh --help` lists every wrapper option.

`to_step_file_checked()` and `write_step(..., checked=true)` refuse designs
with error diagnostics; `to_step_file_checked_result()` returns
`Result[String, Diagnostic]` for library callers that need to recover.
`Design::diagnostics()` reports nominal booleans, dropped nested booleans,
unresolved edge features, and empty solids.

Exports are byte-reproducible when both header fields are pinned, and not
before. Pin the FILE_NAME timestamp on the design intent with
`Design::new(...).with_timestamp("2025-01-01T00:00:00")`, and pin the provenance
command line by passing a `Command:` line as the design's documentation, for
example `Design::new(documentation="Command: moon run ...")` (or
`Design::with_documentation(...)`). Every STEP exporter (flat, assembly,
instanced, CSG, and evaluated) then emits the same bytes for the same design; an
explicit `timestamp` argument to `compile()` or `to_step_file()` still takes
precedence. Without both, the header carries the current time and the invoking
argument vector, so files from different invocations are deliberately not
byte-identical. `MOONBIT_STEP_COMMAND` overrides the recorded command line, and
`examples/run-example.sh` sets it to `./run-example.sh <your arguments>`. Every
generated STEP and 3MF file records the library version (from `get_version()`)
and that command line, which is what makes the file self-documenting.

### CAD kernel boundary

This library is kernel-free by design. `difference()` and `union_all()`
concatenate child faces into a valid closed *nominal* shell; they do not trim or
subtract. Real boolean trimming, fillets and chamfers, tessellation, repair or
healing of imported vendor parts, and interactive edits belong to **SolidCore /
SolidCraft**, the required CAD engine. Resolve a nominal model with `--view`,
`--eval`, or `write_step_evaluated()`, then export from the engine for
downstream work. The full tier boundary is in
[`docs/boundaries.md`](docs/boundaries.md).

For a static vendor B-Rep in the flat output, use `@cad.ImportedStep`. Parse it
with `ImportedStep::from_string(step_text)` (a `Result`), then place it in the
design with `.as_shape().with_name(...).translate(...)`. `Design::compile()`
seeds the repository with the imported entity graph (ids and internal
references intact) and bakes the node's rigid transform into the imported
`CARTESIAN_POINT` / `DIRECTION` entities. Multiple imported files per design
are supported. Imported geometry is placed exactly, never trimmed or repaired;
`ImportedStep::bounding_box()` provides a bounding-box fallback.

`ImportedStep` also queries and edits the parsed repository without a kernel:
`summary()`, `products()`, `colors()`, `dangling_references()`,
`entity_ids_of_type(...)`, `entity_type_name(...)`, `references_from(...)`,
`referrers_of(...)`, and `planar_faces()` inspect the entity graph and its
planar faces. `with_entity`, `with_cartesian_point`, `with_direction`,
`with_color_rgb`, `with_product_name`, `with_added_entity`, and
`without_entity` return an edited copy that keeps references valid, recomputes
the bounding box, and serializes with `to_step_file()`. These are
repository-level edits; trimming, sewing, healing, and topology repair remain
engine work.

## Parsing STEP files

```moonbit nocheck
///|
async fn parse_example(step_text : String) -> Unit {
  match @parse.parse_repository_from_string_result(step_text) {
    @parse.ParseRepositoryResult::Ok(repo) => {
      println("entities=" + repo.len().to_string())
      println(repo.to_step_file())
    }
    @parse.ParseRepositoryResult::Err(info) =>
      @cli.eprintln(@parse.format_step_parse_error(info))
  }
}
```

Parsing is lossless at the entity level: entities whose types are not modeled
are kept as `RawEntity` and re-emitted verbatim, so parse → serialize → parse is
idempotent. `Repository` offers `get`, `add`, `insert_with_id`, `each`, and
`to_step_file()`. The serializer writes ISO 10303-21 reals with a mandatory
decimal point and an upper-case `E` exponent.

## Verification

```bash
./test-all.sh                                       # moon fmt, moon info, moon test
moon run scripts/validate-step -- part.step          # syntax, topology, OCCT checkshape + tessellation
moon run scripts/validate-step -- --no-mesh part.step # syntax, topology, and OCCT checkshape only
moon run scripts/validate-step -- --gmsh part.step    # add a second mesher
moon run scripts/validate-component-examples --       # generate and validate every component example
```

`scripts/validate-step` checks Part 21 syntax, `#id` references, per-shell edge
usage and orientation, `PLANE` planarity, OCCT `checkshape`, and watertight
tessellation (`--no-mesh` skips only tessellation). OCCT and Python OCP are
required for the validators and for the repository's `moon test` suite; see
[External tools](#external-tools). The library itself has no native dependency.
`moon run scripts/manage-examples -- all --validate --render` validates and
renders the registered numbered examples; `components/examples/generate_all.sh`
covers the parametric builders.

`tools/inspect` and `tools/step-stats` are pure-MoonBit utilities for inspecting
in-memory scene graphs and STEP statistics; see
[`tools/README.md`](tools/README.md).

## Interactive Gearbox Studio

`tools/gearbox-studio` is a native GPU-rendered interactive designer for all 6
coaxial gearbox topologies in `gmlewis/step/components/*` (`Planetary`,
`Stepped Planetary`, `Wolfrom (3K)`, `Cycloidal`, `Cup Harmonic`, and
`Flat Harmonic`), built with `gmlewis/gpui`. It provides live parameter
steppers, 2–6 planet auto-fitting, configurable herringbone elbows (or straight
gears), an **Enter Goal Ratio…** closed-form solver across all topologies, a
60 fps meshing cross-section animation, and direct ISO 10303-21 **STEP**,
OrcaSlicer-ready **3MF**, and standalone **MoonBit scripts (`.mbtx`)**:

```bash
./tools/gearbox-studio/run.sh
```

| Planetary | Stepped Planetary |
| :---: | :---: |
| ![Planetary Gearbox](assets/gearbox-planetary.gif) | ![Stepped Planetary Gearbox](assets/gearbox-stepped.gif) |
| **Wolfrom (3K) Differential** | **Cycloidal Drive** |
| ![Wolfrom 3K Gearbox](assets/gearbox-wolfrom.gif) | ![Cycloidal Drive](assets/gearbox-cycloidal.gif) |
| **Cup Harmonic (Strain-Wave)** | **Flat / Pancake Harmonic** |
| ![Cup Harmonic Drive](assets/gearbox-harmonic.gif) | ![Flat Harmonic Drive](assets/gearbox-flat-harmonic.gif) |

Regenerate all six GIFs from the live Studio UI in pure MoonBit with
`./tools/gearbox-studio/run.sh --export-gifs` (add `--kind planetary` for one
topology, or `--out-dir <dir> --target-mb 3.0` to override the output).

## API documentation

Doc comments on every public declaration feed hover docs in editors and the
command line:

```bash
moon doc                                  # static site into _build/doc/
moon doc --serve                          # ... served locally
moon ide doc 'Sketch2D::rounded_rect'     # signature + doc for one symbol
moon ide doc 'Sketch2D'                   # a type and its methods
moon ide doc ''                           # every symbol in the package
```

`moon info` regenerates `pkg.generated.mbti`, the committed public-API
surface; CI fails on unreviewed changes to it.

## Repository layout

| Path | Contents |
| --- | --- |
| `cad/` | Intent-based DSL, shape compilers, STEP writers, analysis, glTF/Blender backends. |
| `entities/`, `parse/`, `repository/`, `header/` | STEP entity model, parser, repository, serializer. |
| `cli/` | Argument parsing and error-reporting helpers. |
| `components/` | Parametric parts, mechanisms, gears, assemblies, collision, catalog, design-family API. |
| `examples/` | Runnable example programs ([`examples/README.md`](examples/README.md)). |
| `tools/` | Inspection and STEP statistics utilities ([`tools/README.md`](tools/README.md)). |
| `scripts/` | Validation, rendering, and example-management harnesses. |
| `tests/` | Cross-package integration tests. |
| `docs/` | Architecture boundary notes. |
| `CHANGELOG.md`, `CONTRIBUTING.md` | Release history, and how to build, test, and document a change. |

## License

Apache-2.0; see [LICENSE](LICENSE). The vendored `baloo` font at
`assets/fonts/baloo.json.gz` is SIL Open Font License 1.1
([license](assets/fonts/LICENSE-baloo.txt)). Measured DIN 472 free-state outline
data for the 10/14/16/18/24/28/32/40 mm sizes is derived from
[FreeCAD-parts_library](https://github.com/sisul01/FreeCAD-parts_library) and
remains CC BY-SA 4.0; [`components/README.md`](components/README.md) has the
attribution details.

## Status

Built and tested with this MoonBit toolchain:

```bash
$ moon version --all
moon 0.1.20261218 (6ec65ea 2026-12-18) ~/.moon/bin/moon
moonc v1.0.0-rc3+59b6157b9 (2026-12-22) ~/.moon/bin/moonc
moonrun 0.1.20261218 (6ec65ea 2026-12-18) ~/.moon/bin/moonrun

```
