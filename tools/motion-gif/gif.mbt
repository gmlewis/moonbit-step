///|
/// Shared-palette transparency-diff GIF encoder + automatic size tuning
/// targeting the 3-10 MB window (never > target_max_mb).

///|
priv struct RenderConfig {
  width : Int32
  height : Int32
  frames : Int32
  delay_cs : Int32
  target_min_mb : Double
  target_max_mb : Double
  use_explode : Bool
  show_hud : Bool
  auto_upscale : Bool
}

///|
priv struct GifEncodeResult {
  bytes : Bytes
  width : Int32
  height : Int32
  frames : Int32
  delay_cs : Int32
  palette_colors : Int32
}

///|
fn collect_palette_samples(
  rgba_frames : Array[@image.RGBA],
  max_samples : Int32,
) -> Array[@color.RGBA] {
  let samples : Array[@color.RGBA] = []
  let n_frames = rgba_frames.length()
  if n_frames == 0 {
    return samples
  }
  let sample_frames = min_i(12, n_frames)
  let per_frame_target = max_i(1, max_samples / max_i(1, sample_frames))
  for j in 0..<sample_frames {
    let fi = if sample_frames == 1 {
      0
    } else {
      j * (n_frames - 1) / (sample_frames - 1)
    }
    let img = rgba_frames[fi]
    let w = img.rect.dx()
    let h = img.rect.dy()
    let total = w * h
    let step = max_i(1, total / per_frame_target)
    let pix = img.pix
    let mut idx = 0
    for y in 0..<h {
      let row = y * img.stride
      for x in 0..<w {
        if idx % step == 0 {
          let off = row + x * 4
          samples.push(
            @color.RGBA::new(pix[off], pix[off + 1], pix[off + 2], b'\xff'),
          )
        }
        idx += 1
      }
    }
  }
  samples
}

///|
fn encode_rgba_frames_gif(
  rgba_frames : Array[@image.RGBA],
  delay_cs : Int32,
  max_colors : Int32,
  samples : Array[@color.RGBA],
) -> Result[GifEncodeResult, String] {
  let n_frames = rgba_frames.length()
  if n_frames == 0 {
    return Err("cannot encode GIF with 0 frames")
  }
  let (palette, ti) = @gif.build_palette(
    samples,
    max_colors,
    reserve_transparent=true,
  )
  let frame0 = @gif.quantize_rgba(rgba_frames[0], palette, transparent_index=ti)
  let pal_frames : Array[@image.Paletted] = [frame0]
  let mut prev = frame0
  for i in 1..<n_frames {
    let cur = @gif.quantize_rgba(rgba_frames[i], palette, transparent_index=ti)
    let diff = @gif.diff_frame(prev, cur, ti.to_byte())
    pal_frames.push(diff)
    prev = cur
  }

  //
  let width = rgba_frames[0].rect.dx()
  let height = rgba_frames[0].rect.dy()
  let gif : @gif.GIF = {
    image: pal_frames,
    delay: Array::make(n_frames, delay_cs),
    loop_count: 0,
    disposal: Array::make(n_frames, @gif.disposal_none),
    config: { color_model: palette, width, height, },
    background_index: 0,
  }
  let buf = @io.Buffer::new(size_hint=1024 * 1024)
  match @gif.encode_all(buf, gif) {
    None =>
      Ok({
        bytes: buf.to_bytes(),
        width,
        height,
        frames: n_frames,
        delay_cs,
        palette_colors: palette.length(),
      })
    Some(e) => Err("GIF encode failed: \{e.to_string()}")
  }
}

///|
fn render_all_frames(
  scene : Scene,
  bound : Array[BoundPartMotion],
  clip : MotionClip,
  union_bbox : BBox3,
  width : Int32,
  height : Int32,
  n_frames : Int32,
  use_explode : Bool,
  show_hud : Bool,
) -> Array[@image.RGBA] {
  let cam = Camera::fit_bbox(union_bbox, width, height)
  let fb = FrameBuffer::new(width, height)
  let out : Array[@image.RGBA] = []
  let denom = if n_frames > 0 { n_frames.to_double() } else { 1.0 }
  for i in 0..<n_frames {
    let u = i.to_double() / denom
    let motion_t = u * clip.duration_s
    let explode_t = if use_explode { demo_explode_t(u) } else { 0.0 }
    let tfs = evaluate_frame_transforms(bound, clip, motion_t, explode_t)
    rasterize_scene_frame(fb, cam, scene, tfs)
    if show_hud {
      draw_hud(fb, clip.label, explode_t > 0.05, u)
    }
    out.push(fb.to_rgba_image())
  }
  out
}

