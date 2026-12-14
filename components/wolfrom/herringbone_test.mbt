///|
/// Herringbone Wolfrom gearbox tests. Straight-path coverage lives in
/// `wolfrom_test.mbt`; these tests cover the `num_elbows > 0` swept path.

///|
fn rot2(pt : (Double, Double), angle : Double) -> (Double, Double) {
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  (pt.0 * c - pt.1 * s, pt.0 * s + pt.1 * c)
}

///|
fn rot_poly(
  pts : Array[(Double, Double)],
  angle : Double,
) -> Array[(Double, Double)] {
  pts.map(fn(p) { rot2(p, angle) })
}

///|
fn translate_poly(
  pts : Array[(Double, Double)],
  dx : Double,
  dy : Double,
) -> Array[(Double, Double)] {
  pts.map(fn(p) { (p.0 + dx, p.1 + dy) })
}

///|
/// Signed twist of the herringbone profile at local height `y`, mirroring
/// `hb_sweep_path`: a triangle wave between 0 and `max_rotation`, with
/// alternating direction per elbow.
fn hb_twist_at(
  y : Double,
  length : Double,
  max_rotation : Double,
  num_elbows : Int32,
  direction : Double,
) -> Double {
  let chunks = num_elbows + 1
  let chunk_len = length / chunks.to_double()
  let mut idx = (y / chunk_len).to_int()
  if y >= length {
    idx = chunks - 1
  }
  let t = (y - idx.to_double() * chunk_len) / chunk_len
  let twist = if idx % 2 == 0 {
    max_rotation * t
  } else {
    max_rotation * (1.0 - t)
  }
  -direction * twist
}

///|
/// Half-sweep angles (radians) of every gear in the stage, mirroring the
/// herringbone builder's twist budgets.
priv struct HalfSweeps {
  sun : Double
  planet1 : Double
  planet2 : Double
  ring1 : Double
  ring2 : Double
}

///|
fn wolfrom_half_sweeps(params : @wolfrom.WolfromParams) -> HalfSweeps {
  let layout = @wolfrom.wolfrom_layout(params)
  let m1 = params.module_mm
  let m2 = layout.output_ring_module_mm
  let zr1 = layout.fixed_ring_teeth.to_double()
  let zr2 = layout.output_ring_teeth.to_double()
  let lf = params.fixed_ring_length_mm
  let lo = params.output_ring_length_mm
  let zs = params.sun_teeth.to_double()
  let zp = params.planet_teeth.to_double()
  let deg = @math.PI / 180.0
  let h = @herringbone.hb_clamp(params.helix_angle_deg, 0.0, 45.0) * deg
  let tan_h = @math.tan(h)
  let tan_bp = tan_h * zp / (zp + 2.0)
  let h_sun = @math.atan(tan_bp * (zs + 2.0) / zs)
  let sun_outer = m1 * (zs / 2.0 + 1.0)
  let p1_outer = m1 * (zp / 2.0 + 1.0)
  let p2_outer = m2 * (zp / 2.0 + 1.0)
  {
    sun: @math.tan(h_sun) * (lf / 2.0) / sun_outer,
    planet1: tan_h * (lf / 2.0) / p1_outer,
    planet2: tan_h * (lo / 2.0) / p2_outer,
    ring1: zp / zr1 * tan_h * (lf / 2.0) / p1_outer,
    ring2: zp / zr2 * tan_h * (lo / 2.0) / p2_outer,
  }
}

