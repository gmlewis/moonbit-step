///|
/// CAD_LENGTH_EPS is the linear coincidence tolerance for boundary checks.
const CAD_LENGTH_EPS : Double = 1.0e-9

///|
/// CAD_AREA_EPS is the area/perimeter degeneracy tolerance.
const CAD_AREA_EPS : Double = 1.0e-12

///|
/// CAD_ANGLE_EPS is the angular/radius agreement tolerance in radians.
const CAD_ANGLE_EPS : Double = 1.0e-6

///|
/// CAD_DEGENERATE_EPS is the threshold below which a length, area, or volume
/// is treated as zero.
const CAD_DEGENERATE_EPS : Double = 1.0e-12

///|
/// Signed area of a 2D polygon in square millimetres; positive when the loop
/// is counter-clockwise, negative when clockwise.
pub fn polygon_area_2d(pts : Array[Vec2]) -> Double {
  let n = pts.length()
  if n < 3 {
    return 0.0
  }
  let mut area = 0.0
  for i in 0..<n {
    let j = (i + 1) % n
    area = area + (pts[i].0 * pts[j].1 - pts[j].0 * pts[i].1)
  }
  area / 2.0
}

///|
/// Return the loop oriented counter-clockwise (reversed copy when the signed
/// area is negative); returns the input unchanged otherwise.
pub fn force_ccw(pts : Array[Vec2]) -> Array[Vec2] {
  if polygon_area_2d(pts) < 0.0 {
    pts.rev()
  } else {
    pts
  }
}

///|
/// Return the loop oriented clockwise (reversed copy when the signed area is
/// positive); returns the input unchanged otherwise.
pub fn force_cw(pts : Array[Vec2]) -> Array[Vec2] {
  if polygon_area_2d(pts) > 0.0 {
    pts.rev()
  } else {
    pts
  }
}

///|
/// Ray-casting point-in-polygon test in the XY plane; boundary behaviour is
/// unspecified, so callers that need a strict interior test should offset the
/// probe point.
pub fn is_point_in_polygon(p : Vec2, poly : Array[Vec2]) -> Bool {
  let n = poly.length()
  if n < 3 {
    return false
  }
  let mut inside = false
  let (px, py) = p
  for i in 0..<n {
    let j = (i + 1) % n
    let (xi, yi) = poly[i]
    let (xj, yj) = poly[j]
    let intersect = (yi > py) != (yj > py) &&
      px < (xj - xi) * (py - yi) / (yj - yi) + xi
    if intersect {
      inside = !inside
    }
  }

  //
  inside
}

///|
/// Area vector of the given vertex cycle: the cross product summed over each
/// edge, with magnitude twice the face area in mm^2 and direction along the
/// face normal.
pub fn cycle_area_3d(pts : Array[Vec3], cycle : Array[Int32]) -> Vec3 {
  let n = cycle.length()
  if n < 3 {
    return (0.0, 0.0, 0.0)
  }
  let mut ax = 0.0
  let mut ay = 0.0
  let mut az = 0.0
  for i in 0..<n {
    let j = (i + 1) % n
    let (x1, y1, z1) = pts[cycle[i]]
    let (x2, y2, z2) = pts[cycle[j]]
    ax = ax + (y1 * z2 - z1 * y2)
    ay = ay + (z1 * x2 - x1 * z2)
    az = az + (x1 * y2 - y1 * x2)
  }

  //
  (ax / 2.0, ay / 2.0, az / 2.0)
}

///|
fn v_sub(a : Vec3, b : Vec3) -> Vec3 {
  let (ax, ay, az) = a
  let (bx, by, bz) = b

  //
  (ax - bx, ay - by, az - bz)
}

///|
fn v_cross(a : Vec3, b : Vec3) -> Vec3 {
  let (ax, ay, az) = a
  let (bx, by, bz) = b

  //
  (ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx)
}

