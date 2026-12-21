# motion-gif

Standalone, headless, pure-MoonBit 3D animated GIF renderer for glTF 2.0 (`.gltf` or uncompressed `.glb`) models driven by `motions.json` (`gmlewis/step/motions@1`) and optional `explode.json`.

## Features

- **100% Pure MoonBit, Zero Display Required**: Runs headless on macOS and Linux CI with no GPU, WebGL, or browser dependency.
- **glTF 2.0 Loader**: Reads `.gltf` (base64 data URIs or external `.bin`) and uncompressed `.glb`, respects node transforms, computes flat normals when `NORMAL` is omitted, lifts dark materials for legibility, and auto-detects meters vs. STEP millimeters.
- **Exact `viewer.js` Motion & Explode Composition**: Matches tracks by `exact`, `contains`, and `prefix` (with sanitized/canonical/suffix-stripped rules) and composes `local`/`world` pivots with smooth cubic assembled-to-exploded scheduling.
- **3D Z-Buffered Studio Rasterizer**: Isometric 3/4 Z-up studio camera auto-framed across the motion + explode union bounding box, 3-point + rim + hemisphere lighting with ACES tone mapping, and a 5×7 bitmap HUD pill + progress bar.
- **Auto-Tuned GIF Encoder**: Shared median-cut palette (up to 255 colors + transparent index) with transparency-diff frame encoding, automatically tuned to stay in the 3–10 MB target window (never exceeding `--target-max-mb`).

## Usage

```bash
./tools/motion-gif/run.sh \
  --gltf /tmp/model.gltf \
  --motions /tmp/motions.json \
  --out /tmp/motion.gif
```

### Options

| Flag | Default | Description |
| --- | --- | --- |
| `--gltf <path>` | *(required)* | Input `.gltf` or uncompressed `.glb` |
| `--motions <path>` | *(required)* | Input `motions.json` (`gmlewis/step/motions@1`) |
| `--explode <path>` | *(optional)* | Optional `explode.json` for assembled ↔ exploded animation |
| `--motion <name>` | *(first clip)* | Motion clip `name` or `label` to render |
| `--out <path.gif>` | *(required)* | Output animated GIF path |
| `--width <px>` | `640` | Base width in pixels |
| `--height <px>` | `480` | Base height in pixels |
| `--frames <N>` | `72` | Number of frames in the loop |
| `--delay-cs <cs>` | `5` | Frame delay in centiseconds (`5` = 50 ms / 20 fps) |
| `--target-min-mb <f>` | `3.0` | Target minimum GIF size in MiB (triggers upscale if under) |
| `--target-max-mb <f>` | `10.0` | Hard maximum GIF size in MiB |
| `--no-explode` | `false` | Disable exploded-view schedule |
| `--no-hud` | `false` | Hide top-left badge and bottom progress bar |
| `--no-upscale` | `false` | Keep exact `--width`/`--height`/`--frames` when under `--target-min-mb` |
