///|
/// 2D vector kinematic animation canvas (`560×560`) and standalone SVG exporter
/// for all 6 gearbox topologies in Gearbox Studio.

///|
const CANVAS_SIZE : Int32 = 560

///|
fn circle_path(
  cx : Double,
  cy : Double,
  r : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.5,
  dash~ : Array[Double] = [],
  segs~ : Int32 = 64,
) -> @gpui.CanvasPath {
  let cmds : Array[@json.Json] = []
  for i in 0..<=segs {
    let a = 2.0 * @math.PI * i.to_double() / segs.to_double()
    let x = cx + r * @math.cos(a)
    let y = cy + r * @math.sin(a)
    if i == 0 {
      cmds.push(@gpui.path_move(x, y))
    } else {
      cmds.push(@gpui.path_line(x, y))
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~, dash~)
}

///|
fn spoke_path(
  cx : Double,
  cy : Double,
  r0 : Double,
  r1 : Double,
  angle : Double,
  stroke : String,
  width~ : Double = 2.0,
) -> @gpui.CanvasPath {
  let ca = @math.cos(angle)
  let sa = @math.sin(angle)
  @gpui.canvas_path(
    [
      @gpui.path_move(cx + r0 * ca, cy + r0 * sa),
      @gpui.path_line(cx + r1 * ca, cy + r1 * sa),
    ],
    stroke~,
    width~,
  )
}

///|
fn push_polar(
  cmds : Array[@json.Json],
  first : Ref[Bool],
  cx : Double,
  cy : Double,
  r : Double,
  a : Double,
) -> Unit {
  let x = cx + r * @math.cos(a)
  let y = cy + r * @math.sin(a)
  if first.val {
    cmds.push(@gpui.path_move(x, y))
    first.val = false
  } else {
    cmds.push(@gpui.path_line(x, y))
  }
}

///|
fn push_xy(
  cmds : Array[@json.Json],
  first : Ref[Bool],
  x : Double,
  y : Double,
) -> Unit {
  if first.val {
    cmds.push(@gpui.path_move(x, y))
    first.val = false
  } else {
    cmds.push(@gpui.path_line(x, y))
  }
}

///|
fn add_crosshairs(paths : Array[@gpui.CanvasPath]) -> Unit {
  paths.push(
    @gpui.canvas_path(
      [@gpui.path_move(0.03, 0.5), @gpui.path_line(0.97, 0.5)],
      stroke="#1e293b55",
      width=1.0,
    ),
  )
  paths.push(
    @gpui.canvas_path(
      [@gpui.path_move(0.5, 0.03), @gpui.path_line(0.5, 0.97)],
      stroke="#1e293b55",
      width=1.0,
    ),
  )
}

///|
/// Closed external involute spur gear polygon with tooth `0` centered at `rotation`.
fn external_gear_path(
  cx : Double,
  cy : Double,
  module_mm : Double,
  teeth : Int32,
  pressure_angle_deg : Double,
  rotation : Double,
  scale : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.6,
) -> @gpui.CanvasPath {
  let z = teeth.to_double()
  let alpha = pressure_angle_deg * @math.PI / 180.0
  let rp = module_mm * z / 2.0
  let rb = rp * @math.cos(alpha)
  let ra = rp + 0.95 * module_mm
  let rf = (rp - 1.2 * module_mm).max(0.2 * module_mm)
  let inv_a = @math.tan(alpha) - alpha
  let half_tooth_base = @math.PI / (2.0 * z) + inv_a
  let r_start = if rb > rf { rb } else { rf }
  let flank_steps = 3
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }

  for k in 0..<teeth {
    let center_a = rotation + 2.0 * @math.PI * k.to_double() / z
    let root_half = half_tooth_base + 0.08 / z
    if rf < rb {
      push_polar(cmds, first, cx, cy, rf * scale, center_a - root_half)
    }
    for s in 0..<=flank_steps {
      let t = s.to_double() / flank_steps.to_double()
      let r = r_start + (ra - r_start) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_tooth_base - inv_phi
      push_polar(cmds, first, cx, cy, r * scale, center_a - da)
    }
    for s in 0..<=flank_steps {
      let t = 1.0 - s.to_double() / flank_steps.to_double()
      let r = r_start + (ra - r_start) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_tooth_base - inv_phi
      push_polar(cmds, first, cx, cy, r * scale, center_a + da)
    }
    if rf < rb {
      push_polar(cmds, first, cx, cy, rf * scale, center_a + root_half)
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~)
}

///|
/// Closed internal ring gear tooth contour with internal tooth `0` centered at `rotation`.
fn internal_ring_teeth_path(
  cx : Double,
  cy : Double,
  module_mm : Double,
  teeth : Int32,
  pressure_angle_deg : Double,
  rotation : Double,
  scale : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.5,
) -> @gpui.CanvasPath {
  let z = teeth.to_double()
  let alpha = pressure_angle_deg * @math.PI / 180.0
  let rp = module_mm * z / 2.0
  let rb = rp * @math.cos(alpha)
  let r_tip = (rp - 0.8 * module_mm).max(rb + 0.05 * module_mm)
  let r_root = rp + 1.2 * module_mm
  let inv_a = @math.tan(alpha) - alpha
  let half_space_base = @math.PI / (2.0 * z) + inv_a
  let pitch_step = 2.0 * @math.PI / z
  let flank_steps = 2
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }

  for k in 0..<teeth {
    let space_a = rotation + (k.to_double() + 0.5) * pitch_step
    for s in 0..<=flank_steps {
      let t = s.to_double() / flank_steps.to_double()
      let r = r_tip + (r_root - r_tip) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_space_base - inv_phi
      push_polar(cmds, first, cx, cy, r * scale, space_a - da)
    }
    for s in 0..<=flank_steps {
      let t = 1.0 - s.to_double() / flank_steps.to_double()
      let r = r_tip + (r_root - r_tip) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_space_base - inv_phi
      push_polar(cmds, first, cx, cy, r * scale, space_a + da)
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~)
}

///|
/// 1. Standard Planetary Gearbox Animation
fn render_planetary_paths(
  state : StudioState,
  paths : Array[@gpui.CanvasPath],
) -> Unit {
  let cx = 0.5
  let cy = 0.5
  let m = state.plan_module_mm
  let zs = state.plan_sun_teeth
  let zp = state.plan_planet_teeth
  let zr = zs + 2 * zp
  let n = state.plan_planet_count
  let r_ring_outer = m * (zr.to_double() / 2.0 + 1.25) + 5.0
  let scale = 0.435 / r_ring_outer
  let cd = m * (zs + zp).to_double() / 2.0
  let sun_a = state.input_angle_rad
  let carrier_a = sun_a * zs.to_double() / (zs + zr).to_double()
  let ring_phase = if zp % 2 == 0 { 0.0 } else { @math.PI / zr.to_double() }

  // Fixed ring housing + internal teeth
  paths.push(
    circle_path(
      cx,
      cy,
      r_ring_outer * scale,
      fill="#0c2238cc",
      stroke="#38bdf888",
      width=2.0,
      segs=72,
    ),
  )
  paths.push(
    internal_ring_teeth_path(
      cx,
      cy,
      m,
      zr,
      20.0,
      ring_phase,
      scale,
      fill="#070b14",
      stroke="#38bdf8cc",
      width=1.5,
    ),
  )

  // Carrier ring + output pointer needle (amber)
  paths.push(
    circle_path(
      cx,
      cy,
      cd * scale,
      stroke="#fbbf2455",
      width=2.0,
      dash=[5.0, 4.0],
      segs=64,
    ),
  )
  let ptr_r1 = (r_ring_outer + 1.4 * m) * scale
  paths.push(
    spoke_path(cx, cy, cd * scale, ptr_r1, carrier_a, "#fbbf24ff", width=3.5),
  )
  paths.push(
    circle_path(
      cx + ptr_r1 * @math.cos(carrier_a),
      cy + ptr_r1 * @math.sin(carrier_a),
      0.011,
      fill="#fbbf24ff",
      stroke="#fef3c7ff",
      width=1.2,
      segs=16,
    ),
  )

  // Sun gear (orange)
  paths.push(
    external_gear_path(
      cx,
      cy,
      m,
      zs,
      20.0,
      sun_a,
      scale,
      fill="#ea580c66",
      stroke="#fb923cff",
      width=1.7,
    ),
  )
  let sun_bore = (m * (zs.to_double() / 2.0 - 1.25) * 0.45).max(1.5)
  for s in 0..<3 {
    let sa = sun_a + 2.0 * @math.PI * s.to_double() / 3.0
    paths.push(
      spoke_path(
        cx,
        cy,
        sun_bore * scale,
        m * zs.to_double() * 0.42 * scale,
        sa,
        "#fdba74cc",
        width=2.0,
      ),
    )
  }
  paths.push(
    circle_path(
      cx,
      cy,
      sun_bore * scale,
      fill="#070b14",
      stroke="#fb923cff",
      width=1.4,
      segs=28,
    ),
  )

  // N Planets (emerald)
  let p_bore = (m * (zp.to_double() / 2.0 - 1.25) * 0.42).max(1.5)
  for i in 0..<n {
    let a = 2.0 * @math.PI * i.to_double() / n.to_double() + carrier_a
    let px = cx + cd * scale * @math.cos(a)
    let py = cy + cd * scale * @math.sin(a)
    let p_rot = a -
      zs.to_double() / zp.to_double() * (sun_a - a) +
      @math.PI +
      @math.PI / zp.to_double()
    paths.push(
      external_gear_path(
        px,
        py,
        m,
        zp,
        20.0,
        p_rot,
        scale,
        fill="#16a34a55",
        stroke="#4ade80ee",
        width=1.6,
      ),
    )
    paths.push(
      spoke_path(
        px,
        py,
        p_bore * scale,
        m * zp.to_double() * 0.4 * scale,
        p_rot,
        "#86efacdd",
        width=2.0,
      ),
    )
    paths.push(
      circle_path(
        px,
        py,
        p_bore * scale,
        fill="#070b14",
        stroke="#fbbf24cc",
        width=1.6,
        segs=24,
      ),
    )
  }
}

///|
/// 2. Stepped Compound Planetary Gearbox Animation
fn render_stepped_paths(
  state : StudioState,
  paths : Array[@gpui.CanvasPath],
) -> Unit {
  let cx = 0.5
  let cy = 0.5
  let m = state.step_module_mm
  let zs = state.step_sun_teeth
  let zp1 = state.step_p1_teeth
  let zp2 = state.step_p2_teeth
  let zr = zs + zp1 + zp2
  let n = state.step_planet_count
  let cd = m * (zs + zp1).to_double() / 2.0
  let r_p1_outer = cd + m * (zp1.to_double() / 2.0 + 1.0)
  let r_ring_outer = m * (zr.to_double() / 2.0 + 1.25) + 5.0
  let max_r = if r_ring_outer > r_p1_outer + 2.0 {
    r_ring_outer
  } else {
    r_p1_outer + 2.0
  }
  let scale = 0.435 / max_r
  let sun_a = state.input_angle_rad
  let ratio = 1.0 + (zr * zp1).to_double() / (zs * zp2).to_double()
  let carrier_a = sun_a / ratio
  let ring_pitch = 2.0 * @math.PI / zr.to_double()
  let ring_turn = @math.PI + @math.PI / zp1.to_double()
  let mut ring_phase_in_pitches = ring_turn /
    (2.0 * @math.PI / zp2.to_double()) %
    1.0
  if ring_phase_in_pitches < 0.0 {
    ring_phase_in_pitches = ring_phase_in_pitches + 1.0
  }
  let ring_rot = ring_pitch * (ring_phase_in_pitches + 0.5)

  // Fixed ring (cyan, rear plane engaging teal Tier-2)
  paths.push(
    circle_path(
      cx,
      cy,
      r_ring_outer * scale,
      fill="#0c2238bb",
      stroke="#38bdf888",
      width=2.0,
      segs=72,
    ),
  )
  paths.push(
    internal_ring_teeth_path(
      cx,
      cy,
      m,
      zr,
      20.0,
      ring_rot,
      scale,
      fill="#070b14",
      stroke="#38bdf8cc",
      width=1.5,
    ),
  )

  // Carrier ring + output needle (amber)
  paths.push(
    circle_path(
      cx,
      cy,
      cd * scale,
      stroke="#fbbf2455",
      width=1.8,
      dash=[5.0, 4.0],
      segs=64,
    ),
  )
  let ptr_r1 = (max_r + 1.2 * m) * scale
  paths.push(
    spoke_path(cx, cy, cd * scale, ptr_r1, carrier_a, "#fbbf24ff", width=3.5),
  )
  paths.push(
    circle_path(
      cx + ptr_r1 * @math.cos(carrier_a),
      cy + ptr_r1 * @math.sin(carrier_a),
      0.011,
      fill="#fbbf24ff",
      stroke="#fef3c7ff",
      width=1.2,
      segs=16,
    ),
  )

  // Tier-2 planets (teal)
  let min_zp = if zp1 < zp2 { zp1 } else { zp2 }
  let p_bore = (m * (min_zp.to_double() / 2.0 - 1.25) * 0.42).max(1.2)
  for i in 0..<n {
    let a = 2.0 * @math.PI * i.to_double() / n.to_double() + carrier_a
    let px = cx + cd * scale * @math.cos(a)
    let py = cy + cd * scale * @math.sin(a)
    let p_rot = a -
      zs.to_double() / zp1.to_double() * (sun_a - a) +
      @math.PI +
      @math.PI / zp1.to_double()
    paths.push(
      external_gear_path(
        px,
        py,
        m,
        zp2,
        20.0,
        p_rot,
        scale,
        fill="#0d948877",
        stroke="#2dd4bfff",
        width=1.7,
      ),
    )
  }

  // Sun gear (orange)
  paths.push(
    external_gear_path(
      cx,
      cy,
      m,
      zs,
      20.0,
      sun_a,
      scale,
      fill="#ea580c66",
      stroke="#fb923cff",
      width=1.7,
    ),
  )
  let sun_bore = (m * (zs.to_double() / 2.0 - 1.25) * 0.45).max(1.5)
  paths.push(
    circle_path(
      cx,
      cy,
      sun_bore * scale,
      fill="#070b14",
      stroke="#fb923cff",
      width=1.4,
      segs=28,
    ),
  )

  // Tier-1 planets (translucent emerald)
  for i in 0..<n {
    let a = 2.0 * @math.PI * i.to_double() / n.to_double() + carrier_a
    let px = cx + cd * scale * @math.cos(a)
    let py = cy + cd * scale * @math.sin(a)
    let p_rot = a -
      zs.to_double() / zp1.to_double() * (sun_a - a) +
      @math.PI +
      @math.PI / zp1.to_double()
    paths.push(
      external_gear_path(
        px,
        py,
        m,
        zp1,
        20.0,
        p_rot,
        scale,
        fill="#16a34a28",
        stroke="#4ade80bb",
        width=1.4,
      ),
    )
    paths.push(
      spoke_path(
        px,
        py,
        p_bore * scale,
        m * zp2.to_double() * 0.42 * scale,
        p_rot,
        "#99f6e4dd",
        width=2.0,
      ),
    )
    paths.push(
      circle_path(
        px,
        py,
        p_bore * scale,
        fill="#070b14",
        stroke="#fbbf24cc",
        width=1.4,
        segs=24,
      ),
    )
  }
}

///|
/// 3. Wolfrom (3K) Differential Gearbox Animation
fn render_wolfrom_paths(
  state : StudioState,
  paths : Array[@gpui.CanvasPath],
) -> Unit {
  let cx = 0.5
  let cy = 0.5
  let m = state.wolf_module_mm
  let zs = state.wolf_sun_teeth
  let zp = state.wolf_planet_teeth
  let zr1 = zs + 2 * zp
  let zr2 = zr1 + state.wolf_ring_diff
  let m2 = m * (zr1 - zp).to_double() / (zr2 - zp).to_double()
  let n = state.wolf_planet_count
  let cd = m * (zs + zp).to_double() / 2.0
  let r1_outer = m * (zr1.to_double() / 2.0 + 1.25) + 5.0
  let r2_outer = m2 * (zr2.to_double() / 2.0 + 1.25) + 4.0
  let max_r = if r1_outer > r2_outer { r1_outer } else { r2_outer }
  let scale = 0.435 / max_r

  let sun_a = state.input_angle_rad
  let carrier_a = sun_a * zs.to_double() / (zs + zr1).to_double()
  let signed_red = (zs + zr1).to_double() *
    zr2.to_double() /
    (zs * (zr2 - zr1)).to_double()
  let out_a = if signed_red.abs() > 1.0e-6 { sun_a / signed_red } else { 0.0 }
  let r1_phase = if zp % 2 == 0 { 0.0 } else { @math.PI / zr1.to_double() }
  let r2_phase = if zp % 2 == 0 { 0.0 } else { @math.PI / zr2.to_double() }

  // Fixed Ring 1 (cyan)
  paths.push(
    circle_path(
      cx,
      cy,
      r1_outer * scale,
      fill="#0c2238cc",
      stroke="#38bdf888",
      width=2.0,
      segs=72,
    ),
  )
  paths.push(
    internal_ring_teeth_path(
      cx,
      cy,
      m,
      zr1,
      20.0,
      r1_phase,
      scale,
      fill="#00000000",
      stroke="#38bdf877",
      width=1.0,
    ),
  )

  // Output Ring 2 (amber + rotating lug)
  paths.push(
    circle_path(
      cx,
      cy,
      r2_outer * scale,
      fill="#00000000",
      stroke="#f59e0b88",
      width=1.5,
      segs=72,
    ),
  )
  let lug_r0 = (m2 * zr2.to_double() / 2.0 + 0.5 * m2) * scale
  let lug_r1 = (max_r + 1.4 * m) * scale
  paths.push(spoke_path(cx, cy, lug_r0, lug_r1, out_a, "#fbbf24ff", width=4.0))
  paths.push(
    circle_path(
      cx + lug_r1 * @math.cos(out_a),
      cy + lug_r1 * @math.sin(out_a),
      0.011,
      fill="#fbbf24ff",
      stroke="#fef3c7ff",
      width=1.2,
      segs=16,
    ),
  )

  // Sun (orange)
  paths.push(
    external_gear_path(
      cx,
      cy,
      m,
      zs,
      20.0,
      sun_a,
      scale,
      fill="#ea580c66",
      stroke="#fb923cff",
      width=1.7,
    ),
  )
  let sun_bore = (m * (zs.to_double() / 2.0 - 1.25) * 0.45).max(1.5)
  paths.push(
    circle_path(
      cx,
      cy,
      sun_bore * scale,
      fill="#070b14",
      stroke="#fb923cff",
      width=1.4,
      segs=28,
    ),
  )

  // N Compound Planets
  let p_bore = (m * (zp.to_double() / 2.0 - 1.25) * 0.42).max(1.5)
  for i in 0..<n {
    let a = 2.0 * @math.PI * i.to_double() / n.to_double() + carrier_a
    let px = cx + cd * scale * @math.cos(a)
    let py = cy + cd * scale * @math.sin(a)
    let p_rot = a -
      zs.to_double() / zp.to_double() * (sun_a - a) +
      @math.PI +
      @math.PI / zp.to_double()
    paths.push(
      external_gear_path(
        px,
        py,
        m,
        zp,
        20.0,
        p_rot,
        scale,
        fill="#16a34a44",
        stroke="#4ade80aa",
        width=1.4,
      ),
    )
    paths.push(
      external_gear_path(
        px,
        py,
        m2,
        zp,
        20.0,
        p_rot,
        scale,
        fill="#0d948855",
        stroke="#2dd4bfee",
        width=1.6,
      ),
    )
    paths.push(
      spoke_path(
        px,
        py,
        p_bore * scale,
        m2 * zp.to_double() * 0.4 * scale,
        p_rot,
        "#99f6e4dd",
        width=2.0,
      ),
    )
    paths.push(
      circle_path(
        px,
        py,
        p_bore * scale,
        fill="#070b14",
        stroke="#2dd4bfcc",
        width=1.4,
        segs=24,
      ),
    )
  }

  // Output ring teeth on top of planets
  paths.push(
    internal_ring_teeth_path(
      cx,
      cy,
      m2,
      zr2,
      20.0,
      r2_phase + out_a,
      scale,
      fill="#00000000",
      stroke="#fbbf24ee",
      width=1.6,
    ),
  )
}

///|
/// Exact epitrochoid cycloidal disk profile.
fn cycloid_disk_path(
  cx : Double,
  cy : Double,
  n_lobes : Int32,
  r_pin_circle : Double,
  r_roller : Double,
  ecc : Double,
  rotation : Double,
  scale : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.8,
) -> @gpui.CanvasPath {
  let n = n_lobes.to_double()
  let n_pins = n + 1.0
  let segs = (n_lobes * 20).max(160)
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }
  let cr = @math.cos(rotation)
  let sr = @math.sin(rotation)
  for i in 0..<=segs {
    let t = 2.0 * @math.PI * i.to_double() / segs.to_double()
    let psi = @math.atan2(
      -@math.sin(n * t),
      r_pin_circle / (ecc * n_pins) - @math.cos(n * t),
    )
    let lx = r_pin_circle * @math.cos(t) -
      r_roller * @math.cos(t + psi) -
      ecc * @math.cos(n_pins * t)
    let ly = r_pin_circle * @math.sin(t) -
      r_roller * @math.sin(t + psi) -
      ecc * @math.sin(n_pins * t)
    let wx = cx + (lx * cr - ly * sr) * scale
    let wy = cy + (lx * sr + ly * cr) * scale
    push_xy(cmds, first, wx, wy)
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~)
}