///|
fn encode_with_palette_backoff(
  rgba_frames : Array[@image.RGBA],
  delay_cs : Int32,
  max_bytes : Int32,
) -> Result[GifEncodeResult, String] {
  let samples = collect_palette_samples(rgba_frames, 120000)
  let mut best : GifEncodeResult? = None
  for colors in [255, 192, 144, 96, 64] {
    match encode_rgba_frames_gif(rgba_frames, delay_cs, colors, samples) {
      Ok(res) => {
        best = Some(res)
        if res.bytes.length() <= max_bytes {
          return Ok(res)
        }
      }
      Err(e) => return Err(e)
    }
  }
  match best {
    Some(res) => Ok(res)
    None => Err("failed to encode GIF")
  }
}

///|
fn render_and_encode_tuned(
  scene : Scene,
  bound : Array[BoundPartMotion],
  clip : MotionClip,
  cfg : RenderConfig,
) -> Result[GifEncodeResult, String] {
  let union_bbox = compute_union_bbox(scene, bound, clip, cfg.use_explode)
  let min_bytes = (cfg.target_min_mb * 1024.0 * 1024.0).to_int()
  let max_bytes = (cfg.target_max_mb * 1024.0 * 1024.0).to_int()

  //
  // 1. Render and encode at requested resolution/frames.
  let frames0 = render_all_frames(
    scene,
    bound,
    clip,
    union_bbox,
    cfg.width,
    cfg.height,
    cfg.frames,
    cfg.use_explode,
    cfg.show_hud,
  )
  let mut cur = match
    encode_with_palette_backoff(frames0, cfg.delay_cs, max_bytes) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  //
  // 2. If still over `target_max_mb`, scale down resolution/frames until it fits.
  if cur.bytes.length() > max_bytes {
    let down_steps : Array[(Double, Double)] = [
      (0.85, 1.0),
      (0.75, 0.8),
      (0.62, 0.7),
      (0.5, 0.6),
    ]
    for step in down_steps {
      let (res_s, frame_s) = step
      let nw = max_i(160, (cfg.width.to_double() * res_s).to_int() / 2 * 2)
      let nh = max_i(120, (cfg.height.to_double() * res_s).to_int() / 2 * 2)
      let nf = max_i(16, (cfg.frames.to_double() * frame_s).to_int())
      let nd = max_i(
        2,
        (cfg.delay_cs.to_double() * cfg.frames.to_double() / nf.to_double() +
        0.5).to_int(),
      )
      let rf = render_all_frames(
        scene,
        bound,
        clip,
        union_bbox,
        nw,
        nh,
        nf,
        cfg.use_explode,
        cfg.show_hud,
      )
      match encode_with_palette_backoff(rf, nd, max_bytes) {
        Ok(res) => {
          cur = res
          if cur.bytes.length() <= max_bytes {
            break
          }
        }
        Err(e) => return Err(e)
      }
    }
    return Ok(cur)
  }

  //
  // 3. If under `target_min_mb` and auto-upscale is enabled, pick a single crisp
  //    upscale target estimated from the current size ratio, staying safely
  //    under `target_max_mb`.
  if cfg.auto_upscale && cur.bytes.length() < min_bytes {
    let cur_len = max_i(1, cur.bytes.length()).to_double()
    let ratio = min_bytes.to_double() / cur_len
    let (res_s, frame_s) = if ratio >= 2.2 {
      (1.5, 1.25)
    } else if ratio >= 1.5 {
      (1.5, 1.0)
    } else {
      (1.25, 1.0)
    }
    let nw = min_i(1280, (cfg.width.to_double() * res_s).to_int() / 2 * 2)
    let nh = min_i(960, (cfg.height.to_double() * res_s).to_int() / 2 * 2)
    let nf = min_i(120, (cfg.frames.to_double() * frame_s).to_int())
    let nd = max_i(
      2,
      (cfg.delay_cs.to_double() * cfg.frames.to_double() / nf.to_double() + 0.5).to_int(),
    )
    let rf = render_all_frames(
      scene,
      bound,
      clip,
      union_bbox,
      nw,
      nh,
      nf,
      cfg.use_explode,
      cfg.show_hud,
    )
    match encode_with_palette_backoff(rf, nd, max_bytes) {
      Ok(res) =>
        if res.bytes.length() <= max_bytes &&
          res.bytes.length() > cur.bytes.length() {
          cur = res
        }
      Err(_) => ()
    }
  }
  Ok(cur)
}
