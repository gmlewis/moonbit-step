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
  assert_true(
    (d1.throat_helix_angle_deg + d2.throat_helix_angle_deg - 90.0).abs() <
    1.0e-9,
  )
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
    ),
  )
  let g2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=24,
      mate_teeth=16,
      shaft_angle_deg=sigma_deg,
      contact_length_mm=36.0,
    ),
  )
  let d1 = g1.geometry()
  let d2 = g2.geometry()
  let a = @gears.hyperboloid_pair_center_distance(g1, g2)
  let b1 = d1.throat_helix_angle_deg * @math.PI / 180.0
  let b2 = d2.throat_helix_angle_deg * @math.PI / 180.0

  for i in 0..<=20 {
    let u = -18.0 + 36.0 * i.to_double() / 20.0
    let p1x = d1.throat_pitch_radius_mm
    let p1y = -u * @math.sin(b1)
    let p1z = u * @math.cos(b1)

    let l2x = -d2.throat_pitch_radius_mm
    let l2y = u * @math.sin(b2)
    let l2z = u * @math.cos(b2)
    let p2x = a + l2x
    let p2y = l2y * @math.cos(sigma) - l2z * @math.sin(sigma)
    let p2z = l2y * @math.sin(sigma) + l2z * @math.cos(sigma)
    assert_true((p1x - p2x).abs() < 1.0e-9)
    assert_true((p1y - p2y).abs() < 1.0e-9)
    assert_true((p1z - p2z).abs() < 1.0e-9)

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
  }
}

///|
test "hyperboloid gear pair compiles to smooth STEP with connectors" {
  let driver = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.5,
      teeth=16,
      mate_teeth=24,
      shaft_angle_deg=35.0,
      contact_length_mm=36.0,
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
  assert_true(step.contains("hyperboloid-gear-m2.5-z16-a35"))
  assert_true(step.contains("hyperboloid-gear-m2.5-z24-a35"))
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
    ),
  )
  let d2 = unwrap_hyp_params(
    @gears.HyperboloidGearParams::new(
      module_mm=2.0,
      teeth=24,
      mate_teeth=16,
      shaft_angle_deg=45.0,
    ),
  )
  assert_true(@gears.hyperboloid_gear_pair(d1, d2) is Err(_))
}