///|
/// Checks tooth-level clearances in both stages at slice height `z` (world
/// frame, `y` up in the STEP frame is handled by the caller mapping). Returns
/// `None` when clear, or a description of the violation.
fn mesh_clearance_at(params : @wolfrom.WolfromParams, z : Double) -> String? {
  let layout = @wolfrom.wolfrom_layout(params)
  let m1 = params.module_mm
  let m2 = layout.output_ring_module_mm
  let pas = params.pressure_angle_deg
  let tol = params.tolerance_mm
  let zs = params.sun_teeth
  let zp = params.planet_teeth
  let zr1 = layout.fixed_ring_teeth
  let zr2 = layout.output_ring_teeth
  let lf = params.fixed_ring_length_mm
  let lo = params.output_ring_length_mm
  let y_out = lf + params.ring_gap_mm
  let res = 5
  let hw = wolfrom_half_sweeps(params)
  let in_tier1 = z >= 0.0 && z <= lf
  let in_tier2 = z >= y_out && z <= y_out + lo
  let zs_d = zs.to_double()
  let zp_d = zp.to_double()
  // Same phase rule as the builder (mirrors `hb_ring_geometry`): derive the
  // ring phase from the first planet's rotation.
  let zp_pitch = 2.0 * @math.PI / zp_d
  let phi0 = @math.PI + @math.PI / zp_d
  let frac0 = phi0 / zp_pitch - (phi0 / zp_pitch).floor()
  let r1_phase = 2.0 * @math.PI / zr1.to_double() * frac0
  let r2_phase = 2.0 * @math.PI / zr2.to_double() * frac0
  // World-frame gear rotations (the component is built in a +Y-up frame and
  // rotated to +Z at the end; relative angles are what matter here).
  let sun_ol = @herringbone.hb_gear_outline(m1, pas, zs, res, tol)
  let p1_ol = @herringbone.hb_gear_outline(m1, pas, zp, res, tol)
  let p2_ol = @herringbone.hb_gear_outline(m2, pas, zp, res, tol)
  let ring1_ol = @herringbone.hb_external_boundary(
    m1,
    pas,
    zr1,
    m1 *
    (
      zr1.to_double() / 2.0 -
      1.0 +
      @herringbone.hb_clamp(0.75 * tol, 0.0, 0.45 * m1) / m1
    ),
    m1 * (zr1.to_double() / 2.0 + 1.25),
    res,
    tol,
  )
  let ring2_ol = @herringbone.hb_external_boundary(
    m2,
    pas,
    zr2,
    m2 *
    (
      zr2.to_double() / 2.0 -
      1.0 +
      @herringbone.hb_clamp(0.75 * tol, 0.0, 0.45 * m2) / m2
    ),
    m2 * (zr2.to_double() / 2.0 + 1.25),
    res,
    tol,
  )
  for i, pair in layout.planets {
    let (px, py) = pair
    // The world frame mirrors the orbit Y axis, so use (px, -py).
    let wx = px
    let wy = -py
    let orbit = 2.0 * @math.PI * i.to_double() / params.planet_count.to_double()
    let mesh = orbit * (1.0 + zs_d / zp_d) + @math.PI + @math.PI / zp_d
    if in_tier1 {
      let sun_rot = hb_twist_at(z, lf, hw.sun, params.num_elbows, 1.0)
      let p1_rot = -mesh +
        hb_twist_at(z, lf, hw.planet1, params.num_elbows, -1.0)
      let r1_rot = -r1_phase +
        hb_twist_at(z, lf, hw.ring1, params.num_elbows, -1.0)
      let sun = rot_poly(sun_ol, sun_rot)
      let p1 = translate_poly(rot_poly(p1_ol, p1_rot), wx, wy)
      let r1 = rot_poly(ring1_ol, r1_rot)
      if polys_overlap(sun, p1) {
        return Some("planet \{i} overlaps sun at z=\{z}")
      }
      if planet_penetrates_ring(p1, r1) is Some(why) {
        return Some("planet \{i} vs fixed ring at z=\{z}: " + why)
      }
      for j in 0..<layout.planets.length() {
        if j <= i {
          continue
        }
        let (qx, qy) = layout.planets[j]
        let orbit_j = 2.0 *
          @math.PI *
          j.to_double() /
          params.planet_count.to_double()
        let mesh_j = orbit_j * (1.0 + zs_d / zp_d) + @math.PI + @math.PI / zp_d
        let p1_j = translate_poly(
          rot_poly(
            p1_ol,
            -mesh_j + hb_twist_at(z, lf, hw.planet1, params.num_elbows, -1.0),
          ),
          qx,
          -qy,
        )
        if polys_overlap(p1, p1_j) {
          return Some("planets \{i} and \{j} overlap at z=\{z}")
        }
      }
    }
    if in_tier2 {
      let zl = z - y_out
      let p2_rot = -mesh +
        hb_twist_at(zl, lo, hw.planet2, params.num_elbows, -1.0)
      let r2_rot = -r2_phase +
        hb_twist_at(zl, lo, hw.ring2, params.num_elbows, -1.0)
      let p2 = translate_poly(rot_poly(p2_ol, p2_rot), wx, wy)
      let r2 = rot_poly(ring2_ol, r2_rot)
      if planet_penetrates_ring(p2, r2) is Some(why) {
        return Some("planet \{i} vs output ring at z=\{z}: " + why)
      }
      for j in 0..<layout.planets.length() {
        if j <= i {
          continue
        }
        let (qx, qy) = layout.planets[j]
        let orbit_j = 2.0 *
          @math.PI *
          j.to_double() /
          params.planet_count.to_double()
        let mesh_j = orbit_j * (1.0 + zs_d / zp_d) + @math.PI + @math.PI / zp_d
        let p2_j = translate_poly(
          rot_poly(
            p2_ol,
            -mesh_j + hb_twist_at(zl, lo, hw.planet2, params.num_elbows, -1.0),
          ),
          qx,
          -qy,
        )
        if polys_overlap(p2, p2_j) {
          return Some("planets \{i} and \{j} overlap (tier 2) at z=\{z}")
        }
      }
    }
  }
  None
}

