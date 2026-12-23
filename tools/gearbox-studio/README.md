# Gearbox Studio

A native GPU-rendered (`gpui`) interactive designer for all 6 coaxial gearbox
topologies in `gmlewis/step/components/*`:

- **Planetary** (`gmlewis/step/components/planetary`) — herringbone or straight
  planetary with 2–6 planet auto-fitting
- **Stepped Planetary** (`gmlewis/step/components/stepped`) — compound two-tier
  planetary
- **Wolfrom (3K) Differential** (`gmlewis/step/components/wolfrom`) — high-ratio
  compound planetary with differential output ring
- **Cycloidal Drive** (`gmlewis/step/components/cycloidal`) — single- or
  dual-disk epitrochoid reducer
- **Cup Harmonic (Strain-Wave)** (`gmlewis/step/components/harmonic`) —
  deforming flexspline + elliptical wave generator
- **Flat / Pancake Harmonic** (`gmlewis/step/components/harmonic`) — dual
  circular spline strain-wave drive

## Features

- **Enter Goal Ratio…** — opens a dialog where you type a target reduction
  (e.g. `85`, `30:1`, `1:100`) and picks from validated closed-form candidates
  across all 6 topologies.
- **Export STEP…** — writes a pure-MoonBit ISO 10303-21 STEP file with native
  `CSG_SOLID` / `BOOLEAN_RESULT` trees wherever the design has booleans.
- **Export 3MF…** — evaluates any CSG tree with `scripts/csg_eval.py`, then
  tessellates the flat B-Rep via `scripts/step-to-3mf` (OCCT) and packages an
  OrcaSlicer-ready `.3mf` archive with provenance metadata.
- **Export MBTX…** — writes a standalone MoonBit CLI script (`*.mbtx`) with
  its package imports in frontmatter. It accepts the same common flags as
  `examples/run-example.sh`: `-o/--out`, `--step`, `--stl`, `--3mf`, `--png`,
  `--eval`, `--view` (live SolidCraft build), `--view-with-preprocess`,
  `--bake`, `--gltf`, `--blend`, `--bpy`, `--nostep`, `--headless`,
  `--verbose`, `--no-connectors`, and `--help`. Run with
  `moon run <file>.mbtx -- [options]`; with no output flags it writes STEP to
  stdout.
- **Background exports** — export buttons run in a child process, so the
  animation keeps playing and the status line updates when the file is ready.
- **60 fps kinematic canvas** — live meshing cross-section with pause/play,
  `0.5×` / `1×` / `2×` speed controls, and reset.
- **Pure-MoonBit GIF export** — headless `--export-gifs` auto-captures the live
  UI and regenerates all six README animations.

## Prerequisites

- [MoonBit](https://www.moonbitlang.com/download/) (`moon`)
- Rust via [rustup](https://rustup.rs) (`cargo`) — only needed once, to build
  the `gpui` shim
- macOS, or Linux with `libxkbcommon-dev libfontconfig-dev libfreetype-dev`
- Open CASCADE (`DRAWEXE` on macOS via `brew install opencascade`, or
  `occt-draw` on Debian/Ubuntu) — only needed for **Export 3MF…**

## Run

```bash
./tools/gearbox-studio/run.sh
```

The **first** run compiles the `gpui` Rust shim (several minutes, a few GB) into
a per-user cache (`~/Library/Caches/moonbit-gpui` on macOS,
`~/.cache/moonbit-gpui` on Linux); later runs reuse it.

Save dialogs open in the last export directory, or the directory from which
`run.sh` was launched before the first export.

## Headless CLI flags

`run.sh` runs synchronously when any `--export-*` flag is passed:

```bash
./tools/gearbox-studio/run.sh --kind planetary --export-step planetary.step
./tools/gearbox-studio/run.sh --kind wolfrom --export-3mf wolfrom.3mf
./tools/gearbox-studio/run.sh --kind cycloidal --export-mbtx cycloidal.mbtx
./tools/gearbox-studio/run.sh --kind harmonic --angle 0.5 --export-svg frame.svg
./tools/gearbox-studio/run.sh --export-gifs
./tools/gearbox-studio/run.sh --export-gifs --kind planetary
./tools/gearbox-studio/run.sh --export-gifs --out-dir /tmp/gifs --target-mb 3.0
```

`--export-gifs` auto-captures the live Studio UI, renders deterministic 1×-speed
frames in pure MoonBit (`@gpui.rasterize_paths` + `@gif.encode_all`), and writes
`assets/gearbox-<kind>.gif` (or `<out-dir>/gearbox-<kind>.gif`). `--kind` limits
the export to one topology; `--target-mb` sets the size budget (default `3.0`).
On macOS, `capture_window_png` needs Screen Recording permission for the
terminal/app that launches the studio.

Valid `--kind` values: `planetary`, `stepped`, `wolfrom`, `cycloidal`,
`harmonic`, `flat-harmonic`.

## How it builds against this repository

The studio is its own MoonBit module because it needs the GUI library `gpui`,
which the repository root does not depend on. The committed `moon.work` in this
directory lists the studio and the repository root as members of one workspace,
so the studio builds against the `gmlewis/step` source in this repository rather
than a published copy. Keep the studio inside the repository clone; it does not
build on its own.
