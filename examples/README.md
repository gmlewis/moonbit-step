# Examples

This directory contains runnable example projects that demonstrate how to use
this package to generate **CAD/CAM/CAE STEP files** with code.

The core idea: model parts and assemblies with a real programming language —
parametric dimensions, reusable generators, design families, programmatic text
and vector artwork, and deterministic outputs for versioning and CI.

You can use this package as a replacement for traditional CAD where
programmability and repeatability matter, or alongside CAD tools to generate
tricky geometry and then finish it in a slicer or CAD application.

## Running an example

Run an example with `./run-example.sh <number|name> [args...]`. Add
`-o file.step` to write the STEP file (otherwise it goes to stdout), and add
`-stl` to also tessellate it into an STL using OpenCASCADE:

```sh
./run-example.sh --list                      # top-level and component examples
./run-example.sh 12 -o coil.step -stl        # writes coil.step and coil.stl
./run-example.sh 12 -o coil.step -stl coil.stl  # names the STL explicitly
./run-example.sh 12 -o coil.stl              # output kind picked by extension
./run-example.sh 12 -o coil.step -o coil.3mf # several outputs in one run
./run-example.sh 12 --step coil.step         # explicit STEP spelling
./run-example.sh 38 -o gears.step --3mf gears.3mf  # names the 3MF explicitly
./run-example.sh --view 12                   # writes /tmp/12-*.step and opens it
./run-example.sh --headless bearing          # generate only; prints the STEP path
```

Options that take a path accept it as the next argument or after `=`
(`-stl coil.stl` and `-stl=coil.stl` are the same). `-o`/`--out` chooses STEP,
STL, 3MF, PNG, glTF, Blender, or Python output from the file extension.

`--view` opens and raises SolidCraft. Use `--headless` for scripted and CI
runs instead: it generates to `/tmp/<example>.step` (or the `-o` path), prints
the STEP and connector-sidecar paths, and never touches the GUI.

The same wrapper runs the parametric component builders in
`components/examples/` by name, including the OCCT-evaluated ones:

```sh
./run-example.sh --view bearing              # component example by bare name
./run-example.sh components/vslot --part wheel --view
./run-example.sh clamp_shaft_collar --view   # OCCT-evaluated compound
./run-example.sh fasteners -- --help         # the builder's own options
```

`STL_DEFLECTION=<mm>` sets the tessellation tolerance (default `0.05`). The
`-stl` and `--png` previews need either `occt-draw` or `DRAWEXE` on `PATH`.

Named mate connectors are published on every view: the run writes a
`<step>.connectors.tsv` sidecar (or a sidecar beside the live script) and adds a
named SolidCraft joint origin for each connector. Pass `--no-connectors` to
suppress both.

`--view` is the fast route: examples with `--scScript` stream their native build
live into a new SolidCraft tab and add the mate frames after it; examples
without it write and open their STEP. Use `--bake` (or `--view <path>`) for the
slow, fully evaluated STEP. Live streaming is silent by default; pass
`--verbose` to print per-command progress and example summaries.

All examples share the standard output options (`--out` and, where supported,
`--blend`, `--bpy`, `--gltf`, `--nostep`) through the `examples/common`
package, so an example's `main.mbt` only declares its own geometry parameters.

Every generated STEP file is **self-documenting**: its header begins with a
comment block listing the library version (`get_version()`), the repository
URL, the exact command line used, and the resolved value of every parameter,
so a downloaded file always explains how to reproduce it. Generated 3MF files
carry the same version and command line in their `<metadata>` tags and
`Metadata/provenance.json`.

## Working examples

- [12-bifilar-electromagnet](./12-bifilar-electromagnet) - A bifilar electromagnet with a PEEC/FastHenry export path and derived electrical geometry reporting.
- [38-planetary-gearbox](./38-planetary-gearbox) - A print-in-place herringbone planetary gearbox (sun, planets, and internal ring gear) with configurable elbows; the full algorithm now lives in `components/planetary` and the example only parses the CLI. Used by `gen-planetary-gears.sh`.
- [39-axial-snap-fit](./39-axial-snap-fit) - A print-ready test pair of concentric Ø32 x 7 mm pucks joined by support-free 45-degree revolved split snap-fit connectors, verifying both print orientations (`--part lower/upper/assembled/exploded/print`); `--3mf` emits separate `*-lower.3mf` and `*-upper.3mf` print files.
- [40-split-ring-planetary](./40-split-ring-planetary) - A print-in-place, two-cartridge, herringbone split-ring compound planetary (Wolfrom) gearbox with integrated 45-degree revolved axial snap-fit planet couplers, exportable exploded, per cartridge, or assembled.

## Shared support

- [`common/`](./common) - Output-path handling and shared example arguments.
- [`run-example.sh`](./run-example.sh) - The wrapper used to run an example and
  derive STL/PNG previews.