///|
test "hyperboloid captive print-in-place fidget sits flat on z=0 and meshes cleanly across rotation" {
  let p_nom = match @gears.HyperboloidPipParams::new() {
    Ok(p) => p
    Err(e) => abort("expected valid default HyperboloidPipParams, got \{e}")
  }
  assert_true(
    (p_nom.tolerance_mm - @common.DEFAULT_GEAR_TOLERANCE_MM).abs() < 1.0e-12,
  )
  assert_true((p_nom.axle_clearance_mm - 0.3).abs() < 1.0e-12)
  let p_fdm = match @gears.HyperboloidPipParams::new(tolerance_mm=0.3) {
    Ok(p) => p
    Err(e) => abort("expected valid FDM HyperboloidPipParams, got \{e}")
  }
  let l_nom = match @gears.hyperboloid_pip_layout(p_nom) {
    Ok(l) => l
    Err(e) => abort("expected layout, got \{e}")
  }
  let l_fdm = match @gears.hyperboloid_pip_layout(p_fdm) {
    Ok(l) => l
    Err(e) => abort("expected FDM layout, got \{e}")
  }
  assert_true(
    (l_nom.pair.center_distance_mm - l_fdm.pair.center_distance_mm).abs() <
    1.0e-12,
  )
  assert_true(l_fdm.driver.backlash_mm > l_nom.driver.backlash_mm)
  assert_true(l_fdm.driver.addendum_factor < l_nom.driver.addendum_factor)
  // Default 2-micron gear tolerance still keeps full 0.3 mm axle clearance.
  assert_true((l_nom.radial_clearance_mm - 0.3).abs() < 1.0e-12)
  assert_true((l_nom.axial_clearance_mm - 0.375).abs() < 1.0e-12)

  // Verify zero tooth inter-penetration across a full tooth pitch of rotation.
  let d1 = l_fdm.pair.driver
  let d2 = l_fdm.pair.driven
  let sigma = p_fdm.shaft_angle_deg * @math.PI / 180.0
  let b1 = d1.throat_helix_angle_deg * @math.PI / 180.0
  let b2 = d2.throat_helix_angle_deg * @math.PI / 180.0
  let r1 = d1.throat_pitch_radius_mm
  let r2 = d2.throat_pitch_radius_mm
  let a = l_fdm.pair.center_distance_mm
  let ra1 = d1.throat_outer_radius_mm
  let ra2 = d2.throat_outer_radius_mm
  let rr2 = d2.throat_root_radius_mm
  let rb1 = d1.throat_base_radius_mm
  let rb2 = d2.throat_base_radius_mm
  let z1 = d1.teeth.to_double()
  let z2 = d2.teeth.to_double()
  let inv = fn(r : Double, rb : Double) -> Double {
    if r <= rb {
      0.0
    } else {
      let th = Double::sqrt(r / rb * (r / rb) - 1.0)
      th - @math.atan(th)
    }
  }
  let inv_p1 = inv(r1, rb1)
  let inv_p2 = inv(r2, rb2)
  let ht_p1 = @math.PI / (2.0 * z1) -
    l_fdm.driver.backlash_mm / @math.cos(b1) / (2.0 * r1)
  let ht_p2 = @math.PI / (2.0 * z2) -
    l_fdm.driven.backlash_mm / @math.cos(b2) / (2.0 * r2)
  let two_pi = 2.0 * @math.PI
  let pitch2 = two_pi / z2
  let mut min_margin_mm = 999.0
  for rot_idx in 0..<16 {
    let phi1 = two_pi / z1 * rot_idx.to_double() / 16.0
    let phi2 = -phi1 * z1 / z2
    for i in 0..<=20 {
      let u1 = -p_fdm.contact_length_mm * 0.5 +
        p_fdm.contact_length_mm * i.to_double() / 20.0
      let s1 = @gears.hyperboloid_section_scale(d1, u1)
      let th1 = phi1 + @gears.hyperboloid_generatrix_twist_rad(d1, u1)
      for r_frac in [0.5, 1.0] {
        let r_cur = r1 + r_frac * (ra1 - r1)
        let ht1 = ht_p1 + inv_p1 - inv(r_cur, rb1)
        for side in [-1.0, 0.0, 1.0] {
          let x1 = r_cur * s1 * @math.cos(th1 + side * ht1)
          let y1 = r_cur * s1 * @math.sin(th1 + side * ht1)
          let z1_w = u1 * @math.cos(b1)
          let lx2 = x1 - a
          let ly2 = y1 * @math.cos(sigma) + z1_w * @math.sin(sigma)
          let lz2 = -y1 * @math.sin(sigma) + z1_w * @math.cos(sigma)
          let u2 = lz2 / @math.cos(b2)
          if u2.abs() > p_fdm.contact_length_mm * 0.5 {
            continue
          }
          let s2 = @gears.hyperboloid_section_scale(d2, u2)
          let r_pt = Double::sqrt(lx2 * lx2 + ly2 * ly2) / s2
          if r_pt < rr2 || r_pt > ra2 {
            continue
          }
          let ang2 = @math.atan2(ly2, lx2)
          let base2 = @math.PI +
            @math.PI / z2 +
            phi2 +
            @gears.hyperboloid_generatrix_twist_rad(d2, u2)
          let mut rel = (ang2 - base2) % pitch2
          if rel < 0.0 {
            rel = rel + pitch2
          }
          if rel > pitch2 * 0.5 {
            rel = rel - pitch2
          }
          let half_th = ht_p2 + inv_p2 - inv(r_pt, rb2)
          let margin_mm = (rel.abs() - half_th) * r_pt * s2
          if margin_mm < min_margin_mm {
            min_margin_mm = margin_mm
          }
        }
      }
    }
  }
  assert_true(min_margin_mm > 0.05)

  let fidget = match @gears.hyperboloid_pip_fidget(p_fdm) {
    Ok(a) => a
    Err(e) => abort("expected fidget assembly, got \{e}")
  }
  let (_, _, _, _, z0, z1_box) = fidget.bounding_box()
  assert_true(z0.abs() < 1.0e-9)
  assert_true(z1_box > l_fdm.throat_z_mm)
  let step = fidget.to_design().to_step_file()
  assert_true(step.contains("ISO-10303-21;"))
  assert_true(step.contains("B_SPLINE_SURFACE_WITH_KNOTS"))
}
