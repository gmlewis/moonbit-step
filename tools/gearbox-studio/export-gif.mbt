///|
/// Pure-MoonBit `--export-gifs` pipeline: auto-capture the live Studio UI,
/// render deterministic 1x-speed frames with `@gpui.rasterize_paths`, and
/// encode a shared-palette transparency-diff GIF with `@gif.encode_all`.

///|
const GIF_CAPTURE_TIMER_ID : Int64 = 110L

///|
const GIF_EXPORT_PREFIX : String = "gearbox"

///|
const GIF_TARGET_WIDTH : Int32 = 760

///|
const GIF_SPEED_1X_DEG_PER_SEC : Double = 125.3345

///|
priv struct GifSpec {
  delay_cs : Int32
  n_frames : Int32
  max_colors : Int32
}

///|
priv struct GifCanvasRect {
  x : Int32
  y : Int32
  w : Int32
  h : Int32
  radius : Double
}

///|
priv struct GifEncodeResult {
  bytes : Bytes
  palette_colors : Int32
}

///|
priv struct CapturedBackdrop {
  kind : GearboxKind
  png_path : String
  info : @gpui.CaptureInfo
  box_bounds : @gpui.NodeBounds
}

///|
priv struct GifCaptureSession {
  queue : Array[GearboxKind]
  mut index : Int32
  mut retries : Int32
  mut armed : Bool
  mut finished : Bool
  captures : Array[CapturedBackdrop]
  mut error : String
  out_dir : String
  target_mb : Double
}

///|
fn GifCaptureSession::new(
  queue : Array[GearboxKind],
  out_dir : String,
  target_mb : Double,
) -> GifCaptureSession {
  {
    queue,
    index: 0,
    retries: 0,
    armed: false,
    finished: false,
    captures: [],
    error: "",
    out_dir,
    target_mb,
  }
}

///|
fn gif_all_kinds() -> Array[GearboxKind] {
  [
    GearboxKind::Planetary,
    GearboxKind::SteppedPlanetary,
    GearboxKind::Wolfrom,
    GearboxKind::Cycloidal,
    GearboxKind::Harmonic,
    GearboxKind::FlatHarmonic,
  ]
}

///|
fn gif_spec_for(kind : GearboxKind) -> GifSpec {
  match kind {
    Planetary => { delay_cs: 2, n_frames: 192, max_colors: 255, }
    SteppedPlanetary => { delay_cs: 4, n_frames: 204, max_colors: 208, }
    Wolfrom => { delay_cs: 3, n_frames: 160, max_colors: 255, }
    Cycloidal => { delay_cs: 2, n_frames: 287, max_colors: 255, }
    Harmonic => { delay_cs: 4, n_frames: 215, max_colors: 160, }
    FlatHarmonic => { delay_cs: 4, n_frames: 180, max_colors: 196, }
  }
}

///|
/// 1x studio animation step per frame: the live timer adds `0.035 rad` every
/// 16 ms, so 1x speed is `2.1875 rad/s`; `delay_cs` is in centiseconds.
fn gif_step_rad(delay_cs : Int32) -> Double {
  2.1875 * (delay_cs.to_double() / 100.0)
}

///|
fn gif_speed_deg_per_sec(delay_cs : Int32) -> Double {
  let step_deg = gif_step_rad(delay_cs) * 180.0 / @math.PI
  step_deg / (delay_cs.to_double() / 100.0)
}