///|
fn v_dot(a : Vec3, b : Vec3) -> Double {
  let (ax, ay, az) = a
  let (bx, by, bz) = b

  //
  ax * bx + ay * by + az * bz
}

///|
fn v_len(a : Vec3) -> Double {
  let (x, y, z) = a

  //
  Double::sqrt(x * x + y * y + z * z)
}

///|
fn v_norm(a : Vec3) -> Vec3 {
  let l = v_len(a)

  //
  if l == 0.0 {
    (1.0, 0.0, 0.0)
  } else {
    let (x, y, z) = a
    (x / l, y / l, z / l)
  }
}

///|
fn reverse_cycle(verts : Array[Int32]) -> Array[Int32] {
  verts.rev()
}

///|
/// Rotate `p` by `rx`, `ry`, `rz` degrees using the `Rz * Ry * Rx` convention.
pub fn rotate_point(p : Vec3, rx : Double, ry : Double, rz : Double) -> Vec3 {
  let m = rotation_matrix(rx, ry, rz)

  //
  apply_matrix(m, p)
}

///|
#derive(Debug, Eq)
/// Row-major 3x3 rotation matrix (degrees in, unitless out); used to compose
/// and invert node orientations.
pub(all) struct Matrix3x3 {
  /// Row 0, column 0.
  m00 : Double
  /// Row 0, column 1.
  m01 : Double
  /// Row 0, column 2.
  m02 : Double
  /// Row 1, column 0.
  m10 : Double
  /// Row 1, column 1.
  m11 : Double
  /// Row 1, column 2.
  m12 : Double
  /// Row 2, column 0.
  m20 : Double
  /// Row 2, column 1.
  m21 : Double
  /// Row 2, column 2.
  m22 : Double
}

///|
pub extend Matrix3x3 with @debug.Debug::{to_repr}

///|
pub extend Matrix3x3 with Eq::{not_equal, equal}

///|
fn rotation_matrix(rx : Double, ry : Double, rz : Double) -> Matrix3x3 {
  let rad_x = rx * @math.PI / 180.0
  let rad_y = ry * @math.PI / 180.0
  let rad_z = rz * @math.PI / 180.0
  let sx = @math.sin(rad_x)
  let cx = @math.cos(rad_x)
  let sy = @math.sin(rad_y)
  let cy = @math.cos(rad_y)
  let sz = @math.sin(rad_z)
  let cz = @math.cos(rad_z)

  // Combined matrix Rz * Ry * Rx
  Matrix3x3::{
    m00: cy * cz,
    m01: sx * sy * cz - cx * sz,
    m02: cx * sy * cz + sx * sz,
    m10: cy * sz,
    m11: sx * sy * sz + cx * cz,
    m12: cx * sy * sz - sx * cz,
    m20: -sy,
    m21: sx * cy,
    m22: cx * cy,
  }
}

///|
fn apply_matrix(m : Matrix3x3, p : Vec3) -> Vec3 {
  let (x, y, z) = p
  (
    m.m00 * x + m.m01 * y + m.m02 * z,
    m.m10 * x + m.m11 * y + m.m12 * z,
    m.m20 * x + m.m21 * y + m.m22 * z,

    //
  )
}

///|
fn multiply_matrices(a : Matrix3x3, b : Matrix3x3) -> Matrix3x3 {
  Matrix3x3::{
    m00: a.m00 * b.m00 + a.m01 * b.m10 + a.m02 * b.m20,
    m01: a.m00 * b.m01 + a.m01 * b.m11 + a.m02 * b.m21,
    m02: a.m00 * b.m02 + a.m01 * b.m12 + a.m02 * b.m22,
    m10: a.m10 * b.m00 + a.m11 * b.m10 + a.m12 * b.m20,
    m11: a.m10 * b.m01 + a.m11 * b.m11 + a.m12 * b.m21,
    m12: a.m10 * b.m02 + a.m11 * b.m12 + a.m12 * b.m22,
    m20: a.m20 * b.m00 + a.m21 * b.m10 + a.m22 * b.m20,
    m21: a.m20 * b.m01 + a.m21 * b.m11 + a.m22 * b.m21,
    m22: a.m20 * b.m02 + a.m21 * b.m12 + a.m22 * b.m22,
  }
}

