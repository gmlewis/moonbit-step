///|
// glTF 2.0 exporter.
//
// The mesh is derived from the compiled B-Rep (not from `Shape`), so booleans,
// composite transforms, and analytic geometry all tessellate uniformly:
//
//   * PLANE faces: boundary loops are sampled, projected to the plane, and
//     triangulated with ear clipping (holes are bridged into the outer loop).
//   * CYLINDRICAL_SURFACE, CONICAL_SURFACE, SPHERICAL_SURFACE, and
//     TOROIDAL_SURFACE faces: trimmed patches are triangulated in surface
//     (u, v) space, while full-revolution bands become structured strips. The
//     caps are ordinary PLANE faces.
//   * SURFACE_OF_LINEAR_EXTRUSION faces: bands over the swept curve, sampled at
//     `gltf_segments` points.
//   * Edge curves: LINE, CIRCLE, ELLIPSE, HYPERBOLA, POLYLINE, and
//     B_SPLINE_CURVE_WITH_KNOTS, including SURFACE_CURVE and TRIMMED_CURVE
//     wrappers.
//
// Output coordinates are Z-up, matching the STEP convention used throughout
// this library. Viewers that expect Y-up can rotate the root node by -90
// degrees about X. Vertex positions are welded (1e-9 grid) so a closed solid
// produces a closed index mesh, and normals are area-weighted per welded
// vertex.

///|
/// gltf_segments is the fixed tessellation resolution for circular and
/// swept-curve bands. A `Cylinder` therefore emits 2*64 band triangles plus
/// two 64-gon caps (62 triangles each).
let gltf_segments : Int32 = 64

///|
/// GltfPrim is one node's welded triangle mesh plus its color.
priv struct GltfPrim {
  name : String
  color : Rgb
  positions : Array[Vec3]
  normals : Array[Vec3]
  indices : Array[Int32]
}

///|
/// MeshBuilder welds positions on a 1e-9 grid and accumulates face normals.
priv struct MeshBuilder {
  verts : Array[Vec3]
  normals : Array[Vec3]
  indices : Array[Int32]
  lookup : Map[String, Int32]
}

///|
fn MeshBuilder::new() -> MeshBuilder {
  { verts: [], normals: [], indices: [], lookup: Map([]), }
}

///|
fn weld_key(p : Vec3) -> String {
  let scale = 1.0e9
  let x = (p.0 * scale).round().to_int64()
  let y = (p.1 * scale).round().to_int64()
  let z = (p.2 * scale).round().to_int64()

  //
  "\{x},\{y},\{z}"
}

///|
fn MeshBuilder::weld(self : MeshBuilder, p : Vec3) -> Int32 {
  let key = weld_key(p)

  //
  match self.lookup.get(key) {
    Some(i) => i
    None => {
      let i = self.verts.length()
      self.verts.push(p)
      self.normals.push((0.0, 0.0, 0.0))
      self.lookup.set(key, i)
      i
    }
  }
}

///|
/// add_triangle emits a triangle whose winding matches `wanted`, accumulating
/// its geometric normal on the three welded vertices.
fn MeshBuilder::add_triangle(
  self : MeshBuilder,
  a : Vec3,
  b : Vec3,
  c : Vec3,
  wanted : Vec3,
) -> Unit {
  let mut n = v_cross(v_sub(b, a), v_sub(c, a))
  if v_len(n) < @step.TOL_1E14 {
    return
  }
  let (b2, c2) = if v_len(wanted) > 0.0 && v_dot(n, wanted) < 0.0 {
    n = (-n.0, -n.1, -n.2)
    (c, b)
  } else {
    (b, c)
  }

  // Weld the three corners and emit the triangle.
  let nn = v_norm(n)
  let ia = self.weld(a)
  let ib = self.weld(b2)
  let ic = self.weld(c2)
  self.indices.push(ia)
  self.indices.push(ib)
  self.indices.push(ic)
  self.normals[ia] = v_add(self.normals[ia], nn)
  self.normals[ib] = v_add(self.normals[ib], nn)

  //
  self.normals[ic] = v_add(self.normals[ic], nn)
}

///|
fn MeshBuilder::finalize(self : MeshBuilder) -> (Array[Vec3], Array[Vec3]) {
  let normals = self.normals.map(fn(n) {
    let len = v_len(n)
    if len < @step.TOL_1E12 {
      (0.0, 0.0, 1.0)
    } else {
      (n.0 / len, n.1 / len, n.2 / len)
    }
  })

  //
  (self.verts, normals)
}

///|
// Small 3D vector helpers (v_sub/v_cross/v_dot/v_len/v_norm come from
// geometry_helpers.mbt).
fn v_add(a : Vec3, b : Vec3) -> Vec3 {
  (a.0 + b.0, a.1 + b.1, a.2 + b.2)
}

///|
fn v_scale(a : Vec3, s : Double) -> Vec3 {
  (a.0 * s, a.1 * s, a.2 * s)
}

///|
// Small 2D helpers for planar triangulation.
fn sub2(a : Vec2, b : Vec2) -> Vec2 {
  (a.0 - b.0, a.1 - b.1)
}

///|
fn cross2(a : Vec2, b : Vec2) -> Double {
  a.0 * b.1 - a.1 * b.0
}

///|
fn dist2(a : Vec2, b : Vec2) -> Double {
  let dx = a.0 - b.0
  let dy = a.1 - b.1

  //
  dx * dx + dy * dy
}

///|
// Repository access helpers.
fn repo_get(
  ctx : StepContext,
  r : @step.Ref,
) -> @repository.AnyEntity raise ExportError {
  match ctx.entities.get(r.id.value) {
    Some(e) => e
    None =>
      raise ExportError(
        "glTF exporter: dangling entity reference #\{r.id.value}",
      )
  }
}

///|
fn parse_num(s : String) -> Double {
  @string.parse_double(s) catch {
    _ => 0.0
  }
}

///|
fn point_of(ctx : StepContext, r : @step.Ref) -> Vec3 raise ExportError {
  match repo_get(ctx, r) {
    CartesianPoint(p) => {
      let c = p.coordinates
      (c[0], c[1], c[2])
    }
    _ => raise ExportError("glTF exporter: expected CARTESIAN_POINT")
  }
}

///|
fn direction_of(ctx : StepContext, r : @step.Ref) -> Vec3 raise ExportError {
  match repo_get(ctx, r) {
    Direction(d) => {
      let c = d.ratios
      (c[0], c[1], c[2])
    }
    _ => raise ExportError("glTF exporter: expected DIRECTION")
  }
}

///|
/// axis2_frame returns (origin, normalized axis, normalized ref direction).
fn axis2_frame(
  ctx : StepContext,
  r : @step.Ref,
) -> (Vec3, Vec3, Vec3) raise ExportError {
  match repo_get(ctx, r) {
    Axis2Placement3D(a) => {
      let o = point_of(ctx, a.location)
      let z = v_norm(direction_of(ctx, a.axis))
      let x = v_norm(direction_of(ctx, a.ref_direction))
      (o, z, x)
    }
    _ => raise ExportError("glTF exporter: expected AXIS2_PLACEMENT_3D")
  }
}

///|
fn vertex_pos(ctx : StepContext, r : @step.Ref) -> Vec3 raise ExportError {
  match repo_get(ctx, r) {
    VertexPoint(v) => point_of(ctx, v.vertex_geometry)
    _ => raise ExportError("glTF exporter: expected VERTEX_POINT")
  }
}

///|
/// clean_collinear_closed drops consecutive duplicates and interior collinear
/// vertices from a closed loop, so that a band sampled from the same curve and
/// the corresponding cap end up with identical boundary edges.
fn clean_collinear_closed(pts : Array[Vec3]) -> Array[Vec3] {
  let deduped : Array[Vec3] = []

  // 1. Drop consecutive duplicates.
  for p in pts {
    let dup = match deduped.last() {
      Some(q) => v_len(v_sub(p, q)) <= @step.TOL_1E12
      None => false
    }
    if !dup {
      deduped.push(p)
    }
  }

  // 2. Iteratively drop interior collinear vertices.
  let mut out = deduped
  let mut changed = true
  while changed && out.length() > 3 {
    changed = false
    let n = out.length()
    let keep : Array[Vec3] = []
    for i in 0..<n {
      let prev = out[(i + n - 1) % n]
      let cur = out[i]
      let next = out[(i + 1) % n]
      let a = v_sub(cur, prev)
      let b = v_sub(next, cur)
      let la = v_len(a)
      let lb = v_len(b)
      let collinear = la > 0.0 &&
        lb > 0.0 &&
        v_len(v_cross(a, b)) / (la * lb) < CAD_LENGTH_EPS
      if collinear && v_dot(a, b) > 0.0 {
        changed = true
      } else {
        keep.push(cur)
      }
    }
    out = keep
  }

  //
  out
}

