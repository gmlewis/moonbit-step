# Project Agents.md Guide

This is a [MoonBit](https://docs.moonbitlang.com) project.

## Project Structure

- MoonBit packages are organized per directory, for each directory, there is a
  `moon.pkg` file listing its dependencies. Each package has its files and
  blackbox test files (common, ending in `_test.mbt`) and whitebox test files
  (ending in `_wbtest.mbt`).

- In the toplevel directory, this is a `moon.mod` file listing about the
  module and some meta information.

- **Workspace Preference**: Avoid creating separate `moon.mod` files for
  new examples unless absolutely necessary (e.g., when requiring a large
  dependency like a specific font data package that shouldn't be in the root).
  If an example can run using only root dependencies, keep it as part of the
  main workspace.
- **Programs that need the current repository**: a package of the root module
  imports `gmlewis/step/...` without a version and gets this repository's code
  (as `tools/inspect` does). A program that must be its own module, such as
  `tools/gearbox-studio`, commits a `moon.work` in its own directory listing
  itself and the repository root as members, with paths inside the
  repository. `moon.work` files are part of the repository: keep them valid
  for a checkout of this repository alone, and do not point them at sibling
  repositories.

## Architectural Principles (CAD Package)

The `cad` package follows an **intent-based architecture**. Do not revert to eager B-Rep generation.

1. **Separation of Intent and Implementation**:
   - `Shape` and `SceneNode` capture *what* the user wants (e.g., "a cube at (10,0,0)").
   - `Design` stores a Scene Graph (`Array[SceneNode]`).
   - Compilation to STEP entities is deferred until `Design::compile()` is called.

2. **Decentralized Compilers**:
   - Each shape has its own compiler (e.g., `compiler_cuboid.mbt`).
   - Compilers take a `StepContext` and return a `@step.Ref` to the generated B-Rep solid.

3. **StepContext & Deduplication**:
   - Use `StepContext` for all repository operations.
   - Always use `ctx.direction()`, `ctx.vector()`, and `ctx.cartesian_point()` to ensure geometric primitives are deduplicated, keeping the STEP file efficient.

4. **Fluent API**:
   - Maintain the builder pattern (`Shape::new().with_name().translate()`).
   - All transformations should return a new `SceneNode` or `Shape` intent, never mutate the repository directly.

5. **The kernel boundary is deliberate — SolidCraft is the CAD engine**:
   - This repository is kernel-free **by design**. It authors intent and exact
     STEP; it does not implement a CAD kernel. **SolidCore / SolidCraft is the
     required engine** for boolean trimming, fillets/chamfers, tessellation,
     interactive import, positioning, and repair of vendor parts, and
     interactive edits.
   - The full Tier 1 / engine / Tier 2–3 boundary and the `--view` iteration
     loop are documented in [`docs/boundaries.md`](docs/boundaries.md).
   - `difference()`/`union_all()` concatenate child faces in the flat writer.
     That is the kernel-free nominal representation, not a defect. Do not
     "fix" it by attempting real CSG in this repo; resolve it with the engine
     (`--view`, `Design::write_step_evaluated()`, or SolidCraft).
   - A boolean nested inside another boolean contributes no faces and is
     reported as an error by `Design::diagnostics()`.
   - Designs containing a nominal boolean carry a one-line notice in the STEP
     header; `Design::to_step_file_checked()` refuses error designs.
   - Avoid tessellation by default: use analytic STEP primitives (`Cylinder`,
     `Cone`, `RevolvedProfile`, `ToroidalBend`, `ExtrudedArcProfile`,
     `round_bore=`) or seamless `SweptProfile(..., smooth_sides=true,
     smooth_profile=true)` / `smooth_helix=true` instead of polygon-sampled
     circles, fillets, or longitudinal strips unless an EM/FEA solver explicitly
     requires discretization.

6. **Mate connectors sit on the contact plane**:
   - A mate connector's placement is the exact plane/point where the mating
     parts come into contact or alignment (a bore's mouth, a shaft's tip, the
     plane a face seats against), with zero offset and zero twist. Snapping
     two such mates together (`snap_connectors`, or a CAD tool's snap) must
     produce the fully seated pose with no extra rotation or offset.
   - Do not place a mate at the far end of a feature expecting callers to add
     offsets; callers should never need to compute angles or axial shifts.
   - Keep genders consistent: `CylindricalShaft` = Male, `CylindricalBore` =
     Female, `PlaneFace`/`ProfileSlot`/`Datum` = Neutral.
   - When a vendor or boolean-cut part must appear in an assembly or export,
     import its OCCT-evaluated solid with `BodyPart::imported_step`; the
     evaluated file's placement is rewritten so the body's node transform is
     applied exactly once.
  - The imported-part query/edit layer (`cad/step-query.mbt`,
    `cad/step-edit.mbt`) works on the parsed entity graph: counts, products,
    colors, references, planar faces, and entity-level edits validated against
    dangling references. Keep it at that level; no kernel feature (trimming,
    sewing, healing, re-tessellation, or booleans on imported bodies) belongs
    there.

## Coding convention

- All source code and markdown files should end in a newline.

- MoonBit code is organized in block style, each block is separated by `///|`,
  the order of each block is irrelevant. In some refactorings, you can process
  block by block independently.

- Prefer **functional-style programming**:
  - Use `map`, `filter`, `fold`, etc., over manual `for i = 0...` loops.
  - For simple iteration, use the idiomatic `for x in array { ... }` or `for i in 0..<n { ... }`.
  - **Range Precedence**: To ensure `moon fmt` doesn't break range logic, use explicit parentheses: `0..<(n - 1)`.

- Try to keep deprecated blocks in file called `deprecated.mbt` in each
  directory.

- Try to keep filenames relatively short and consistent; 30+
  characters in a filename is starting to feel pretty long.

- Please keep `using` statement contents lexicographically sorted for fast
  visual recognition.

- Please keep imports within `moon.pkg` and dependencies within `moon.mod`
  lexicographically sorted.

## Tooling & Verification

- `moon fmt` is used to format your code properly.
- `./test-all.sh`: Blazing fast unit tests and format checks. Run this frequently.
- New repo automation (helper scripts, checkers, codemods) is written in
  MoonBit `.mbtx` script mode and run with `moon run scripts/<name>.mbtx`;
  import `gmlewis/step` for library logic instead of re-implementing it.
  Convert an existing Python/shell script only when you are already touching
  it and it has no OCCT/OCCT-subprocess dependency.
- **Two-tier CI invariant (`check.yml` vs `step-validation.yml`)**:
  - `check.yml` (and `moon test`) must remain **pure-MoonBit** with **no external CAD kernel** (`solidcraft-cli`, `occt-draw`, `DRAWEXE`, or Python OCP). Never add OCCT/OCP installation back to `check.yml`, and never add unguarded kernel-dependent tests to `moon test`. Put kernel-dependent integration tests in `scripts/*` run by `step-validation.yml` (or guard them behind `REQUIRE_CAD_KERNEL=1` and run them in `step-validation.yml`).
  - `step-validation.yml` (pinned `ubuntu-24.04`) installs `occt-draw` and `cadquery-ocp` for example/component STEP validation and fails loudly when OCCT or OCP is missing.
  - Before pushing, run `moon test`, `moon info`, and `moon fmt --check` locally.
- `scripts/README.md` and `tools/README.md` list every script and tool with its
  purpose and requirements.
- Fast checks that need no OCCT, to run before any Python or OCCT check:
  - `moon run tools/inspect -- --gearbox planetary|stepped|wolfrom [--num-elbows N]`
    builds a component with the library's own builders and reports layers,
    bounding boxes, volumes and exact sections. Add `--step /tmp/x.step` to
    write the STEP file.
  - `moon run scripts/gear-clearance -- --gearbox planetary|stepped|wolfrom`
    reports the clearance between every pair of gears in a stage, in seconds.
    A negative value is an overlap. It is a pre-filter: confirm what it
    reports on the real solids.
- `scripts/check-interference.py <file.step>`: OCCT overlap volume for every
  pair of solids that interpenetrate. This is the final check for parts that
  must move past each other, such as meshing gears.
- `moon run scripts/validate-step -- <file.step>`: STEP syntax/reference checks,
  per-shell edge topology and orientation, PLANE planarity, OCCT checkshape, and
  watertight tessellation (`--no-mesh` skips tessellation; `--gmsh` adds a
  second mesher).
- `moon run scripts/manage-examples -- [target] [options]`: Comprehensive suite for validation, rendering, and README generation.
  - **Validation**: `--validate` runs the same checks as `scripts/validate-step`:
    per-shell topology/orientation, PLANE planarity, OCCT checkshape, and
    watertight tessellation.
  - **Rendering**: Uses OCCT's `DRAWEXE`. On macOS, this requires a Cocoa/OpenGL context.
    The four-view PNG is a smoke test only — never use it to judge whether a model looks
    right or matches a reference photo. Inspect geometry in SolidCraft instead (see the
    `solidcraft-inspect` skill); agents use the headless `mcp__solidcraft__*` tools or
    `solidcraft-cli snapshot` / `solidcraft-cli eval` directly, and never open the GUI on
    the user's behalf. When matching photos, calibrate `px/mm` on an un-foreshortened
    axis and overlay candidate rings/sectors on a scratch image before editing, and check
    `.connectors.tsv` sidecars so mate connectors sit only on open mounting holes/spokes
    (never in air gaps or screw-filled counterbores).
  - **Running GUI helper**: `scripts/solidcraft-app` is a MoonBit program in
    this repository that discovers the running app's control port, opens tabs,
    runs commands, takes window screenshots and inspects the active design.
    `scripts/open-with-connectors`, `compare-golden.sh` and
    `run-example.sh --view` use it; there is no hidden helper path and no
    helper-path environment variable. Agents still use the headless
    `mcp__solidcraft__*` tools and never open the GUI themselves.
  - **CSG STEP in SolidCraft**: SolidCraft's headless STEP reader does not
    evaluate `CSG_SOLID` / `BOOLEAN_RESULT` trees. `run-example.sh` writes the
    baked, trimmed STEP at `.step` (bodies keep their design names) and keeps
    the raw tree as `<name>-csg.step`; `--view` opens the baked file and
    `--3mf` tessellates it. Native `--scScript` streaming and an example's
    `--evaluated` switch remain available. See
    `devnotes/solidcraft-step-csg.md` for the measured behavior.
  - **macOS Rendering Quirk**: `DRAWEXE` must be called via a STDIN pipe (not script file or `-c`) to properly initialize the Cocoa event loop. It often falls back to `.ppm` files; the script uses `sips` to convert to `.png`.
- Note that an agent should _NEVER_ have to call `./update.sh` as that is used
  by the package maintainer when it is known that external dependencies have been updated.

### Disk usage

Keep the working tree light. `moon` rebuilds quickly, so build caches and
generated artifacts are disposable.

- Do **not** run the full `components/examples/generate_all.sh` after every
  change. Validate the changed artifact(s) directly, e.g.
  `moon run components/examples/mechanism_kit -- --part <name> -o /tmp/<name>.step`
  followed by `moon run scripts/validate-step -- --no-mesh /tmp/<name>.step`.
  Run the full generator only at a meaningful checkpoint or when asked.
- When a full generation is needed, use `generate_all.sh --clean
  --no-evaluated` for routine runs; `--clean` removes stale generated files and
  `--no-evaluated` skips the slow, large OCCT-evaluated fixtures.
- `_build/` (the MoonBit build cache) can grow to gigabytes. Delete
  `_build/` and `components/examples/output/` when they are large; both are
  generated and safe to remove. Do not leave multi-gigabyte caches or repeated
  generated copies around.
- Write ad-hoc validation STEP/PNG/STL files to `/tmp`, not into the repository.
  Never commit generated artifacts.
- Do not use OCCT/DRAWEXE tessellation or the evaluated export path unless the
  task needs it; they are the slowest and largest steps.

## Documentation

- Committed Markdown is for end users and agents using the repository, not a
  project journal. Keep it concise, task-focused, and free of progress logs,
  dated change notes, and first-person narratives.
- User documentation lives in `README.md`, `components/README.md`,
  `examples/`, and `tools/README.md`.
- `CONTRIBUTING.md` is the build/test gate and the convention guide;
  `CHANGELOG.md` is the release history, Keep-a-Changelog formatted, with one
  `## [vX.Y.Z] - YYYY-MM-DD` section per tag. `moon run scripts/check-doc-links`
  fails when `CHANGELOG.md` is missing, when its `## [Unreleased]` heading is
  missing or duplicated, or when a `v0.2.*` tag newer than the oldest section
  has no section, so a user-visible change needs a line there.
- Development-only reference material (golden corpus details, provenance,
  audits, known issues, and progress notes) lives in the ignored `devnotes/`
  directory and is not published.

## Documentation & IDE

- `moon doc` builds a static site from `///` doc comments into
  `_build/doc/<module>/` (one HTML page per source file plus a sidebar and a
  copy of `README.md`). It **never fails** on missing docs, so coverage is
  enforced separately: `moon run scripts/check-doc-coverage --all` must
  print 0 problems. Serve the site locally with `moon doc --serve` (e.g.
  `moon doc --serve --bind 127.0.0.1 --port 3000`) and open the printed URL.
- `moon ide doc` is the fastest way to inspect API docs from a terminal:
  ```
  moon ide doc ''                        # symbols in the current package
  moon ide doc 'Sketch2D'                # a type and its methods
  moon ide doc 'Sketch2D::rounded_rect'  # one method
  moon ide doc 'Sketch2D::*bolt*'        # glob across a type's methods
  ```
  Also useful: `moon ide outline <file>`, `moon ide peek-def`,
  `moon ide find-references`, `moon ide hover`. Prefer these over ad-hoc
  grep for "where is/uses X".
- `moon info` regenerates `pkg.generated.mbti`. Review its diff like an API
  changelog; CI runs `moon info && git diff --exit-code`. Never hand-edit
  `.mbti` files.
- `README.md` is both Markdown and a black-box test file: fenced
  ` ```mbt check ` blocks run under `moon test`, and `README.mbt.md` is a symlink
  to it. Use `mbt nocheck` for snippets that must not execute.
- Every new `pub`/`pub(all)` declaration and every `pub(all)` field ships
  with a real `///` doc: state the contract, units, and error behavior, not
  a restatement of the name. New or non-obvious public APIs also get at
  least one `mbt check` doc example.

## Error Handling

- **CLI/Main**: Never use `println` for errors. Use `@cli.eprintln("msg")` followed by `abort("")` to ensure non-zero exit codes and proper short-circuiting in shell chains (`&&`).
- **Library**: Use `Result` or `raise` for internal logic errors.

## Geometry Pitfalls (`@cad.SceneNode` Transform Order)

- `@cad.SceneNode` stores flat `(tx, ty, tz, rx, ry, rz)` Euler fields and
  ALWAYS evaluates **rotations (`Rz * Ry * Rx`) BEFORE translation
  (`Translate(tx, ty, tz)`)**, regardless of the method-chaining order of
  `.translate(...)` and `.rotate_x/y/z(...)`.
- Never rely on `.translate(...).rotate_x(...)` to pre-center a profile before
  rotating (e.g., centering an `ExtrudedProfile` of width `w` along `z` before
  `rotate_x(90)`): the translation is applied *after* the rotation in world
  coordinates. Instead, keep the 2D profile in local coordinates, write
  `.rotate_*()` before `.translate()` to reflect actual evaluation order,
  compute the post-rotation world `(tx, ty, tz)` offset explicitly, and
  visually verify with `solidcraft-cli snapshot` when adding rotated features.
