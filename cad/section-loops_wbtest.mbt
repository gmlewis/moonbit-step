///|
test "section_loops of an extrusion rejects heights off the solid" {
  let shape = ExtrudedProfile::new(
    [(0.0, 0.0), (10.0, 0.0), (10.0, 4.0), (0.0, 4.0)],
    6.0,
    holes=[[(1.0, 1.0), (2.0, 1.0), (2.0, 2.0), (1.0, 2.0)]],
  )
  let section = shape.section_loops(3.0).unwrap()
  assert_eq(section.outer.length(), 4)
  assert_eq(section.holes.length(), 1)
  assert_true(shape.section_loops(7.0) is Err(_))
  assert_true(shape.section_loops(-0.5) is Err(_))
}

///|
test "section_loops samples arcs inside the true circle" {
  let circle = arc_circle_segments_for_test()
  let shape = ExtrudedArcProfile::new(circle, 2.0).as_shape()
  let section = shape.section_loops(1.0).unwrap()
  let area = polygon_area_2d(section.outer)
  // The polygon stays inside the disc of radius 10.
  assert_true(area < @math.PI * 100.0)
  // ... but within the chord tolerance band of it.
  assert_true(area > @math.PI * (10.0 - 0.005) * (10.0 - 0.005) - 0.05)
  for p in section.outer {
    assert_true(p.0 * p.0 + p.1 * p.1 <= 100.0 + 1.0e-9)
  }
}

///|
test "section_loops of a sweep turns with the frame" {
  // A triangle in the XZ plane swept along +Y while the frame turns 0.2 rad
  // per millimetre: the same construction the herringbone gears use.
  // `straight_outline=false` makes the outer boundary follow the frame, as
  // the herringbone gear builders request.
  let profile = SweepProfile::new(
    [(6.0, 0.0, 0.0), (0.0, 0.0, 2.0), (0.0, 0.0, -2.0)],
    normal_dir=(0.0, 1.0, 0.0),
    right_dir=(1.0, 0.0, 0.0),
  )
  let path_points = [0.0, 1.0, 2.0, 3.0].map(fn(y) { (0.0, y, 0.0) })
  let normals = [0.0, 1.0, 2.0, 3.0].map(fn(k) {
    let a = 0.2 * k
    (@math.cos(a), 0.0, @math.sin(a))
  })
  let shape = SweptProfile::new(
    path={
      points: path_points,
      normals,
      tangents: path_points.map(fn(_) { (0.0, 1.0, 0.0) }),
    },
    profile~,
    straight_outline=false,
    smooth_sides=true,
  )
  let section = shape.section_loops(2.5).unwrap()
  // Frame angle at 2.5 mm is 0.5 rad.
  let phi = 0.5
  let tip = section.outer[0]
  assert_true((tip.0 - 6.0 * @math.cos(phi)).abs() < 1.0e-9)
  assert_true((tip.1 - 6.0 * @math.sin(phi)).abs() < 1.0e-9)
  // World position of that vertex in the shape's local frame.
  let world = section.point_at(tip)
  let expected = (6.0 * @math.sin(phi), 2.5, -6.0 * @math.cos(phi))
  assert_true((world.0 - expected.0).abs() < 1.0e-9)
  assert_true((world.1 - expected.1).abs() < 1.0e-9)
  assert_true((world.2 - expected.2).abs() < 1.0e-9)
}

///|
/// A counter-clockwise circle of radius 10 built from four quarter arcs.
fn arc_circle_segments_for_test() -> Array[ProfileSegment] {
  let c = (0.0, 0.0)
  [
    SegmentArc((10.0, 0.0), (0.0, 10.0), c),
    SegmentArc((0.0, 10.0), (-10.0, 0.0), c),
    SegmentArc((-10.0, 0.0), (0.0, -10.0), c),
    SegmentArc((0.0, -10.0), (10.0, 0.0), c),
  ]
}

///|

///|