///|
/// expand_knots materializes the full knot vector from multiplicities.
fn expand_knots(mults : Array[Int32], knots : Array[String]) -> Array[Double] {
  let u : Array[Double] = []
  for i in 0..<mults.length() {
    let v = parse_num(knots[i])
    for _ in 0..<mults[i] {
      u.push(v)
    }
  }

  //
  u
}

///|
/// bspline_eval evaluates a B-spline curve at `t` with de Boor's algorithm.
fn bspline_eval(
  pts : Array[Vec3],
  p : Int32,
  u : Array[Double],
  t : Double,
) -> Vec3 {
  let n = pts.length()
  let mut k = n - 1
  for i in p..<n {
    if u[i] <= t && t < u[i + 1] {
      k = i
    }
  }
  let d : Array[Vec3] = Array::make(p + 1, (0.0, 0.0, 0.0))
  for j in 0..<=p {
    d[j] = pts[k - p + j]
  }
  for r in 1..<=p {
    let mut j = p
    while j >= r {
      let denom = u[j + 1 + k - r] - u[j + k - p]
      let alpha = if denom == 0.0 { 0.0 } else { (t - u[j + k - p]) / denom }
      d[j] = v_add(v_scale(d[j - 1], 1.0 - alpha), v_scale(d[j], alpha))
      j = j - 1
    }
  }

  //
  d[p]
}

///|
fn sample_bspline(
  ctx : StepContext,
  b : @geometry.BSplineCurveWithKnots,
  closed~ : Bool,
  along~ : Bool,
) -> Array[Vec3] raise ExportError {
  let p = b.degree
  let pts = b.control_points.map(r => point_of(ctx, r))
  let u = expand_knots(b.knot_multiplicities, b.knots)
  let n = pts.length()
  if n < p + 1 || u.length() < n + p + 1 {
    return []
  }
  let t0 = u[p]
  let t1 = u[n]
  let m = gltf_segments
  let out : Array[Vec3] = []

  //
  if closed {
    for i in 0..<m {
      let t = t0 + (t1 - t0) * i.to_double() / m.to_double()
      out.push(bspline_eval(pts, p, u, t))
    }
    let cleaned = clean_collinear_closed(out)
    if along {
      cleaned
    } else {
      cleaned.rev()
    }
  } else {
    for i in 0..<=m {
      let t = t0 + (t1 - t0) * i.to_double() / m.to_double()
      out.push(bspline_eval(pts, p, u, t))
    }
    if along {
      out
    } else {
      out.rev()
    }
  }
}

///|
fn sample_circle(
  ctx : StepContext,
  pos_ref : @step.Ref,
  rx : Double,
  ry : Double,
  start_pos : Vec3,
  end_pos : Vec3,
  closed~ : Bool,
  along~ : Bool,
) -> Array[Vec3] raise ExportError {
  let (o, a, x) = axis2_frame(ctx, pos_ref)
  let y = v_norm(v_cross(a, x))
  let angle = fn(p : Vec3) -> Double {
    let rel = v_sub(p, o)
    let ax = if rx.abs() > @step.TOL_1E14 {
      v_dot(rel, x) / rx
    } else {
      v_dot(rel, x)
    }
    let ay = if ry.abs() > @step.TOL_1E14 {
      v_dot(rel, y) / ry
    } else {
      v_dot(rel, y)
    }
    @math.atan2(ay, ax)
  }
  let point = fn(theta : Double) -> Vec3 {
    v_add(
      o,
      v_add(
        v_scale(x, rx * @math.cos(theta)),
        v_scale(y, ry * @math.sin(theta)),
      ),
    )
  }
  let m = gltf_segments
  let tau = 2.0 * @math.PI
  let out : Array[Vec3] = []

  //
  if closed {
    let t0 = angle(start_pos)
    for i in 0..<m {
      let t = if along {
        t0 + tau * i.to_double() / m.to_double()
      } else {
        t0 - tau * i.to_double() / m.to_double()
      }
      out.push(point(t))
    }
    out
  } else {
    let ts = angle(start_pos)
    let te = angle(end_pos)
    let mut delta = te - ts
    if along {
      if delta <= 0.0 {
        delta = delta + tau
      }
    } else if delta >= 0.0 {
      delta = delta - tau
    }
    for i in 0..<=m {
      out.push(point(ts + delta * i.to_double() / m.to_double()))
    }
    out
  }
}

///|
/// sample_hyperbola samples the hyperbola segment between two points on its
/// branch. STEP places the hyperbola in the X-Y plane of its placement with
/// `a * cosh(t)` along X and `b * sinh(t)` along Y.
fn sample_hyperbola(
  ctx : StepContext,
  h : @geometry.Hyperbola,
  p_start : Vec3,
  p_end : Vec3,
) -> Array[Vec3] {
  let (o, z, x) = axis2_frame(ctx, h.position) catch {
    _ => return [p_start, p_end]
  }
  let y = v_norm(v_cross(z, x))
  let a = h.semi_axis
  let b = h.semi_imag_axis
  if a.abs() < @step.TOL_1E12 || b.abs() < @step.TOL_1E12 {
    return [p_start, p_end]
  }
  let t_of = fn(p : Vec3) -> Double {
    let rel = v_sub(p, o)
    @math.asinh(v_dot(rel, y) / b)
  }
  let t0 = t_of(p_start)
  let t1 = t_of(p_end)
  let n = gltf_segments
  let out : Array[Vec3] = []
  for i in 0..<=n {
    let t = t0 + (t1 - t0) * i.to_double() / n.to_double()
    let ct = @math.cosh(t)
    let st = @math.sinh(t)
    out.push(v_add(o, v_add(v_scale(x, a * ct), v_scale(y, b * st))))
  }
  out
}

///|
/// sample_curve_between samples an edge geometry from `p_start` to `p_end`.
/// `increasing` is true when the traversal follows the geometry's parameter
/// direction (accounting for `same_sense` and oriented-edge orientation).
fn sample_curve_between(
  ctx : StepContext,
  geom_ref : @step.Ref,
  p_start : Vec3,
  p_end : Vec3,
  closed : Bool,
  increasing : Bool,
) -> Array[Vec3] raise ExportError {
  match repo_get(ctx, geom_ref) {
    SurfaceCurve(sc) =>
      sample_curve_between(ctx, sc.curve_3d, p_start, p_end, closed, increasing)
    TrimmedCurve(tc) =>
      sample_curve_between(
        ctx,
        tc.basis_curve,
        p_start,
        p_end,
        closed,
        if tc.sense_agreement {
          increasing
        } else {
          !increasing
        },
      )
    Line(_) => [p_start, p_end]
    Circle(c) => {
      let r = parse_num(c.radius_literal)
      sample_circle(
        ctx,
        c.position,
        r,
        r,
        p_start,
        p_end,
        closed~,
        along=increasing,
      )
    }
    Ellipse(e) => {
      let rx = parse_num(e.semi_axis_1_literal)
      let ry = parse_num(e.semi_axis_2_literal)
      sample_circle(
        ctx,
        e.position,
        rx,
        ry,
        p_start,
        p_end,
        closed~,
        along=increasing,
      )
    }
    BSplineCurveWithKnots(b) =>
      sample_bspline(ctx, b, closed~, along=increasing)
    Hyperbola(h) => sample_hyperbola(ctx, h, p_start, p_end)
    Polyline(p) => {
      let pts = p.points.map(r => point_of(ctx, r))
      if increasing {
        pts
      } else {
        pts.rev()
      }
    }
    _ => raise ExportError("glTF exporter: unsupported edge curve")
  }
}

///|
/// sample_oriented_edge samples one oriented edge into ordered 3D points.
fn sample_oriented_edge(
  ctx : StepContext,
  oe_ref : @step.Ref,
) -> Array[Vec3] raise ExportError {
  let oe = match repo_get(ctx, oe_ref) {
    OrientedEdge(o) => o
    _ => raise ExportError("glTF exporter: expected ORIENTED_EDGE")
  }
  let ec = match repo_get(ctx, oe.edge_element) {
    EdgeCurve(e) => e
    _ => raise ExportError("glTF exporter: expected EDGE_CURVE")
  }
  let edge_start = vertex_pos(ctx, ec.edge_start)
  let edge_end = vertex_pos(ctx, ec.edge_end)
  let closed = ec.edge_start.id.value == ec.edge_end.id.value
  let (p_start, p_end) = if oe.orientation {
    (edge_start, edge_end)
  } else {
    (edge_end, edge_start)
  }
  let increasing = oe.orientation == ec.same_sense
  sample_curve_between(
    ctx,
    ec.edge_geometry,
    p_start,
    p_end,
    closed,
    increasing,
  )
}