///|
/// Extract Euler angles (degrees, `Rz * Ry * Rx` order) from a rotation
/// matrix. Near gimbal lock (`|cos ry| <= 1e-4`) the X angle is reported as 0
/// and the Z angle absorbs the remaining twist.
pub fn matrix_to_euler(m : Matrix3x3) -> Vec3 {
  // Extract Euler angles from rotation matrix assuming order Rz * Ry * Rx
  let ry = -@math.asin(m.m20)

  //
  if Double::abs(@math.cos(ry)) > 0.0001 {
    let rx = @math.atan2(m.m21, m.m22)
    let rz = @math.atan2(m.m10, m.m00)
    (rx * 180.0 / @math.PI, ry * 180.0 / @math.PI, rz * 180.0 / @math.PI)
  } else {
    // Gimbal lock
    let rx = 0.0
    let rz = @math.atan2(-m.m01, m.m11)
    (rx, ry * 180.0 / @math.PI, rz * 180.0 / @math.PI)
  }
}

///|
/// add_plane_face_with_edge_loops emits a planar face whose outer boundary is a
/// polygon cycle and whose holes are already-built edge loops (for example
/// analytic circles). The outer cycle is oriented so its area vector points
/// along `expected_out`; the hole loops are used exactly as supplied.
fn add_plane_face_with_edge_loops(
  ctx : StepContext,
  edges : Array[EdgeInfo],
  pts : Array[Vec3],
  cp_refs : Array[@step.Ref],
  outer_cycle_in : Array[Int32],
  hole_loops_in : Array[@step.Ref],
  expected_out : Vec3,
  reverse~ : Bool = false,
) -> @step.Ref {
  let area_vec = cycle_area_3d(pts, outer_cycle_in)
  let cycle = if v_dot(area_vec, expected_out) < 0.0 {
    reverse_cycle(outer_cycle_in)
  } else {
    outer_cycle_in
  }
  let b0 = cycle[0]
  let axis_raw = v_norm(expected_out)
  let refd_raw = v_norm(v_sub(pts[cycle[1]], pts[cycle[0]]))
  let a2p_ref = ctx.axis2_placement_3d(
    cp_refs[b0],
    ctx.direction(axis_raw.0, axis_raw.1, axis_raw.2),
    ctx.direction(refd_raw.0, refd_raw.1, refd_raw.2),
  )
  let plane_ref = ctx.add(
    @repository.any_entity_plane(@geometry.Plane::new("", a2p_ref)),
  )

  // Build the bounds: the outer bound, then one bound per hole loop.
  let outer_loop_ref = face_loop(ctx, edges, cycle)
  let bounds : Array[@step.Ref] = [ctx.face_outer_bound(outer_loop_ref, true)]
  for loop_ref in hole_loops_in {
    bounds.push(ctx.face_bound(loop_ref, true))
  }

  //
  ctx.advanced_face(bounds, plane_ref, !reverse)
}

///|
/// add_plane_face_from_loops emits a planar face from an already-built outer
/// edge loop (for example an analytic circle) and zero or more hole loops. The
/// caller supplies the loop orientations; this helper only attaches them to the
/// plane. The plane normal is `axis` when `reverse` is false.
fn add_plane_face_from_loops(
  ctx : StepContext,
  origin_cp : @step.Ref,
  axis : Vec3,
  refd : Vec3,
  outer_loop : @step.Ref,
  hole_loops : Array[@step.Ref],
  reverse~ : Bool = false,
) -> @step.Ref {
  let axis_raw = v_norm(axis)
  let ref_raw = v_norm(refd)
  let a2p_ref = ctx.axis2_placement_3d(
    origin_cp,
    ctx.direction(axis_raw.0, axis_raw.1, axis_raw.2),
    ctx.direction(ref_raw.0, ref_raw.1, ref_raw.2),
  )
  let plane_ref = ctx.add(
    @repository.any_entity_plane(@geometry.Plane::new("", a2p_ref)),
  )
  let bounds : Array[@step.Ref] = [ctx.face_outer_bound(outer_loop, true)]
  for loop_ref in hole_loops {
    bounds.push(ctx.face_bound(loop_ref, true))
  }

  //
  ctx.advanced_face(bounds, plane_ref, !reverse)
}