///|
/// 4. Cycloidal Drive Animation
fn render_cycloidal_paths(
  state : StudioState,
  paths : Array[@gpui.CanvasPath],
) -> Unit {
  let cx = 0.5
  let cy = 0.5
  let n = state.cyc_lobes
  let r_pc = state.cyc_pin_circle_mm
  let r_pin = state.cyc_ring_pin_mm
  let ecc = state.cyc_ecc_mm
  let r_housing = r_pc + r_pin + 5.0
  let scale = 0.435 / r_housing
  let in_a = state.input_angle_rad
  let out_a = -in_a / n.to_double()

  // Outer housing ring
  paths.push(
    circle_path(
      cx,
      cy,
      r_housing * scale,
      fill="#0c2238aa",
      stroke="#38bdf877",
      width=2.0,
      segs=72,
    ),
  )
  paths.push(
    circle_path(
      cx,
      cy,
      (r_pc + r_pin + 0.5) * scale,
      fill="#070b14",
      stroke="#1e293b",
      width=1.2,
      segs=72,
    ),
  )

  // Back disk 180° out of phase when 2 disks
  if state.cyc_disks >= 2 {
    let dx2 = cx - ecc * scale * @math.cos(in_a)
    let dy2 = cy - ecc * scale * @math.sin(in_a)
    paths.push(
      cycloid_disk_path(
        dx2,
        dy2,
        n,
        r_pc,
        r_pin,
        ecc,
        out_a + @math.PI / n.to_double(),
        scale,
        fill="#0d948833",
        stroke="#2dd4bf88",
        width=1.4,
      ),
    )
  }

  // Front cycloidal disk (emerald)
  let dx = cx + ecc * scale * @math.cos(in_a)
  let dy = cy + ecc * scale * @math.sin(in_a)
  paths.push(
    cycloid_disk_path(
      dx,
      dy,
      n,
      r_pc,
      r_pin,
      ecc,
      out_a,
      scale,
      fill="#16a34a55",
      stroke="#4ade80ee",
      width=1.8,
    ),
  )

  // Output pin clearance holes
  let out_pin_count = 6
  let out_pc = r_pc * 0.54
  let out_pin_r = (r_pc * 0.08).max(2.0)
  let hole_r = out_pin_r + ecc
  for k in 0..<out_pin_count {
    let ha = out_a + 2.0 * @math.PI * k.to_double() / out_pin_count.to_double()
    let hx = dx + out_pc * scale * @math.cos(ha)
    let hy = dy + out_pc * scale * @math.sin(ha)
    paths.push(
      circle_path(
        hx,
        hy,
        hole_r * scale,
        fill="#070b14",
        stroke="#4ade8088",
        width=1.2,
        segs=24,
      ),
    )
  }

  // Stationary outer ring pins (N + 1 cyan rollers)
  let n_pins = n + 1
  for k in 0..<n_pins {
    let pa = 2.0 * @math.PI * k.to_double() / n_pins.to_double()
    let px = cx + r_pc * scale * @math.cos(pa)
    let py = cy + r_pc * scale * @math.sin(pa)
    paths.push(
      circle_path(
        px,
        py,
        r_pin * scale,
        fill="#0284c7aa",
        stroke="#38bdf8ff",
        width=1.4,
        segs=18,
      ),
    )
  }

  // Rotating output pins (amber) + output indicator needle
  for k in 0..<out_pin_count {
    let oa = out_a + 2.0 * @math.PI * k.to_double() / out_pin_count.to_double()
    let ox = cx + out_pc * scale * @math.cos(oa)
    let oy = cy + out_pc * scale * @math.sin(oa)
    paths.push(
      circle_path(
        ox,
        oy,
        out_pin_r * scale,
        fill="#f59e0bcc",
        stroke="#fef3c7ff",
        width=1.4,
        segs=18,
      ),
    )
  }
  let ptr_r1 = (r_housing + 1.5) * scale
  paths.push(
    spoke_path(cx, cy, out_pc * scale, ptr_r1, out_a, "#fbbf24ff", width=3.5),
  )
  paths.push(
    circle_path(
      cx + ptr_r1 * @math.cos(out_a),
      cy + ptr_r1 * @math.sin(out_a),
      0.011,
      fill="#fbbf24ff",
      stroke="#fef3c7ff",
      width=1.2,
      segs=16,
    ),
  )

  // Eccentric input cam (coral-orange)
  let cam_r = (r_pc * 0.25).max(5.0)
  paths.push(
    circle_path(
      dx,
      dy,
      cam_r * scale,
      fill="#ea580c77",
      stroke="#fb923cff",
      width=1.8,
      segs=32,
    ),
  )
  paths.push(
    spoke_path(cx, cy, 0.0, cam_r * scale, in_a, "#fdba74ff", width=2.2),
  )
  paths.push(
    circle_path(
      cx,
      cy,
      cam_r * 0.35 * scale,
      fill="#070b14",
      stroke="#fb923cff",
      width=1.4,
      segs=20,
    ),
  )
}