///|
/// sample_loop concatenates a bound's oriented edges into one closed loop.
fn sample_loop(
  ctx : StepContext,
  loop_ref : @step.Ref,
  orientation : Bool,
) -> Array[Vec3] raise ExportError {
  let el = match repo_get(ctx, loop_ref) {
    EdgeLoop(e) => e
    _ => raise ExportError("glTF exporter: expected EDGE_LOOP")
  }
  let pts : Array[Vec3] = []
  for oe_ref in el.edges {
    for p in sample_oriented_edge(ctx, oe_ref) {
      let dup = match pts.last() {
        Some(q) => v_len(v_sub(p, q)) <= @step.TOL_1E12
        None => false
      }
      if !dup {
        pts.push(p)
      }
    }
  }
  if pts.length() > 1 &&
    v_len(v_sub(pts[0], pts[pts.length() - 1])) <= @step.TOL_1E12 {
    let _ = pts.pop()
  }

  //
  if orientation {
    pts
  } else {
    pts.rev()
  }
}

///|
/// loop_area returns the signed area of an index loop in 2D.
fn loop_area(pts : Array[Vec2], idx : Array[Int32]) -> Double {
  let n = idx.length()
  let mut area = 0.0
  for i in 0..<n {
    let p = pts[idx[i]]
    let q = pts[idx[(i + 1) % n]]
    area = area + (p.0 * q.1 - q.0 * p.1)
  }

  //
  area / 2.0
}

///|
fn seg_proper(a : Vec2, b : Vec2, c : Vec2, d : Vec2) -> Bool {
  let d1 = cross2(sub2(b, a), sub2(c, a))
  let d2 = cross2(sub2(b, a), sub2(d, a))
  let d3 = cross2(sub2(d, c), sub2(a, c))
  let d4 = cross2(sub2(d, c), sub2(b, c))
  ((d1 > 0.0 && d2 < 0.0) || (d1 < 0.0 && d2 > 0.0)) &&

  //
  ((d3 > 0.0 && d4 < 0.0) || (d3 < 0.0 && d4 > 0.0))
}

///|
fn segment_clear(
  pts : Array[Vec2],
  a : Int32,
  b : Int32,
  poly : Array[Int32],
  holes : Array[Array[Int32]],
) -> Bool {
  let pa = pts[a]
  let pb = pts[b]
  let n = poly.length()
  for i in 0..<n {
    let c = poly[i]
    let d = poly[(i + 1) % n]
    if c == a || d == a || c == b || d == b {
      continue
    }
    if seg_proper(pa, pb, pts[c], pts[d]) {
      return false
    }
  }

  // Check the holes too.
  for hole in holes {
    let m = hole.length()
    for i in 0..<m {
      let c = hole[i]
      let d = hole[(i + 1) % m]
      if c == a || d == a || c == b || d == b {
        continue
      }
      // Edges incident to a or b were skipped above; touching the bridge
      // endpoint is allowed.
      if seg_proper(pa, pb, pts[c], pts[d]) {
        return false
      }
    }
  }

  //
  true
}

///|
fn point_in_tri(p : Vec2, a : Vec2, b : Vec2, c : Vec2) -> Bool {
  let eps = @step.TOL_1E12
  let d1 = cross2(sub2(p, a), sub2(b, a))
  let d2 = cross2(sub2(p, b), sub2(c, b))
  let d3 = cross2(sub2(p, c), sub2(a, c))
  let has_neg = d1 < -eps || d2 < -eps || d3 < -eps
  let has_pos = d1 > eps || d2 > eps || d3 > eps

  //
  !(has_neg && has_pos)
}

///|
fn is_ear(
  pts : Array[Vec2],
  poly : Array[Int32],
  prev : Int32,
  cur : Int32,
  next : Int32,
) -> Bool {
  let a = pts[prev]
  let b = pts[cur]
  let c = pts[next]
  if cross2(sub2(b, a), sub2(c, b)) <= @step.TOL_1E12 {
    return false
  }
  for v in poly {
    if v == prev || v == cur || v == next {
      continue
    }
    if point_in_tri(pts[v], a, b, c) {
      return false
    }
  }

  //
  true
}

///|
fn ear_clip(
  pts : Array[Vec2],
  poly_in : Array[Int32],
) -> Array[(Int32, Int32, Int32)] {
  let mut poly = poly_in.copy()
  if loop_area(pts, poly) < 0.0 {
    poly = poly.rev()
  }
  let out : Array[(Int32, Int32, Int32)] = []
  if poly.length() < 3 {
    return out
  }
  let limit = poly.length() * poly.length() + 10
  let mut steps = 0
  while poly.length() > 3 && steps < limit {
    steps = steps + 1
    let n = poly.length()
    let mut removed = false
    for i in 0..<n {
      let prev = poly[(i + n - 1) % n]
      let cur = poly[i]
      let next = poly[(i + 1) % n]
      if is_ear(pts, poly, prev, cur, next) {
        out.push((prev, cur, next))
        let rest : Array[Int32] = []
        for j in 0..<n {
          if j != i {
            rest.push(poly[j])
          }
        }
        poly = rest
        removed = true
        break
      }
    }
    if !removed {
      break
    }
  }
  if poly.length() == 3 {
    out.push((poly[0], poly[1], poly[2]))
  } else if poly.length() > 3 {
    // Flush the remaining fan as a last resort.
    for i in 1..<(poly.length() - 1) {
      out.push((poly[0], poly[i], poly[i + 1]))
    }
  }

  //
  out
}

///|
/// triangulate_face_2d triangulates an outer loop with holes. Holes are bridged
/// into the outer loop (keyhole), then the resulting simple polygon is ear
/// clipped. Returned indices refer to `pts`.
fn triangulate_face_2d(
  pts : Array[Vec2],
  outer_in : Array[Int32],
  holes_in : Array[Array[Int32]],
) -> Array[(Int32, Int32, Int32)] {
  let mut outer = outer_in.copy()
  if loop_area(pts, outer) < 0.0 {
    outer = outer.rev()
  }
  let mut poly = outer

  // Bridge each hole into the outer loop (keyhole join).
  for hole_in in holes_in {
    let mut hole = hole_in.copy()
    if hole.length() < 3 {
      continue
    }
    if loop_area(pts, hole) > 0.0 {
      hole = hole.rev()
    }
    let mut hi = 0
    for i in 1..<hole.length() {
      if pts[hole[i]].0 > pts[hole[hi]].0 {
        hi = i
      }
    }
    let hv = hole[hi]
    let mut best = 0
    let mut best_d = 1.0e300
    for j in 0..<poly.length() {
      let ov = poly[j]
      if segment_clear(pts, hv, ov, poly, holes_in) {
        let d = dist2(pts[hv], pts[ov])
        if d < best_d {
          best_d = d
          best = j
        }
      }
    }
    let ov = poly[best]
    let ins : Array[Int32] = []
    let hn = hole.length()
    for k in 0..<hn {
      ins.push(hole[(hi + k) % hn])
    }
    ins.push(hv)
    ins.push(ov)
    let spliced : Array[Int32] = []
    for j in 0..<poly.length() {
      spliced.push(poly[j])
      if j == best {
        spliced.push_iter(ins.iter())
      }
    }
    poly = spliced
  }

  //
  ear_clip(pts, poly)
}

///|
fn tessellate_plane(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  plane : @geometry.Plane,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let (o, surface_n, x_surf) = axis2_frame(ctx, plane.position)
  let face_n = if af.same_sense { surface_n } else { v_scale(surface_n, -1.0) }
  let u = v_norm(x_surf)
  let v = v_norm(v_cross(face_n, u))
  let pts3d : Array[Vec3] = []
  let pts2d : Array[Vec2] = []
  let mut outer : Array[Int32] = []
  let holes : Array[Array[Int32]] = []

  // 1. Sample each bound loop into 3D and 2D points.
  for bound_ref in af.bounds {
    let (loop_ref, orientation, is_outer) = match repo_get(ctx, bound_ref) {
      FaceOuterBound(b) => (b.bound, b.orientation, true)
      FaceBound(b) => (b.bound, b.orientation, false)
      _ => raise ExportError("glTF exporter: expected FACE_BOUND")
    }
    let loop_pts = sample_loop(ctx, loop_ref, orientation)
    if loop_pts.length() < 3 {
      continue
    }
    let idx : Array[Int32] = []
    for p in loop_pts {
      let base = pts3d.length()
      pts3d.push(p)
      let rel = v_sub(p, o)
      pts2d.push((v_dot(rel, u), v_dot(rel, v)))
      idx.push(base)
    }
    if is_outer {
      outer = idx
    } else {
      holes.push(idx)
    }
  }
  if outer.length() < 3 {
    return
  }

  //
  for tri in triangulate_face_2d(pts2d, outer, holes) {
    let (i0, i1, i2) = tri
    mb.add_triangle(pts3d[i0], pts3d[i1], pts3d[i2], face_n)
  }
}