///|
/// CylindricalBand is the analytic lateral band emitted by
/// `compile_cylindrical_band`: the seam loop and its cylindrical surface, the
/// bottom and top circular boundary edges, and (for outer walls built with
/// `cap_planes`) the two cap planes.
priv struct CylindricalBand {
  bottom_edge : @step.Ref
  top_edge : @step.Ref
  lateral_loop : @step.Ref
  surface : @step.Ref
  bottom_plane : @step.Ref?
  top_plane : @step.Ref?
}

///|
/// compile_cylindrical_band emits the analytic cylinder band shared by the
/// cylinder, round-bore, bevel-bore and chamfered-prism compilers.
///
/// `bottom_center_ref` / `top_center_ref` are CARTESIAN_POINT references on the
/// axis and `up_ref` / `right_ref` are the transformed axis and reference
/// directions. `seam_bottom` / `seam_top` are the world-space seam endpoints at
/// `+X`. `inner` selects a bore wall: its circular edges run the opposite way
/// and the surface sense is inverted relative to the axis. `cap_planes` emits a
/// downward-facing bottom cap plane and an upward-facing top cap plane for an
/// outer wall whose caps are separate faces.
///
/// Entities are created in the same order the five former call sites used, so
/// generated STEP bytes are unchanged.
fn compile_cylindrical_band(
  ctx : StepContext,
  bottom_center_ref : @step.Ref,
  top_center_ref : @step.Ref,
  up_ref : @step.Ref,
  right_ref : @step.Ref,
  radius_mm : Double,
  seam_bottom : Vec3,
  seam_top : Vec3,
  down_ref~ : @step.Ref? = None,
  inner~ : Bool = false,
  cap_planes~ : Bool = false,
) -> CylindricalBand {
  let radius = @step.fmt_num(radius_mm)
  let a2p_bottom = ctx.axis2_placement_3d(bottom_center_ref, up_ref, right_ref)
  let a2p_top = ctx.axis2_placement_3d(top_center_ref, up_ref, right_ref)
  let a2p_bottom_plane : @step.Ref? = if cap_planes {
    Some(
      ctx.axis2_placement_3d(bottom_center_ref, down_ref.unwrap(), right_ref),
    )
  } else {
    None
  }

  // Circles, the cylindrical surface, and optional cap planes.
  let circle_bottom_ref = ctx.add(
    @repository.any_entity_circle(@geometry.Circle::new("", a2p_bottom, radius)),
  )
  let circle_top_ref = ctx.add(
    @repository.any_entity_circle(@geometry.Circle::new("", a2p_top, radius)),
  )
  let surface_ref = ctx.add(
    @repository.any_entity_cylindrical_surface(
      @geometry.CylindricalSurface::new("", a2p_bottom, radius),
    ),
  )
  let bottom_plane : @step.Ref? = if cap_planes {
    Some(
      ctx.add(
        @repository.any_entity_plane(
          @geometry.Plane::new("", a2p_bottom_plane.unwrap()),
        ),
      ),
    )
  } else {
    None
  }
  let top_plane : @step.Ref? = if cap_planes {
    Some(
      ctx.add(@repository.any_entity_plane(@geometry.Plane::new("", a2p_top))),
    )
  } else {
    None
  }

  // Seam and circular edges, then the lateral loop.
  let cp_sb = ctx.cartesian_point(seam_bottom.0, seam_bottom.1, seam_bottom.2)
  let cp_st = ctx.cartesian_point(seam_top.0, seam_top.1, seam_top.2)
  let vp_sb = ctx.vertex_point(cp_sb)
  let vp_st = ctx.vertex_point(cp_st)
  let seam = ctx.edge_curve(
    vp_sb,
    vp_st,
    ctx.line(cp_sb, ctx.vector(up_ref, 1.0)),
    true,
  )
  let bottom_edge = ctx.edge_curve(vp_sb, vp_sb, circle_bottom_ref, true)
  let top_edge = ctx.edge_curve(vp_st, vp_st, circle_top_ref, true)
  let lateral_loop = if inner {
    ctx.edge_loop([
      ctx.oriented_edge(seam, true),
      ctx.oriented_edge(top_edge, true),
      ctx.oriented_edge(seam, false),
      ctx.oriented_edge(bottom_edge, false),
    ])
  } else {
    ctx.edge_loop([
      ctx.oriented_edge(seam, true),
      ctx.oriented_edge(top_edge, false),
      ctx.oriented_edge(seam, false),
      ctx.oriented_edge(bottom_edge, true),
    ])
  }

  //
  {
    bottom_edge,
    top_edge,
    lateral_loop,
    surface: surface_ref,
    bottom_plane,
    top_plane,
  }
}

