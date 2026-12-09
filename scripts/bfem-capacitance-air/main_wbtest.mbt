///|
test "segment_distance_m parallel and skew segments" {
  let d_par = segment_distance_m(
    { x: 0.0, y: 0.0, z: 0.0, },
    { x: 1.0, y: 0.0, z: 0.0, },
    { x: 0.0, y: 2.0, z: 0.0, },
    { x: 1.0, y: 2.0, z: 0.0, },
  )
  assert_true((d_par - 2.0).abs() < 1.0e-12)

  let d_skew = segment_distance_m(
    { x: 0.0, y: 0.0, z: 0.0, },
    { x: 1.0, y: 0.0, z: 0.0, },
    { x: 0.5, y: -1.0, z: 3.0, },
    { x: 0.5, y: 1.0, z: 3.0, },
  )
  assert_true((d_skew - 3.0).abs() < 1.0e-12)
}

///|
test "estimate_ceff_air computes capacitance for two parallel legs" {
  // U-shaped path: leg 0 goes (0,0,0)->(10mm,0,0), bridge goes (10mm,0,0)->(10mm,1.2mm,0),
  // leg 2 goes (10mm,1.2mm,0)->(0,1.2mm,0).
  let json =
    #|{
    #|  "schema": "bfem:conductor-network:v1",
    #|  "params": {"wireWidth_mm": 1.0},
    #|  "paths": [
    #|    {
    #|      "name": "u",
    #|      "points": [[0.0, 0.0, 0.0], [10.0, 0.0, 0.0], [10.0, 1.2, 0.0], [0.0, 1.2, 0.0]]
    #|    }
    #|  ]
    #|}
  let (pts, w_m) = load_series_from_json(json)
  let (segs, total) = build_segments(pts)
  assert_eq(segs.length(), 3)
  assert_true((total - 0.0212).abs() < 1.0e-12)
  let (ceff, pairs) = estimate_ceff_air(segs, w_m, 0.005, 1, 0.95, 0.35)
  assert_eq(pairs, 1)
  assert_true(ceff > 0.0)
}
