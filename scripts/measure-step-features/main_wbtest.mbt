///|
test "analyze_text parses solids, faces, cones, cylinders, and vertex rings" {
  let step =
    #|ISO-10303-21;
    #|DATA;
    #|#1 = MANIFOLD_SOLID_BREP('part', #2);
    #|#10 = ADVANCED_FACE('', (#11), #20, .T.);
    #|#11 = ADVANCED_FACE('', (#12), #21, .T.);
    #|#20 = CYLINDRICAL_SURFACE('', #30, 2.5);
    #|#21 = CONICAL_SURFACE('', #30, 2.5, 0.7853981633974483);
    #|#22 = PLANE('', #30);
    #|#40 = CARTESIAN_POINT('', (2.5, 0.0, 0.0));
    #|#41 = CARTESIAN_POINT('', (0.0, 2.5, 0.0));
    #|#42 = CARTESIAN_POINT('', (-2.5, 0.0, 0.0));
    #|#43 = CARTESIAN_POINT('', (0.0, -2.5, 0.0));
    #|#50 = VERTEX_POINT('', #40);
    #|#51 = VERTEX_POINT('', #41);
    #|#52 = VERTEX_POINT('', #42);
    #|#53 = VERTEX_POINT('', #43);
    #|ENDSEC;
    #|END-ISO-10303-21;
    #|
  let r = analyze_text("test.step", step)
  assert_eq(r.solids, 1)
  assert_eq(r.advanced_faces, 2)
  assert_eq(r.angle_unit, "radian")
  assert_eq(r.cylinders.length(), 1)
  assert_eq(r.cones.length(), 1)
  assert_eq(r.vertex_count, 4)
  assert_eq(r.vertex_rings, [(0.0, 2.5, 4)])
  assert_eq(r.vertex_radius_clusters, [(2.5, 4)])
  match r.cones[0].semi_angle_deg {
    Some(deg) => assert_true((deg - 45.0).abs() < 1.0e-6)
    None => fail("expected cone semi_angle_deg")
  }
}

///|
test "split_args respects nested parentheses and strings" {
  let parts = split_args("'a,b', (1.0, 2.0, 3.0), 4.5")
  assert_eq(parts, ["'a,b'", "(1.0, 2.0, 3.0)", "4.5"])
}
