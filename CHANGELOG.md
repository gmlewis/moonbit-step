# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Entries start with the most recent releases.

## [Unreleased]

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