///|
/// cylindrical_band_face attaches a band's seam loop to its cylindrical surface
/// as an advanced face. The caller invokes it where its former inline code
/// emitted the face, preserving entity ordering. `inner` selects a bore wall,
/// whose surface sense is inverted relative to the axis.
fn cylindrical_band_face(
  ctx : StepContext,
  band : CylindricalBand,
  inner~ : Bool = false,
  reverse~ : Bool = false,
) -> @step.Ref {
  ctx.advanced_face(
    [ctx.face_outer_bound(band.lateral_loop, true)],
    band.surface,
    if inner {
      reverse
    } else {
      !reverse
    },

    //
  )
}

///|
/// One edge of a face boundary: indices into the vertex array plus the STEP
/// edge entity shared with neighbouring faces.
pub(all) struct EdgeInfo {
  /// Index into the face's vertex array of the edge start.
  start : Int32
  /// Index into the face's vertex array of the edge end.
  end : Int32
  /// STEP entity reference for the edge.
  edge : @step.Ref
}

///|
fn find_edge(
  edges : Array[EdgeInfo],
  a : Int32,
  b : Int32,
) -> (@step.Ref, Bool) {
  try {
    for e in edges {
      if e.start == a && e.end == b {
        return (e.edge, true)
      }
      if e.start == b && e.end == a {
        return (e.edge, false)
      }
    }
    raise ExportError("edge not found between points \{a} and \{b}")
  } catch {
    ExportError(msg) => abort(msg)
  }
}

///|
fn face_loop(
  ctx : StepContext,
  edges : Array[EdgeInfo],
  verts : Array[Int32],
) -> @step.Ref {
  let oe_refs : Array[@step.Ref] = []
  let n = verts.length()
  for i in 0..<n {
    let a = verts[i]
    let b = verts[(i + 1) % n]
    let (edge_ref, ori) = find_edge(edges, a, b)
    oe_refs.push(ctx.oriented_edge(edge_ref, ori))
  }

  //
  ctx.edge_loop(oe_refs)
}

///|
fn add_plane_face(
  ctx : StepContext,
  edges : Array[EdgeInfo],
  verts_cycle : Array[Int32],
  location_pt : @step.Ref,
  axis_dir : @step.Ref,
  ref_dir : @step.Ref,
  reverse~ : Bool = false,
) -> @step.Ref {
  let a2p_ref = ctx.axis2_placement_3d(location_pt, axis_dir, ref_dir)
  let plane = @geometry.Plane::new("", a2p_ref)
  let plane_ref = ctx.add(@repository.any_entity_plane(plane))
  let loop_ref = face_loop(ctx, edges, verts_cycle)
  let fob_ref = ctx.face_outer_bound(loop_ref, true)

  //
  ctx.advanced_face([fob_ref], plane_ref, !reverse)
}

