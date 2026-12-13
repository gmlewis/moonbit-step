///|
/// SectionLoops is a polygonal cross-section of a shape at one height along
/// its extrusion or sweep axis, in the shape's local frame.
///
/// A point of the section sits at
/// `axis_origin + height_mm * axis + x * u + y * v` for local `(x, y)` loop
/// coordinates. `outer` is the outside boundary and every loop in `holes` lies
/// inside it, so the section's material is `outer` minus the holes. Arcs are
/// sampled so that no chord leaves the true arc by more than the requested
/// chord tolerance; the polygon therefore never leaves curved material.
pub(all) struct SectionLoops {
  /// Height along `axis` at which the section was taken, in mm.
  height_mm : Double
  /// Unit direction along which the shape extends.
  axis : Vec3
  /// Point on the axis at height 0.
  axis_origin : Vec3
  /// Unit vector for the first coordinate of `outer` and `holes`.
  u : Vec3
  /// Unit vector for the second coordinate of `outer` and `holes`.
  v : Vec3
  /// Outside boundary, as a closed loop of `(x, y)` points.
  outer : Array[Vec2]
  /// Inner boundaries inside `outer`, each a closed loop of `(x, y)` points.
  holes : Array[Array[Vec2]]
}

///|
/// Default maximum sagitta, in mm, between a sampled chord and its arc.
pub const SECTION_CHORD_TOL_MM : Double = 0.005

///|
fn sl_dot(a : Vec3, b : Vec3) -> Double {
  a.0 * b.0 + a.1 * b.1 + a.2 * b.2
}

///|
fn sl_mag(a : Vec3) -> Double {
  Double::sqrt(sl_dot(a, a))
}

///|
/// Local-frame point of a section vertex `(x, y)`.
pub fn SectionLoops::point_at(self : SectionLoops, pt : Vec2) -> Vec3 {
  let origin = self.axis_origin
  let a = self.axis
  let u = self.u
  let v = self.v

  (
    origin.0 + self.height_mm * a.0 + pt.0 * u.0 + pt.1 * v.0,
    origin.1 + self.height_mm * a.1 + pt.0 * u.1 + pt.1 * v.1,
    origin.2 + self.height_mm * a.2 + pt.0 * u.2 + pt.1 * v.2,
  )
}

///|
/// Drops consecutive duplicates and a closing duplicate of the first point.
fn sl_sq(a : Vec2, b : Vec2) -> Double {
  let dx = a.0 - b.0
  let dy = a.1 - b.1
  dx * dx + dy * dy
}

///|
fn sl_close_loop(pts : Array[Vec2]) -> Array[Vec2] {
  let out : Array[Vec2] = []
  for p in pts {
    if out.length() == 0 || sl_sq(p, out[out.length() - 1]) > 1.0e-16 {
      out.push(p)
    }
  }
  while out.length() > 1 && sl_sq(out[0], out[out.length() - 1]) <= 1.0e-16 {
    let _ = out.pop()
  }
  out
}

///|
/// Samples one line-or-arc loop into a closed polygon.
fn sl_arc_loop(segs : Array[ProfileSegment], chord_tol : Double) -> Array[Vec2] {
  let out : Array[Vec2] = []
  for seg in segs {
    match seg {
      SegmentLine(a, _) => out.push(a)
      SegmentArc(a, b, c) => {
        let rho = arc_dist2(a, c)
        let a0 = @math.atan2(a.1 - c.1, a.0 - c.0)
        let a1 = @math.atan2(b.1 - c.1, b.0 - c.0)
        let delta = arc_signed_sweep(a1 - a0)
        let step = if rho > chord_tol {
          2.0 * @math.acos((rho - chord_tol) / rho)
        } else {
          @math.PI / 2.0
        }
        let n = (delta.abs() / step).ceil().to_int().max(1)
        for k in 0..<n {
          let ang = a0 + delta * k.to_double() / n.to_double()
          out.push((c.0 + rho * @math.cos(ang), c.1 + rho * @math.sin(ang)))
        }
      }
    }
  }
  sl_close_loop(out)
}

///|
/// Samples a full circle, counter-clockwise.
fn sl_circle(center : Vec2, radius : Double, chord_tol : Double) -> Array[Vec2] {
  let step = if radius > chord_tol {
    2.0 * @math.acos((radius - chord_tol) / radius)
  } else {
    @math.PI / 4.0
  }
  let n = (2.0 * @math.PI / step).ceil().to_int().max(8)
  let pts : Array[Vec2] = []
  for k in 0..<n {
    let ang = 2.0 * @math.PI * k.to_double() / n.to_double()
    pts.push(
      (center.0 + radius * @math.cos(ang), center.1 + radius * @math.sin(ang)),
    )
  }
  pts
}