///|
test "herringbone wolfrom builds with expected layers, connectors, and bounds" {
  let params = match
    @wolfrom.WolfromParams::new(
      sun_teeth=12,
      planet_teeth=18,
      ring_tooth_diff=3,
      planet_count=3,
      fixed_ring_length_mm=8.0,
      output_ring_length_mm=8.0,
      ring_gap_mm=1.0,
      num_elbows=4,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let comp = match @wolfrom.wolfrom_gearbox(params) {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  // sun + 3 * (tier1 + neck + tier2) + 2 rings
  assert_eq(comp.layers().length(), 12)
  let names : Array[String] = comp.layers().map(fn(l) { l.name })
  let expected = [
    "sun", "planet-1-fixed", "planet-1-neck", "planet-1-output", "planet-2-fixed",
    "planet-2-neck", "planet-2-output", "planet-3-fixed", "planet-3-neck", "planet-3-output",
    "ring-fixed", "ring-output",
  ]
  for suffix in expected {
    assert_true(names.any(fn(n) { n.has_suffix(suffix) }))
  }
  let connectors : Array[String] = comp.connectors().map(fn(c) { c.name })
  assert_true(connectors.contains("ring-outer-seat"))
  assert_true(connectors.contains("input-bore"))
  assert_true(connectors.contains("output-ring-outer-seat"))
  assert_true(connectors.contains("output-face"))
  let step = comp.to_design().to_step_file()
  assert_true(step.contains("ISO-10303-21;"))
  assert_true(step.contains("ADVANCED_BREP_SHAPE_REPRESENTATION"))
  assert_true(step.contains("B_SPLINE"))
  let (x0, x1, y0, y1, z0, z1) = comp.bounding_box()
  let layout = @wolfrom.wolfrom_layout(params)
  // The node bbox rotates the axis-aligned local box (conservative by
  // design), so only symmetry, a √2-padded radius, and z height are exact.
  let limit = 1.5 * layout.ring_outer_radius_mm
  assert_true((x0 + x1).abs() < 1.0e-6)
  assert_true((y0 + y1).abs() < 1.0e-6)
  assert_true(x1 - x0 <= 2.0 * limit && y1 - y0 <= 2.0 * limit)
  assert_true((z1 - z0 - layout.total_length_mm).abs() < 1.0e-6)
}

///|
test "herringbone wolfrom slices never interpenetrate across elbows" {
  let params = match
    @wolfrom.WolfromParams::new(
      sun_teeth=12,
      planet_teeth=18,
      ring_tooth_diff=3,
      planet_count=3,
      fixed_ring_length_mm=8.0,
      output_ring_length_mm=8.0,
      ring_gap_mm=1.0,
      num_elbows=4,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let lf = params.fixed_ring_length_mm
  let lo = params.output_ring_length_mm
  let y_out = lf + params.ring_gap_mm
  let slices = [
    0.0,
    lf / 8.0,
    lf / 4.0,
    3.0 * lf / 8.0,
    lf / 2.0,
    5.0 * lf / 8.0,
    3.0 * lf / 4.0,
    lf,
    y_out,
    y_out + lo / 8.0,
    y_out + lo / 4.0,
    y_out + 3.0 * lo / 8.0,
    y_out + lo / 2.0,
    y_out + 5.0 * lo / 8.0,
    y_out + 3.0 * lo / 4.0,
    y_out + lo,
  ]
  for z in slices {
    match mesh_clearance_at(params, z) {
      Some(why) => fail("slice z=\{z}: " + why)
      None => ()
    }
  }
}

///|
test "herringbone wolfrom meshing holds for odd planet counts and reversed dZr" {
  let cases : Array[(String, @wolfrom.WolfromParams)] = []
  let p1 = match
    @wolfrom.WolfromParams::new(
      sun_teeth=15,
      planet_teeth=15,
      ring_tooth_diff=3,
      planet_count=3,
      num_elbows=2,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  cases.push(("odd Zp 3P", p1))
  let p2 = match
    @wolfrom.WolfromParams::new(
      sun_teeth=12,
      planet_teeth=18,
      ring_tooth_diff=-3,
      planet_count=3,
      num_elbows=2,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  cases.push(("reversed dZr", p2))
  let p3 = match
    @wolfrom.WolfromParams::new(
      module_mm=1.2,
      sun_teeth=16,
      planet_teeth=18,
      ring_tooth_diff=4,
      planet_count=4,
      fixed_ring_length_mm=7.0,
      output_ring_length_mm=7.0,
      planet_bore_radius_mm=3.5,
      num_elbows=3,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  cases.push(("4P zs16 zp18", p3))
  for (label, params) in cases {
    let lf = params.fixed_ring_length_mm
    let lo = params.output_ring_length_mm
    let y_out = lf + params.ring_gap_mm
    let zs = [
      0.0,
      lf / 3.0,
      lf / 2.0,
      lf,
      y_out + lo / 4.0,
      y_out + lo / 2.0,
      y_out + lo,
    ]
    for z in zs {
      match mesh_clearance_at(params, z) {
        Some(why) => fail("\{label} z=\{z}: " + why)
        None => ()
      }
    }
    match @wolfrom.wolfrom_gearbox(params) {
      Ok(_) => ()
      Err(e) => fail("\{label}: \{e.message()}")
    }
  }
}

///|
test "num_elbows 0 keeps the straight extrusion path" {
  let params = match
    @wolfrom.WolfromParams::new(sun_teeth=12, planet_teeth=18, num_elbows=0) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let comp = match @wolfrom.wolfrom_gearbox(params) {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  let step = comp.to_design().to_step_file()
  assert_false(step.contains("B_SPLINE_CURVE_WITH_KNOTS"))
}

///|
test "negative num_elbows is rejected" {
  assert_true(@wolfrom.WolfromParams::new(num_elbows=-1) is Err(_))
}
