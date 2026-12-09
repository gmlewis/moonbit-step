///|
fn unwrap_hyp_params(
  r : Result[@gears.HyperboloidGearParams, @common.SpecError],
) -> @gears.HyperboloidGearParams {
  match r {
    Ok(p) => p
    Err(e) => abort("expected valid HyperboloidGearParams, got \{e}")
  }
}

///|
test "hyperboloid parallel-axis limit matches cylindrical spur gear" {
  let g1 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=16,
      mate_teeth=24,
      shaft_angle_deg=0.0,
      contact_length_mm=20.0,
    ),
  )
  let g2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=24,
      mate_teeth=16,
      shaft_angle_deg=0.0,
      contact_length_mm=20.0,
    ),
  )
  let d1 = g1.geometry()
  let d2 = g2.geometry()
  assert_true(d1.throat_helix_angle_deg.abs() < 1.0e-12)
  assert_true(d2.throat_helix_angle_deg.abs() < 1.0e-12)
  assert_true((d1.throat_pitch_radius_mm - 16.0).abs() < 1.0e-12)
  assert_true((d2.throat_pitch_radius_mm - 24.0).abs() < 1.0e-12)
  assert_true((d1.waist_ratio - 1.0).abs() < 1.0e-12)
  assert_true((d2.waist_ratio - 1.0).abs() < 1.0e-12)
  assert_true((d1.axial_length_mm - 20.0).abs() < 1.0e-12)
  let cd = @gears.hyperboloid_pair_center_distance(g1, g2)
  assert_true((cd - 40.0).abs() < 1.0e-12)
}

///|
test "hyperboloid equal-tooth skew pair is symmetric at any shaft angle" {
  let g1 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=20,
      mate_teeth=20,
      shaft_angle_deg=40.0,
      contact_length_mm=36.0,
    ),
  )
  let g2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=20,
      mate_teeth=20,
      shaft_angle_deg=40.0,
      contact_length_mm=36.0,
    ),
  )
  let d1 = g1.geometry()
  let d2 = g2.geometry()
  assert_true((d1.throat_helix_angle_deg - 20.0).abs() < 1.0e-9)
  assert_true((d2.throat_helix_angle_deg - 20.0).abs() < 1.0e-9)
  assert_true(
    (d1.throat_pitch_radius_mm - d2.throat_pitch_radius_mm).abs() < 1.0e-12,
  )
  assert_true((d1.waist_ratio - d2.waist_ratio).abs() < 1.0e-12)
  assert_true(d1.waist_ratio > 1.02)
}

///|
test "hyperboloid orthogonal axes satisfy exact r1/r2 = z1^2/z2^2" {
  let g1 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=12,
      mate_teeth=24,
      shaft_angle_deg=90.0,
      contact_length_mm=24.0,
    ),
  )
  let g2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=24,
      mate_teeth=12,
      shaft_angle_deg=90.0,
      contact_length_mm=24.0,
    ),
  )
  let d1 = g1.geometry()
  let d2 = g2.geometry()
  // beta1 + beta2 = 90 deg
  assert_true(
    (d1.throat_helix_angle_deg + d2.throat_helix_angle_deg - 90.0).abs() <
    1.0e-9,
  )
  // r1 / r2 = (z1 / z2)^2 = 1/4
  let ratio = d1.throat_pitch_radius_mm / d2.throat_pitch_radius_mm
  assert_true((ratio - 0.25).abs() < 1.0e-9)
}

