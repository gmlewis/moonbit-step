///|
fn transform_poly(
  pts : Array[(Double, Double)],
  tx : Double,
  ty : Double,
  rz_deg : Double,
) -> Array[(Double, Double)] {
  let rad = rz_deg * @math.PI / 180.0
  let c = @math.cos(rad)
  let s = @math.sin(rad)
  pts.map(fn(p) { (tx + p.0 * c - p.1 * s, ty + p.0 * s + p.1 * c) })
}

///|
fn point_in_poly(pt : (Double, Double), poly : Array[(Double, Double)]) -> Bool {
  let n = poly.length()
  let mut inside = false
  let mut j = n - 1
  for i in 0..<n {
    let (xi, yi) = poly[i]
    let (xj, yj) = poly[j]
    let crosses = (yi > pt.1) != (yj > pt.1)
    if crosses {
      let x_int = (xj - xi) * (pt.1 - yi) / (yj - yi) + xi
      if pt.0 < x_int {
        inside = !inside
      }
    }
    j = i
  }
  inside
}

///|
fn orient2d(
  a : (Double, Double),
  b : (Double, Double),
  c : (Double, Double),
) -> Double {
  (b.0 - a.0) * (c.1 - a.1) - (b.1 - a.1) * (c.0 - a.0)
}

///|
fn segs_strictly_intersect(
  a : (Double, Double),
  b : (Double, Double),
  c : (Double, Double),
  d : (Double, Double),
) -> Bool {
  let eps = 1.0e-9
  let o1 = orient2d(a, b, c)
  let o2 = orient2d(a, b, d)
  let o3 = orient2d(c, d, a)
  let o4 = orient2d(c, d, b)
  ((o1 > eps && o2 < -eps) || (o1 < -eps && o2 > eps)) &&
  ((o3 > eps && o4 < -eps) || (o3 < -eps && o4 > eps))
}

///|
fn poly_bbox(
  poly : Array[(Double, Double)],
) -> (Double, Double, Double, Double) {
  let mut min_x = 1.0e30
  let mut min_y = 1.0e30
  let mut max_x = -1.0e30
  let mut max_y = -1.0e30
  for p in poly {
    if p.0 < min_x {
      min_x = p.0
    }
    if p.1 < min_y {
      min_y = p.1
    }
    if p.0 > max_x {
      max_x = p.0
    }
    if p.1 > max_y {
      max_y = p.1
    }
  }
  (min_x, min_y, max_x, max_y)
}

///|
fn polys_overlap(
  a : Array[(Double, Double)],
  b : Array[(Double, Double)],
) -> Bool {
  let (ax0, ay0, ax1, ay1) = poly_bbox(a)
  let (bx0, by0, bx1, by1) = poly_bbox(b)
  if ax1 < bx0 || bx1 < ax0 || ay1 < by0 || by1 < ay0 {
    return false
  }
  let na = a.length()
  let nb = b.length()
  for i in 0..<na {
    let a0 = a[i]
    let a1 = a[(i + 1) % na]
    for j in 0..<nb {
      let b0 = b[j]
      let b1 = b[(j + 1) % nb]
      if segs_strictly_intersect(a0, a1, b0, b1) {
        return true
      }
    }
  }
  for p in a {
    if point_in_poly(p, b) {
      return true
    }
  }
  for p in b {
    if point_in_poly(p, a) {
      return true
    }
  }
  false
}

///|
/// Verifies that an external planet polygon sits strictly inside an internal
/// ring's bore polygon with zero edge crossings and zero wall penetration.
fn planet_penetrates_ring(
  planet : Array[(Double, Double)],
  ring_bore : Array[(Double, Double)],
) -> String? {
  let np = planet.length()
  let nr = ring_bore.length()
  for i in 0..<np {
    let p0 = planet[i]
    let p1 = planet[(i + 1) % np]
    for j in 0..<nr {
      let r0 = ring_bore[j]
      let r1 = ring_bore[(j + 1) % nr]
      if segs_strictly_intersect(p0, p1, r0, r1) {
        return Some(
          "edge crossing at planet seg \{i} (\{p0.0}, \{p0.1}) vs ring seg \{j} (\{r0.0}, \{r0.1})",
        )
      }
    }
  }
  for i in 0..<np {
    let p = planet[i]
    if !point_in_poly(p, ring_bore) {
      return Some("planet vertex \{i} (\{p.0}, \{p.1}) outside ring bore")
    }
  }
  for j in 0..<nr {
    let r = ring_bore[j]
    if point_in_poly(r, planet) {
      return Some("ring vertex \{j} (\{r.0}, \{r.1}) inside planet")
    }
  }
  None
}

