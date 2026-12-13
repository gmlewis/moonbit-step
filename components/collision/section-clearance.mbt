///|
/// A point of a section loop.
type ScPt = @cad.Vec2

///|
/// Bounds `(xmin, ymin, xmax, ymax)` of one loop.
type ScBox = (Double, Double, Double, Double)

///|
fn sc_bbox(pts : Array[ScPt]) -> ScBox {
  let first = pts[0]
  let mut x0 = first.0
  let mut y0 = first.1
  let mut x1 = first.0
  let mut y1 = first.1
  for p in pts {
    if p.0 < x0 {
      x0 = p.0
    }
    if p.0 > x1 {
      x1 = p.0
    }
    if p.1 < y0 {
      y0 = p.1
    }
    if p.1 > y1 {
      y1 = p.1
    }
  }
  (x0, y0, x1, y1)
}

///|
fn sc_seg_box(a : ScPt, b : ScPt) -> ScBox {
  let x0 = if a.0 < b.0 { a.0 } else { b.0 }
  let y0 = if a.1 < b.1 { a.1 } else { b.1 }
  let x1 = if a.0 < b.0 { b.0 } else { a.0 }
  let y1 = if a.1 < b.1 { b.1 } else { a.1 }
  (x0, y0, x1, y1)
}

///|
fn sc_touch(a : ScBox, b : ScBox, margin : Double) -> Bool {
  a.0 <= b.2 + margin &&
  b.0 <= a.2 + margin &&
  a.1 <= b.3 + margin &&
  b.1 <= a.3 + margin
}

///|
/// Bounding box `(xmin, ymin, xmax, ymax)` around every loop of `section`.
pub fn section_bounds(section : @common.LayerSection) -> ScBox {
  let outer = sc_bbox(section.outer)
  let mut x0 = outer.0
  let mut y0 = outer.1
  let mut x1 = outer.2
  let mut y1 = outer.3
  for h in section.holes {
    let b = sc_bbox(h)
    if b.0 < x0 {
      x0 = b.0
    }
    if b.1 < y0 {
      y0 = b.1
    }
    if b.2 > x1 {
      x1 = b.2
    }
    if b.3 > y1 {
      y1 = b.3
    }
  }
  (x0, y0, x1, y1)
}

///|
fn sc_pt_seg_dist(p : ScPt, a : ScPt, b : ScPt) -> Double {
  let dx = b.0 - a.0
  let dy = b.1 - a.1
  let len2 = dx * dx + dy * dy
  let t = if len2 <= 0.0 {
    0.0
  } else {
    let raw = ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len2
    if raw < 0.0 {
      0.0
    } else if raw > 1.0 {
      1.0
    } else {
      raw
    }
  }
  let ex = p.0 - (a.0 + t * dx)
  let ey = p.1 - (a.1 + t * dy)
  Double::sqrt(ex * ex + ey * ey)
}

///|
fn sc_seg_dist(a : ScPt, b : ScPt, c : ScPt, d : ScPt) -> Double {
  let d1 = sc_pt_seg_dist(a, c, d)
  let d2 = sc_pt_seg_dist(b, c, d)
  let d3 = sc_pt_seg_dist(c, a, b)
  let d4 = sc_pt_seg_dist(d, a, b)
  d1.min(d2).min(d3).min(d4)
}

///|
fn sc_orient(a : ScPt, b : ScPt, c : ScPt) -> Double {
  (b.0 - a.0) * (c.1 - a.1) - (b.1 - a.1) * (c.0 - a.0)
}

///|
fn sc_crosses(a : ScPt, b : ScPt, c : ScPt, d : ScPt) -> Bool {
  let eps = 1.0e-9
  let o1 = sc_orient(a, b, c)
  let o2 = sc_orient(a, b, d)
  let o3 = sc_orient(c, d, a)
  let o4 = sc_orient(c, d, b)
  ((o1 > eps && o2 < -eps) || (o1 < -eps && o2 > eps)) &&
  ((o3 > eps && o4 < -eps) || (o3 < -eps && o4 > eps))
}

///|
fn sc_inside(pt : ScPt, pts : Array[ScPt]) -> Bool {
  let n = pts.length()
  let mut inside = false
  let mut j = n - 1
  for i in 0..<n {
    let (xi, yi) = pts[i]
    let (xj, yj) = pts[j]
    if (yi > pt.1) != (yj > pt.1) {
      let x_int = (xj - xi) * (pt.1 - yi) / (yj - yi) + xi
      if pt.0 < x_int {
        inside = !inside
      }
    }
    j = i
  }
  inside
}

///|
fn sc_dist_to_loops(pt : ScPt, loops : Array[Array[ScPt]]) -> Double {
  let mut best = 1.0e30
  for pts in loops {
    let n = pts.length()
    for i in 0..<n {
      let d = sc_pt_seg_dist(pt, pts[i], pts[(i + 1) % n])
      if d < best {
        best = d
      }
    }
  }
  best
}

///|
/// How deep `pt` lies inside the material of `section`; `None` when outside.
fn sc_depth_in(pt : ScPt, section : @common.LayerSection) -> Double? {
  if !sc_inside(pt, section.outer) {
    return None
  }
  for h in section.holes {
    if sc_inside(pt, h) {
      return None
    }
  }
  Some(sc_dist_to_loops(pt, [section.outer, ..section.holes]))
}