///|
/// Dynamically deformed elliptical flexspline tooth loop.
fn deformed_flexspline_path(
  cx : Double,
  cy : Double,
  module_mm : Double,
  teeth : Int32,
  delta_mm : Double,
  wave_angle : Double,
  flex_rotation : Double,
  scale : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.6,
) -> @gpui.CanvasPath {
  let z = teeth.to_double()
  let rp = module_mm * z / 2.0
  let r_tip_off = 0.9 * module_mm
  let r_root_off = -1.0 * module_mm
  let pitch = 2.0 * @math.PI / z
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }
  let offsets : Array[(Double, Double)] = [
    (-0.42, r_root_off),
    (-0.28, r_root_off),
    (-0.16, r_tip_off),
    (0.16, r_tip_off),
    (0.28, r_root_off),
    (0.42, r_root_off),
  ]
  for k in 0..<teeth {
    let base_a = flex_rotation + k.to_double() * pitch
    for pt in offsets {
      let (df, dr) = pt
      let theta = base_a + df * pitch
      let deform = delta_mm * @math.cos(2.0 * (theta - wave_angle))
      let r = rp + deform + dr
      push_polar(cmds, first, cx, cy, r * scale, theta)
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~)
}

///|
/// Elliptical wave generator cam + 18 rolling bearing balls orbiting at
/// half-speed `(wave_angle + flex_angle) / 2`.
fn add_wave_generator(
  paths : Array[@gpui.CanvasPath],
  cx : Double,
  cy : Double,
  r_flex_inner : Double,
  delta : Double,
  wave_angle : Double,
  flex_angle : Double,
  scale : Double,
) -> Unit {
  let ball_r = (r_flex_inner * 0.065).max(1.0).min(2.2)
  let r_cam_base = (r_flex_inner - 2.0 * ball_r - 0.3).max(4.0)
  let r_major = r_cam_base + delta
  let r_minor = (r_cam_base - delta).max(3.0)
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }
  let cw = @math.cos(wave_angle)
  let sw = @math.sin(wave_angle)
  let segs = 64
  for i in 0..<=segs {
    let t = 2.0 * @math.PI * i.to_double() / segs.to_double()
    let lx = r_major * @math.cos(t)
    let ly = r_minor * @math.sin(t)
    let wx = cx + (lx * cw - ly * sw) * scale
    let wy = cy + (lx * sw + ly * cw) * scale
    push_xy(cmds, first, wx, wy)
  }
  cmds.push(@gpui.path_close())
  paths.push(
    @gpui.canvas_path(cmds, fill="#ea580c55", stroke="#fb923cff", width=2.0),
  )
  paths.push(
    spoke_path(
      cx,
      cy,
      -r_major * 0.85 * scale,
      r_major * 0.85 * scale,
      wave_angle,
      "#fdba74ee",
      width=2.5,
    ),
  )
  let n_balls = 18
  let r_ball_center = r_flex_inner - ball_r
  let cage_angle = 0.5 * (wave_angle + flex_angle)
  for b in 0..<n_balls {
    let world_theta = 2.0 * @math.PI * b.to_double() / n_balls.to_double() +
      cage_angle
    let t = world_theta - wave_angle
    let lx = (r_ball_center + delta) * @math.cos(t)
    let ly = (r_ball_center - delta) * @math.sin(t)
    let wx = cx + (lx * cw - ly * sw) * scale
    let wy = cy + (lx * sw + ly * cw) * scale
    paths.push(
      circle_path(
        wx,
        wy,
        ball_r * 0.88 * scale,
        fill="#fed7aadd",
        stroke="#fb923cff",
        width=1.0,
        segs=12,
      ),
    )
  }
  paths.push(
    circle_path(
      cx,
      cy,
      r_minor * 0.34 * scale,
      fill="#070b14",
      stroke="#fb923cff",
      width=1.5,
      segs=24,
    ),
  )
}