///|
fn add_plane_face_oriented(
  ctx : StepContext,
  edges : Array[EdgeInfo],
  pts : Array[Vec3],
  cp_refs : Array[@step.Ref],
  verts_cycle : Array[Int32],
  expected_out : Vec3,
  reverse~ : Bool = false,
) -> @step.Ref {
  let area_vec = cycle_area_3d(pts, verts_cycle)
  let cycle = if v_dot(area_vec, expected_out) < 0.0 {
    reverse_cycle(verts_cycle)
  } else {
    verts_cycle
  }
  let b0 = cycle[0]
  let axis_raw = v_norm(expected_out)
  let refd_raw = v_norm(v_sub(pts[cycle[1]], pts[cycle[0]]))
  let axis_ref = ctx.direction(axis_raw.0, axis_raw.1, axis_raw.2)
  let ref_ref = ctx.direction(refd_raw.0, refd_raw.1, refd_raw.2)

  //
  add_plane_face(ctx, edges, cycle, cp_refs[b0], axis_ref, ref_ref, reverse~)
}

///|
fn add_plane_face_with_holes_oriented(
  ctx : StepContext,
  edges : Array[EdgeInfo],
  pts : Array[Vec3],
  cp_refs : Array[@step.Ref],
  outer_cycle_in : Array[Int32],
  hole_cycles_in : Array[Array[Int32]],
  expected_out : Vec3,
  reverse~ : Bool = false,
) -> @step.Ref {
  let area_vec = cycle_area_3d(pts, outer_cycle_in)
  let outer_cycle = if v_dot(area_vec, expected_out) < 0.0 {
    reverse_cycle(outer_cycle_in)
  } else {
    outer_cycle_in
  }
  // Use the oriented outer loop's area vector. After the reversal above it
  // always points along expected_out; using the original area_vec instead
  // inverted every hole whenever the outer loop had to be reversed, so the
  // cap traversed its hole edges in the same direction as the adjacent
  // (twisted) side faces. That leaves the shell with inconsistently oriented
  // edges, which some STEP tessellators report as mesh gaps.
  let outer_area = v_dot(cycle_area_3d(pts, outer_cycle), expected_out)

  // Holes must be oriented opposite to the outer boundary for STEP faces.
  let hole_cycles = hole_cycles_in.map(fn(hc) {
    let ha_vec = cycle_area_3d(pts, hc)
    // If hole has same orientation as outer (relative to expected_out), reverse it.
    if v_dot(ha_vec, expected_out) * outer_area > 0.0 {
      reverse_cycle(hc)
    } else {
      hc
    }
  })

  //
  let b0 = outer_cycle[0]
  let axis_raw = v_norm(expected_out)
  let refd_raw = v_norm(v_sub(pts[outer_cycle[1]], pts[outer_cycle[0]]))
  let axis_ref = ctx.direction(axis_raw.0, axis_raw.1, axis_raw.2)
  let ref_ref = ctx.direction(refd_raw.0, refd_raw.1, refd_raw.2)

  //
  let a2p_ref = ctx.axis2_placement_3d(cp_refs[b0], axis_ref, ref_ref)
  let plane = @geometry.Plane::new("", a2p_ref)
  let plane_ref = ctx.add(@repository.any_entity_plane(plane))

  //
  let outer_loop_ref = face_loop(ctx, edges, outer_cycle)
  let fob_ref = ctx.face_outer_bound(outer_loop_ref, true)

  //
  let bounds : Array[@step.Ref] = [fob_ref]
  bounds.push_iter(
    hole_cycles
    .iter()
    .map(fn(loop_pts) {
      let loop_ref = face_loop(ctx, edges, loop_pts)
      ctx.face_bound(loop_ref, true)
    }),
  )

  //
  ctx.advanced_face(bounds, plane_ref, !reverse)
}
