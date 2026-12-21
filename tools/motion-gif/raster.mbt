///|
/// Fast Pure-MoonBit 3D Z-buffered studio rasterizer + 5x7 bitmap HUD.

///|
priv struct Camera {
  eye : Vec3
  right : Vec3
  up : Vec3
  forward : Vec3
  focal : Double
  cx : Double
  cy : Double
}

///|
priv struct FrameBuffer {
  width : Int32
  height : Int32
  rgba : Array[Byte]
  zbuf : FixedArray[Double]
  backdrop : Array[Byte]
  srgb_lut : FixedArray[Double]
}

///|
fn FrameBuffer::new(width : Int32, height : Int32) -> FrameBuffer {
  let n_pix = width * height
  let backdrop : Array[Byte] = Array::make(n_pix * 4, b'\xff')
  // Clean bright studio vertical gradient (#f4f7fb -> #dde5f0).
  let denom = if height > 1 { (height - 1).to_double() } else { 1.0 }
  for y in 0..<height {
    let t = y.to_double() / denom
    let r = (244.0 + (221.0 - 244.0) * t + 0.5).to_int().to_byte()
    let g = (247.0 + (229.0 - 247.0) * t + 0.5).to_int().to_byte()
    let b = (251.0 + (240.0 - 251.0) * t + 0.5).to_int().to_byte()
    let row = y * width * 4
    for x in 0..<width {
      let off = row + x * 4
      backdrop[off] = r
      backdrop[off + 1] = g
      backdrop[off + 2] = b
      backdrop[off + 3] = b'\xff'
    }
  }
  let rgba : Array[Byte] = Array::make(n_pix * 4, b'\xff')
  let zbuf : FixedArray[Double] = FixedArray::make(n_pix, 1.0e30)
  let srgb_lut = build_srgb_lut()
  { width, height, rgba, zbuf, backdrop, srgb_lut, }
}

///|
fn FrameBuffer::clear(self : FrameBuffer) -> Unit {
  let n_bytes = self.rgba.length()
  let src = self.backdrop
  let dst = self.rgba
  for i in 0..<n_bytes {
    dst[i] = src[i]
  }
  let n_pix = self.zbuf.length()
  let zb = self.zbuf
  for i in 0..<n_pix {
    zb[i] = 1.0e30
  }
}

///|
fn FrameBuffer::to_rgba_image(self : FrameBuffer) -> @image.RGBA {
  let copy : Array[Byte] = Array::make(self.rgba.length(), b'\xff')
  for i in 0..<self.rgba.length() {
    copy[i] = self.rgba[i]
  }
  @image.RGBA::{
    pix: @io.Slice::new(copy),
    stride: self.width * 4,
    rect: @image.rect(0, 0, self.width, self.height),
  }
}

///|
/// Compute union bounding box across sampled frames (including exploded pose if
/// active) so the camera never clips any moving or exploded part.
fn compute_union_bbox(
  scene : Scene,
  bound : Array[BoundPartMotion],
  clip : MotionClip,
  use_explode : Bool,
) -> BBox3 {
  let union = BBox3::empty()
  let sample_count = 9
  for s in 0..<sample_count {
    let u = s.to_double() / (sample_count - 1).to_double()
    let motion_t = u * clip.duration_s
    let explode_t = if use_explode { demo_explode_t(u) } else { 0.0 }
    let tfs = evaluate_frame_transforms(bound, clip, motion_t, explode_t)
    for pi in 0..<scene.parts.length() {
      let part = scene.parts[pi]
      if part.bbox.empty {
        continue
      }
      let tf = tfs[pi]
      let mn = part.bbox.min
      let mx = part.bbox.max
      let corners = [
        Vec3::new(mn.x, mn.y, mn.z),
        Vec3::new(mx.x, mn.y, mn.z),
        Vec3::new(mn.x, mx.y, mn.z),
        Vec3::new(mx.x, mx.y, mn.z),
        Vec3::new(mn.x, mn.y, mx.z),
        Vec3::new(mx.x, mn.y, mx.z),
        Vec3::new(mn.x, mx.y, mx.z),
        Vec3::new(mx.x, mx.y, mx.z),
      ]
      for c in corners {
        union.expand(transform_vertex(c, tf))
      }
    }
  }
  if union.empty {
    union.expand(Vec3::new(-10.0, -10.0, -10.0))
    union.expand(Vec3::new(10.0, 10.0, 10.0))
  }
  union
}