///|
/// 5 & 6. Cup Harmonic & Flat Harmonic Strain-Wave Animation
fn render_harmonic_paths(
  state : StudioState,
  is_flat : Bool,
  paths : Array[@gpui.CanvasPath],
) -> Unit {
  let cx = 0.5
  let cy = 0.5
  let m = if is_flat { state.fharm_module_mm } else { state.harm_module_mm }
  let zf = if is_flat { state.fharm_flex_teeth } else { state.harm_flex_teeth }
  let dz = if is_flat { state.fharm_tooth_diff } else { state.harm_tooth_diff }
  let wall = if is_flat { state.fharm_wall_mm } else { state.harm_wall_mm }
  let zc = zf + dz
  let r_circ_pitch = m * zc.to_double() / 2.0
  let r_outer = r_circ_pitch + 1.25 * m + 4.5
  let scale = 0.435 / r_outer

  let wave_a = state.input_angle_rad
  let flex_a = -wave_a * dz.to_double() / zf.to_double()
  let delta = m * dz.to_double() * 0.65
  let circ_phase = @math.PI / zc.to_double()

  // Fixed circular spline (cyan)
  paths.push(
    circle_path(
      cx,
      cy,
      r_outer * scale,
      fill="#0c2238cc",
      stroke="#38bdf888",
      width=2.0,
      segs=72,
    ),
  )
  paths.push(
    internal_ring_teeth_path(
      cx,
      cy,
      m,
      zc,
      20.0,
      circ_phase,
      scale,
      fill="#070b14",
      stroke="#38bdf8cc",
      width=1.4,
    ),
  )

  // Flat Harmonic adds a second rotating output dynamic spline (amber, Z_f teeth)
  // coupled 1:1 to the flexspline, so it rotates with the flexspline at flex_a
  // (-wave_a * dz / zf, matching signed_reduction = -zf / dz).
  if is_flat {
    let out_a = flex_a
    paths.push(
      circle_path(
        cx,
        cy,
        (r_outer - 1.2) * scale,
        fill="#f59e0b14",
        stroke="#fbbf2477",
        width=1.5,
        dash=[6.0, 4.0],
        segs=72,
      ),
    )
    paths.push(
      internal_ring_teeth_path(
        cx,
        cy,
        m,
        zf,
        20.0,
        @math.PI / zf.to_double() + out_a,
        scale,
        fill="#00000000",
        stroke="#fbbf24bb",
        width=1.3,
      ),
    )
    let lug_r0 = (r_circ_pitch + 0.5 * m) * scale
    let lug_r1 = (r_outer + 1.4 * m) * scale
    paths.push(
      spoke_path(cx, cy, lug_r0, lug_r1, out_a, "#fbbf24ff", width=4.0),
    )
    paths.push(
      circle_path(
        cx + lug_r1 * @math.cos(out_a),
        cy + lug_r1 * @math.sin(out_a),
        0.011,
        fill="#fbbf24ff",
        stroke="#fef3c7ff",
        width=1.2,
        segs=16,
      ),
    )
  }

  // Deforming elliptical flexspline (emerald)
  paths.push(
    deformed_flexspline_path(
      cx,
      cy,
      m,
      zf,
      delta,
      wave_a,
      flex_a,
      scale,
      fill="#16a34a44",
      stroke="#4ade80ee",
      width=1.5,
    ),
  )

  // Inner flexspline wall cavity
  let r_flex_inner = (m * zf.to_double() / 2.0 - 1.15 * m - wall).max(6.0)
  let inner_cmds : Array[@json.Json] = []
  let first_in : Ref[Bool] = { val: true, }
  for i in 0..<=72 {
    let t = 2.0 * @math.PI * i.to_double() / 72.0
    let r = r_flex_inner + delta * @math.cos(2.0 * (t - wave_a))
    push_polar(inner_cmds, first_in, cx, cy, r * scale, t)
  }
  inner_cmds.push(@gpui.path_close())
  paths.push(
    @gpui.canvas_path(inner_cmds, fill="#070b14", stroke="#4ade8099", width=1.3),
  )

  // Flexspline output marker (Cup Harmonic)
  if !is_flat {
    let ptr_r0 = r_flex_inner * scale
    let ptr_r1 = (r_outer + 1.4 * m) * scale
    paths.push(
      spoke_path(cx, cy, ptr_r0, ptr_r1, flex_a, "#fbbf24ff", width=3.5),
    )
    paths.push(
      circle_path(
        cx + ptr_r1 * @math.cos(flex_a),
        cy + ptr_r1 * @math.sin(flex_a),
        0.011,
        fill="#fbbf24ff",
        stroke="#fef3c7ff",
        width=1.2,
        segs=16,
      ),
    )
  }

  // Elliptical wave generator + rolling bearing cage
  add_wave_generator(paths, cx, cy, r_flex_inner, delta, wave_a, flex_a, scale)
}

