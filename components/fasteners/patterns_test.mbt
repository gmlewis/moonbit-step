///|
test "fastener pattern standard drill diameters match ISO / 3D-print specs" {
  assert_true(
    (@fasteners.heat_set_insert_pilot_diam_mm(@standards.M3) - 4.4).abs() <
    1.0e-9,
  )
  assert_true(
    (@fasteners.metric_clearance_hole_diam_mm(@standards.M3) - 3.4).abs() <
    1.0e-9,
  )
  assert_true(
    (@fasteners.metric_clearance_hole_diam_mm(@standards.M4) - 4.5).abs() <
    1.0e-9,
  )
  assert_true(
    (@fasteners.metric_tap_drill_diam_mm(@standards.M3) - 2.5).abs() < 1.0e-9,
  )
  assert_true(
    (@fasteners.metric_tap_drill_diam_mm(@standards.M4) - 3.3).abs() < 1.0e-9,

    //
  )
}

///|
test "pattern mate_connectors generate accurately positioned contact-plane mates" {
  let inserts = @fasteners.HeatSetInsertPattern::rect(
    @standards.M3,
    width_mm=32.0,
    height_mm=32.0,
    depth_mm=6.0,
  )
  let ins_mates = inserts.mate_connectors(z_mm=10.0)
  assert_eq(ins_mates.length(), 4)
  assert_eq(ins_mates[0].name, "insert_0")
  assert_eq(ins_mates[0].diameter_mm, Some(4.4))
  assert_eq(ins_mates[0].depth_mm, Some(6.0))

  let bolts = @fasteners.BoltCirclePattern::ring(
    @standards.M4,
    count=6,
    bolt_circle_diam_mm=34.0,
  )
  let bolt_mates = bolts.mate_connectors(z_mm=8.0, depth_mm=8.0)
  assert_eq(bolt_mates.length(), 6)
  assert_eq(bolt_mates[0].diameter_mm, Some(4.5))

  let dowels = @fasteners.DowelPinPattern::ring(
    pin_diam_mm=8.0,
    count=4,
    bolt_circle_diam_mm=38.0,
  )
  let dowel_mates = dowels.mate_connectors(z_mm=0.0)
  assert_eq(dowel_mates.length(), 4)
  assert_eq(dowel_mates[0].diameter_mm, Some(8.1))

  let p = @fasteners.AxialSnapPinParams::new().unwrap()
  let snap = @fasteners.AxialSnapFit::ring(p, count=3, bolt_circle_diam_mm=20.0)
  let m_mates = snap.male_connectors(z_mm=7.0)
  let f_mates = snap.female_connectors(z_mm=0.0)
  assert_eq(m_mates.length(), 3)
  assert_eq(f_mates.length(), 3)
  assert_eq(m_mates[0].axis, (0.0, 0.0, 1.0))
  assert_eq(f_mates[0].axis, (0.0, 0.0, -1.0))
}
