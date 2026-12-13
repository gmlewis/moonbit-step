///|
test "micro_fissure_centers respects radial margins and keepout circles" {
  // Too thin for a safe fissure -> empty
  assert_eq(micro_fissure_centers(5.0, 7.0).length(), 0)

  // Normal single-ring annulus
  let single = micro_fissure_centers(4.0, 10.0)
  assert_true(single.length() >= 4)
  for c in single {
    let r = (c.0 * c.0 + c.1 * c.1).sqrt()
    assert_true(r > 5.6 && r < 8.4)
  }

  // Keepout circle filters out colliding centers
  let avoid = [(7.0, 0.0, 3.0)]
  let filtered = micro_fissure_centers(4.0, 10.0, avoid_circles=avoid)
  assert_true(filtered.length() < single.length())
  for c in filtered {
    let dx = c.0 - 7.0
    let dy = c.1
    assert_true((dx * dx + dy * dy).sqrt() >= 3.25)
  }
}

///|
test "micro_fissure_loops and micro_fissure_blind_cutters share unified Ø0.5 mm layout" {
  let centers = micro_fissure_centers(6.0, 18.0)
  let loops = micro_fissure_loops(6.0, 18.0)
  assert_eq(loops.length(), centers.length())
  assert_true(loops.length() >= 8)

  let cutters = micro_fissure_blind_cutters(centers, 0.0, 10.0, cap_mm=1.0)
  assert_eq(cutters.length(), centers.length())
  let (_, _, _, _, z0, z1) = cutters[0].bounding_box()
  assert_true((z0 - 1.0).abs() < 1.0e-6)
  assert_true((z1 - 9.0).abs() < 1.0e-6)
}