///|
/// unwrap_periodic shifts `x` by whole periods so it is nearest `prev`.
fn unwrap_periodic(x : Double, prev : Double) -> Double {
  let period = 2.0 * @math.PI
  let k = ((prev - x) / period).round()

  //
  x + k * period
}

///|
/// Angle difference normalized into `(-pi, pi]`.
fn gltf_angle_delta(a : Double, b : Double) -> Double {
  let two_pi = 2.0 * @math.PI
  let mut d = a - b
  while d > @math.PI {
    d = d - two_pi
  }
  while d <= -@math.PI {
    d = d + two_pi
  }
  d
}

///|
fn gltf_angle_close(a : Double, b : Double) -> Bool {
  gltf_angle_delta(a, b).abs() < 1.0e-6
}

///|
/// collect_periodic_ring sorts full-circle ring samples by angle and removes
/// the duplicated seam station.
fn collect_periodic_ring(
  entries : Array[(Double, Vec3)],
) -> (Array[Vec3], Array[Double]) {
  let sorted = entries.copy()
  sorted.sort_by(fn(a, b) { a.0.compare(b.0) })
  let pts : Array[Vec3] = []
  let angles : Array[Double] = []
  for entry in sorted {
    let ang = entry.0
    let mut dup = false
    for existing in angles {
      if gltf_angle_close(existing, ang) {
        dup = true
        break
      }
    }
    if !dup {
      pts.push(entry.1)
      angles.push(ang)
    }
  }
  (pts, angles)
}

///|
/// ring_align_shift finds the cyclic offset that aligns ring `b`'s angles with
/// ring `a`'s angles.
fn ring_align_shift(
  a_angles : Array[Double],
  b_angles : Array[Double],
) -> Int32? {
  let n = a_angles.length()
  if n == 0 || b_angles.length() != n {
    return None
  }
  for s in 0..<n {
    let mut ok = true
    for i in 0..<n {
      if gltf_angle_delta(a_angles[i], b_angles[(i + s) % n]).abs() > 1.0e-4 {
        ok = false
        break
      }
    }
    if ok {
      return Some(s)
    }
  }
  None
}

///|
/// True when a face boundary reuses an edge (the seam of a full revolution
/// surface).
fn face_has_duplicate_edge(
  ctx : StepContext,
  af : @topology.AdvancedFace,
) -> Bool raise ExportError {
  let counts : Map[Int32, Int32] = Map([])
  for bound_ref in af.bounds {
    let loop_ref = match repo_get(ctx, bound_ref) {
      FaceOuterBound(b) => b.bound
      FaceBound(b) => b.bound
      _ => raise ExportError("glTF exporter: expected FACE_BOUND")
    }
    match repo_get(ctx, loop_ref) {
      EdgeLoop(el) =>
        for oe_ref in el.edges {
          match repo_get(ctx, oe_ref) {
            OrientedEdge(oe) => {
              let key = oe.edge_element.id.value
              let count = counts.get(key).unwrap_or(0)
              if count >= 1 {
                return true
              }
              counts.set(key, count + 1)
            }
            _ => ()
          }
        }
      _ => ()
    }
  }
  false
}

///|
/// single_bound_loop returns the sole bound loop of a face, or None when the
/// face has multiple bounds.
fn single_bound_loop(
  ctx : StepContext,
  af : @topology.AdvancedFace,
) -> (@step.Ref, Bool)? raise ExportError {
  if af.bounds.length() != 1 {
    return None
  }
  match repo_get(ctx, af.bounds[0]) {
    FaceOuterBound(b) => Some((b.bound, b.orientation))
    FaceBound(b) => Some((b.bound, b.orientation))
    _ => None
  }
}

///|
/// tessellate_periodic_band emits a full-revolution or partial band as a
/// structured strip between its two boundary rings. The periodic direction is
/// the ring's circular coordinate; interior rows are sampled along the other
/// parameter. Seam duplicates stay welded to a single station per ring.
fn tessellate_periodic_band(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  mb : MeshBuilder,
  uv_of : (Vec3) -> Vec2,
  normal_of : (Vec3) -> Vec3,
  point_of_uv : (Double, Double) -> Vec3,
  dual_periodic~ : Bool = false,
  curved~ : Bool = false,
) -> Bool raise ExportError {
  let (loop_ref, orientation) = match single_bound_loop(ctx, af) {
    Some(v) => v
    None => return false
  }
  let pts = sample_loop(ctx, loop_ref, orientation)
  if pts.length() < 3 {
    return false
  }
  let uvs : Array[Vec2] = []
  let mut prev_u = 0.0
  let mut prev_v = 0.0
  let mut first = true
  for p in pts {
    let raw = uv_of(p)
    let mut u = raw.0
    let mut v = raw.1
    if first {
      first = false
    } else {
      u = unwrap_periodic(u, prev_u)
      if dual_periodic {
        v = unwrap_periodic(v, prev_v)
      }
    }
    prev_u = u
    prev_v = v
    uvs.push((u, v))
  }
  let mut u_min = uvs[0].0
  let mut u_max = uvs[0].0
  let mut v_min = uvs[0].1
  let mut v_max = uvs[0].1
  for uv in uvs {
    if uv.0 < u_min {
      u_min = uv.0
    }
    if uv.0 > u_max {
      u_max = uv.0
    }
    if uv.1 < v_min {
      v_min = uv.1
    }
    if uv.1 > v_max {
      v_max = uv.1
    }
  }
  let ring_is_u = if dual_periodic {
    u_max - u_min >= v_max - v_min
  } else {
    true
  }
  let lo = if ring_is_u { v_min } else { u_min }
  let hi = if ring_is_u { v_max } else { u_max }
  let span = hi - lo
  if span <= @step.TOL_1E12 {
    return false
  }
  let tol = span * 1.0e-4
  let entries_a : Array[(Double, Vec3)] = []
  let entries_b : Array[(Double, Vec3)] = []
  for i in 0..<pts.length() {
    let coord = if ring_is_u { uvs[i].1 } else { uvs[i].0 }
    let raw = uv_of(pts[i])
    let ang = if ring_is_u { raw.0 } else { raw.1 }
    if (coord - lo).abs() <= tol {
      entries_a.push((ang, pts[i]))
    } else if (coord - hi).abs() <= tol {
      entries_b.push((ang, pts[i]))
    }
  }
  let (a_pts, a_ang) = collect_periodic_ring(entries_a)
  let (b_pts0, b_ang0) = collect_periodic_ring(entries_b)
  let n = a_pts.length()
  if n < 3 || b_pts0.length() != n {
    return false
  }
  let shift = match ring_align_shift(a_ang, b_ang0) {
    Some(s) => s
    None => return false
  }
  let b_pts : Array[Vec3] = []
  for i in 0..<n {
    b_pts.push(b_pts0[(i + shift) % n])
  }
  let mut steps = 1
  if curved {
    let computed = (n.to_double() * span / (2.0 * @math.PI)).round().to_int()
    steps = if computed < 2 { 2 } else { computed }
  }
  let rows : Array[Array[Vec3]] = []
  rows.push(a_pts)
  for k in 1..<steps {
    let mid = lo + span * k.to_double() / steps.to_double()
    let row : Array[Vec3] = []
    for ang in a_ang {
      if ring_is_u {
        row.push(point_of_uv(ang, mid))
      } else {
        row.push(point_of_uv(mid, ang))
      }
    }
    rows.push(row)
  }
  rows.push(b_pts)
  let sign = if af.same_sense { 1.0 } else { -1.0 }
  let add_tri = fn(pa : Vec3, pb : Vec3, pc : Vec3) -> Unit {
    let centroid : Vec3 = (
      (pa.0 + pb.0 + pc.0) / 3.0,
      (pa.1 + pb.1 + pc.1) / 3.0,
      (pa.2 + pb.2 + pc.2) / 3.0,
    )
    mb.add_triangle(pa, pb, pc, v_scale(normal_of(centroid), sign))
  }
  for k in 0..<steps {
    let r0 = rows[k]
    let r1 = rows[k + 1]
    for j in 0..<n {
      let jn = (j + 1) % n
      add_tri(r0[j], r0[jn], r1[jn])
      add_tri(r0[j], r1[jn], r1[j])
    }
  }
  true
}

