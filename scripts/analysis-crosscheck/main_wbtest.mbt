///|
test "matrix has 26 representative parts" {
  let m = build_matrix()
  assert_eq(m.length(), 26)
  assert_eq(m[0].name, "ISO4762-M4x20-detailed")
  assert_eq(m[25].name, "frame-300x200x300")
}

///|
test "parse_last_json extracts trailing JSON" {
  let raw = "building...\n{\"solids\": 2, \"ok\": true}\n"
  let j = parse_last_json(raw).unwrap()
  assert_eq(json_as_int(json_get(j, "solids")), 2)
  assert_true(json_as_bool(json_get(j, "ok")))
}

///|
test "analyze_step_features counts solids and surfaces" {
  let step = "#1=PLANE('',#2);\n#2=CYLINDRICAL_SURFACE('',#3,5.0);\n#3=MANIFOLD_SOLID_BREP('',#4);\n"
  let feat = analyze_step_features(step)
  assert_eq(feat.solids, 1)
  assert_eq(feat.surface_counts.get("plane").unwrap_or(0), 1)
  assert_eq(feat.surface_counts.get("cylinder").unwrap_or(0), 1)
}

///|
test "section_at computes square cross-section area and perimeter" {
  // Unit cube [0,1]x[0,1]x[0,1] lateral faces (outward normals)
  let tris : Array[Tri] = [
    // x = 0 face (normal -x)
    ((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 1.0, 1.0)),
    ((0.0, 0.0, 0.0), (0.0, 1.0, 1.0), (0.0, 1.0, 0.0)),
    // x = 1 face (normal +x)
    ((1.0, 0.0, 0.0), (1.0, 1.0, 0.0), (1.0, 1.0, 1.0)),
    ((1.0, 0.0, 0.0), (1.0, 1.0, 1.0), (1.0, 0.0, 1.0)),
    // y = 0 face (normal -y)
    ((0.0, 0.0, 0.0), (1.0, 0.0, 0.0), (1.0, 0.0, 1.0)),
    ((0.0, 0.0, 0.0), (1.0, 0.0, 1.0), (0.0, 0.0, 1.0)),
    // y = 1 face (normal +y)
    ((0.0, 1.0, 0.0), (0.0, 1.0, 1.0), (1.0, 1.0, 1.0)),
    ((0.0, 1.0, 0.0), (1.0, 1.0, 1.0), (1.0, 1.0, 0.0)),
  ]
  let sec = section_at(tris, 0.5)
  assert_true(close(sec.area_mm2, 1.0, 1.0e-6))
  assert_true(close(sec.perimeter_mm, 4.0, 1.0e-6))
  assert_true(close(sec.x_extent_mm, 1.0, 1.0e-6))
  assert_true(close(sec.y_extent_mm, 1.0, 1.0e-6))
}