///|
fn stage_paths(state : StudioState, paths : Array[@gpui.CanvasPath]) -> Unit {
  match state.kind {
    Planetary => render_planetary_paths(state, paths)
    SteppedPlanetary => render_stepped_paths(state, paths)
    Wolfrom => render_wolfrom_paths(state, paths)
    Cycloidal => render_cycloidal_paths(state, paths)
    Harmonic => render_harmonic_paths(state, false, paths)
    FlatHarmonic => render_harmonic_paths(state, true, paths)
  }
}

///|
fn hex_nibble(c : Int32) -> Int32 {
  if c >= '0'.to_int() && c <= '9'.to_int() {
    c - '0'.to_int()
  } else if c >= 'a'.to_int() && c <= 'f'.to_int() {
    10 + (c - 'a'.to_int())
  } else if c >= 'A'.to_int() && c <= 'F'.to_int() {
    10 + (c - 'A'.to_int())
  } else {
    15
  }
}

///|
fn svg_color_and_opacity(hex : String) -> (String, String) {
  if hex == "" {
    return ("none", "")
  }
  if hex.length() == 9 && hex.has_prefix("#") {
    let rgb = String::unsafe_substring(hex, start=0, end=7)
    let alpha = hex_nibble(hex[7].to_int()) * 16 + hex_nibble(hex[8].to_int())
    let op = (alpha.to_double() / 255.0).to_string()
    (rgb, op)
  } else {
    (hex, "")
  }
}