///|
/// Section of a `+Z` extrusion of `height_mm`: rejects heights off the solid.
fn sl_extruded_section(
  outer : Array[Vec2],
  polygon_holes : Array[Array[Vec2]],
  round_bore : (Vec2, Double)?,
  height_mm : Double,
  height : Double,
  chord_tol : Double,
) -> Result[SectionLoops, AnalysisError] {
  if height < -@step.TOL_1E7 || height > height_mm + @step.TOL_1E7 {
    return Err(EmptySection)
  }
  if outer.length() < 3 {
    return Err(DegenerateProfile)
  }
  let holes = polygon_holes.copy()
  match round_bore {
    Some((center, diameter)) =>
      holes.push(sl_circle(center, diameter / 2.0, chord_tol))
    None => ()
  }
  Ok({
    height_mm: height,
    axis: (0.0, 0.0, 1.0),
    axis_origin: (0.0, 0.0, 0.0),
    u: (1.0, 0.0, 0.0),
    v: (0.0, 1.0, 0.0),
    outer,
    holes,
  })
}

///|
/// Wraps an angle difference into `(-pi, pi]`.
fn sl_wrap(a : Double) -> Double {
  let two_pi = 2.0 * @math.PI
  let mut x = a
  while x > @math.PI {
    x = x - two_pi
  }
  while x <= -@math.PI {
    x = x + two_pi
  }
  x
}

///|
/// Angle of the sweep frame's normal at `height`, measured in the `(u, v)`
/// basis of the first frame. Within one path interval the frame turns linearly,
/// which is the true helix between two samples.
fn sl_sweep_angle(
  normals : Array[Vec3],
  heights : Array[Double],
  height : Double,
  u : Vec3,
  v : Vec3,
) -> Double {
  let n = heights.length()
  let mut idx = 0
  while idx < n - 2 && heights[idx + 1] < height {
    idx = idx + 1
  }
  let angle = fn(i : Int32) -> Double {
    let normal = v_norm(normals[i])
    @math.atan2(sl_dot(normal, v), sl_dot(normal, u))
  }
  let start = angle(idx)
  let change = sl_wrap(angle(idx + 1) - start)
  let span = heights[idx + 1] - heights[idx]
  let t = if span <= 0.0 { 1.0 } else { (height - heights[idx]) / span }
  let t = if t < 0.0 { 0.0 } else if t > 1.0 { 1.0 } else { t }
  start + change * t
}

///|
/// Validated `(origin, unit axis, length)` of a sweep on one straight axis.
fn sl_sweep_axis(
  s : SweptProfile,
) -> Result[(Vec3, Vec3, Double), AnalysisError] {
  let points = s.path.points
  if points.length() < 2 {
    return Err(UnsupportedTransform("sweep path has fewer than two points"))
  }
  if s.sections.length() > 0 || s.scales.length() > 0 {
    return Err(UnsupportedTransform("sweep with explicit sections or scales"))
  }
  let raw = v_sub(points[points.length() - 1], points[0])
  let length = sl_mag(raw)
  if length <= @step.TOL_1E7 {
    return Err(UnsupportedTransform("sweep path has zero length"))
  }
  let axis = (raw.0 / length, raw.1 / length, raw.2 / length)
  for p in points {
    let off = v_sub(p, points[0])
    if sl_mag(v_cross(axis, off)) > 1.0e-6 * (1.0 + length) {
      return Err(UnsupportedTransform("sweep path is not one straight axis"))
    }
  }
  for t in s.path.tangents {
    let tangent = v_norm(t)
    if sl_mag(v_cross(tangent, axis)) > 1.0e-6 || sl_dot(tangent, axis) <= 0.0 {
      return Err(UnsupportedTransform("sweep tangent leaves the axis"))
    }
  }
  Ok((points[0], axis, length))
}