///|
/// tessellate_rect_strip emits a partial band whose UV boundary is a rectangle
/// with two opposite rings at the v extremes and straight side edges. It
/// matches the ring vertices exactly and avoids long diagonals across adjacent
/// planar caps.
fn tessellate_rect_strip(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  mb : MeshBuilder,
  uv_of : (Vec3) -> Vec2,
  normal_of : (Vec3) -> Vec3,
) -> Bool raise ExportError {
  let (loop_ref, orientation) = match single_bound_loop(ctx, af) {
    Some(v) => v
    None => return false
  }
  let pts = sample_loop(ctx, loop_ref, orientation)
  if pts.length() < 3 {
    return false
  }
  let uvs : Array[Vec2] = []
  let mut prev_u = 0.0
  let mut first = true
  for p in pts {
    let raw = uv_of(p)
    let mut u = raw.0
    if first {
      first = false
    } else {
      u = unwrap_periodic(u, prev_u)
    }
    prev_u = u
    uvs.push((u, raw.1))
  }
  let mut v_min = uvs[0].1
  let mut v_max = uvs[0].1
  for uv in uvs {
    if uv.1 < v_min {
      v_min = uv.1
    }
    if uv.1 > v_max {
      v_max = uv.1
    }
  }
  let span = v_max - v_min
  if span <= @step.TOL_1E12 {
    return false
  }
  let tol = span * 1.0e-4
  for uv in uvs {
    if (uv.1 - v_min).abs() > tol && (uv.1 - v_max).abs() > tol {
      return false
    }
  }
  let low : Array[(Double, Vec3)] = []
  let high : Array[(Double, Vec3)] = []
  for i in 0..<pts.length() {
    let uv = uvs[i]
    if (uv.1 - v_min).abs() <= tol {
      low.push((uv.0, pts[i]))
    } else if (uv.1 - v_max).abs() <= tol {
      high.push((uv.0, pts[i]))
    }
  }
  let sort_unique = fn(
    entries_in : Array[(Double, Vec3)],
  ) -> (Array[Vec3], Array[Double]) {
    let entries = entries_in.copy()
    entries.sort_by(fn(a, b) { a.0.compare(b.0) })
    let out_pts : Array[Vec3] = []
    let out_us : Array[Double] = []
    for entry in entries {
      let dup = match out_us.last() {
        Some(last) => (entry.0 - last).abs() < 1.0e-7
        None => false
      }
      if !dup {
        out_pts.push(entry.1)
        out_us.push(entry.0)
      }
    }
    (out_pts, out_us)
  }
  let (a_pts, a_us) = sort_unique(low)
  let (b_pts, b_us) = sort_unique(high)
  let n = a_pts.length()
  if n < 3 || b_pts.length() != n {
    return false
  }
  let uspan = a_us[n - 1] - a_us[0]
  let utol = if uspan.abs() > 1.0e-9 { uspan.abs() * 1.0e-4 } else { 1.0e-6 }
  for i in 0..<n {
    if (a_us[i] - b_us[i]).abs() > utol {
      return false
    }
  }
  let sign = if af.same_sense { 1.0 } else { -1.0 }
  let add_tri = fn(pa : Vec3, pb : Vec3, pc : Vec3) -> Unit {
    let centroid : Vec3 = (
      (pa.0 + pb.0 + pc.0) / 3.0,
      (pa.1 + pb.1 + pc.1) / 3.0,
      (pa.2 + pb.2 + pc.2) / 3.0,
    )
    mb.add_triangle(pa, pb, pc, v_scale(normal_of(centroid), sign))
  }
  for i in 0..<(n - 1) {
    add_tri(a_pts[i], b_pts[i], b_pts[i + 1])
    add_tri(a_pts[i], b_pts[i + 1], a_pts[i + 1])
  }
  true
}

///|
/// tessellate_uv_surface tessellates a curved face by mapping its boundary
/// loops into the surface's (u, v) parameter space, triangulating that domain,
/// and emitting the triangles with the analytic surface normal. It respects
/// partial trims and holes, unlike a full-circle band sweep.
fn tessellate_uv_surface(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  mb : MeshBuilder,
  uv_of : (Vec3) -> Vec2,
  normal_of : (Vec3) -> Vec3,
  periodic_v~ : Bool = false,
) -> Unit raise ExportError {
  let pts3d : Array[Vec3] = []
  let pts2d : Array[Vec2] = []
  let mut outer : Array[Int32] = []
  let holes : Array[Array[Int32]] = []
  for bound_ref in af.bounds {
    let (loop_ref, orientation, is_outer) = match repo_get(ctx, bound_ref) {
      FaceOuterBound(b) => (b.bound, b.orientation, true)
      FaceBound(b) => (b.bound, b.orientation, false)
      _ => raise ExportError("glTF exporter: expected FACE_BOUND")
    }
    let loop_pts = sample_loop(ctx, loop_ref, orientation)
    if loop_pts.length() < 3 {
      continue
    }
    let idx : Array[Int32] = []
    let mut prev_u = 0.0
    let mut prev_v = 0.0
    let mut first = true
    for p in loop_pts {
      let raw = uv_of(p)
      let mut u = raw.0
      let mut v = raw.1
      if first {
        first = false
      } else {
        u = unwrap_periodic(u, prev_u)
        if periodic_v {
          v = unwrap_periodic(v, prev_v)
        }
      }
      prev_u = u
      prev_v = v
      let base = pts3d.length()
      pts3d.push(p)
      pts2d.push((u, v))
      idx.push(base)
    }
    if is_outer {
      outer = idx
    } else {
      holes.push(idx)
    }
  }
  if outer.length() < 3 {
    return
  }
  let sign = if af.same_sense { 1.0 } else { -1.0 }
  for tri in triangulate_face_2d(pts2d, outer, holes) {
    let (i0, i1, i2) = tri
    let a = pts3d[i0]
    let b = pts3d[i1]
    let c = pts3d[i2]
    let centroid : Vec3 = (
      (a.0 + b.0 + c.0) / 3.0,
      (a.1 + b.1 + c.1) / 3.0,
      (a.2 + b.2 + c.2) / 3.0,
    )
    let wanted = v_scale(normal_of(centroid), sign)
    mb.add_triangle(a, b, c, wanted)
  }
}

///|
fn tessellate_cylinder(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  cs : @geometry.CylindricalSurface,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let (o, a, x) = axis2_frame(ctx, cs.position)
  let y = v_norm(v_cross(a, x))
  let uv_of = fn(p : Vec3) -> Vec2 {
    let rel = v_sub(p, o)
    (@math.atan2(v_dot(rel, y), v_dot(rel, x)), v_dot(rel, a))
  }
  let normal_of = fn(p : Vec3) -> Vec3 {
    let rel = v_sub(p, o)
    let axial = v_scale(a, v_dot(rel, a))
    v_norm(v_sub(rel, axial))
  }
  let r = parse_num(cs.radius_literal)
  let point_of_uv = fn(u : Double, v : Double) -> Vec3 {
    let radial = v_add(v_scale(x, @math.cos(u)), v_scale(y, @math.sin(u)))
    v_add(v_add(o, v_scale(a, v)), v_scale(radial, r))
  }
  if face_has_duplicate_edge(ctx, af) {
    if tessellate_periodic_band(ctx, af, mb, uv_of, normal_of, point_of_uv) {
      return
    }
  }
  if tessellate_rect_strip(ctx, af, mb, uv_of, normal_of) {
    return
  }
  tessellate_uv_surface(ctx, af, mb, uv_of, normal_of)
}

///|
fn tessellate_conical(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  cs : @geometry.ConicalSurface,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let (o, a, x) = axis2_frame(ctx, cs.position)
  let y = v_norm(v_cross(a, x))
  let alpha = parse_num(cs.semi_angle_literal)
  let cos_a = @math.cos(alpha)
  let sin_a = @math.sin(alpha)
  let uv_of = fn(p : Vec3) -> Vec2 {
    let rel = v_sub(p, o)
    (@math.atan2(v_dot(rel, y), v_dot(rel, x)), v_dot(rel, a))
  }
  let normal_of = fn(p : Vec3) -> Vec3 {
    let rel = v_sub(p, o)
    let rx = v_dot(rel, x)
    let ry = v_dot(rel, y)
    let radial = v_norm(v_add(v_scale(x, rx), v_scale(y, ry)))
    v_norm(v_sub(v_scale(radial, cos_a), v_scale(a, sin_a)))
  }
  let r0 = parse_num(cs.radius_literal)
  let tan_a = @math.tan(alpha)
  let point_of_uv = fn(u : Double, v : Double) -> Vec3 {
    let radial = v_add(v_scale(x, @math.cos(u)), v_scale(y, @math.sin(u)))
    let rad = r0 + v * tan_a
    v_add(v_add(o, v_scale(a, v)), v_scale(radial, rad))
  }
  if face_has_duplicate_edge(ctx, af) {
    if tessellate_periodic_band(ctx, af, mb, uv_of, normal_of, point_of_uv) {
      return
    }
  }
  if tessellate_rect_strip(ctx, af, mb, uv_of, normal_of) {
    return
  }
  tessellate_uv_surface(ctx, af, mb, uv_of, normal_of)
}