///|
/// Build an isometric 3/4 studio camera (azimuth 38 deg, elevation 26 deg, Z-up)
/// auto-framed around `bbox` with ~12% margin.
fn Camera::fit_bbox(bbox : BBox3, width : Int32, height : Int32) -> Camera {
  let az = 38.0 * @math.PI / 180.0
  let el = 26.0 * @math.PI / 180.0
  let dir = Vec3::new(
    @math.cos(el) * @math.cos(az),
    @math.cos(el) * @math.sin(az),
    @math.sin(el),
  ).normalize()
  let forward = dir.scale(-1.0)
  let right = forward.cross(Vec3::new(0.0, 0.0, 1.0)).normalize()
  let up = right.cross(forward).normalize()

  //
  let target = bbox.center()
  let fov_rad = 32.0 * @math.PI / 180.0
  let half_tan = @math.tan(fov_rad * 0.5)
  let focal = height.to_double() * 0.5 / half_tan
  let half_w = width.to_double() * 0.5 * 0.88
  let half_h = height.to_double() * 0.5 * 0.88

  //
  // Solve minimum distance along `dir` so all 8 union bbox corners project
  // cleanly within the 88% safe viewport box (~12% margin).
  let mn = bbox.min
  let mx = bbox.max
  let corners = [
    Vec3::new(mn.x, mn.y, mn.z),
    Vec3::new(mx.x, mn.y, mn.z),
    Vec3::new(mn.x, mx.y, mn.z),
    Vec3::new(mx.x, mx.y, mn.z),
    Vec3::new(mn.x, mn.y, mx.z),
    Vec3::new(mx.x, mn.y, mx.z),
    Vec3::new(mn.x, mx.y, mx.z),
    Vec3::new(mx.x, mx.y, mx.z),
  ]
  let mut dist = max_d(bbox.max_extent() * 1.5, 1.0)
  for c in corners {
    let rel = c.sub(target)
    let rx = rel.dot(right).abs()
    let ry = rel.dot(up).abs()
    let rz = rel.dot(dir)
    let req_x = rz + rx * focal / half_w
    let req_y = rz + ry * focal / half_h
    dist = max_d(dist, max_d(req_x, req_y))
  }

  //
  let eye = target.add(dir.scale(dist))
  {
    eye,
    right,
    up,
    forward,
    focal,
    cx: width.to_double() * 0.5,
    cy: height.to_double() * 0.5,
  }
}

///|
fn aces_tonemap(x : Double) -> Double {
  let v = max_d(0.0, x * 1.15)
  let num = v * (2.51 * v + 0.03)
  let den = v * (2.43 * v + 0.59) + 0.14
  clamp_d(num / den, 0.0, 1.0)
}

///|
fn build_srgb_lut() -> FixedArray[Double] {
  let lut : FixedArray[Double] = FixedArray::make(1025, 0.0)
  for i in 0..<=1024 {
    let x = i.to_double() / 1024.0
    lut[i] = @math.pow(x, 1.0 / 2.2) * 255.0
  }
  lut
}

///|
fn linear_to_srgb_lut(c : Double, lut : FixedArray[Double]) -> Double {
  let mapped = aces_tonemap(c)
  let idx = clamp_i((mapped * 1024.0 + 0.5).to_int(), 0, 1024)
  lut[idx]
}

///|
fn fast_pow16(x : Double) -> Double {
  let x2 = x * x
  let x4 = x2 * x2
  let x8 = x4 * x4
  x8 * x8
}