///|
/// Cross-section of a sweep whose path is the single axis `axis`.
fn sl_swept_section(
  s : SweptProfile,
  axis : Vec3,
  length : Double,
  height : Double,
) -> Result[SectionLoops, AnalysisError] {
  if height < -@step.TOL_1E7 || height > length + @step.TOL_1E7 {
    return Err(EmptySection)
  }
  let points = s.path.points
  let tangents = s.path.tangents
  let normals = s.path.normals
  let origin = points[0]
  let heights = points.map(fn(p) { sl_dot(v_sub(p, origin), axis) })
  let t0 = v_norm(tangents[0])
  let n0 = v_norm(normals[0])
  let u = v_norm(v_cross(t0, n0))
  let angle = sl_sweep_angle(normals, heights, height, u, n0)
  let cos_a = @math.cos(angle)
  let sin_a = @math.sin(angle)

  // Profile-local axes (relative to the profile center).
  let prof_x = v_norm(s.profile.right_dir)
  let prof_z = v_norm(s.profile.normal_dir)
  let prof_y = v_norm(v_cross(prof_z, prof_x))

  // One loop in the section plane: a vertex is `(x, y)` in the first frame
  // and turns with the sweep frame unless it must stay straight. With the
  // frame normal at angle `a`, the frame's right vector is
  // `sin(a) * u - cos(a) * v` and its normal is `cos(a) * u + sin(a) * v`.
  let section_loop = fn(
    pts : Array[Vec3],
    keep_straight : Bool,
  ) -> Array[Vec2] {
    pts.map(fn(w) {
      let d = v_sub(w, s.profile.center)
      let x = sl_dot(d, prof_x)
      let y = sl_dot(d, prof_y)
      if keep_straight {
        (x, y)
      } else {
        (x * sin_a + y * cos_a, y * sin_a - x * cos_a)
      }
    })
  }
  let outer = sl_close_loop(
    section_loop(s.profile.vertices, s.straight_outline),
  )
  if outer.length() < 3 {
    return Err(DegenerateProfile)
  }
  let holes : Array[Array[Vec2]] = []
  let mut hole_idx = 0
  for h in s.profile.holes {
    if h.length() >= 3 {
      holes.push(
        sl_close_loop(section_loop(h, sweep_hole_is_straight(s, hole_idx))),
      )
      hole_idx = hole_idx + 1
    }
  }
  Ok({ height_mm: height, axis, axis_origin: origin, u, v: n0, outer, holes, })
}

///|
/// Axis a shape extends along: `(point on the axis at height 0, unit axis,
/// length)` in the shape's local frame. This is the axis `section_loops` cuts
/// across. Supported shapes and errors are the same as for `section_loops`;
/// the length is the valid range of heights.
///
/// ```mbt check
/// test {
///   let shape = @cad.ExtrudedProfile::new(
///     [(0.0, 0.0), (2.0, 0.0), (2.0, 2.0)],
///     5.0,
///   )
///   let (_, axis, length) = match shape.section_axis() {
///     Ok(a) => a
///     Err(_) => abort("unexpected section error")
///   }
///   assert_eq(axis, (0.0, 0.0, 1.0))
///   assert_eq(length, 5.0)
/// }
/// ```
pub fn Shape::section_axis(
  self : Shape,
) -> Result[(Vec3, Vec3, Double), AnalysisError] {
  match self {
    ExtrudedProfile(e) => Ok(((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), e.height_mm))
    ExtrudedArcProfile(e) => Ok(((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), e.height_mm))
    SweptProfile(s) => sl_sweep_axis(s)
    _ =>
      Err(UnsupportedTransform("shape is not an extrusion or a straight sweep"))
  }
}

///|
/// Polygonal cross-section of a shape at `height` along its axis.
///
/// The section is perpendicular to the shape's axis: local `+Z` for
/// `ExtrudedProfile` and `ExtrudedArcProfile`, and the single axis every path
/// point must lie on for a `SweptProfile`. `chord_tol` bounds how far a sampled
/// chord may lie inside a true arc. Errors: `EmptySection` when `height` is
/// off the solid, `UnsupportedTransform` for any other shape or a sweep on a
/// curved, scaled, or explicitly sectioned path, and `DegenerateProfile` when
/// the outside boundary has fewer than three points.
///
/// ```mbt check
/// test {
///   // A 10 x 4 rectangle extruded 6 mm, cut at mid height.
///   let shape = @cad.ExtrudedProfile::new(
///     [(0.0, 0.0), (10.0, 0.0), (10.0, 4.0), (0.0, 4.0)],
///     6.0,
///   )
///   let section = match shape.section_loops(3.0) {
///     Ok(s) => s
///     Err(_) => abort("unexpected section error")
///   }
///   assert_eq(section.outer.length(), 4)
///   // Off the solid.
///   assert_true(shape.section_loops(7.0) is Err(_))
/// }
/// ```
pub fn Shape::section_loops(
  self : Shape,
  height : Double,
  chord_tol~ : Double = SECTION_CHORD_TOL_MM,
) -> Result[SectionLoops, AnalysisError] {
  match self {
    ExtrudedProfile(e) =>
      sl_extruded_section(
        e.profile.outer,
        e.profile.holes,
        e.round_bore,
        e.height_mm,
        height,
        chord_tol,
      )
    ExtrudedArcProfile(e) =>
      sl_extruded_section(
        sl_arc_loop(e.segments, chord_tol),
        e.holes.map(fn(h) { sl_arc_loop(h, chord_tol) }),
        e.round_bore,
        e.height_mm,
        height,
        chord_tol,
      )
    SweptProfile(s) => {
      let (_, axis, length) = match sl_sweep_axis(s) {
        Ok(a) => a
        Err(e) => return Err(e)
      }
      sl_swept_section(s, axis, length, height)
    }
    _ =>
      Err(UnsupportedTransform("shape is not an extrusion or a straight sweep"))
  }
}
