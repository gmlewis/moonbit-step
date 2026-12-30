# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Entries start with the most recent releases.

## [Unreleased]

## [v0.2.70] - 2026-12-30

## [v0.2.69] - 2026-12-30

## [v0.2.68] - 2026-12-23

## [v0.2.67] - 2026-12-22

### Fixed

- Gearbox Studio's exported `.mbtx` scripts now perform the common `examples/run-example.sh` CLI processing (`-o/--out`, `--step`, `--3mf`, `--stl`, `--png`, `--eval`, `--view` live SolidCraft build, `--bake`, `--gltf`, `--blend`, `--bpy`, `--headless`, and `--help`) instead of treating the first argument as a STEP path.

## [v0.2.66] - 2026-12-22

### Fixed

- Flat harmonic output dynamic spline now derives its effective module and tip/root radii from its own tooth count, removing tooth interference with the flex-ring.

## [v0.2.65] - 2026-12-21

- Example 39 (`--3mf`) now emits separate `*-lower.3mf` and `*-upper.3mf` print files, with `--part lower`/`--part upper` export modes.
- Worm drive motion now turns the worm wheel in the direction the helical thread drives it.

## [v0.2.64] - 2026-12-20

- Gearbox Studio `-h`/`--help` prints CLI usage.
- Gearbox Studio exports MoonBit `.mbtx` scripts with frontmatter imports.
- Gearbox Studio export dialogs start in the caller's directory and remember the last chosen directory.
- Restored `harmonic_gearbox_motions` for downstream library compatibility.

## [v0.2.63] - 2026-12-20

- Four-bar linkage motion now oscillates instead of self-intersecting on a full crank revolution.
- Worm drive now models a true helical worm thread on a bored shaft.
- Removed the harmonic-drive motion clip because rigid-body tracks cannot flex the strain-wave spline.

## [v0.2.62] - 2026-12-20

- NEMA stepper components and frame presets for NEMA8, NEMA11, NEMA14, NEMA23, NEMA24, NEMA34, and NEMA42.

## [v0.2.61] - 2026-12-20

### Added

- Motion clips for 22 mechanism components in the GitHub Pages viewer.

## [v0.2.60] - 2026-12-20

### Added

- Added the `motion-gif` renderer for animated catalog previews.

## [v0.2.59] - 2026-12-20

### Added

- Added motion clips, viewer motion controls, and a faster `test-all.sh`.

## [v0.2.58] - 2026-12-18

### Fixed

- Fixed `build-gh-pages` caching and asset handling.

## [v0.2.57] - 2026-12-18

### Added

- Added SolidCraft output verification to `csg_eval.py`.

## [v0.2.56] - 2026-12-18

### Fixed

- Fixed flat-harmonic studio animation and updated CI workflows.

## [v0.2.55] - 2026-12-18

### Added

- Added a 30 MiB publish size guard and an OCCT CI Docker image.

## [v0.2.54] - 2026-12-18

### Changed

- Expanded Blender and glTF output to support all design features.

## [v0.2.53] - 2026-12-17

### Added

- Pure-MoonBit `--export-gifs` regenerates the README GIFs from the live UI.

## [v0.2.52] - 2026-12-16

### Changed

- Improved CI validation workflows, example verbosity, and `test-all.sh` speed.

## [v0.2.51] - 2026-12-16

### Fixed

- Fixed `--view` leaf node ordering in SolidCraft export.

## [v0.2.50] - 2026-12-16

### Added

- Repository query/edit layer for imported STEP (`cad/step-query.mbt`,
  `cad/step-edit.mbt`): `ImportedStep::summary`, `products`, `colors`,
  `entity_ids_of_type`, `entity_type_name`, `references_from`, `referrers_of`,
  `dangling_references`, `planar_faces`, `repository`, `to_step_file`, and
  guarded entity edits (`with_entity`, `with_cartesian_point`, `with_direction`,
  `with_color_rgb`, `with_product_name`, `with_added_entity`,
  `without_entity`). `Repository` gains `type_name`, `references`,
  `references_from`, `referrers_of`, `dangling_references`, `max_id`,
  `replace_entity`, and `remove_entity`. `ImportedStep::shifted` now serializes
  an edited or transformed repository when the original source text is absent.

## [v0.2.49] - 2026-12-16

### Added

- `Design::to_blender_python_result()` returns `Ok(script)` or `Err(message)`
  instead of aborting, so a caller that only wanted a Blender script survives a
  design the exporter cannot re-create. `Design::to_blender_python()` keeps its
  signature and shares one rendering body with it.
- `CHANGELOG.md` (this file), `CONTRIBUTING.md`, and
  `.github/PULL_REQUEST_TEMPLATE.md`.
- The documentation gate (`moon run scripts/check-doc-links`) also checks this
  file: it must exist, carry exactly one `## [Unreleased]` heading, and give
  every `v0.2.*` tag newer than the oldest release heading a heading.

### Changed

- The Blender exporter names the node it refuses to re-create, for example
  `imported STEP solid 'moteus-board' is not re-created by the Blender
  exporter`, and `docs/boundaries.md` states the limit and the `Result` entry
  point that reports it.

## [v0.2.48] - 2026-12-15

### Fixed

- Documentation errors across the README and the component guides.
- A `scripts/check-doc-links` bug, now covered by whitebox tests.

## [v0.2.47] - 2026-12-14

### Changed

- The gearbox studio's canvas reflows when the window is resized.

### Fixed

- Mate connectors on stepped planet gears, and the README that described them.

## [v0.2.46] - 2026-12-14

### Added

- `scripts/solidcraft-app` and `scripts/solidcraft-app-lib`: a MoonBit helper
  that discovers the running SolidCraft app's control port, drives it over MCP,
  and takes window screenshots, so no script needs a hidden helper path.
- Mate connectors on the `--view` path, so a previewed design carries the same
  connector metadata as the STEP sidecar.

### Changed

- `run-example.sh` writes the baked STEP file (bodies keep their design names)
  and keeps the raw CSG tree beside it, matching what SolidCraft's headless
  reader can open.
- The CSG evaluation harness is faster.

## [v0.2.45] - 2026-12-14

### Fixed

- Snap-pin usage.

## [v0.2.44] - 2026-12-13

### Changed

- The GitHub Pages build.

### Fixed

- Exploded views.