///|
fn tessellate_torus(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  ts : @geometry.ToroidalSurface,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let (o, a, x) = axis2_frame(ctx, ts.position)
  let y = v_norm(v_cross(a, x))
  let major = parse_num(ts.major_radius_literal)
  let uv_of = fn(p : Vec3) -> Vec2 {
    let rel = v_sub(p, o)
    let u = @math.atan2(v_dot(rel, y), v_dot(rel, x))
    let radial = v_add(v_scale(x, @math.cos(u)), v_scale(y, @math.sin(u)))
    let rho = v_dot(rel, radial) - major
    let axial = v_dot(rel, a)
    (u, @math.atan2(axial, rho))
  }
  let normal_of = fn(p : Vec3) -> Vec3 {
    let rel = v_sub(p, o)
    let u = @math.atan2(v_dot(rel, y), v_dot(rel, x))
    let radial = v_add(v_scale(x, @math.cos(u)), v_scale(y, @math.sin(u)))
    let tube_center = v_add(o, v_scale(radial, major))
    v_norm(v_sub(p, tube_center))
  }
  let minor = parse_num(ts.minor_radius_literal)
  let point_of_uv = fn(u : Double, phi : Double) -> Vec3 {
    let radial = v_add(v_scale(x, @math.cos(u)), v_scale(y, @math.sin(u)))
    let ring_r = major + minor * @math.cos(phi)
    let axial = minor * @math.sin(phi)
    v_add(v_add(o, v_scale(radial, ring_r)), v_scale(a, axial))
  }
  if face_has_duplicate_edge(ctx, af) {
    if tessellate_periodic_band(
        ctx,
        af,
        mb,
        uv_of,
        normal_of,
        point_of_uv,
        dual_periodic=true,
        curved=true,
      ) {
      return
    }
  }
  tessellate_uv_surface(ctx, af, mb, uv_of, normal_of, periodic_v=true)
}

///|
/// tessellate_sphere_poles emits a full-revolution spherical cap or sphere as
/// a latitude/longitude grid. Rim angles are taken from the face's rim-circle
/// samples so the seam welds to adjacent planar annuli.
fn tessellate_sphere_poles(
  af : @topology.AdvancedFace,
  o : Vec3,
  a : Vec3,
  x : Vec3,
  r : Double,
  phi_min : Double,
  phi_max : Double,
  north : Bool,
  south : Bool,
  rim_angles : Array[Double],
  mb : MeshBuilder,
) -> Unit {
  let y = v_norm(v_cross(a, x))
  let theta_list : Array[Double] = if rim_angles.length() >= 3 {
    rim_angles
  } else {
    let m = gltf_segments
    let out : Array[Double] = []
    for j in 0..<m {
      out.push(2.0 * @math.PI * j.to_double() / m.to_double())
    }
    out
  }
  let ncol = theta_list.length()
  let point = fn(theta : Double, phi : Double) -> Vec3 {
    let cp = @math.cos(phi)
    let sp = @math.sin(phi)
    let radial = v_add(
      v_scale(x, @math.cos(theta)),
      v_scale(y, @math.sin(theta)),
    )
    v_add(o, v_scale(v_add(v_scale(radial, cp), v_scale(a, sp)), r))
  }
  let span = phi_max - phi_min
  let computed = (ncol.to_double() * span / (2.0 * @math.PI)).round().to_int()
  let steps = if computed < 8 { 8 } else { computed }
  let rows : Array[Array[Vec3]] = []
  let south_pt = v_sub(o, v_scale(a, r))
  let north_pt = v_add(o, v_scale(a, r))
  for i in 0..<=steps {
    let phi = phi_min + span * i.to_double() / steps.to_double()
    if i == 0 && south {
      rows.push([south_pt])
    } else if i == steps && north {
      rows.push([north_pt])
    } else {
      let ring : Array[Vec3] = []
      for theta in theta_list {
        ring.push(point(theta, phi))
      }
      rows.push(ring)
    }
  }
  let sign = if af.same_sense { 1.0 } else { -1.0 }
  let add_tri = fn(pa : Vec3, pb : Vec3, pc : Vec3) -> Unit {
    let centroid : Vec3 = (
      (pa.0 + pb.0 + pc.0) / 3.0,
      (pa.1 + pb.1 + pc.1) / 3.0,
      (pa.2 + pb.2 + pc.2) / 3.0,
    )
    let outward = v_norm(v_sub(centroid, o))
    mb.add_triangle(pa, pb, pc, v_scale(outward, sign))
  }
  for i in 0..<steps {
    let row0 = rows[i]
    let row1 = rows[i + 1]
    if row0.length() == 1 && row1.length() == 1 {
      continue
    } else if row0.length() == 1 {
      let pole = row0[0]
      for j in 0..<ncol {
        let jn = (j + 1) % ncol
        add_tri(pole, row1[j], row1[jn])
      }
    } else if row1.length() == 1 {
      let pole = row1[0]
      for j in 0..<ncol {
        let jn = (j + 1) % ncol
        add_tri(row0[j], row0[jn], pole)
      }
    } else {
      for j in 0..<ncol {
        let jn = (j + 1) % ncol
        add_tri(row0[j], row0[jn], row1[jn])
        add_tri(row0[j], row1[jn], row1[j])
      }
    }
  }
}

///|
fn tessellate_sphere(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  ss : @geometry.SphericalSurface,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let (o, a, x) = axis2_frame(ctx, ss.position)
  let y = v_norm(v_cross(a, x))
  let r = parse_num(ss.radius_literal)
  if r <= @step.TOL_1E12 {
    return
  }

  // Check for a seam edge reused in both directions, which marks a full
  // revolution cap/sphere whose pole collapses the parameter domain.
  let seam_counts : Map[Int32, Int32] = Map([])
  let mut has_duplicate_edge = false
  let loops : Array[Array[Vec3]] = []
  let mut phi_min = @math.PI / 2.0
  let mut phi_max = -@math.PI / 2.0
  let mut has_north = false
  let mut has_south = false
  let tol = if r > 1.0 { r * 1.0e-4 } else { 1.0e-4 }
  let north_pt = v_add(o, v_scale(a, r))
  let south_pt = v_sub(o, v_scale(a, r))
  for bound_ref in af.bounds {
    let (loop_ref, orientation) = match repo_get(ctx, bound_ref) {
      FaceOuterBound(b) => (b.bound, b.orientation)
      FaceBound(b) => (b.bound, b.orientation)
      _ => raise ExportError("glTF exporter: expected FACE_BOUND")
    }
    match repo_get(ctx, loop_ref) {
      EdgeLoop(el) =>
        for oe_ref in el.edges {
          match repo_get(ctx, oe_ref) {
            OrientedEdge(oe) =>
              match repo_get(ctx, oe.edge_element) {
                EdgeCurve(_) => {
                  let key = oe.edge_element.id.value
                  let count = seam_counts.get(key).unwrap_or(0)
                  seam_counts.set(key, count + 1)
                  if count >= 1 {
                    has_duplicate_edge = true
                  }
                }
                _ => ()
              }
            _ => ()
          }
        }
      _ => ()
    }
    let pts = sample_loop(ctx, loop_ref, orientation)
    loops.push(pts)
    for p in pts {
      let rel = v_sub(p, o)
      let h = v_dot(rel, a) / r
      let clamped = if h > 1.0 { 1.0 } else if h < -1.0 { -1.0 } else { h }
      let phi = @math.asin(clamped)
      if phi < phi_min {
        phi_min = phi
      }
      if phi > phi_max {
        phi_max = phi
      }
      if v_len(v_sub(p, north_pt)) <= tol {
        has_north = true
      }
      if v_len(v_sub(p, south_pt)) <= tol {
        has_south = true
      }
    }
  }

  //
  if has_duplicate_edge && (has_north || has_south) {
    let rim_angles : Array[Double] = []
    if has_north != has_south {
      let rim_phi = if has_north { phi_min } else { phi_max }
      for pts in loops {
        for p in pts {
          let rel = v_sub(p, o)
          let h = v_dot(rel, a) / r
          let clamped = if h > 1.0 { 1.0 } else if h < -1.0 { -1.0 } else { h }
          let phi = @math.asin(clamped)
          if (phi - rim_phi).abs() <= 1.0e-4 {
            let th = @math.atan2(v_dot(rel, y), v_dot(rel, x))
            let mut dup = false
            for existing in rim_angles {
              let d = (existing - th).abs()
              if d < 1.0e-6 || (2.0 * @math.PI - d).abs() < 1.0e-6 {
                dup = true
                break
              }
            }
            if !dup {
              rim_angles.push(th)
            }
          }
        }
      }
      rim_angles.sort()
    }
    tessellate_sphere_poles(
      af, o, a, x, r, phi_min, phi_max, has_north, has_south, rim_angles, mb,
    )
    return
  }
  let uv_of = fn(p : Vec3) -> Vec2 {
    let rel = v_sub(p, o)
    let u = @math.atan2(v_dot(rel, y), v_dot(rel, x))
    let h = v_dot(rel, a) / r
    let clamped = if h > 1.0 { 1.0 } else if h < -1.0 { -1.0 } else { h }
    (u, @math.asin(clamped))
  }
  let normal_of = fn(p : Vec3) -> Vec3 { v_norm(v_sub(p, o)) }
  let point_of_uv = fn(theta : Double, phi : Double) -> Vec3 {
    let cp = @math.cos(phi)
    let sp = @math.sin(phi)
    let radial = v_add(
      v_scale(x, @math.cos(theta)),
      v_scale(y, @math.sin(theta)),
    )
    v_add(o, v_scale(v_add(v_scale(radial, cp), v_scale(a, sp)), r))
  }
  if has_duplicate_edge {
    if tessellate_periodic_band(
        ctx,
        af,
        mb,
        uv_of,
        normal_of,
        point_of_uv,
        curved=true,
      ) {
      return
    }
  }
  tessellate_uv_surface(ctx, af, mb, uv_of, normal_of)
}

