///|
fn skp_area(pts : Array[(Double, Double)]) -> Double {
  @cad.polygon_area_2d(pts)
}

///|
fn skp_bbox(pts : Array[(Double, Double)]) -> (Double, Double, Double, Double) {
  let mut x0 = pts[0].0
  let mut y0 = pts[0].1
  let mut x1 = pts[0].0
  let mut y1 = pts[0].1
  for p in pts {
    if p.0 < x0 {
      x0 = p.0
    }
    if p.1 < y0 {
      y0 = p.1
    }
    if p.0 > x1 {
      x1 = p.0
    }
    if p.1 > y1 {
      y1 = p.1
    }
  }

  //
  (x0, y0, x1, y1)
}

///|
test "curved_arm bulges to the left by default and keeps an arc profile" {
  let arm = @cad.Sketch2D::curved_arm((0.0, 0.0), (40.0, 0.0), 8.0, 12.0)
  assert_true(skp_area(arm.outer) > 0.0)
  let (x0, y0, x1, y1) = skp_bbox(arm.outer)
  assert_true(y1 > 8.0) // bulges upward
  assert_true(y0 < 0.0) // cap dipped below chord
  assert_true(x0 < 0.1 && x1 > 39.9)
  // Contains both endpoints (caps are part of the outline).
  assert_true(arm.contains_point((0.0, 0.0)))
  assert_true(arm.contains_point((40.0, 0.0)))
}

///|
test "curved_arm with zero bulge is a stadium link" {
  let arm = @cad.Sketch2D::curved_arm((0.0, 0.0), (40.0, 0.0), 0.0, 12.0)
  // Polygon-approximated caps lose a little area to chord error.
  let expected = 40.0 * 12.0 + @math.PI * 36.0
  assert_true((skp_area(arm.outer) - expected).abs() < 2.0)
}

///|
test "curved_arm sign of bulge flips the side, area is invariant" {
  let up = @cad.Sketch2D::curved_arm((0.0, 0.0), (40.0, 0.0), 8.0, 12.0)
  let down = @cad.Sketch2D::curved_arm((0.0, 0.0), (40.0, 0.0), -8.0, 12.0)
  assert_true((skp_area(up.outer) - skp_area(down.outer)).abs() < 1.0e-6)
  let (_, _, _, up_max) = skp_bbox(up.outer)
  let (_, dn_min, _, _) = skp_bbox(down.outer)
  assert_true(up_max > 8.0)
  assert_true(dn_min < -8.0)
}

///|
test "clevis_fork outline: slot void, cheek solid, tip solid" {
  let fork = @cad.Sketch2D::clevis_fork(24.0, 10.0, 14.0)
  assert_true(fork.outer.length() > 0)
  assert_true(skp_area(fork.outer) > 0.0)
  // Slot is open at the base.
  assert_true(!fork.contains_point((0.0, 2.0)))
  assert_true(!fork.contains_point((0.0, 12.0))) // 12 < boss_diam, inside slot
  // Cheeks are solid.
  assert_true(fork.contains_point((9.0, 2.0)))
  assert_true(fork.contains_point((-9.0, 6.0)))
  // The bridge above the slot arc (y=16) is still slot void; above it is solid.
  assert_true(!fork.contains_point((0.0, 16.0)))
  assert_true(fork.contains_point((0.0, 23.0)))
  let (x0, y0, x1, y1) = skp_bbox(fork.outer)
  assert_true((x1 - x0 - 24.0).abs() < 1.0e-9)
  assert_true(y0.abs() < 1.0e-9)
  assert_true(y1 > 14.0)
}

///|
test "clevis_fork tip_radius grows the tip" {
  let base = @cad.Sketch2D::clevis_fork(24.0, 10.0, 14.0)
  let tall = @cad.Sketch2D::clevis_fork(24.0, 10.0, 14.0, tip_radius=18.0)
  assert_true(skp_area(tall.outer) > skp_area(base.outer))
  let (_, _, _, base_top) = skp_bbox(base.outer)
  let (_, _, _, tall_top) = skp_bbox(tall.outer)
  assert_true(tall_top > base_top)
}

///|
test "truss_cutout yields one clockwise pocket per interior web plus one" {
  let holes = @cad.truss_cutout(120.0, 40.0, webs=2)
  assert_eq(holes.length(), 3)
  for hole in holes {
    assert_true(skp_area(hole) < 0.0) // holes are wound clockwise
    let (_, y0, _, y1) = skp_bbox(hole)
    assert_true(y0 >= -12.0 - 1.0e-9 && y1 <= 12.0 + 1.0e-9) // 0.6 * 40 = 24 tall
  }
  let webs0 = @cad.truss_cutout(120.0, 40.0, webs=0)
  assert_eq(webs0.length(), 1)
}

