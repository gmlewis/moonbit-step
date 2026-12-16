# Scripts

Helper programs for checking, measuring and exporting `gmlewis/step` output.
Most are MoonBit packages run from the repository root:

```bash
moon run scripts/<name> -- <arguments>
```

Pass `--help` where a script accepts options to list them. Write scratch
output to `/tmp`, not into the repository.

## Requirements

- **None**: pure MoonBit, using only this repository and the language core.
- **OCCT**: calls `occt-draw` (Linux) or `DRAWEXE` (macOS) for exact B-Rep
  geometry, which the repository itself does not compute.
- **Python**: Python 3; scripts marked *OCP* also need the Open CASCADE Python
  bindings (`pip install cadquery-ocp`).
- **Blender**: runs Blender headlessly.
- **SolidCraft**: drives `solidcraft-cli`.

## Which script when

Work from the fastest check to the slowest, and stop as soon as one fails.

| Question | Use | Needs |
| --- | --- | --- |
| What did the builder make: layers, sizes, volumes, sections? | `tools/inspect` | none |
| Do the gears of a stage mesh without touching? | `gear-clearance` | none |
| What is in this STEP file? | `tools/step-stats` | none |
| Is the STEP file valid for import and manufacture? | `validate-step` | OCCT |
| Do any two solids interpenetrate? | `check-interference.py` | OCP |

`tools/inspect` and `tools/step-stats` are described in
[`tools/README.md`](../tools/README.md). To get a STEP file for the OCCT
checks without writing a throwaway program, have `tools/inspect` write it:

```bash
moon run tools/inspect -- --gearbox stepped --num-elbows 4 --step /tmp/stepped.step
```

## Checking generated geometry

| Script | Purpose | Needs |
| --- | --- | --- |
| `validate-step` | Validate a STEP file the way a strict importer or fabricator will. | OCCT |
| `check-interference.py` | Report every pair of solids that overlap, with the overlap volume in mm³. | OCP |
| `measure-step-occt` | Measure a STEP file with Open CASCADE and print JSON. | OCCT |
| `measure-step-features` | Report the analytic feature inventory of a STEP file. | none |
| `measure-step-mesh` | Measure a STEP file's tessellation for distance and section comparison. | OCCT |
| `validate-frame-geometry` | Independent post-export geometry validation for a rectangular T-slot frame. | OCCT |
| `validate-component-examples` | Generate and validate every component example's STEP output. | none |
| `analysis-crosscheck` | Cross-check the MoonBit analysis tooling against Open CASCADE. | OCCT, Python |
| `step_to_glb.py` | Convert an assembly STEP file to a `.glb`, keeping part names and colors and embedding the assembled/exploded animation. | OCP |

`check-interference.py` is the final check for anything with parts that must
move past each other, such as meshing gears. `gear-clearance` and the 2D
outline tests in the component packages are pre-filters for it: they run in
seconds and find the usual problems, but only OCCT measures the true curved
surfaces.

## Gearbox meshing

`gear-clearance` builds a planetary, stepped planetary or Wolfrom stage with the
library's own builder, cuts it into horizontal slices and reports the smallest
clearance for every pair of layers that comes near another. A negative value is
an overlap and makes the exit status 1. It needs nothing but MoonBit.

```bash
moon run scripts/gear-clearance -- --gearbox planetary --num-elbows 4
moon run scripts/gear-clearance -- --gearbox stepped --tolerance 0.1
moon run scripts/gear-clearance -- --gearbox wolfrom --step /tmp/wolfrom.step
```

It changes one setting at a time (`--tolerance`, `--num-elbows`, tooth counts)
so you can see how each moves the clearance. It checks only the assembled
pose it is built in.

It exits with status 1 when any pair exceeds the threshold (`--min-volume`,
default `1e-4` mm³).

Two shell scripts cover the same ground: `validate_with_occt.sh` runs an OCCT
check on one STEP file, and `compare-golden.sh` generates and opens the
parametric counterpart of downloaded reference parts.

## Golden references

| Script | Purpose | Needs |
| --- | --- | --- |
| `fetch-golden-references` | Fetch a curated corpus of standardized STEP references for local comparison. | none |
| `compare-golden` | Compare parametric components against golden-reference fixtures. | OCCT |
| `golden-matrix` | Build and validate the M2-M5 fastener golden matrix. | OCCT |