///|
fn sc_min_dist(a : Array[ScPt], b : Array[ScPt]) -> Double {
  let b_box = sc_bbox(b)
  let mut best = 1.0e30
  let n = a.length()
  let m = b.length()
  for i in 0..<n {
    let a0 = a[i]
    let a1 = a[(i + 1) % n]
    let s_box = sc_seg_box(a0, a1)
    if !sc_touch(s_box, b_box, best) {
      continue
    }
    for j in 0..<m {
      let b0 = b[j]
      let b1 = b[(j + 1) % m]
      if !sc_touch(s_box, sc_seg_box(b0, b1), best) {
        continue
      }
      let d = sc_seg_dist(a0, a1, b0, b1)
      if d < best {
        best = d
      }
    }
  }
  best
}

///|
/// Smallest distance from any point of the crossing segments `ab` and `cd`
/// to the other segment.
fn sc_sliver(a : ScPt, b : ScPt, c : ScPt, d : ScPt) -> Double {
  sc_pt_seg_dist(a, c, d)
  .min(sc_pt_seg_dist(b, c, d))
  .min(sc_pt_seg_dist(c, a, b))
  .min(sc_pt_seg_dist(d, a, b))
}

///|
/// Largest overlap of two section outlines that cross without any vertex
/// of one section lying inside the other's material. Zero when they do not cross.
fn sc_crossing_sliver(
  loops_a : Array[Array[ScPt]],
  loops_b : Array[Array[ScPt]],
) -> Double {
  let mut worst = 0.0
  for la in loops_a {
    let la_box = sc_bbox(la)
    let n = la.length()
    for i in 0..<n {
      let a0 = la[i]
      let a1 = la[(i + 1) % n]
      let s_box = sc_seg_box(a0, a1)
      if !sc_touch(s_box, la_box, 0.0) {
        continue
      }
      for lb in loops_b {
        if !sc_touch(la_box, sc_bbox(lb), 0.0) {
          continue
        }
        let m = lb.length()
        for j in 0..<m {
          let b0 = lb[j]
          let b1 = lb[(j + 1) % m]
          if !sc_touch(s_box, sc_seg_box(b0, b1), 0.0) {
            continue
          }
          if sc_crosses(a0, a1, b0, b1) {
            worst = worst.max(sc_sliver(a0, a1, b0, b1))
          }
        }
      }
    }
  }
  worst
}

///|
/// Deepest sample of any loop in `loops` inside the material of `other`; zero
/// when none is. Every vertex and the middle of every edge is sampled, so an
/// overlap is also found when the outlines only touch at corners or run
/// along each other without a vertex inside.
fn sc_vertex_depth(
  loops : Array[Array[ScPt]],
  other : @common.LayerSection,
) -> Double {
  let mut worst = 0.0
  for pts in loops {
    let n = pts.length()
    for i in 0..<n {
      let p = pts[i]
      let q = pts[(i + 1) % n]
      let mid = ((p.0 + q.0) / 2.0, (p.1 + q.1) / 2.0)
      for sample in [p, mid] {
        match sc_depth_in(sample, other) {
          Some(d) => worst = worst.max(d)
          None => ()
        }
      }
    }
  }
  worst
}

///|
/// Signed clearance, in mm, between the material of two sections in one plane.
///
/// The value is the smallest gap between the two materials when they are
/// apart. When they overlap it is negative: minus the largest distance a
/// vertex or edge midpoint of one section lies inside the other's material, or
/// a small value when outlines cross without any such point inside. Sections are
/// polygons whose curved boundaries lie inside the true material, so a
/// positive clearance is a lower bound on the true gap, and a small negative
/// value may be a polygon artefact. Confirm overlaps on the real solids.
///
/// ```mbt check
/// test {
///   let square = fn(x : Double, y : Double) -> @common.LayerSection {
///     {
///       name: "",
///       z_mm: 0.0,
///       outer: [(x, y), (x + 4.0, y), (x + 4.0, y + 4.0), (x, y + 4.0)],
///       holes: [],
///     }
///   }
///   // Two squares 2 mm apart.
///   let gap = @collision.layer_clearance(square(0.0, 0.0), square(6.0, 0.0))
///   assert_true((gap - 2.0).abs() < 1.0e-9)
///   // The second square overlaps the first by 1 mm.
///   let overlap = @collision.layer_clearance(square(0.0, 0.0), square(3.0, 0.0))
///   assert_true((overlap + 1.0).abs() < 1.0e-9)
/// }
/// ```
pub fn layer_clearance(
  a : @common.LayerSection,
  b : @common.LayerSection,
) -> Double {
  let loops_a = [a.outer, ..a.holes]
  let loops_b = [b.outer, ..b.holes]
  let depth = sc_vertex_depth(loops_a, b).max(sc_vertex_depth(loops_b, a))
  if depth > 0.0 {
    return -depth
  }
  let sliver = sc_crossing_sliver(loops_a, loops_b)
  if sliver > 0.0 {
    return -sliver
  }
  let mut best = 1.0e30
  for la in loops_a {
    for lb in loops_b {
      best = best.min(sc_min_dist(la, lb))
    }
  }
  best
}