///|
/// 3-point + rim + hemisphere studio shading in Z-up world space.
fn shade_vertex(
  n_raw : Vec3,
  view_dir : Vec3,
  key_dir : Vec3,
  fill_dir : Vec3,
  rim_dir : Vec3,
  base_r : Double,
  base_g : Double,
  base_b : Double,
  roughness : Double,
  metalness : Double,
  srgb_lut : FixedArray[Double],
) -> (Double, Double, Double) {
  let n = if n_raw.dot(view_dir) < 0.0 { n_raw.scale(-1.0) } else { n_raw }

  //
  // Hemisphere ambient (sky #f6f9ff vs ground #334155 along world +Z).
  let hemi_t = clamp_d(0.5 + 0.5 * n.z, 0.0, 1.0)
  let amb_r = (0.20 + (0.965 - 0.20) * hemi_t) * 0.58
  let amb_g = (0.255 + (0.976 - 0.255) * hemi_t) * 0.58
  let amb_b = (0.333 + (1.0 - 0.333) * hemi_t) * 0.58

  //
  // Key, fill, and rim diffuse contributions.
  let ndl_key = max_d(0.0, n.dot(key_dir))
  let ndl_fill = max_d(0.0, n.dot(fill_dir))
  let ndl_rim = max_d(0.0, n.dot(rim_dir))
  let diff_r = amb_r +
    ndl_key * 0.98 * 1.0 +
    ndl_fill * 0.44 * 0.86 +
    ndl_rim * 0.42 * 0.88
  let diff_g = amb_g +
    ndl_key * 0.98 * 0.98 +
    ndl_fill * 0.44 * 0.92 +
    ndl_rim * 0.42 * 0.95
  let diff_b = amb_b +
    ndl_key * 0.98 * 0.94 +
    ndl_fill * 0.44 * 1.0 +
    ndl_rim * 0.42 * 1.0

  //
  // Blinn-Phong specular highlight (fast power without transcendental `pow`).
  let half_key = key_dir.add(view_dir).normalize()
  let ndh = max_d(0.0, n.dot(half_key))
  let spec_pow = if roughness < 0.35 {
    let p16 = fast_pow16(ndh)
    p16 * p16
  } else {
    fast_pow16(ndh)
  }
  let spec_k = spec_pow * (0.18 + 0.42 * metalness)
  let spec_r = spec_k * (1.0 - metalness + metalness * base_r)
  let spec_g = spec_k * (1.0 - metalness + metalness * base_g)
  let spec_b = spec_k * (1.0 - metalness + metalness * base_b)

  //
  let lin_r = base_r * diff_r + spec_r
  let lin_g = base_g * diff_g + spec_g
  let lin_b = base_b * diff_b + spec_b
  (
    linear_to_srgb_lut(lin_r, srgb_lut),
    linear_to_srgb_lut(lin_g, srgb_lut),
    linear_to_srgb_lut(lin_b, srgb_lut),
  )
}

