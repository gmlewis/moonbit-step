# Wolfrom Gearbox Studio

A native GPU-rendered (gpui) interactive designer for compound Wolfrom 3K
planetary gearboxes. "Export STEP…" writes the STEP file; "Export MBT…" writes a
standalone MoonBit program that regenerates it.

## Prerequisites

- [MoonBit](https://www.moonbitlang.com/download/) (`moon`)
- Rust via [rustup](https://rustup.rs) (`cargo`) — only needed once, to build
  the gpui shim
- macOS, or Linux with `libxkbcommon-dev libfontconfig-dev libfreetype-dev`

## Run

```
git clone <this repository>
cd <repo>/tools/wolfrom-studio
./run.sh
```

The **first** run compiles the gpui Rust shim (several minutes, a few GB)
into a per-user cache (`~/Library/Caches/moonbit-gpui` on macOS,
`~/.cache/moonbit-gpui` on Linux); later runs reuse it.

Save dialogs open in the repository root.