///|
fn assert_no_wolfrom_interpenetration(
  label : String,
  params : @wolfrom.WolfromParams,
) -> Unit raise {
  let layout = @wolfrom.wolfrom_layout(params)
  let sun_poly = @gears.external_involute_outline(
    params.module_mm,
    params.sun_teeth,
    params.pressure_angle_deg,
    backlash_mm=params.tolerance_mm,
  )
  let p1_base = @gears.external_involute_outline(
    params.module_mm,
    params.planet_teeth,
    params.pressure_angle_deg,
    backlash_mm=params.tolerance_mm,
  )
  let p2_base = @gears.external_involute_outline(
    layout.output_ring_module_mm,
    params.planet_teeth,
    params.pressure_angle_deg,
    backlash_mm=params.tolerance_mm,
  )
  let r1_base = match
    @gears.internal_involute_ring_profile(
      params.module_mm,
      layout.fixed_ring_teeth,
      params.pressure_angle_deg,
      backlash_mm=params.tolerance_mm,
    ) {
    Ok(pts) => pts
    Err(e) => fail("\{label}: r1 profile failed: " + e.message())
  }
  let r2_base = match
    @gears.internal_involute_ring_profile(
      layout.output_ring_module_mm,
      layout.output_ring_teeth,
      params.pressure_angle_deg,
      backlash_mm=params.tolerance_mm,
    ) {
    Ok(pts) => pts
    Err(e) => fail("\{label}: r2 profile failed: " + e.message())
  }
  let r1_phase_deg = if params.planet_teeth % 2 == 0 {
    0.0
  } else {
    180.0 / layout.fixed_ring_teeth.to_double()
  }
  let r2_phase_deg = if params.planet_teeth % 2 == 0 {
    0.0
  } else {
    180.0 / layout.output_ring_teeth.to_double()
  }
  let r1_poly = transform_poly(r1_base, 0.0, 0.0, r1_phase_deg)
  let r2_poly = transform_poly(r2_base, 0.0, 0.0, r2_phase_deg)

  let zs_d = params.sun_teeth.to_double()
  let zp_d = params.planet_teeth.to_double()
  let n_d = params.planet_count.to_double()
  let p1_polys : Array[Array[(Double, Double)]] = []
  let p2_polys : Array[Array[(Double, Double)]] = []
  for i in 0..<layout.planets.length() {
    let (px, py) = layout.planets[i]
    let orbit_rad = 2.0 * @math.PI * i.to_double() / n_d
    let mesh_rad = orbit_rad * (1.0 + zs_d / zp_d) + @math.PI + @math.PI / zp_d
    let mesh_deg = mesh_rad * 180.0 / @math.PI
    let p1 = transform_poly(p1_base, px, py, mesh_deg)
    let p2 = transform_poly(p2_base, px, py, mesh_deg)
    if polys_overlap(sun_poly, p1) {
      fail("\{label}: sun overlaps planet \{i + 1} (fixed stage)")
    }
    match planet_penetrates_ring(p1, r1_poly) {
      Some(why) =>
        fail("\{label}: planet \{i + 1} penetrates fixed ring: " + why)
      None => ()
    }
    match planet_penetrates_ring(p2, r2_poly) {
      Some(why) =>
        fail("\{label}: planet \{i + 1} penetrates output ring: " + why)
      None => ()
    }
    p1_polys.push(p1)
    p2_polys.push(p2)
  }
  for i in 0..<p1_polys.length() {
    for j in (i + 1)..<p1_polys.length() {
      if polys_overlap(p1_polys[i], p1_polys[j]) {
        fail("\{label}: planet \{i + 1} overlaps planet \{j + 1} (fixed stage)")
      }
      if polys_overlap(p2_polys[i], p2_polys[j]) {
        fail(
          "\{label}: planet \{i + 1} overlaps planet \{j + 1} (output stage)",
        )
      }
    }
  }
}