///|
test "truss pockets integrate with with_holes and contain clear material" {
  let holes = @cad.truss_cutout(120.0, 40.0, webs=2)
  let panel = @cad.Sketch2D::rect(120.0, 40.0).with_holes(holes)
  assert_eq(panel.holes.length(), 3)
  // Pocket centers are void...
  let pitch = 120.0 / 4.0
  for k in 0..<3 {
    let cx = -60.0 + pitch * (k.to_double() + 1.0)
    assert_true(!panel.contains_point((cx, 0.0)))
  }
  // ...but the ribs between them and the rim stay solid.
  assert_true(panel.contains_point((-60.0 + pitch * 1.5, 0.0)))
  assert_true(panel.contains_point((58.0, 0.0)))
  // Holes were normalized to clockwise.
  for hole in panel.holes {
    assert_true(skp_area(hole) < 0.0)
  }
}

///|
test "offset_2d grows and shrinks a rectangle symmetrically" {
  let grown = @cad.Sketch2D::rect(20.0, 10.0).offset_2d(2.0)
  let shrunk = @cad.Sketch2D::rect(20.0, 10.0).offset_2d(-2.0)
  assert_true((skp_area(grown.outer) - 24.0 * 14.0).abs() < 1.0e-6)
  assert_true((skp_area(shrunk.outer) - 16.0 * 6.0).abs() < 1.0e-6)
  assert_true(skp_area(grown.outer) > 0.0)
  assert_true(skp_area(shrunk.outer) > 0.0)
}

///|
test "offset_2d grows holes inward and shrinks them outward" {
  let sketch = @cad.Sketch2D::rect(100.0, 100.0).with_hole_circle(
    0.0,
    0.0,
    diam=12.0,
    segs=48,
  )
  let grown = sketch.offset_2d(-2.0) // negative delta grows holes, shrinks outer
  let shrunk = sketch.offset_2d(2.0)
  fn hole_area(s : @cad.Sketch2D) -> Double {
    let mut a = 0.0
    for h in s.holes {
      a = a + skp_area(h).abs()
    }
    a
  }
  let base = hole_area(sketch)
  assert_true(hole_area(grown) > base)
  assert_true(hole_area(shrunk) < base)
  // Outer area moves the other way.
  assert_true(skp_area(grown.outer) < skp_area(sketch.outer))
  assert_true(skp_area(shrunk.outer) > skp_area(sketch.outer))
}

///|
test "offset_2d keeps outer CCW and holes CW" {
  let sketch = @cad.Sketch2D::rect(60.0, 40.0).with_hole_circle(
    0.0,
    0.0,
    diam=10.0,
  )
  let offset = sketch.offset_2d(-3.0)
  assert_true(skp_area(offset.outer) > 0.0)
  for hole in offset.holes {
    assert_true(skp_area(hole) < 0.0)
  }
}

///|
test "offset_2d miter joins hold on rectangles, arc joins on sharp spikes" {
  // A very sharp spike forces the round-join fallback for small miter limits.
  let spike = @cad.Sketch2D::polygon([(0.0, 0.0), (6.0, 0.0), (3.0, 50.0)])
  let mitered = spike.offset_2d(1.0, miter_limit=100.0)
  let rounded = spike.offset_2d(1.0, miter_limit=1.1, arc_segs=8)
  assert_true(skp_area(mitered.outer) > 0.0)
  assert_true(skp_area(rounded.outer) > 0.0)
  // Round join emits extra points around the apex; boundary stays closed & CCW.
  assert_true(skp_area(rounded.outer) < skp_area(mitered.outer) + 1.0)
  assert_true(rounded.outer.length() > mitered.outer.length())
}

///|
test "offset_2d drops holes that collapse, and emptying the outer loop" {
  let small_hole = @cad.Sketch2D::rect(50.0, 50.0).with_hole_circle(
    0.0,
    0.0,
    diam=4.0,
  )
  let offset = small_hole.offset_2d(3.0)
  assert_eq(offset.holes.length(), 0)
  let vanished = @cad.Sketch2D::rect(10.0, 10.0).offset_2d(-6.0)
  assert_eq(vanished.outer.length(), 0)
}

///|
test "offset_2d on truss pockets shrinks each pocket" {
  let panel = @cad.Sketch2D::rect(120.0, 40.0).with_holes(
    @cad.truss_cutout(120.0, 40.0, webs=2),
  )
  let offset = panel.offset_2d(1.5)
  fn total_hole_area(s : @cad.Sketch2D) -> Double {
    s.holes.fold(init=0.0, fn(acc, h) { acc + skp_area(h).abs() })
  }
  assert_true(total_hole_area(offset) < total_hole_area(panel))
  assert_true(skp_area(offset.outer) > skp_area(panel.outer))
}

///|
test "contains_point respects holes and bounds" {
  let sketch = @cad.Sketch2D::rect(40.0, 20.0).with_hole_circle(
    0.0,
    0.0,
    diam=8.0,
  )
  assert_true(sketch.contains_point((15.0, 0.0)))
  assert_true(!sketch.contains_point((0.0, 0.0)))
  assert_true(!sketch.contains_point((30.0, 0.0)))
}
