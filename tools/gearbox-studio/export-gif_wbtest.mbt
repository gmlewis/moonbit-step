///|
test "gif 1x timing math matches studio 125.3345 deg/s" {
  for delay_cs in [2, 3, 4] {
    let step = gif_step_rad(delay_cs)
    let expected_step = 2.1875 * (delay_cs.to_double() / 100.0)
    assert_true((step - expected_step).abs() < 1.0e-12)
    let speed = gif_speed_deg_per_sec(delay_cs)
    assert_true(
      (speed - 125.3345).abs() <= 0.01,
      msg="delay \{delay_cs} gave \{speed} deg/s",
    )
  }
}

///|
test "canvas inner rect maps capture info into 1x logical backdrop" {
  let info : @gpui.CaptureInfo = {
    width: 1600,
    height: 1200,
    scale: 2.0,
    content_origin_x: 0.0,
    content_origin_y: 28.0,
  }
  let rect = gif_canvas_inner_rect_xy(350.0, 100.0, 440.0, 480.0, info)
  let logical_w = (info.width.to_double() / info.scale).round().to_int()
  let logical_h = (info.height.to_double() / info.scale).round().to_int()
  let canvas_size = gif_canvas_size_wh(440.0, 480.0)
  assert_eq(rect.w, canvas_size - 2)
  assert_eq(rect.h, canvas_size - 2)
  assert_eq(rect.x, 355)
  assert_eq(rect.y, 153)
  assert_true(rect.x > 0 && rect.y > 0)
  assert_true(rect.x + rect.w < logical_w)
  assert_true(rect.y + rect.h < logical_h)
}

///|
test "gif_downsample_rgba box averages 4x4 by 2.0 to 2x2" {
  let src = @image.RGBA::new(@image.rect(0, 0, 4, 4)) catch {
    _ => abort("bad rect")
  }
  for y in 0..<4 {
    for x in 0..<4 {
      let r = (x * 40 + y * 10).to_byte()
      let g = ((3 - x) * 50 + y * 5).to_byte()
      let b = (x * 20 + y * 60).to_byte()
      let a = (200 + x * 10 + y).to_byte()
      src.set_rgba(x, y, @color.RGBA::new(r, g, b, a))
    }
  }
  let out = gif_downsample_rgba(src, 2.0)
  assert_eq(out.rect.dx(), 2)
  assert_eq(out.rect.dy(), 2)
  for oy in 0..<2 {
    for ox in 0..<2 {
      let mut sr = 0
      let mut sg = 0
      let mut sb = 0
      let mut sa = 0
      for dy in 0..<2 {
        for dx in 0..<2 {
          let c = src.rgba_at(ox * 2 + dx, oy * 2 + dy)
          sr += c.r.to_int()
          sg += c.g.to_int()
          sb += c.b.to_int()
          sa += c.a.to_int()
        }
      }
      let got = out.rgba_at(ox, oy)
      assert_eq(got.r.to_int(), (sr + 2) / 4)
      assert_eq(got.g.to_int(), (sg + 2) / 4)
      assert_eq(got.b.to_int(), (sb + 2) / 4)
      assert_eq(got.a.to_int(), (sa + 2) / 4)
    }
  }
}

///|
fn gif_test_solid_backdrop(w : Int32, h : Int32) -> @image.RGBA {
  let img = @image.RGBA::new(@image.rect(0, 0, w, h)) catch {
    _ => abort("bad rect")
  }
  for y in 0..<h {
    for x in 0..<w {
      let c = if x < 4 || y < 4 {
        @color.RGBA::new(15, 23, 42, 255)
      } else {
        @color.RGBA::new(32, 41, 55, 255)
      }
      img.set_rgba(x, y, c)
    }
  }
  img
}

///|
test "headless planetary gif pipeline encodes moving transparency diffs" {
  let w = 160
  let h = 140
  let backdrop = gif_test_solid_backdrop(w, h)
  let rect : GifCanvasRect = { x: 20, y: 16, w: 120, h: 108, radius: 10.0, }
  let state = StudioState::new()
  let delay_cs = 3
  let n_frames = 6
  let result = gif_encode_animation(
    state,
    GearboxKind::Planetary,
    backdrop,
    rect,
    n_frames,
    delay_cs,
    64,
  )
  assert_true(result.bytes.length() > 0)
  assert_true(gif_verify_bytes(result.bytes, delay_cs, n_frames, w, h) == None)
  let buf = @io.Buffer::from_bytes(result.bytes)
  let decoded = match @gif.decode_all(buf) {
    (gif, None) => gif
    (_, Some(e)) => abort("decode failed: " + e.to_string())
  }
  assert_eq(decoded.image.length(), n_frames)
  assert_eq(decoded.loop_count, 0)
  assert_eq(decoded.delay.length(), n_frames)
  for d in decoded.delay {
    assert_eq(d, delay_cs)
  }
  assert_eq(decoded.config.width, w)
  assert_eq(decoded.config.height, h)
  for i in 1..<n_frames {
    let r = decoded.image[i].rect
    assert_true(r.dx() * r.dy() > 1, msg="frame \{i} diff is empty")
    assert_true(r.min.x >= rect.x && r.min.y >= rect.y)
    assert_true(r.max.x <= rect.x + rect.w)
    assert_true(r.max.y <= rect.y + rect.h)
  }
}