///|
fn rasterize_scene_frame(
  fb : FrameBuffer,
  cam : Camera,
  scene : Scene,
  transforms : Array[PartTransform],
) -> Unit {
  fb.clear()
  let w = fb.width
  let h = fb.height
  let rgba = fb.rgba
  let zbuf = fb.zbuf

  //
  // Camera-relative studio light directions in world Z-up space.
  let to_eye = cam.forward.scale(-1.0)
  let key_dir = cam.right
    .scale(0.55)
    .add(cam.up.scale(0.72))
    .add(to_eye.scale(0.62))
    .normalize()
  let fill_dir = cam.right
    .scale(-0.75)
    .add(cam.up.scale(0.32))
    .add(to_eye.scale(0.55))
    .normalize()
  let rim_dir = to_eye
    .scale(-0.82)
    .add(cam.up.scale(0.52))
    .add(cam.right.scale(-0.22))
    .normalize()

  //
  for pi in 0..<scene.parts.length() {
    let part = scene.parts[pi]
    let tf = transforms[pi]
    let num_verts = part.positions.length() / 3
    if num_verts == 0 {
      continue
    }

    //
    // 1. Transform, project, and shade all vertices of this part once.
    let sx : FixedArray[Double] = FixedArray::make(num_verts, 0.0)
    let sy : FixedArray[Double] = FixedArray::make(num_verts, 0.0)
    let sz : FixedArray[Double] = FixedArray::make(num_verts, 0.0)
    let cr : FixedArray[Double] = FixedArray::make(num_verts, 0.0)
    let cg : FixedArray[Double] = FixedArray::make(num_verts, 0.0)
    let cb : FixedArray[Double] = FixedArray::make(num_verts, 0.0)
    let pos = part.positions
    let norm = part.normals
    for vi in 0..<num_verts {
      let i3 = vi * 3
      let pw = transform_vertex(
        Vec3::new(pos[i3], pos[i3 + 1], pos[i3 + 2]),
        tf,
      )
      let rel = pw.sub(cam.eye)
      let cz = rel.dot(cam.forward)
      sz[vi] = cz
      if cz > 1.0e-4 {
        let inv_z = cam.focal / cz
        sx[vi] = cam.cx + rel.dot(cam.right) * inv_z
        sy[vi] = cam.cy - rel.dot(cam.up) * inv_z
      }
      let nw = transform_normal(
        Vec3::new(norm[i3], norm[i3 + 1], norm[i3 + 2]),
        tf,
      )
      let view_dir = cam.eye.sub(pw).normalize()
      let (r, g, b) = shade_vertex(
        nw,
        view_dir,
        key_dir,
        fill_dir,
        rim_dir,
        part.color_r,
        part.color_g,
        part.color_b,
        part.roughness,
        part.metalness,
        fb.srgb_lut,
      )
      cr[vi] = r
      cg[vi] = g
      cb[vi] = b
    }

    //
    // 2. Rasterize indexed triangles with back-face culling and Z-buffering.
    let idx = part.indices
    let num_tris = idx.length() / 3
    for ti in 0..<num_tris {
      let i0 = idx[ti * 3]
      let i1 = idx[ti * 3 + 1]
      let i2 = idx[ti * 3 + 2]
      if i0 < 0 ||
        i0 >= num_verts ||
        i1 < 0 ||
        i1 >= num_verts ||
        i2 < 0 ||
        i2 >= num_verts {
        continue
      }
      let z0 = sz[i0]
      let z1 = sz[i1]
      let z2 = sz[i2]
      if z0 <= 1.0e-4 || z1 <= 1.0e-4 || z2 <= 1.0e-4 {
        continue
      }
      let x0 = sx[i0]
      let y0 = sy[i0]
      let x1 = sx[i1]
      let y1 = sy[i1]
      let x2 = sx[i2]
      let y2 = sy[i2]

      //
      // Signed 2D area: CCW front-facing triangles in Y-down screen space have
      // `area < 0`; skip back-facing or degenerate triangles.
      let area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
      if area >= -1.0e-6 {
        continue
      }
      let inv_pos_area = -1.0 / area

      //
      let min_x = clamp_i(min_d(x0, min_d(x1, x2)).floor().to_int(), 0, w - 1)
      let max_x = clamp_i(max_d(x0, max_d(x1, x2)).ceil().to_int(), 0, w - 1)
      let min_y = clamp_i(min_d(y0, min_d(y1, y2)).floor().to_int(), 0, h - 1)
      let max_y = clamp_i(max_d(y0, max_d(y1, y2)).ceil().to_int(), 0, h - 1)
      if min_x > max_x || min_y > max_y {
        continue
      }

      //
      let r0 = cr[i0]
      let g0 = cg[i0]
      let b0 = cb[i0]
      let r1 = cr[i1]
      let g1 = cg[i1]
      let b1 = cb[i1]
      let r2 = cr[i2]
      let g2 = cg[i2]
      let b2 = cb[i2]

      //
      let dx12 = x2 - x1
      let dy12 = y2 - y1
      let dx20 = x0 - x2
      let dy20 = y0 - y2
      let dx01 = x1 - x0
      let dy01 = y1 - y0

      //
      for py in min_y..<=max_y {
        let fy = py.to_double() + 0.5
        let row_pix = py * w
        let fx0 = min_x.to_double() + 0.5
        let mut e0 = (fx0 - x1) * dy12 - (fy - y1) * dx12
        let mut e1 = (fx0 - x2) * dy20 - (fy - y2) * dx20
        let mut e2 = (fx0 - x0) * dy01 - (fy - y0) * dx01
        for px in min_x..<=max_x {
          if e0 >= 0.0 && e1 >= 0.0 && e2 >= 0.0 {
            let w0 = e0 * inv_pos_area
            let w1 = e1 * inv_pos_area
            let w2 = 1.0 - w0 - w1
            let z = w0 * z0 + w1 * z1 + w2 * z2
            let pidx = row_pix + px
            if z < zbuf[pidx] {
              zbuf[pidx] = z
              let off = pidx * 4
              let rr = clamp_i(
                (w0 * r0 + w1 * r1 + w2 * r2 + 0.5).to_int(),
                0,
                255,
              )
              let gg = clamp_i(
                (w0 * g0 + w1 * g1 + w2 * g2 + 0.5).to_int(),
                0,
                255,
              )
              let bb = clamp_i(
                (w0 * b0 + w1 * b1 + w2 * b2 + 0.5).to_int(),
                0,
                255,
              )
              rgba[off] = rr.to_byte()
              rgba[off + 1] = gg.to_byte()
              rgba[off + 2] = bb.to_byte()
              rgba[off + 3] = b'\xff'
            }
          }
          e0 += dy12
          e1 += dy20
          e2 += dy01
        }
      }
    }
  }
}

