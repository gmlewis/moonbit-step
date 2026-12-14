///|
/// Herringbone stepped-planetary tests. Straight-path coverage lives in
/// `stepped_test.mbt`; this covers the `num_elbows > 0` swept path.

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
  for i, p in planet {
    if !point_in_poly(p, ring_bore) {
      return Some("planet vertex \{i} outside ring bore")
    }
  }
  for j, r in ring_bore {
    if point_in_poly(r, planet) {
      return Some("ring vertex \{j} inside planet")
    }
  }
  None
}

///|
fn polys_overlap(
  a : Array[(Double, Double)],
  b : Array[(Double, Double)],
) -> Bool {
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
/// Signed twist of the swept profile at local height `y` (mirror of `hb_sweep_path`).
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
/// Half-sweep angles (radians) used by the stepped herringbone builder.
priv struct SteppedHalfSweeps {
  sun : Double
  planet1 : Double
  planet2 : Double
  ring : Double
}

///|
fn stepped_half_sweeps(
  params : @stepped.SteppedPlanetaryParams,
) -> SteppedHalfSweeps {
  let layout = @stepped.stepped_planetary_layout(params)
  let m = params.module_mm
  let zs = params.sun_teeth.to_double()
  let zp1 = params.planet_sun_teeth.to_double()
  let zp2 = params.planet_ring_teeth.to_double()
  let lf = params.tier1_length_mm
  let l2 = params.tier2_length_mm
  let tan_h = @math.tan(params.helix_angle_deg * @math.PI / 180.0)
  let tan_bp = tan_h * zp1 / (zp1 + 2.0)
  let h_sun = @math.atan(tan_bp * (zs + 2.0) / zs)
  let sun_outer = m * (zs / 2.0 + 1.0)
  let p1_outer = m * (zp1 / 2.0 + 1.0)
  let p2_outer = m * (zp2 / 2.0 + 1.0)
  {
    sun: @math.tan(h_sun) * (lf / 2.0) / sun_outer,
    planet1: tan_h * (lf / 2.0) / p1_outer,
    planet2: tan_h * (l2 / 2.0) / p2_outer,
    ring: zp2 / layout.ring_teeth.to_double() * tan_h * (l2 / 2.0) / p2_outer,
  }
}

///|
/// Checks tooth-level clearances in both tiers at a slice height `z`.
/// Returns `None` when clear, or a description of the violation.
fn mesh_clearance_at(
  params : @stepped.SteppedPlanetaryParams,
  z : Double,
) -> String? {
  let layout = @stepped.stepped_planetary_layout(params)
  let m = params.module_mm
  let pa = params.pressure_angle_deg
  let zs = params.sun_teeth
  let zp1 = params.planet_sun_teeth
  let zp2 = params.planet_ring_teeth
  let zr = layout.ring_teeth
  let lf = params.tier1_length_mm
  let zt = lf + params.tier_gap_mm
  let l2 = params.tier2_length_mm
  let zs_f = zs.to_double()
  let zp1_f = zp1.to_double()
  let zp2_f = zp2.to_double()
  let res = 5
  let hw = stepped_half_sweeps(params)
  let in_tier1 = z >= 0.0 && z <= lf
  let in_tier2 = z >= zt && z <= zt + l2
  let sun_backlash = @stepped.stepped_sun_mesh_backlash_mm(params)
  let sun_ol = @herringbone.hb_gear_outline(m, pa, zs, res, sun_backlash)
  let p1_ol = @herringbone.hb_gear_outline(m, pa, zp1, res, sun_backlash)
  let ring_backlash = @stepped.stepped_ring_mesh_backlash_mm(params)
  let p2_ol = @herringbone.hb_gear_outline(m, pa, zp2, res, ring_backlash)
  let ring_ol = @herringbone.hb_ring_bore(m, pa, zr, res, ring_backlash).rev() // phantom was wound for holes; flip back out
  // Planet phase per the builder (matches `stepped_planet_phase`).
  let phi0 = @math.PI + @math.PI / zp1_f
  let zp2_pitch = 2.0 * @math.PI / zp2_f
  let zr_pitch = 2.0 * @math.PI / zr.to_double()
  let frac0 = phi0 / zp2_pitch - (phi0 / zp2_pitch).floor()
  let ring_phase = zr_pitch * frac0
  let center = layout.center_distance_mm
  for i in 0..<layout.planets.length() {
    let orbit = 2.0 * @math.PI * i.to_double() / params.planet_count.to_double()
    let mesh = orbit * (1.0 + zs_f / zp1_f) + phi0
    let px = center * @math.cos(orbit)
    let py = -center * @math.sin(orbit)
    if in_tier1 {
      let sun_rot = hb_twist_at(z, lf, hw.sun, params.num_elbows, 1.0)
      let p1_rot = -mesh +
        hb_twist_at(z, lf, hw.planet1, params.num_elbows, -1.0)
      let sun = rot_poly(sun_ol, sun_rot)
      let p1 = translate_poly(rot_poly(p1_ol, p1_rot), px, py)
      if polys_overlap(sun, p1) {
        return Some("planet \{i} overlaps sun at z=\{z}")
      }
      for j in 0..<layout.planets.length() {
        if j <= i {
          continue
        }
        let orbit_j = 2.0 *
          @math.PI *
          j.to_double() /
          params.planet_count.to_double()
        let mesh_j = orbit_j * (1.0 + zs_f / zp1_f) + phi0
        let pj = translate_poly(
          rot_poly(
            p1_ol,
            -mesh_j + hb_twist_at(z, lf, hw.planet1, params.num_elbows, -1.0),
          ),
          center * @math.cos(orbit_j),
          -center * @math.sin(orbit_j),
        )
        if polys_overlap(p1, pj) {
          return Some("planets \{i} and \{j} overlap at z=\{z}")
        }
      }
    }
    if in_tier2 {
      let zl = z - zt
      let p2_rot = -mesh +
        hb_twist_at(zl, l2, hw.planet2, params.num_elbows, -1.0)
      let ring_rot = -ring_phase +
        hb_twist_at(zl, l2, hw.ring, params.num_elbows, -1.0)
      let p2 = translate_poly(rot_poly(p2_ol, p2_rot), px, py)
      let ring = rot_poly(ring_ol, ring_rot)
      match planet_penetrates_ring(p2, ring) {
        Some(why) => return Some("planet \{i} vs ring at z=\{z}: " + why)
        None => ()
      }
      for j in 0..<layout.planets.length() {
        if j <= i {
          continue
        }
        let orbit_j = 2.0 *
          @math.PI *
          j.to_double() /
          params.planet_count.to_double()
        let mesh_j = orbit_j * (1.0 + zs_f / zp1_f) + phi0
        let pj = translate_poly(
          rot_poly(
            p2_ol,
            -mesh_j + hb_twist_at(zl, l2, hw.planet2, params.num_elbows, -1.0),
          ),
          center * @math.cos(orbit_j),
          -center * @math.sin(orbit_j),
        )
        if polys_overlap(p2, pj) {
          return Some("planets \{i} and \{j} overlap (tier 2) at z=\{z}")
        }
      }
    }
  }
  None
}

///|
test "herringbone stepped planetary builds with expected layers, connectors, and STEP" {
  let params = match
    @stepped.SteppedPlanetaryParams::new(
      module_mm=1.5,
      sun_teeth=12,
      planet_sun_teeth=24,
      planet_ring_teeth=10,
      planet_count=3,
      num_elbows=4,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let comp = match @stepped.stepped_planetary_gearbox(params) {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  // sun + 3 * 2 tiers + ring + sleeve
  assert_eq(comp.layers().length(), 9)
  let names : Array[String] = comp.layers().map(fn(l) { l.name })
  for
    expected in [
      "sun", "planet-1-tier1", "planet-1-tier2", "planet-3-tier2", "ring", "ring-sleeve",
    ] {
    assert_true(names.any(fn(n) { n.has_suffix(expected) }))
  }
  let connectors : Array[String] = comp.connectors().map(fn(c) { c.name })
  assert_true(connectors.contains("ring-outer-seat"))
  assert_true(connectors.contains("input-bore"))
  assert_true(connectors.contains("output-face"))
  assert_true(connectors.contains("planet-1-bore"))
  assert_true(connectors.contains("planet-2-bore"))
  assert_true(connectors.contains("planet-3-bore"))
  let step = comp.to_design().to_step_file()
  assert_true(step.contains("ISO-10303-21;"))
  assert_true(step.contains("ADVANCED_BREP_SHAPE_REPRESENTATION"))
  assert_true(step.contains("B_SPLINE"))
}

///|
test "herringbone stepped planetary slices never interpenetrate across elbows" {
  let params = match
    @stepped.SteppedPlanetaryParams::new(
      module_mm=1.5,
      sun_teeth=12,
      planet_sun_teeth=24,
      planet_ring_teeth=10,
      planet_count=3,
      num_elbows=4,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let lf = params.tier1_length_mm
  let l2 = params.tier2_length_mm
  let zt = lf + params.tier_gap_mm
  let slices = [
    0.0,
    lf / 4.0,
    lf / 2.0,
    3.0 * lf / 4.0,
    lf,
    zt,
    zt + l2 / 4.0,
    zt + l2 / 2.0,
    zt + 3.0 * l2 / 4.0,
    zt + l2,
  ]
  for z in slices {
    match mesh_clearance_at(params, z) {
      Some(why) => fail("slice z=\{z}: " + why)
      None => ()
    }
  }
}

///|
test "num_elbows 0 keeps the straight extrusion path" {
  let params = match @stepped.SteppedPlanetaryParams::new(num_elbows=0) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let comp = match @stepped.stepped_planetary_gearbox(params) {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  let step = comp.to_design().to_step_file()
  assert_false(step.contains("B_SPLINE_CURVE_WITH_KNOTS"))
}

///|
test "9-tooth small planet tier clears the fixed ring" {
  // 12/18/9 with 3 planets: Zr = 39, 12*9 + 39*18 = 810 = 15 * (3 * 18).
  let params = match
    @stepped.SteppedPlanetaryParams::new(
      sun_teeth=12,
      planet_sun_teeth=18,
      planet_ring_teeth=9,
      planet_count=3,
      num_elbows=4,
    ) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let lf = params.tier1_length_mm
  let l2 = params.tier2_length_mm
  let zt = lf + params.tier_gap_mm
  for z in [0.0, lf / 2.0, lf, zt, zt + l2 / 2.0, zt + l2] {
    match mesh_clearance_at(params, z) {
      Some(why) => fail("9-tooth slice z=\{z}: " + why)
      None => ()
    }
  }
}

///|
test "negative num_elbows is rejected" {
  assert_true(@stepped.SteppedPlanetaryParams::new(num_elbows=-1) is Err(_))
}