## Rendering and viewing

| Script | Purpose | Needs |
| --- | --- | --- |
| `render-step` | Render a STEP file to a four-view PNG preview. | OCCT, SolidCraft |
| `step-to-3mf` | Convert a STEP file to 3MF with parallel B-Rep tessellation. | OCCT |
| `solidcraft-app` | Reach the running SolidCraft GUI: discover its control port, open tabs, run commands, take window screenshots, inspect. | SolidCraft |
| `open-with-connectors` | Open a STEP file in SolidCraft and restore its mate-connector joint origins. | SolidCraft |
| `run_solidcraft_live.py` | Run SolidCraft live on a model, headless or with the window open. | Python, SolidCraft |
| `validate-bpy` | Validate a Blender Python script by running Blender headlessly. | Python, Blender |

A rendered PNG is a smoke test only. Judge geometry in SolidCraft.

### Driving the running SolidCraft GUI

`scripts/solidcraft-app` is the repository's MoonBit helper for the *visible*
app (not the headless MCP session). It discovers the app's control port,
verifies it against the app's token file, and proxies MCP through
`solidcraft-cli mcp --connect`. There is no hidden helper path and no
helper-path environment variable.

```bash
moon run scripts/solidcraft-app -- port
moon run scripts/solidcraft-app -- open model.step --up z
moon run scripts/solidcraft-app -- exec document.inspect '{}'
moon run scripts/solidcraft-app -- shot /tmp/solidcraft.png
moon run scripts/solidcraft-app -- list-commands --filter fillet
```

`open-with-connectors` (used by `run-example.sh --view`) and
`compare-golden.sh` use the same helper. If the GUI is not running or its
control port is unavailable, `--view` falls back to `open -a SolidCraft`.

## STEP files with CSG booleans

`to_csg_step()` writes a native `CSG_SOLID` / `BOOLEAN_RESULT` tree; `to_step_file()`
is the flat/nominal writer. SolidCraft's headless STEP reader does not evaluate
CSG trees, so `run-example.sh` writes the **baked** geometry at `.step`:

- the CSG tree is evaluated with `scripts/csg_eval.py`, preserving the design's
  body names;
- the raw recipe is kept beside it as `<name>-csg.step`;
- `--view` opens the baked `.step`, and `--3mf` tessellates it.

Examples with `--scScript` still stream native SolidCraft commands, and
examples with an `--evaluated` switch use their own evaluated export.


## Examples and documentation

| Script | Purpose | Needs |
| --- | --- | --- |
| `manage-examples` | Manage, validate, render, and update READMEs for curated examples. | OCCT, Python, Blender, SolidCraft |
| `build-gh-pages` | Build the static GitHub Pages catalog site into `_site/`. | OCCT, Python, SolidCraft |
| `check-doc-coverage` | Fail on public MoonBit declarations that lack `///` doc comments. | none |
| `check-doc-links` | Fail on a document that quotes a helper this repository does not ship, and on a stale `CHANGELOG.md`: the file must exist, keep exactly one `## [Unreleased]` heading, and head every `v0.2.*` tag newer than its oldest section. | none |

## Electromagnet example (BFEM)

Helpers for the bifilar electromagnet (BFEM) example. All are pure
MoonBit and work on its JSON exports.

| Script | Purpose |
| --- | --- |
| `bfem-analyze` | Quick electrical estimation helper. |
| `bfem-capacitance-air` | Air-only ballpark effective capacitance estimate. |
| `bfem-fasthenry` | Generate a FastHenry2 input deck from the conductor-network export. |
| `bfem-parse-fasthenry-zc` | Parse FastHenry `Zc.mat` and derive R and L. |
| `bfem-resonance` | Compute the resonant frequency from equivalent L and C. |
| `bfem-verify-connectivity` | Check connectivity of centerline and conductor-network exports. |
| `bfem-prove-single-wire` | Export the conductor network and verify connectivity in one command. |

## Adding a script

Write new automation as a MoonBit package in `scripts/<name>/` with a
`main.mbt` and import `gmlewis/step` for library logic instead of
re-implementing it. Use Python only when the work depends on OCCT or another
Python-only tool. Add the script to the table above, and give its package a
`main_wbtest.mbt` when it has logic worth testing.