///|
fn canvas_to_svg(state : StudioState) -> String {
  let paths : Array[@gpui.CanvasPath] = []
  add_crosshairs(paths)
  stage_paths(state, paths)
  let sz = CANVAS_SIZE.to_double()
  let buf = StringBuilder()
  buf.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\{CANVAS_SIZE}\" height=\"\{CANVAS_SIZE}\" viewBox=\"0 0 \{CANVAS_SIZE} \{CANVAS_SIZE}\">\n",
  )
  buf.write_string(
    "  <rect width=\"\{CANVAS_SIZE}\" height=\"\{CANVAS_SIZE}\" fill=\"#070b14\"/>\n",
  )
  for p in paths {
    let d = StringBuilder()
    for cmd in p.commands {
      match cmd {
        @json.Json::Array(arr) =>
          if arr.length() >= 1 {
            match arr[0] {
              @json.Json::String("move") =>
                if arr.length() >= 3 {
                  match (arr[1], arr[2]) {
                    (@json.Json::Number(x, ..), @json.Json::Number(y, ..)) =>
                      d.write_string("M\{x * sz} \{y * sz} ")
                    _ => ()
                  }
                }
              @json.Json::String("line") =>
                if arr.length() >= 3 {
                  match (arr[1], arr[2]) {
                    (@json.Json::Number(x, ..), @json.Json::Number(y, ..)) =>
                      d.write_string("L\{x * sz} \{y * sz} ")
                    _ => ()
                  }
                }
              @json.Json::String("close") => d.write_string("Z ")
              _ => ()
            }
          }
        _ => ()
      }
    }
    let (fill_c, fill_op) = svg_color_and_opacity(p.fill)
    let (stroke_c, stroke_op) = svg_color_and_opacity(p.stroke)
    buf.write_string("  <path d=\"\{d.to_string()}\" fill=\"\{fill_c}\"")
    if fill_op != "" {
      buf.write_string(" fill-opacity=\"\{fill_op}\"")
    }
    buf.write_string(" stroke=\"\{stroke_c}\" stroke-width=\"\{p.width}\"")
    if stroke_op != "" {
      buf.write_string(" stroke-opacity=\"\{stroke_op}\"")
    }
    if p.dash.length() > 0 {
      let da = p.dash.map(fn(v) { v.to_string() }).join(",")
      buf.write_string(" stroke-dasharray=\"\{da}\"")
    }
    buf.write_string("/>\n")
  }
  buf.write_string("</svg>\n")
  buf.to_string()
}

///|
/// Draws the kinetic stage in a square of `size` pixels. Path coordinates are
/// fractions of the canvas, so the whole drawing scales with the window.
fn render_stage_canvas(state : StudioState, size : Int32) -> @gpui.Node {
  let paths : Array[@gpui.CanvasPath] = []
  add_crosshairs(paths)
  stage_paths(state, paths)
  @gpui.div()
  .flex_col()
  .relative()
  .w(size)
  .h(size)
  .bg("#070b14")
  .rounded(14)
  .border(1, "#1e293b")
  .items_center()
  .justify_center()
  .child(@gpui.canvas_paths(paths, size, size))
}