///|
/// 5x7 crisp bitmap font rows (5 bits wide, MSB on left, 7 rows).
fn glyph_5x7(ch : Char) -> FixedArray[Int32] {
  let c = ch.to_int()
  let up = if c >= 97 && c <= 122 { (c - 32).unsafe_to_char() } else { ch }
  match up {
    'A' => [0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11]
    'B' => [0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E]
    'C' => [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E]
    'D' => [0x1E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x1E]
    'E' => [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F]
    'F' => [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10]
    'G' => [0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F]
    'H' => [0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11]
    'I' => [0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E]
    'J' => [0x07, 0x02, 0x02, 0x02, 0x12, 0x12, 0x0C]
    'K' => [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11]
    'L' => [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F]
    'M' => [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11]
    'N' => [0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11]
    'O' => [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E]
    'P' => [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10]
    'Q' => [0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D]
    'R' => [0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11]
    'S' => [0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E]
    'T' => [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04]
    'U' => [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E]
    'V' => [0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04]
    'W' => [0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11]
    'X' => [0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11]
    'Y' => [0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04]
    'Z' => [0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F]
    '0' => [0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E]
    '1' => [0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E]
    '2' => [0x0E, 0x11, 0x01, 0x02, 0x04, 0x08, 0x1F]
    '3' => [0x1E, 0x01, 0x01, 0x0E, 0x01, 0x01, 0x1E]
    '4' => [0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02]
    '5' => [0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E]
    '6' => [0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E]
    '7' => [0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08]
    '8' => [0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E]
    '9' => [0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C]
    '-' => [0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00]
    '+' => [0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00]
    '.' => [0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C]
    ':' => [0x00, 0x0C, 0x0C, 0x00, 0x0C, 0x0C, 0x00]
    '/' => [0x01, 0x02, 0x02, 0x04, 0x08, 0x08, 0x10]
    '(' => [0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02]
    ')' => [0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08]
    '_' => [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F]
    '·' => [0x00, 0x00, 0x0C, 0x0C, 0x00, 0x00, 0x00]
    '%' => [0x18, 0x19, 0x02, 0x04, 0x08, 0x13, 0x03]
    _ => [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
  }
}

///|
fn blend_pixel(
  fb : FrameBuffer,
  x : Int32,
  y : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  alpha : Double,
) -> Unit {
  if x < 0 || x >= fb.width || y < 0 || y >= fb.height {
    return
  }
  let off = (y * fb.width + x) * 4
  let inv = 1.0 - alpha
  let br = fb.rgba[off].to_int().to_double()
  let bg = fb.rgba[off + 1].to_int().to_double()
  let bb = fb.rgba[off + 2].to_int().to_double()
  fb.rgba[off] = clamp_i(
    (br * inv + r.to_double() * alpha + 0.5).to_int(),
    0,
    255,
  ).to_byte()
  fb.rgba[off + 1] = clamp_i(
    (bg * inv + g.to_double() * alpha + 0.5).to_int(),
    0,
    255,
  ).to_byte()
  fb.rgba[off + 2] = clamp_i(
    (bb * inv + b.to_double() * alpha + 0.5).to_int(),
    0,
    255,
  ).to_byte()
}

///|
fn draw_rounded_pill(
  fb : FrameBuffer,
  x0 : Int32,
  y0 : Int32,
  w : Int32,
  h : Int32,
  radius : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  alpha : Double,
) -> Unit {
  let rad = min_i(radius, min_i(w / 2, h / 2))
  let r_sq = (rad * rad).to_double()
  for dy in 0..<h {
    for dx in 0..<w {
      let mut cx = 0
      let mut cy = 0
      let mut in_corner = false
      if dx < rad && dy < rad {
        cx = rad - dx
        cy = rad - dy
        in_corner = true
      } else if dx >= w - rad && dy < rad {
        cx = dx - (w - rad - 1)
        cy = rad - dy
        in_corner = true
      } else if dx < rad && dy >= h - rad {
        cx = rad - dx
        cy = dy - (h - rad - 1)
        in_corner = true
      } else if dx >= w - rad && dy >= h - rad {
        cx = dx - (w - rad - 1)
        cy = dy - (h - rad - 1)
        in_corner = true
      }
      if in_corner && (cx * cx + cy * cy).to_double() > r_sq {
        continue
      }
      blend_pixel(fb, x0 + dx, y0 + dy, r, g, b, alpha)
    }
  }
}

///|
fn draw_hud(
  fb : FrameBuffer,
  label : String,
  exploded : Bool,
  progress : Double,
) -> Unit {
  let scale = if fb.width >= 780 { 2 } else { 1 }
  let text = if exploded { label + " · EXPLODED" } else { label }
  let chars = text.to_array()
  let char_w = 5 * scale
  let char_h = 7 * scale
  let gap = 1 * scale
  let text_w = if chars.length() > 0 {
    chars.length() * (char_w + gap) - gap
  } else {
    0
  }
  let pad_x = 9 * scale
  let pad_y = 6 * scale
  let pill_x = 12 * scale
  let pill_y = 12 * scale
  let pill_w = text_w + pad_x * 2
  let pill_h = char_h + pad_y * 2

  //
  // 1. Top-left semi-transparent pill badge + crisp 5x7 text.
  draw_rounded_pill(
    fb,
    pill_x,
    pill_y,
    pill_w,
    pill_h,
    6 * scale,
    15,
    23,
    42,
    0.78,
  )
  let mut cursor_x = pill_x + pad_x
  let text_y = pill_y + pad_y
  for ch in chars {
    let rows = glyph_5x7(ch)
    for ry in 0..<7 {
      let bits = rows[ry]
      for rx in 0..<5 {
        if ((bits >> (4 - rx)) & 1) != 0 {
          for sy in 0..<scale {
            for sx in 0..<scale {
              blend_pixel(
                fb,
                cursor_x + rx * scale + sx,
                text_y + ry * scale + sy,
                248,
                250,
                252,
                0.96,
              )
            }
          }
        }
      }
    }
    cursor_x += char_w + gap
  }

  //
  // 2. Subtle 3px progress bar along the bottom edge.
  let bar_h = 3
  let y_start = max_i(0, fb.height - bar_h)
  let fill_w = clamp_i(
    (clamp_d(progress, 0.0, 1.0) * fb.width.to_double() + 0.5).to_int(),
    0,
    fb.width,
  )
  for y in y_start..<fb.height {
    for x in 0..<fb.width {
      if x < fill_w {
        blend_pixel(fb, x, y, 37, 99, 235, 0.92)
      } else {
        blend_pixel(fb, x, y, 15, 23, 42, 0.16)
      }
    }
  }
}