///|
fn sample_closed_curve(
  ctx : StepContext,
  curve_ref : @step.Ref,
) -> Array[Vec3] raise ExportError {
  match repo_get(ctx, curve_ref) {
    BSplineCurveWithKnots(b) => sample_bspline(ctx, b, closed=true, along=true)
    Circle(c) => {
      let r = parse_num(c.radius_literal)
      let (o, a, x) = axis2_frame(ctx, c.position)
      let y = v_norm(v_cross(a, x))
      let m = gltf_segments
      let out : Array[Vec3] = []
      for i in 0..<m {
        let th = 2.0 * @math.PI * i.to_double() / m.to_double()
        let radial = v_add(v_scale(x, @math.cos(th)), v_scale(y, @math.sin(th)))
        out.push(v_add(o, v_scale(radial, r)))
      }
      out
    }
    Polyline(p) => {
      let pts = p.points.map(r => point_of(ctx, r))
      if pts.length() > 1 &&
        v_len(v_sub(pts[0], pts[pts.length() - 1])) <= @step.TOL_1E12 {
        let _ = pts.pop()
      }
      pts
    }
    _ => raise ExportError("glTF exporter: unsupported swept curve")
  }
}

///|
fn tessellate_extrusion(
  ctx : StepContext,
  af : @topology.AdvancedFace,
  s : @geometry.SurfaceOfLinearExtrusion,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let (direction, magnitude) = match repo_get(ctx, s.extrusion_axis) {
    Vector(v) => (v_norm(direction_of(ctx, v.orientation)), v.magnitude)
    _ => raise ExportError("glTF exporter: expected VECTOR")
  }
  let vec = v_scale(direction, magnitude)
  let base = sample_closed_curve(ctx, s.swept_curve)
  let n = base.length()
  if n < 3 {
    return
  }
  let sign = if af.same_sense { 1.0 } else { -1.0 }

  //
  for i in 0..<n {
    let j = (i + 1) % n
    let tangent = v_sub(base[j], base[i])
    if v_len(tangent) < @step.TOL_1E14 {
      continue
    }
    let wanted = v_scale(v_norm(v_cross(tangent, vec)), sign)
    let bi = base[i]
    let bj = base[j]
    let ti = v_add(bi, vec)
    let tj = v_add(bj, vec)
    mb.add_triangle(bi, bj, tj, wanted)
    mb.add_triangle(bi, tj, ti, wanted)
  }
}

///|
fn tessellate_face(
  ctx : StepContext,
  face_ref : @step.Ref,
  mb : MeshBuilder,
) -> Unit raise ExportError {
  let af = match repo_get(ctx, face_ref) {
    AdvancedFace(a) => a
    _ => raise ExportError("glTF exporter: expected ADVANCED_FACE")
  }

  //
  match repo_get(ctx, af.surface) {
    Plane(p) => tessellate_plane(ctx, af, p, mb)
    CylindricalSurface(c) => tessellate_cylinder(ctx, af, c, mb)
    ConicalSurface(c) => tessellate_conical(ctx, af, c, mb)
    SphericalSurface(s) => tessellate_sphere(ctx, af, s, mb)
    ToroidalSurface(t) => tessellate_torus(ctx, af, t, mb)
    SurfaceOfLinearExtrusion(s) => tessellate_extrusion(ctx, af, s, mb)
    _ =>
      raise ExportError(
        "glTF exporter: unsupported face surface for '\{af.name}'; only PLANE, CYLINDRICAL_SURFACE, CONICAL_SURFACE, SPHERICAL_SURFACE, TOROIDAL_SURFACE, and SURFACE_OF_LINEAR_EXTRUSION are tessellated",
      )
  }
}

///|
/// collect_faces_for_node compiles one top-level node exactly as
/// `Design::compile` does and returns its ADVANCED_FACE references.
fn collect_faces_for_node(
  ctx : StepContext,
  node : SceneNode,
) -> Array[@step.Ref] {
  match node.shape {
    Union(u) => {
      if u.nodes.length() == 0 {
        return []
      }
      let parent = Transform::from_node(node)
      if u.nodes.length() == 1 {
        return compile_node_shape(
          ctx,
          { ..u.nodes[0], name: node.name, },
          parent=Some(parent),
        )
      }
      let faces : Array[@step.Ref] = []
      for child in u.nodes {
        faces.push_iter(
          compile_node_shape(ctx, child, parent=Some(parent)).iter(),
        )
      }
      faces
    }
    Difference(d) => {
      let parent = Transform::from_node(node)
      if d.cutters.length() == 0 {
        return compile_node_shape(
          ctx,
          { ..d.base, name: node.name, },
          parent=Some(parent),
        )
      }
      let faces : Array[@step.Ref] = []
      faces.push_iter(
        compile_node_shape(ctx, d.base, parent=Some(parent)).iter(),
      )
      for cutter in d.cutters {
        faces.push_iter(
          compile_node_shape(ctx, cutter, reverse=true, parent=Some(parent)).iter(),
        )
      }
      faces
    }
    _ => compile_node_shape(ctx, node)
  }
}

///|
/// validate_gltf_node rejects shape families that cannot be tessellated
/// directly by the in-process glTF exporter (edge features that require a
/// kernel, and imported STEP solids whose B-Rep is not compiled from DSL
/// nodes).
fn validate_gltf_node(node : SceneNode) -> Unit raise ExportError {
  match node.shape {
    Fillet(_) | Chamfer(_) =>
      raise ExportError(
        "glTF exporter: edge feature '\{node.name}' cannot be tessellated directly; evaluate with Design::to_step_evaluated() (SolidCore) and convert with scripts/step_to_glb.py",
      )
    ImportedStep(_) =>
      raise ExportError(
        "glTF exporter: imported STEP '\{node.name}' cannot be tessellated directly; export STEP (or bake with Design::to_step_evaluated()) and convert with scripts/step_to_glb.py (SolidCore)",
      )
    Union(u) =>
      for child in u.nodes {
        validate_gltf_node(child)
      }
    Difference(d) => {
      validate_gltf_node(d.base)
      for cutter in d.cutters {
        validate_gltf_node(cutter)
      }
    }
    _ => ()
  }
}