///|
test "wolfrom 3K params validation and exact Willis reduction ratio" {
  // Reject ring_tooth_diff == 0 or not divisible by planet_count.
  assert_true(@wolfrom.WolfromParams::new(ring_tooth_diff=0) is Err(_))
  assert_true(
    @wolfrom.WolfromParams::new(ring_tooth_diff=2, planet_count=3) is Err(_),
  )
  // Default: Zs=12, Zp=18, Zr1=48, Zr2=51 => R = (60*51)/(12*3) = +85.0.
  let params = match @wolfrom.WolfromParams::new() {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let layout = @wolfrom.wolfrom_layout(params)
  assert_eq(layout.fixed_ring_teeth, 48)
  assert_eq(layout.output_ring_teeth, 51)
  assert_true((layout.signed_reduction - 85.0).abs() < 1.0e-9)
  // Reversed tooth diff: Zr2=45 => R = (60*45)/(12*(-3)) = -75.0.
  let rev_params = match @wolfrom.WolfromParams::new(ring_tooth_diff=-3) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let rev_layout = @wolfrom.wolfrom_layout(rev_params)
  assert_true((rev_layout.signed_reduction + 75.0).abs() < 1.0e-9)
}

///|
test "wolfrom_gearbox compiles to valid STEP with expected connectors" {
  let params = match @wolfrom.WolfromParams::new() {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let comp = match @wolfrom.wolfrom_gearbox(params) {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  let names = comp.connectors().map(fn(c) { c.name })
  assert_true(names.contains("ring-outer-seat"))
  assert_true(names.contains("input-bore"))
  assert_true(names.contains("output-ring-outer-seat"))
  assert_true(names.contains("output-face"))
  let step_text = comp.to_design().to_step_file()
  assert_true(step_text.contains("ISO-10303-21;"))
  assert_true(step_text.contains("ADVANCED_BREP_SHAPE_REPRESENTATION"))
}

///|
test "zero tooth inter-penetration across studio presets and odd/negative variants" {
  let cases : Array[(String, Result[@wolfrom.WolfromParams, @common.SpecError])] = [
    (
      "3P 85:1",
      @wolfrom.WolfromParams::new(
        module_mm=1.5,
        sun_teeth=12,
        planet_teeth=18,
        ring_tooth_diff=3,
        planet_count=3,
        sun_bore_radius_mm=4.1,
        planet_bore_radius_mm=4.0,
        tolerance_mm=0.12,
      ),
    ),
    (
      "4P 52:1",
      @wolfrom.WolfromParams::new(
        module_mm=1.2,
        sun_teeth=16,
        planet_teeth=12,
        ring_tooth_diff=4,
        planet_count=4,
        sun_bore_radius_mm=4.1,
        planet_bore_radius_mm=3.5,
        tolerance_mm=0.12,
      ),
    ),
    (
      "6P 108:1",
      @wolfrom.WolfromParams::new(
        module_mm=1.0,
        sun_teeth=24,
        planet_teeth=12,
        ring_tooth_diff=6,
        planet_count=6,
        sun_bore_radius_mm=4.1,
        planet_bore_radius_mm=2.5,
        tolerance_mm=0.12,
      ),
    ),
    (
      "odd Zp 3P",
      @wolfrom.WolfromParams::new(
        module_mm=1.5,
        sun_teeth=15,
        planet_teeth=15,
        ring_tooth_diff=3,
        planet_count=3,
        sun_bore_radius_mm=4.1,
        planet_bore_radius_mm=4.0,
        tolerance_mm=0.12,
      ),
    ),
    (
      "reversed dZr -3",
      @wolfrom.WolfromParams::new(
        module_mm=1.5,
        sun_teeth=12,
        planet_teeth=18,
        ring_tooth_diff=-3,
        planet_count=3,
        sun_bore_radius_mm=4.1,
        planet_bore_radius_mm=4.0,
        tolerance_mm=0.12,
      ),
    ),
  ]
  for entry in cases {
    let (label, res) = entry
    let params = match res {
      Ok(p) => p
      Err(e) => fail("\{label}: invalid params: " + e.message())
    }
    assert_no_wolfrom_interpenetration(label, params)
    // Also verify the full 3D component builds without error.
    match @wolfrom.wolfrom_gearbox(params) {
      Ok(_) => ()
      Err(e) => fail("\{label}: wolfrom_gearbox failed: " + e.message())
    }
  }
}

///|
test "straight meshes clear at the default tolerance" {
  // The studio presets above ask for 0.12 mm of backlash; this checks the
  // default, where the builder raises the backlash to its minimum.
  let params = @wolfrom.WolfromParams::new().unwrap()
  let gearbox = @wolfrom.wolfrom_gearbox(params).unwrap()
  for z in [0.5, 5.0, 9.5, 14.5] {
    let sections = gearbox.xy_section(z).unwrap()
    for i in 0..<sections.length() {
      for j in (i + 1)..<sections.length() {
        let a = sections[i]
        let b = sections[j]
        let (ax0, ay0, ax1, ay1) = @collision.section_bounds(a)
        let (bx0, by0, bx1, by1) = @collision.section_bounds(b)
        let near = ax0 <= bx1 && bx0 <= ax1 && ay0 <= by1 && by0 <= ay1
        if near {
          let clearance = @collision.layer_clearance(a, b)
          assert_true(
            clearance > 0.0,
            msg="\{a.name} and \{b.name} overlap by \{-clearance} mm at z=\{z}",
          )
        }
      }
    }
  }
}