///|
test "hyperboloid pair contact generatrix and normal pitch coincide at every u" {
  let sigma_deg = 35.0
  let sigma = sigma_deg * @math.PI / 180.0
  let g1 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=16,
      mate_teeth=24,
      shaft_angle_deg=sigma_deg,
      contact_length_mm=36.0,
      num_elbows=4,
      herringbone_angle_deg=Some(25.0),
      herringbone_hand=1,
    ),
  )
  let g2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=24,
      mate_teeth=16,
      shaft_angle_deg=sigma_deg,
      contact_length_mm=36.0,
      num_elbows=4,
      herringbone_angle_deg=Some(25.0),
      herringbone_hand=-1,
    ),
  )
  let d1 = g1.geometry()
  let d2 = g2.geometry()
  let a = @gears.hyperboloid_pair_center_distance(g1, g2)
  let b1 = d1.throat_helix_angle_deg * @math.PI / 180.0
  let b2 = d2.throat_helix_angle_deg * @math.PI / 180.0

  // Sample 21 points along the full contact generatrix, including elbow bounds.
  for i in 0..<=20 {
    let u = -18.0 + 36.0 * i.to_double() / 20.0
    // Contact point on Gear 1 in world frame.
    let p1x = d1.throat_pitch_radius_mm
    let p1y = -u * @math.sin(b1)
    let p1z = u * @math.cos(b1)

    // Contact point on Gear 2 in local frame (-r2, +u*sin(b2), +u*cos(b2)),
    // transformed by Translate(a, 0, 0) * Rx(sigma).
    let l2x = -d2.throat_pitch_radius_mm
    let l2y = u * @math.sin(b2)
    let l2z = u * @math.cos(b2)
    let p2x = a + l2x
    let p2y = l2y * @math.cos(sigma) - l2z * @math.sin(sigma)
    let p2z = l2y * @math.sin(sigma) + l2z * @math.cos(sigma)
    assert_true((p1x - p2x).abs() < 1.0e-9)
    assert_true((p1y - p2y).abs() < 1.0e-9)
    assert_true((p1z - p2z).abs() < 1.0e-9)

    // Exact normal pitch invariance: pn1(u) == pn2(u).
    let pn1 = 2.0 *
      @math.PI /
      g1.teeth.to_double() *
      Double::sqrt(
        d1.throat_pitch_radius_mm *
        @math.cos(b1) *
        (d1.throat_pitch_radius_mm * @math.cos(b1)) +
        u * @math.sin(b1) * (u * @math.sin(b1)),
      )
    let pn2 = 2.0 *
      @math.PI /
      g2.teeth.to_double() *
      Double::sqrt(
        d2.throat_pitch_radius_mm *
        @math.cos(b2) *
        (d2.throat_pitch_radius_mm * @math.cos(b2)) +
        u * @math.sin(b2) * (u * @math.sin(b2)),
      )
    assert_true((pn1 - pn2).abs() < 1.0e-9)

    // Multi-elbow herringbone phase cancels identically: Phi_1(u) + Phi_2(u) = 0.
    let phi1 = @gears.hyperboloid_herringbone_phase_rad(g1, u)
    let phi2 = @gears.hyperboloid_herringbone_phase_rad(g2, u)
    assert_true((phi1 + phi2).abs() < 1.0e-12)
  }
}

///|
test "hyperboloid 4-elbow herringbone gear pair compiles to smooth STEP with connectors" {
  let driver = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=16,
      mate_teeth=24,
      shaft_angle_deg=35.0,
      contact_length_mm=36.0,
      num_elbows=4,
      bore_diameter_mm=10.0,
      backlash_mm=0.05,
    ),
  )
  let driven = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=24,
      mate_teeth=16,
      shaft_angle_deg=35.0,
      contact_length_mm=36.0,
      num_elbows=4,
      bore_diameter_mm=12.0,
      backlash_mm=0.05,
    ),
  )
  let single = match @gears.hyperboloid_gear(driver, smooth=true) {
    Ok(c) => c
    Err(e) => abort("expected single hyperboloid gear, got \{e}")
  }
  assert_true(single.connector("bore") is Ok(_))
  assert_true(single.connector("bottom-face") is Ok(_))
  assert_true(single.connector("top-face") is Ok(_))
  assert_true(single.connector("throat-datum") is Ok(_))
  assert_true(single.connector("pitch-generatrix") is Ok(_))
  let pair = match @gears.hyperboloid_gear_pair(driver, driven, smooth=true) {
    Ok(a) => a
    Err(e) => abort("expected hyperboloid gear pair, got \{e}")
  }
  let step = pair.to_design().to_step_file()
  assert_true(step.contains("ISO-10303-21;"))
  assert_true(step.contains("B_SPLINE_SURFACE_WITH_KNOTS"))
  assert_true(step.contains("hyperboloid-gear-m2.5-z16-a35-e4"))
  assert_true(step.contains("hyperboloid-gear-m2.5-z24-a35-e4"))
}

///|
test "hyperboloid parameter validation rejects invalid inputs" {
  assert_true(
    @gears.HyperboloidGearParams::new(module_mm=2.0, teeth=5) is Err(_),
  )
  assert_true(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=16,
      shaft_angle_deg=125.0,
    )
    is Err(_),
  )
  assert_true(
    @gears.HyperboloidGearParams::new(module_mm=2.0, teeth=16, num_elbows=-1)
    is Err(_),
  )
  assert_true(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=16,
      bore_diameter_mm=30.0,
    )
    is Err(_),
  )
  let d1 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=16,
      mate_teeth=24,
      shaft_angle_deg=30.0,
      num_elbows=4,
    ),
  )
  let d2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=24,
      mate_teeth=16,
      shaft_angle_deg=30.0,
      num_elbows=2,
    ),
  )
  assert_true(@gears.hyperboloid_gear_pair(d1, d2) is Err(_))
}
