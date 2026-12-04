///|
fn arc_count_sub(haystack : String, needle : String) -> Int32 {
  haystack.split(needle).collect().length() - 1
}

///|
fn keyed_test_profile() -> Array[ProfileSegment] {
  let radius = 5.0
  let hw = 1.5
  let y_top = Double::sqrt(radius * radius - hw * hw)
  let y_bottom = radius - 1.5
  [
    SegmentArc((-hw, y_top), (0.0, -radius), (0.0, 0.0)),
    SegmentArc((0.0, -radius), (hw, y_top), (0.0, 0.0)),
    SegmentLine((hw, y_top), (hw, y_bottom)),
    SegmentLine((hw, y_bottom), (-hw, y_bottom)),
    SegmentLine((-hw, y_bottom), (-hw, y_top)),

    //
  ]
}

///|
test "arc profile has analytic cylinder faces and exact volume" {
  let profile = ExtrudedArcProfile::new(keyed_test_profile(), 40.0)
  assert_true(profile.validate())
  let shape = profile.as_shape()
  let inventory = shape.surface_inventory()
  assert_eq(inventory.plane, 5)
  assert_eq(inventory.cylinder, 2)
  assert_eq(inventory.cone, 0)
  let volume = match shape.analysis_volume() {
    Ok(v) => v
    Err(e) => abort(e.message())
  }
  assert_true((volume - 2970.718239149312).abs() < TEST_VALUE_EPS)
  let centroid = match shape.analysis_centroid() {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  assert_true(centroid.0.abs() < TEST_LENGTH_EPS)
  // The keyway removes material on +Y, so the centroid drops below the axis.
  assert_true((centroid.1 + 0.2423656308133004).abs() < TEST_VALUE_EPS)
  assert_true((centroid.2 - 20.0).abs() < TEST_LENGTH_EPS)
  let section = match shape.section_at_local(5.0) {
    Ok(s) => s
    Err(e) => abort(e.message())
  }
  assert_true((section.area_mm2 - 74.2679559787328).abs() < TEST_VALUE_EPS)
  assert_true((section.perimeter_mm - 33.90839200991341).abs() < TEST_VALUE_EPS)
  assert_true((section.outer_radius_mm - 5.0).abs() < TEST_LENGTH_EPS)
}

///|
fn holed_test_profile() -> (Array[ProfileSegment], Array[ProfileSegment]) {
  let outer : Array[ProfileSegment] = [
    SegmentLine((5.0, -5.0), (5.0, 5.0)),
    SegmentLine((5.0, 5.0), (-5.0, 5.0)),
    SegmentLine((-5.0, 5.0), (-5.0, -5.0)),
    SegmentLine((-5.0, -5.0), (5.0, -5.0)),
  ]
  let hole : Array[ProfileSegment] = [
    SegmentArc((2.0, 0.0), (0.0, 2.0), (0.0, 0.0)),
    SegmentArc((0.0, 2.0), (-2.0, 0.0), (0.0, 0.0)),
    SegmentArc((-2.0, 0.0), (0.0, -2.0), (0.0, 0.0)),
    SegmentArc((0.0, -2.0), (2.0, 0.0), (0.0, 0.0)),
  ]

  //
  (outer, hole)
}

///|
test "arc profile supports analytic inner loops" {
  let (outer, hole) = holed_test_profile()
  let profile = ExtrudedArcProfile::new(outer, 10.0, holes=[hole])
  assert_true(profile.validate())
  let shape = profile.as_shape()
  let inventory = shape.surface_inventory()
  assert_eq(inventory.plane, 6)
  assert_eq(inventory.cylinder, 4)
  let volume = match shape.analysis_volume() {
    Ok(v) => v
    Err(e) => abort(e.message())
  }
  assert_true((volume - (100.0 - 4.0 * @math.PI) * 10.0).abs() < TEST_VALUE_EPS)
  let section = match shape.section_at_local(5.0) {
    Ok(s) => s
    Err(e) => abort(e.message())
  }
  assert_true(
    (section.area_mm2 - (100.0 - 4.0 * @math.PI)).abs() < TEST_VALUE_EPS,
  )
  assert_true(
    (section.perimeter_mm - (40.0 + 4.0 * @math.PI)).abs() < TEST_VALUE_EPS,
  )
  assert_true((section.inner_radius_mm - 2.0).abs() < TEST_LENGTH_EPS)
}

///|
test "arc profile with an inner loop compiles one closed solid" {
  let (outer, hole) = holed_test_profile()
  let profile = ExtrudedArcProfile::new(outer, 10.0, holes=[hole])
  let step = Design::new(name="holed")
    .add(profile.as_shape().with_name("holed"))
    .to_step_file()
  // The full circular hole is emitted as one analytic cylinder with a single
  // seam: four outer side planes + two cap planes + one hole cylinder.
  assert_eq(arc_count_sub(step, "ADVANCED_FACE("), 7)
  assert_eq(arc_count_sub(step, "PLANE("), 6)
  assert_eq(arc_count_sub(step, "CYLINDRICAL_SURFACE("), 1)
  assert_eq(arc_count_sub(step, "CLOSED_SHELL("), 1)
}

///|
test "arc profile compiles to one closed solid with two cylinders" {
  let profile = ExtrudedArcProfile::new(keyed_test_profile(), 40.0)
  let step = Design::new(name="keyed")
    .add(profile.as_shape().with_name("keyed"))
    .to_step_file()
  assert_eq(arc_count_sub(step, "ADVANCED_FACE("), 7)
  assert_eq(arc_count_sub(step, "PLANE("), 5)
  assert_eq(arc_count_sub(step, "CYLINDRICAL_SURFACE("), 2)
  assert_eq(arc_count_sub(step, "CLOSED_SHELL("), 1)
  assert_eq(arc_count_sub(step, "MANIFOLD_SOLID_BREP("), 1)
}

///|
fn concave_corner_profile() -> Array[ProfileSegment] {
  // A 20 x 20 square with a concave quarter-circle (r = 10) cut from one
  // corner. The arc is traversed clockwise on the counter-clockwise boundary.
  [
    SegmentLine((0.0, 0.0), (20.0, 0.0)),
    SegmentLine((20.0, 0.0), (20.0, 10.0)),
    SegmentArc((20.0, 10.0), (10.0, 20.0), (20.0, 20.0)),
    SegmentLine((10.0, 20.0), (0.0, 20.0)),
    SegmentLine((0.0, 20.0), (0.0, 0.0)),

    //
  ]
}

///|
test "arc profile supports a concave minor arc as one cylinder" {
  let profile = ExtrudedArcProfile::new(concave_corner_profile(), 5.0)
  assert_true(profile.validate())
  let shape = profile.as_shape()
  let inventory = shape.surface_inventory()
  assert_eq(inventory.plane, 6)
  assert_eq(inventory.cylinder, 1)
  let volume = match shape.analysis_volume() {
    Ok(v) => v
    Err(e) => abort(e.message())
  }
  // 400 - 25*pi square millimetres, 5 mm long.
  assert_true((volume - (400.0 - 25.0 * @math.PI) * 5.0).abs() < TEST_VALUE_EPS)
  let section = match shape.section_at_local(2.5) {
    Ok(s) => s
    Err(e) => abort(e.message())
  }
  assert_true(
    (section.area_mm2 - (400.0 - 25.0 * @math.PI)).abs() < TEST_VALUE_EPS,
  )
  assert_true(
    (section.perimeter_mm - (60.0 + 5.0 * @math.PI)).abs() < TEST_VALUE_EPS,
  )
  let step = Design::new(name="concave")
    .add(profile.as_shape().with_name("concave"))
    .to_step_file()
  assert_eq(arc_count_sub(step, "ADVANCED_FACE("), 7)
  assert_eq(arc_count_sub(step, "PLANE("), 6)
  assert_eq(arc_count_sub(step, "CYLINDRICAL_SURFACE("), 1)
  assert_eq(arc_count_sub(step, "CLOSED_SHELL("), 1)
}

///|
fn arc_test_square() -> Array[ProfileSegment] {
  [
    SegmentLine((-5.0, -5.0), (5.0, -5.0)),
    SegmentLine((5.0, -5.0), (5.0, 5.0)),
    SegmentLine((5.0, 5.0), (-5.0, 5.0)),
    SegmentLine((-5.0, 5.0), (-5.0, -5.0)),

    //
  ]
}

///|
fn arc_test_circle(
  cx : Double,
  cy : Double,
  r : Double,
) -> Array[ProfileSegment] {
  [
    SegmentArc((cx + r, cy), (cx, cy + r), (cx, cy)),
    SegmentArc((cx, cy + r), (cx - r, cy), (cx, cy)),
    SegmentArc((cx - r, cy), (cx, cy - r), (cx, cy)),
    SegmentArc((cx, cy - r), (cx + r, cy), (cx, cy)),

    //
  ]
}

///|
test "arc profile hole containment and minimum wall" {
  let good = ExtrudedArcProfile::new(arc_test_square(), 3.0, holes=[
    arc_test_circle(0.0, 0.0, 1.0),
  ])
  assert_true(good.validate())
  assert_true((good.min_hole_wall_mm() - 4.0).abs() < 0.1)

  //
  // A hole that breaks through the outer edge is not a valid profile.
  let broken = ExtrudedArcProfile::new(arc_test_square(), 3.0, holes=[
    arc_test_circle(5.0, 0.0, 1.0),
  ])
  assert_false(broken.holes_contained())
  assert_false(broken.validate())

  //
  // Two overlapping holes are rejected as well.
  let overlapped = ExtrudedArcProfile::new(arc_test_square(), 3.0, holes=[
    arc_test_circle(-1.0, 0.0, 1.5),
    arc_test_circle(1.0, 0.0, 1.5),
  ])
  assert_false(overlapped.holes_contained())

  //
  // A hole near the edge reports a thin wall.
  let thin = ExtrudedArcProfile::new(arc_test_square(), 3.0, holes=[
    arc_test_circle(3.5, 0.0, 1.0),
  ])
  assert_true(thin.validate())
  assert_true((thin.min_hole_wall_mm() - 0.5).abs() < 0.1)
  assert_eq(
    ExtrudedArcProfile::new(arc_test_square(), 3.0).min_hole_wall_mm(),
    1.0 / 0.0,
  )

  //
  // Per-hole geometry.
  let info = good.hole_info()
  assert_eq(info.length(), 1)
  assert_true(info[0].center_mm.0.abs() < 1.0e-6)
  assert_true(info[0].center_mm.1.abs() < 1.0e-6)
  assert_true((info[0].outer_radius_mm - 1.0).abs() < 0.01)
  assert_true((info[0].inner_radius_mm - 1.0).abs() < 0.01)
  assert_true((info[0].wall_mm - 4.0).abs() < 0.1)
}