///|
fn gif_min_i32(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn gif_max_i32(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn gif_min_d(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn gif_max_d(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn gif_canvas_size_wh(width : Double, height : Double) -> Int32 {
  let side = gif_min_d(width, height)
  if side > 0.0 {
    let fitting = (side - 8.0).to_int()
    if fitting < 8 {
      8
    } else {
      fitting
    }
  } else {
    CANVAS_SIZE
  }
}

///|
/// Map `CANVAS_BOX_ID` bounds and `CaptureInfo` into the 1x logical backdrop's
/// inner canvas rectangle (inside the 1 px border of the rounded stage div).
fn gif_canvas_inner_rect_xy(
  box_x : Double,
  box_y : Double,
  box_w : Double,
  box_h : Double,
  info : @gpui.CaptureInfo,
) -> GifCanvasRect {
  let canvas_size = gif_canvas_size_wh(box_w, box_h)
  let outer_x = box_x + (box_w - canvas_size.to_double()) / 2.0
  let outer_y = box_y + (box_h - canvas_size.to_double()) / 2.0
  let inner_x = (outer_x + 1.0 + info.content_origin_x).round().to_int()
  let inner_y = (outer_y + 1.0 + info.content_origin_y).round().to_int()
  {
    x: inner_x,
    y: inner_y,
    w: canvas_size - 2,
    h: canvas_size - 2,
    radius: 13.0,
  }
}

///|
fn gif_canvas_inner_rect(
  box : @gpui.NodeBounds,
  info : @gpui.CaptureInfo,
) -> GifCanvasRect {
  gif_canvas_inner_rect_xy(box.x, box.y, box.width, box.height, info)
}

///|
fn gif_scale_rect(rect : GifCanvasRect, scale : Double) -> GifCanvasRect {
  if scale == 1.0 {
    rect
  } else {
    {
      x: (rect.x.to_double() * scale).round().to_int(),
      y: (rect.y.to_double() * scale).round().to_int(),
      w: (rect.w.to_double() * scale).round().to_int(),
      h: (rect.h.to_double() * scale).round().to_int(),
      radius: rect.radius * scale,
    }
  }
}

///|
fn gif_copy_rgba(src : @image.RGBA) -> @image.RGBA {
  let rect = src.rect
  let w = rect.dx()
  let h = rect.dy()
  let data : Array[Byte] = Array::make(w * h * 4, b'\x00')
  let pix = src.pix
  for y in 0..<h {
    let src_row = y * src.stride
    let dst_row = y * w * 4
    for x in 0..<w {
      let s = src_row + x * 4
      let d = dst_row + x * 4
      data[d] = pix[s]
      data[d + 1] = pix[s + 1]
      data[d + 2] = pix[s + 2]
      data[d + 3] = pix[s + 3]
    }
  }
  @image.RGBA::{
    pix: @io.Slice::new(data),
    stride: w * 4,
    rect: @image.rect(0, 0, w, h),
  }
}

///|
fn gif_raster_to_rgba(r : @gpui.RasterImage) -> @image.RGBA {
  let w = r.width
  let h = r.height
  let data : Array[Byte] = Array::make(w * h * 4, b'\x00')
  for i in 0..<(w * h * 4) {
    data[i] = r.rgba[i]
  }
  @image.RGBA::{
    pix: @io.Slice::new(data),
    stride: w * 4,
    rect: @image.rect(0, 0, w, h),
  }
}

///|
fn gif_pixel_at(
  pix : @io.Slice[Byte],
  stride : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let off = y * stride + x * 4
  (
    pix[off].to_int(),
    pix[off + 1].to_int(),
    pix[off + 2].to_int(),
    pix[off + 3].to_int(),
  )
}

///|
fn gif_image_to_rgba(img : &@image.Image) -> @image.RGBA {
  let bounds = img.bounds()
  let w = bounds.dx()
  let h = bounds.dy()
  let data : Array[Byte] = Array::make(w * h * 4, b'\x00')
  let bpp = img.get_bytes_per_pixel()
  let stride = img.get_stride()
  let raw = img.raw_data()
  for y in 0..<h {
    for x in 0..<w {
      let d = (y * w + x) * 4
      if bpp == 4 {
        let off = y * stride + x * 4
        data[d] = raw[off]
        data[d + 1] = raw[off + 1]
        data[d + 2] = raw[off + 2]
        data[d + 3] = raw[off + 3]
      } else {
        let c = @color.RGBA::from(img.at(bounds.min.x + x, bounds.min.y + y))
        data[d] = c.r
        data[d + 1] = c.g
        data[d + 2] = c.b
        data[d + 3] = c.a
      }
    }
  }
  @image.RGBA::{
    pix: @io.Slice::new(data),
    stride: w * 4,
    rect: @image.rect(0, 0, w, h),
  }
}

///|
fn gif_round_byte(v : Double) -> Byte {
  let n = (v + 0.5).to_int()
  let clamped = if n < 0 { 0 } else if n > 255 { 255 } else { n }
  clamped.to_byte()
}

///|
/// Area-weighted box-filter downsample. A scale of `2.0` on a 4x4 image yields
/// exact 2x2 box averages.
fn gif_downsample_rgba(src : @image.RGBA, scale : Double) -> @image.RGBA {
  if scale <= 1.0 {
    return gif_copy_rgba(src)
  }
  let sw = src.rect.dx()
  let sh = src.rect.dy()
  let ow = gif_max_i32(1, (sw.to_double() / scale).round().to_int())
  let oh = gif_max_i32(1, (sh.to_double() / scale).round().to_int())
  let ratio_x = sw.to_double() / ow.to_double()
  let ratio_y = sh.to_double() / oh.to_double()
  let pix = src.pix
  let data : Array[Byte] = Array::make(ow * oh * 4, b'\x00')
  for oy in 0..<oh {
    let y0 = oy.to_double() * ratio_y
    let y1 = (oy + 1).to_double() * ratio_y
    let iy0 = y0.floor().to_int()
    let iy1 = gif_min_i32(sh, y1.ceil().to_int())
    for ox in 0..<ow {
      let x0 = ox.to_double() * ratio_x
      let x1 = (ox + 1).to_double() * ratio_x
      let ix0 = x0.floor().to_int()
      let ix1 = gif_min_i32(sw, x1.ceil().to_int())
      let mut sr = 0.0
      let mut sg = 0.0
      let mut sb = 0.0
      let mut sa = 0.0
      let mut sw_sum = 0.0
      for sy in iy0..<iy1 {
        let wy = gif_min_d(y1, (sy + 1).to_double()) -
          gif_max_d(y0, sy.to_double())
        if wy <= 0.0 {
          continue
        }
        for sx in ix0..<ix1 {
          let wx = gif_min_d(x1, (sx + 1).to_double()) -
            gif_max_d(x0, sx.to_double())
          if wx <= 0.0 {
            continue
          }
          let weight = wx * wy
          let off = sy * src.stride + sx * 4
          sr += pix[off].to_double() * weight
          sg += pix[off + 1].to_double() * weight
          sb += pix[off + 2].to_double() * weight
          sa += pix[off + 3].to_double() * weight
          sw_sum += weight
        }
      }
      let d = (oy * ow + ox) * 4
      if sw_sum > 0.0 {
        data[d] = gif_round_byte(sr / sw_sum)
        data[d + 1] = gif_round_byte(sg / sw_sum)
        data[d + 2] = gif_round_byte(sb / sw_sum)
        data[d + 3] = gif_round_byte(sa / sw_sum)
      }
    }
  }
  @image.RGBA::{
    pix: @io.Slice::new(data),
    stride: ow * 4,
    rect: @image.rect(0, 0, ow, oh),
  }
}

///|
fn gif_resize_to_width(src : @image.RGBA, target_w : Int32) -> @image.RGBA {
  let w = src.rect.dx()
  if w <= target_w {
    return gif_copy_rgba(src)
  }
  let scale = w.to_double() / target_w.to_double()
  gif_downsample_rgba(src, scale)
}

///|
fn gif_composite_frame(
  backdrop : @image.RGBA,
  canvas : @image.RGBA,
  rect : GifCanvasRect,
) -> @image.RGBA {
  let out = gif_copy_rgba(backdrop)
  let bw = backdrop.rect.dx()
  let bh = backdrop.rect.dy()
  let out_pix = out.pix
  let canvas_pix = canvas.pix
  for y in 0..<rect.h {
    let dy = rect.y + y
    if dy < 0 || dy >= bh {
      continue
    }
    for x in 0..<rect.w {
      let dx = rect.x + x
      if dx < 0 || dx >= bw {
        continue
      }
      let cov = @gpui.rounded_rect_coverage(x, y, rect.w, rect.h, rect.radius)
      if cov <= 0.0 {
        continue
      }
      let (cr, cg, cb, _) = gif_pixel_at(canvas_pix, canvas.stride, x, y)
      let doff = dy * out.stride + dx * 4
      if cov >= 1.0 {
        out_pix.set(doff, cr.to_byte())
        out_pix.set(doff + 1, cg.to_byte())
        out_pix.set(doff + 2, cb.to_byte())
        out_pix.set(doff + 3, b'\xff')
      } else {
        let (br, bg, bb, _) = gif_pixel_at(
          backdrop.pix,
          backdrop.stride,
          dx,
          dy,
        )
        let inv = 1.0 - cov
        let r = (br.to_double() * inv + cr.to_double() * cov).round().to_int()
        let g = (bg.to_double() * inv + cg.to_double() * cov).round().to_int()
        let b = (bb.to_double() * inv + cb.to_double() * cov).round().to_int()
        out_pix.set(doff, r.to_byte())
        out_pix.set(doff + 1, g.to_byte())
        out_pix.set(doff + 2, b.to_byte())
        out_pix.set(doff + 3, b'\xff')
      }
    }
  }
  out
}

///|
fn gif_mask_corners(
  pm : @image.Paletted,
  w : Int32,
  h : Int32,
  radius : Double,
  ti : Byte,
) -> Unit {
  for y in 0..<h {
    for x in 0..<w {
      if @gpui.rounded_rect_coverage(x, y, w, h, radius) <= 0.5 {
        pm.set_color_index(x, y, ti)
      }
    }
  }
}

///|
fn gif_translate_paletted(
  pm : @image.Paletted,
  dx : Int32,
  dy : Int32,
) -> @image.Paletted {
  let r = pm.rect
  @image.Paletted::{
    pix: pm.pix,
    stride: pm.stride,
    rect: @image.rect(r.min.x + dx, r.min.y + dy, r.max.x + dx, r.max.y + dy),
    palette: pm.palette,
  }
}

///|
fn gif_push_sample(
  samples : Array[@color.RGBA],
  pix : @io.Slice[Byte],
  stride : Int32,
  x : Int32,
  y : Int32,
) -> Unit {
  let (r, g, b, _) = gif_pixel_at(pix, stride, x, y)
  samples.push(@color.RGBA::new(r.to_byte(), g.to_byte(), b.to_byte(), b'\xff'))
}

///|
fn gif_collect_backdrop_samples(
  backdrop : @image.RGBA,
  rect : GifCanvasRect,
  target : Int32,
  samples : Array[@color.RGBA],
) -> Unit {
  let w = backdrop.rect.dx()
  let h = backdrop.rect.dy()
  let total = w * h
  let inside = rect.w * rect.h
  let outside = gif_max_i32(1, total - inside)
  let step = gif_max_i32(1, outside / target)
  let pix = backdrop.pix
  let mut index = 0
  for y in 0..<h {
    for x in 0..<w {
      let in_canvas = x >= rect.x &&
        x < rect.x + rect.w &&
        y >= rect.y &&
        y < rect.y + rect.h
      if in_canvas {
        continue
      }
      if index % step == 0 {
        gif_push_sample(samples, pix, backdrop.stride, x, y)
      }
      index += 1
    }
  }
}

///|
/// Render the geometry-only canvas at `angle` as a fresh RGBA image.
fn gif_render_stage_frame(
  state : StudioState,
  kind : GearboxKind,
  angle : Double,
  width : Int32,
  height : Int32,
) -> @image.RGBA {
  state.kind = kind
  state.input_angle_rad = angle
  let paths : Array[@gpui.CanvasPath] = []
  add_crosshairs(paths)
  stage_paths(state, paths)
  let raster = @gpui.rasterize_paths(
    paths,
    width,
    height,
    bg="#070b14",
    supersample=2,
    stroke_scale=width.to_double() / CANVAS_SIZE.to_double(),
  )
  gif_raster_to_rgba(raster)
}

///|
fn gif_collect_samples(
  state : StudioState,
  kind : GearboxKind,
  backdrop : @image.RGBA,
  rect : GifCanvasRect,
  n_frames : Int32,
  step_rad : Double,
) -> Array[@color.RGBA] {
  let samples : Array[@color.RGBA] = []
  gif_collect_backdrop_samples(backdrop, rect, 90000, samples)
  let sample_frames = gif_min_i32(12, n_frames)
  let per_frame_target = 90000 / gif_max_i32(1, sample_frames)
  let total = rect.w * rect.h
  let step = gif_max_i32(1, total / gif_max_i32(1, per_frame_target))
  for j in 0..<sample_frames {
    let fi = if sample_frames == 1 {
      0
    } else {
      j * (n_frames - 1) / (sample_frames - 1)
    }
    let frame = gif_render_stage_frame(
      state,
      kind,
      step_rad * fi.to_double(),
      rect.w,
      rect.h,
    )
    let pix = frame.pix
    let mut index = 0
    for y in 0..<rect.h {
      for x in 0..<rect.w {
        if index % step == 0 {
          gif_push_sample(samples, pix, frame.stride, x, y)
        }
        index += 1
      }
    }
  }
  samples
}

///|
fn gif_encode_frames(
  state : StudioState,
  kind : GearboxKind,
  backdrop : @image.RGBA,
  rect : GifCanvasRect,
  n_frames : Int32,
  delay_cs : Int32,
  max_colors : Int32,
  samples : Array[@color.RGBA],
) -> GifEncodeResult {
  let (palette, ti) = @gif.build_palette(
    samples,
    max_colors,
    reserve_transparent=true,
  )
  let step_rad = gif_step_rad(delay_cs)
  let canvas0 = gif_render_stage_frame(state, kind, 0.0, rect.w, rect.h)
  let composited = gif_composite_frame(backdrop, canvas0, rect)
  let frame0 = @gif.quantize_rgba(composited, palette, transparent_index=ti)
  let frames : Array[@image.Paletted] = [frame0]
  let mut prev = @gif.quantize_rgba(canvas0, palette, transparent_index=ti)
  gif_mask_corners(prev, rect.w, rect.h, rect.radius, ti.to_byte())
  for i in 1..<n_frames {
    let canvas = gif_render_stage_frame(
      state,
      kind,
      step_rad * i.to_double(),
      rect.w,
      rect.h,
    )
    let cur = @gif.quantize_rgba(canvas, palette, transparent_index=ti)
    gif_mask_corners(cur, rect.w, rect.h, rect.radius, ti.to_byte())
    let diff = @gif.diff_frame(prev, cur, ti.to_byte())
    frames.push(gif_translate_paletted(diff, rect.x, rect.y))
    prev = cur
  }
  let width = backdrop.rect.dx()
  let height = backdrop.rect.dy()
  let gif : @gif.GIF = {
    image: frames,
    delay: Array::make(n_frames, delay_cs),
    loop_count: 0,
    disposal: Array::make(n_frames, @gif.disposal_none),
    config: { color_model: palette, width, height, },
    background_index: 0,
  }
  let buf = @io.Buffer::new(size_hint=1024 * 1024)
  match @gif.encode_all(buf, gif) {
    None => ()
    Some(e) => abort("GIF encode failed for \{kind.slug()}: \{e.to_string()}")
  }
  { bytes: buf.to_bytes(), palette_colors: palette.length(), }
}

///|
fn gif_encode_animation(
  state : StudioState,
  kind : GearboxKind,
  backdrop : @image.RGBA,
  rect : GifCanvasRect,
  n_frames : Int32,
  delay_cs : Int32,
  max_colors : Int32,
) -> GifEncodeResult {
  let samples = gif_collect_samples(
    state,
    kind,
    backdrop,
    rect,
    n_frames,
    gif_step_rad(delay_cs),
  )
  gif_encode_frames(
    state, kind, backdrop, rect, n_frames, delay_cs, max_colors, samples,
  )
}

///|
fn gif_verify_bytes(
  bytes : Bytes,
  delay_cs : Int32,
  n_frames : Int32,
  width : Int32,
  height : Int32,
) -> String? {
  let buf = @io.Buffer::from_bytes(bytes)
  let gif = match @gif.decode_all(buf) {
    (gif, None) => gif
    (_, Some(e)) => return Some("decode failed: \{e.to_string()}")
  }
  if gif.image.length() != n_frames {
    return Some("frame count \{gif.image.length()} != expected \{n_frames}")
  }
  if gif.loop_count != 0 {
    return Some("loop_count \{gif.loop_count} != 0")
  }
  if delay_cs < 2 {
    return Some("delay_cs \{delay_cs} < 2 (Chrome clamps sub-20 ms)")
  }
  if gif.delay.length() != n_frames {
    return Some("delay array length mismatch")
  }
  for d in gif.delay {
    if d != delay_cs {
      return Some("non-uniform delay \{d} != \{delay_cs}")
    }
  }
  if gif.config.width != width || gif.config.height != height {
    return Some(
      "dimensions \{gif.config.width}x\{gif.config.height} != \{width}x\{height}",
    )
  }
  let speed = gif_speed_deg_per_sec(delay_cs)
  if (speed - GIF_SPEED_1X_DEG_PER_SEC).abs() > 0.05 {
    return Some("speed \{speed} deg/s is not 1x")
  }
  for i in 1..<n_frames {
    let r = gif.image[i].rect
    if r.dx() * r.dy() <= 1 {
      return Some("frame \{i} has an empty diff")
    }
    if r.min.x < 0 || r.min.y < 0 || r.max.x > width || r.max.y > height {
      return Some("frame \{i} diff rect is out of bounds")
    }
  }
  None
}

///|
fn gif_next_lower_colors(colors : Int32) -> Int32? {
  for candidate in [192, 128, 96] {
    if candidate < colors && candidate >= 80 {
      return Some(candidate)
    }
  }
  None
}

///|
fn gif_ensure_dir(path : String) -> Unit {
  if path == "" || @fs.path_exists(path) {
    return
  }
  let mut cur = if path.has_prefix("/") { "/" } else { "" }
  for part_view in path.split("/") {
    let part = part_view.to_owned()
    if part == "" {
      continue
    }
    cur = if cur == "" {
      part
    } else if cur == "/" {
      "/" + part
    } else {
      cur + "/" + part
    }
    if !@fs.path_exists(cur) {
      @fs.create_dir(cur) catch {
        _ => abort("Cannot create directory " + cur)
      }
    }
  }
}

///|
fn gif_write_file(path : String, bytes : Bytes) -> Unit {
  // `moonbitlang/x/fs` has no rename; write directly and remove a partial file
  // if the write fails.
  @fs.write_bytes_to_file(path, bytes) catch {
    _ => {
      let _ = @fs.remove_file(path) catch { _ => () }
      abort("Write failed for " + path)
    }
  }
}

///|
fn gif_fmt_fixed(v : Double, digits : Int32) -> String {
  let mut factor = 1.0
  for _ in 0..<digits {
    factor = factor * 10.0
  }
  let neg = v < 0.0
  let scaled = ((if neg { -v } else { v }) * factor + 0.5).to_int()
  let whole = scaled / factor.to_int()
  let frac = scaled % factor.to_int()
  let mut frac_str = frac.to_string()
  for _ in 0..<(digits - frac_str.length()) {
    frac_str = "0" + frac_str
  }
  if digits <= 0 {
    return if neg { "-\{whole}" } else { "\{whole}" }
  }
  let sign = if neg { "-" } else { "" }
  "\{sign}\{whole}.\{frac_str}"
}

///|
fn gif_capture_begin(state : StudioState, session : GifCaptureSession) -> Unit {
  state.playing = false
  state.speed_mult = 1.0
  state.input_angle_rad = 0.0
  if session.queue.length() > 0 {
    state.kind = session.queue[0]
  }
}

///|
fn gif_advance_capture(
  state : StudioState,
  session : GifCaptureSession,
) -> Unit {
  if session.error != "" || session.index >= session.queue.length() {
    @gpui.quit()
    return
  }
  let kind = session.queue[session.index]
  state.kind = kind
  state.input_angle_rad = 0.0
  state.playing = false
  let bounds = @gpui.node_bounds(CANVAS_BOX_ID)
  if bounds.width <= 0.0 || bounds.height <= 0.0 {
    session.retries += 1
    if session.retries <= 50 {
      @gpui.after(100UL, GIF_CAPTURE_TIMER_ID)
      return
    }
    session.error = "canvas bounds unavailable for " + kind.slug()
    gif_finish_export(state, session)
    return
  }
  let png_path = "/tmp/\{GIF_EXPORT_PREFIX}-studio-gif-\{kind.slug()}.png"
  match @gpui.capture_window_png(png_path) {
    Ok(info) =>
      session.captures.push(CapturedBackdrop::{
        kind,
        png_path,
        info,
        box_bounds: bounds,
      })
    Err(msg) => {
      session.error = "capture failed for \{kind.slug()}: \{msg}"
      gif_finish_export(state, session)
      return
    }
  }
  session.retries = 0
  session.index += 1
  if session.index < session.queue.length() {
    state.kind = session.queue[session.index]
    state.input_angle_rad = 0.0
    state.playing = false
    @gpui.after(200UL, GIF_CAPTURE_TIMER_ID)
  } else {
    gif_finish_export(state, session)
    @gpui.quit()
  }
}

///|
fn gif_export_captured(
  state : StudioState,
  cap : CapturedBackdrop,
  out_dir : String,
  target_mb : Double,
) -> Unit {
  let png_bytes = @fs.read_file_to_bytes(cap.png_path) catch {
    _ => abort("Cannot read capture PNG " + cap.png_path)
  }
  let _ = @fs.remove_file(cap.png_path) catch { _ => () }
  let png_buf = @io.Buffer::from_bytes(png_bytes)
  let img = match @png.decode(png_buf) {
    (img, None) => img
    (_, Some(e)) =>
      abort("PNG decode failed for \{cap.png_path}: \{e.to_string()}")
  }
  let decoded = gif_image_to_rgba(img)
  let logical = if cap.info.scale > 1.0 {
    gif_downsample_rgba(decoded, cap.info.scale)
  } else {
    decoded
  }
  let backdrop = gif_resize_to_width(logical, GIF_TARGET_WIDTH)
  let logical_rect = gif_canvas_inner_rect(cap.box_bounds, cap.info)
  let final_scale = backdrop.rect.dx().to_double() /
    logical.rect.dx().to_double()
  let rect = gif_scale_rect(logical_rect, final_scale)
  let fw = backdrop.rect.dx()
  let fh = backdrop.rect.dy()
  if rect.x < 0 ||
    rect.y < 0 ||
    rect.w <= 0 ||
    rect.h <= 0 ||
    rect.x + rect.w > fw ||
    rect.y + rect.h > fh {
    abort(
      "Computed canvas rect (\{rect.x},\{rect.y},\{rect.w},\{rect.h}) is outside \{fw}x\{fh} backdrop",
    )
  }
  let spec = gif_spec_for(cap.kind)
  let mut colors = spec.max_colors
  let mut result = gif_encode_animation(
    state,
    cap.kind,
    backdrop,
    rect,
    spec.n_frames,
    spec.delay_cs,
    colors,
  )
  let budget = (target_mb * 1_050_000.0).to_int()
  if result.bytes.length() > budget {
    let samples = gif_collect_samples(
      state,
      cap.kind,
      backdrop,
      rect,
      spec.n_frames,
      gif_step_rad(spec.delay_cs),
    )
    while result.bytes.length() > budget {
      match gif_next_lower_colors(colors) {
        Some(next) => {
          colors = next
          result = gif_encode_frames(
            state,
            cap.kind,
            backdrop,
            rect,
            spec.n_frames,
            spec.delay_cs,
            colors,
            samples,
          )
        }
        None => break
      }
    }
  }
  match gif_verify_bytes(result.bytes, spec.delay_cs, spec.n_frames, fw, fh) {
    None => ()
    Some(err) => abort("GIF verification failed for \{cap.kind.slug()}: \{err}")
  }
  let out_path = out_dir +
    "/" +
    GIF_EXPORT_PREFIX +
    "-" +
    cap.kind.slug() +
    ".gif"
  gif_write_file(out_path, result.bytes)
  let delay_ms = spec.delay_cs * 10
  let duration_s = (spec.n_frames * spec.delay_cs).to_double() / 100.0
  let delta_deg = gif_step_rad(spec.delay_cs) *
    spec.n_frames.to_double() *
    180.0 /
    @math.PI
  let speed = gif_speed_deg_per_sec(spec.delay_cs)
  let size_mb = result.bytes.length().to_double() / 1_000_000.0
  println(
    "\{out_path} d=\{delay_ms}ms N=\{spec.n_frames} T=\{gif_fmt_fixed(duration_s, 2)}s delta=\{gif_fmt_fixed(delta_deg, 2)}deg speed=\{gif_fmt_fixed(speed, 4)}deg/s pal=\{result.palette_colors} size=\{gif_fmt_fixed(size_mb, 2)}MB",
  )
}

///|
fn gif_finish_export(state : StudioState, session : GifCaptureSession) -> Unit {
  if session.finished {
    return
  }
  session.finished = true
  if session.error != "" {
    abort(session.error)
  }
  if session.captures.length() != session.queue.length() {
    abort(
      "GIF capture incomplete: \{session.captures.length()} of \{session.queue.length()}",
    )
  }
  gif_ensure_dir(session.out_dir)
  for cap in session.captures {
    gif_export_captured(state, cap, session.out_dir, session.target_mb)
  }
}