///|
/// Design::to_gltf_build is the raising core shared by `to_gltf` and
/// `to_gltf_checked`. It serializes the design as a self-contained glTF 2.0
/// JSON document with an embedded base64 buffer, one mesh per `SceneNode`.
///
/// Coordinates are Z-up (STEP convention). Faces on unsupported surfaces
/// (such as raw B-spline surfaces) are rejected rather than emitted as an
/// invalid mesh.
fn Design::to_gltf_build(self : Design) -> String raise ExportError {
  let ctx = StepContext::new(snapping?=self.snapping)
  ctx.init_standard_context(self.name)
  let prims : Array[GltfPrim] = []
  for node in self.nodes {
    validate_gltf_node(node)
    let mb = MeshBuilder::new()
    for face_ref in collect_faces_for_node(ctx, node) {
      tessellate_face(ctx, face_ref, mb)
    }
    if mb.indices.is_empty() {
      continue
    }
    let (positions, normals) = mb.finalize()
    prims.push({
      name: node.name,
      color: node.color,
      positions,
      normals,
      indices: mb.indices,
    })
  }

  //
  build_gltf(prims)
}

///|
/// Design::to_gltf serializes the design as a self-contained glTF 2.0 JSON
/// document with an embedded base64 buffer, one mesh per `SceneNode`.
///
/// Coordinates are Z-up (STEP convention). Faces on unsupported surfaces
/// (such as raw B-spline surfaces) are rejected rather than emitted as an
/// invalid mesh. Aborts with the exporter's message on failure; use
/// `to_gltf_checked` to recover instead.
pub fn Design::to_gltf(self : Design) -> String {
  self.to_gltf_build() catch {
    ExportError(msg) => abort(msg)
  }
}

///|
/// Design::to_gltf_checked is the recoverable form of `to_gltf`: it raises
/// `ExportError` instead of aborting when the export cannot be produced, so
/// library callers can catch it with `try`/`catch`.
pub fn Design::to_gltf_checked(self : Design) -> String raise ExportError {
  self.to_gltf_build()
}

///|
/// Design::to_gltf_file writes the design's glTF document to `out_path`.
pub async fn Design::to_gltf_file(self : Design, out_path : String?) -> Unit {
  write_text_file(self.to_gltf(), out_path)
}

///|
fn json_int(n : Int32) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
fn json_num(n : Double) -> Json {
  Json::number(n)
}

///|
fn json_str(s : String) -> Json {
  Json::string(s)
}

///|
fn json_obj(pairs : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([])
  for p in pairs {
    m.set(p.0, p.1)
  }

  //
  Json::object(m)
}

///|
fn vec_bounds(pts : Array[Vec3]) -> (Vec3, Vec3) {
  let mut mn = (1.0e300, 1.0e300, 1.0e300)
  let mut mx = (-1.0e300, -1.0e300, -1.0e300)
  for p in pts {
    if p.0 < mn.0 {
      mn = (p.0, mn.1, mn.2)
    }
    if p.1 < mn.1 {
      mn = (mn.0, p.1, mn.2)
    }
    if p.2 < mn.2 {
      mn = (mn.0, mn.1, p.2)
    }
    if p.0 > mx.0 {
      mx = (p.0, mx.1, mx.2)
    }
    if p.1 > mx.1 {
      mx = (mx.0, p.1, mx.2)
    }
    if p.2 > mx.2 {
      mx = (mx.0, mx.1, p.2)
    }
  }

  //
  (mn, mx)
}

///|
fn pad_to_4(buf : @buffer.Buffer) -> Unit {
  while buf.length() % 4 != 0 {
    buf.write_byte(b'\x00')
  }
}

///|
fn buffer_view_json(off : Int32, len : Int32, target : Int32) -> Json {
  json_obj([
    ("buffer", json_int(0)),
    ("byteOffset", json_int(off)),
    ("byteLength", json_int(len)),
    ("target", json_int(target)),

    //
  ])
}

///|
fn accessor_json(
  bv : Int32,
  component_type : Int32,
  count : Int32,
  ty : String,
  bounds : (Vec3, Vec3)?,
) -> Json {
  let pairs : Array[(String, Json)] = [
    ("bufferView", json_int(bv)),
    ("byteOffset", json_int(0)),
    ("componentType", json_int(component_type)),
    ("count", json_int(count)),
    ("type", json_str(ty)),
  ]
  match bounds {
    Some((mn, mx)) => {
      pairs.push(
        ("min", Json::array([json_num(mn.0), json_num(mn.1), json_num(mn.2)])),
      )
      pairs.push(
        ("max", Json::array([json_num(mx.0), json_num(mx.1), json_num(mx.2)])),
      )
    }
    None => ()
  }

  //
  json_obj(pairs)
}

///|
fn build_gltf(prims : Array[GltfPrim]) -> String {
  let empty : Array[Byte] = []
  let buf = @buffer.from_array(empty)
  let buffer_views : Array[Json] = []
  let accessors : Array[Json] = []
  let meshes : Array[Json] = []
  let nodes : Array[Json] = []
  let materials : Array[Json] = []
  let scene_nodes : Array[Json] = []

  for pi in 0..<prims.length() {
    let prim = prims[pi]
    let nverts = prim.positions.length()
    // POSITION
    pad_to_4(buf)
    let pos_off = buf.length()
    for p in prim.positions {
      buf.write_float_le(Float::from_double(p.0))
      buf.write_float_le(Float::from_double(p.1))
      buf.write_float_le(Float::from_double(p.2))
    }
    let pos_bv = buffer_views.length()
    buffer_views.push(buffer_view_json(pos_off, buf.length() - pos_off, 34962))
    let (mn, mx) = vec_bounds(prim.positions)
    let pos_acc = accessors.length()
    accessors.push(accessor_json(pos_bv, 5126, nverts, "VEC3", Some((mn, mx))))
    // NORMAL
    pad_to_4(buf)
    let nrm_off = buf.length()
    for n in prim.normals {
      buf.write_float_le(Float::from_double(n.0))
      buf.write_float_le(Float::from_double(n.1))
      buf.write_float_le(Float::from_double(n.2))
    }
    let nrm_bv = buffer_views.length()
    buffer_views.push(buffer_view_json(nrm_off, buf.length() - nrm_off, 34962))
    let nrm_acc = accessors.length()
    accessors.push(accessor_json(nrm_bv, 5126, nverts, "VEC3", None))
    // indices
    pad_to_4(buf)
    let idx_off = buf.length()
    for i in prim.indices {
      buf.write_int_le(i)
    }
    let idx_bv = buffer_views.length()
    buffer_views.push(buffer_view_json(idx_off, buf.length() - idx_off, 34963))
    let idx_acc = accessors.length()
    accessors.push(
      accessor_json(idx_bv, 5125, prim.indices.length(), "SCALAR", None),
    )
    // mesh, material, node
    let mesh_index = meshes.length()
    meshes.push(
      json_obj([
        ("name", json_str(prim.name)),
        (
          "primitives",
          Json::array([
            json_obj([
              (
                "attributes",
                json_obj([
                  ("POSITION", json_int(pos_acc)),
                  ("NORMAL", json_int(nrm_acc)),
                ]),
              ),
              ("indices", json_int(idx_acc)),
              ("material", json_int(pi)),
              ("mode", json_int(4)),
            ]),
          ]),
        ),
      ]),
    )
    let color = prim.color
    materials.push(
      json_obj([
        ("name", json_str(prim.name)),
        (
          "pbrMetallicRoughness",
          json_obj([
            (
              "baseColorFactor",
              Json::array([
                json_num(color.r),
                json_num(color.g),
                json_num(color.b),
                json_num(1.0),
              ]),
            ),
            ("metallicFactor", json_num(0.0)),
            ("roughnessFactor", json_num(1.0)),
          ]),
        ),
      ]),
    )
    nodes.push(
      json_obj([("mesh", json_int(mesh_index)), ("name", json_str(prim.name))]),
    )
    scene_nodes.push(json_int(pi))
  }

  // Assemble the document JSON.
  let b64 = @base64.std_encode2str(buf.to_bytes().to_fixedarray())
  let doc = json_obj([
    (
      "asset",
      json_obj([
        ("version", json_str("2.0")),
        ("generator", json_str("gmlewis/step/cad")),
      ]),
    ),
    ("scene", json_int(0)),
    ("scenes", Json::array([json_obj([("nodes", Json::array(scene_nodes))])])),
    ("nodes", Json::array(nodes)),
    ("meshes", Json::array(meshes)),
    ("materials", Json::array(materials)),
    ("accessors", Json::array(accessors)),
    ("bufferViews", Json::array(buffer_views)),
    (
      "buffers",
      Json::array([
        json_obj([
          ("byteLength", json_int(buf.length())),
          ("uri", json_str("data:application/octet-stream;base64," + b64)),
        ]),
      ]),
    ),
  ])

  //
  doc.stringify()
}
