///|
/// SweptProfile::new generates a new Shape by sweeping a 2D profile along a 3D path.
/// By default, it generates end caps, making it a topologically-closed solid.
///
/// When `straight_holes` is true the profile's holes keep the orientation of the
/// first path point instead of following the path frame, which gives straight
/// bores through twisted sweeps (e.g. a hex socket in a herringbone gear).
///
/// When `straight_outline` is true (the default) the outer boundary keeps the
/// orientation of the first path point, which gives a straight outer wall while
/// the holes twist with the path (e.g. a smooth cylindrical shell around a
/// herringbone ring gear). Set it to false when the outer boundary itself must
/// follow the path, such as a thread or a coil wire.
///
/// When `smooth_sides` is true the B-rep is emitted as smooth ruled B-spline
/// side surfaces (one per profile edge) with planar caps instead of planar
/// facets. The swept shape is the same; only its representation changes.
/// `sharp_creases` lists path point indices that must stay sharp (one-sided
/// chord tangents), which keeps piecewise-linear elbows as exact creases.
pub fn SweptProfile::new(
  path~ : SweepPath,
  profile~ : SweepProfile,
  make_start_cap~ : Bool = true,
  make_end_cap~ : Bool = true,
  straight_holes~ : Bool = false,
  straight_hole_indices~ : Array[Int32] = [],
  straight_outline~ : Bool = true,
  smooth_helix~ : Bool = false,
  smooth_sides~ : Bool = false,
  smooth_profile~ : Bool = false,
  sharp_creases~ : Array[Int32] = [],
  corner_override~ : (Array[Vec3], Array[Vec3])? = None,
  scales~ : Array[Double] = [],
  sections~ : Array[Array[Vec3]] = [],
) -> Shape {
  Shape::SweptProfile({
    path,
    profile,
    make_start_cap,
    make_end_cap,
    straight_holes,
    straight_hole_indices,
    straight_outline,
    smooth_helix,
    smooth_sides,
    smooth_profile,
    sharp_creases,
    corner_override,
    scales,
    sections,
  })
}

///|
fn sweep_hole_is_straight(s : SweptProfile, hole_idx : Int32) -> Bool {
  if s.straight_holes {
    return true
  }
  for idx in s.straight_hole_indices {
    if idx == hole_idx {
      return true
    }
  }
  false
}

///|
fn compile_swept_profile(
  ctx : StepContext,
  node : SceneNode,
  s : SweptProfile,
  reverse~ : Bool = false,
  parent~ : Transform? = None,
) -> Array[@step.Ref] {
  let xform = node_transform(node, parent)
  let path = s.path
  let profile = s.profile
  if path.points.length() < 2 || profile.vertices.length() < 3 {
    return []
  }
  if s.smooth_helix {
    return compile_smooth_helix(ctx, node, s, reverse~, parent~)
  }
  if s.smooth_sides {
    return compile_smooth_swept_profile(ctx, node, s, reverse~, parent~)
  }
  let num_path_pts = path.points.length()

  // Profile loops: outer boundary first, then any holes.
  let loops : Array[Array[Vec3]] = [
    profile.vertices,
    ..profile.holes.filter(fn(h) { h.length() >= 3 }),
  ]
  let num_loops = loops.length()

  // 1. Calculate profile-local to global (centered at origin)
  let prof_z = v_norm(profile.normal_dir)
  let prof_x = v_norm(profile.right_dir)
  let prof_y = v_norm(v_cross(prof_z, prof_x))

  // global to profile-local (centered at origin)
  let m_global_to_prof = Matrix3x3::{
    m00: prof_x.0,
    m01: prof_x.1,
    m02: prof_x.2,
    m10: prof_y.0,
    m11: prof_y.1,
    m12: prof_y.2,
    m20: prof_z.0,
    m21: prof_z.1,
    m22: prof_z.2,
  }

  // Vertices in profile-local coordinate system (relative to profile.center).
  // All loops are flattened into one array; `loop_offsets` records where each
  // loop starts (within a single profile slice).
  let local_loops = loops.map(fn(lp) {
    lp.map(fn(v) { apply_matrix(m_global_to_prof, v_sub(v, profile.center)) })
  })
  let loop_offsets : Array[Int32] = []
  let local_verts : Array[Vec3] = []
  let is_straight : Array[Bool] = []
  let mut loop_index = 0
  for lp in local_loops {
    loop_offsets.push(local_verts.length())
    let keep = if loop_index == 0 {
      s.straight_outline
    } else {
      sweep_hole_is_straight(s, loop_index - 1)
    }
    for v in lp {
      local_verts.push(v)
      is_straight.push(keep)
    }
    loop_index = loop_index + 1
  }
  let num_prof_verts = local_verts.length()

  // Holes and/or the outer boundary can optionally stay parallel to the sweep
  // axis instead of rotating with the path frame. Each then uses the frame at
  // the first path point.
  let t0 = v_norm(path.tangents[0])
  let n0 = v_norm(path.normals[0])
  let r0 = v_norm(v_cross(t0, n0))

  // 2. Transform local_verts to each path point (or use explicit sections).
  let pts_raw : Array[Vec3] = []
  let use_sections = s.sections.length() == num_path_pts
  for i in 0..<num_path_pts {
    if use_sections && s.sections[i].length() == num_prof_verts {
      for pt in s.sections[i] {
        pts_raw.push(pt)
      }
      continue
    }
    let p_origin = path.points[i]
    let p_tangent = v_norm(path.tangents[i])
    let p_normal = v_norm(path.normals[i])
    let p_right = v_norm(v_cross(p_tangent, p_normal))

    // Path-point-local to global:
    // Z = tangent, Y = normal, X = right
    let m_path_to_global = Matrix3x3::{
      m00: p_right.0,
      m01: p_normal.0,
      m02: p_tangent.0,
      m10: p_right.1,
      m11: p_normal.1,
      m12: p_tangent.1,
      m20: p_right.2,
      m21: p_normal.2,
      m22: p_tangent.2,
    }
    let m_start_to_global = Matrix3x3::{
      m00: r0.0,
      m01: n0.0,
      m02: t0.0,
      m10: r0.1,
      m11: n0.1,
      m12: t0.1,
      m20: r0.2,
      m21: n0.2,
      m22: t0.2,
    }
    let scale = if i < s.scales.length() { s.scales[i] } else { 1.0 }
    for j, v in local_verts {
      let keep_straight = is_straight[j]
      let gv = if keep_straight {
        apply_matrix(m_start_to_global, v)
      } else {
        let sv = if scale == 1.0 { v } else { (v.0 * scale, v.1 * scale, v.2) }
        apply_matrix(m_path_to_global, sv)
      }
      pts_raw.push((gv.0 + p_origin.0, gv.1 + p_origin.1, gv.2 + p_origin.2))
    }
  }

  // 3. Apply Node transform (Rotate then Translate, parent applied last)
  let pts = pts_raw.map(fn(pt) { xform.apply(pt) })

  // 4. Create STEP entities
  let cp_refs = pts.map(fn(pt) { ctx.cartesian_point(pt.0, pt.1, pt.2) })
  let vp_refs = cp_refs.map(fn(cp_ref) { ctx.vertex_point(cp_ref) })
  let edges : Array[EdgeInfo] = []
  let seen : Map[String, Bool] = Map([])
  let add_edge = fn(a : Int32, b : Int32) -> Unit {
    let key = if a < b { "\{a}:\{b}" } else { "\{b}:\{a}" }
    if seen.get(key).unwrap_or(false) {
      return
    }
    seen.set(key, true)
    let start = if a < b { a } else { b }
    let end = if a < b { b } else { a }
    let dir_raw = v_norm(v_sub(pts[end], pts[start]))
    let dir_ref = ctx.direction(dir_raw.0, dir_raw.1, dir_raw.2)
    let vec_ref = ctx.vector(dir_ref, 1.0)
    let line_ref = ctx.line(cp_refs[start], vec_ref)
    let ec_ref = ctx.edge_curve(vp_refs[start], vp_refs[end], line_ref, true)
    edges.push(EdgeInfo::{ start, end, edge: ec_ref, })
  }

  // Profile edges (at each path point)
  for i in 0..<num_path_pts {
    let offset = i * num_prof_verts
    for li in 0..<num_loops {
      let lo = loop_offsets[li]
      let n = local_loops[li].length()
      for j in 0..<n {
        let k = (j + 1) % n
        add_edge(offset + lo + j, offset + lo + k)
      }
    }
  }

  // Longitudinal edges (between consecutive path points)
  for i in 0..<(num_path_pts - 1) {
    let offset1 = i * num_prof_verts
    let offset2 = (i + 1) * num_prof_verts
    for li in 0..<num_loops {
      let lo = loop_offsets[li]
      let n = local_loops[li].length()
      for j in 0..<n {
        add_edge(offset1 + lo + j, offset2 + lo + j)
      }
    }
  }

  // 5. Create side faces
  //
  // The four corners of a swept band are generally not coplanar: the surface
  // between two rotated cross-sections is a patch of a helicoid. A STEP PLANE
  // face requires a coplanar boundary, so declaring the quad as a plane lets
  // downstream tessellators tear the shared edges apart (the "mesh has gaps"
  // warning some online fabricators report). Split such bands along their
  // diagonal into two exactly planar triangles; keep exactly planar quads.
  let face_refs : Array[@step.Ref] = []
  for i in 0..<(num_path_pts - 1) {
    let offset1 = i * num_prof_verts
    let offset2 = (i + 1) * num_prof_verts
    for li in 0..<num_loops {
      let lo = loop_offsets[li]
      let n = local_loops[li].length()
      for j in 0..<n {
        let k = (j + 1) % n
        let b1 = offset1 + lo + j
        let b2 = offset1 + lo + k
        let t1 = offset2 + lo + j
        let t2 = offset2 + lo + k
        let p0 = pts[b1]
        let p1 = pts[b2]
        let p2 = pts[t1]
        let p3 = pts[t2]
        let expected = v_norm(v_cross(v_sub(p1, p0), v_sub(p2, p0)))
        let off_plane = Double::abs(v_dot(v_sub(p3, p0), expected))
        if off_plane <= @step.TOL_1E6 {
          face_refs.push(
            add_plane_face_oriented(
              ctx,
              edges,
              pts,
              cp_refs,
              [b1, b2, t2, t1],
              expected,
              reverse~,
            ),
          )
        } else {
          add_edge(b1, t2)
          let n1 = v_norm(v_cross(v_sub(p1, p0), v_sub(p3, p0)))
          let n2 = v_norm(v_cross(v_sub(p3, p0), v_sub(p2, p0)))
          face_refs.push(
            add_plane_face_oriented(
              ctx,
              edges,
              pts,
              cp_refs,
              [b1, b2, t2],
              n1,
              reverse~,
            ),
          )
          face_refs.push(
            add_plane_face_oriented(
              ctx,
              edges,
              pts,
              cp_refs,
              [b1, t2, t1],
              n2,
              reverse~,
            ),
          )
        }
      }
    }
  }

  // Build the vertex cycle of loop `li` at path point `base`.
  let loop_cycle = fn(base : Int32, li : Int32) -> Array[Int32] {
    let lo = loop_offsets[li]
    let n = local_loops[li].length()
    let cycle = Array::make(n, 0)
    for j in 0..<n {
      cycle[j] = base + lo + j
    }
    cycle
  }

  // Start cap
  if s.make_start_cap {
    let tangent = path.tangents[0]
    let (tx, ty, tz) = xform.apply_dir(tangent)
    let expected_out = (-tx, -ty, -tz)
    let hole_cycles : Array[Array[Int32]] = []
    for li in 1..<num_loops {
      hole_cycles.push(loop_cycle(0, li))
    }
    face_refs.push(
      add_plane_face_with_holes_oriented(
        ctx,
        edges,
        pts,
        cp_refs,
        loop_cycle(0, 0),
        hole_cycles,
        expected_out,
        reverse~,
      ),
    )
  }

  // End cap
  if s.make_end_cap {
    let tangent = path.tangents[num_path_pts - 1]
    let (tx, ty, tz) = xform.apply_dir(tangent)
    let expected_out = (tx, ty, tz)
    let offset = (num_path_pts - 1) * num_prof_verts
    let hole_cycles : Array[Array[Int32]] = []
    for li in 1..<num_loops {
      hole_cycles.push(loop_cycle(offset, li))
    }
    face_refs.push(
      add_plane_face_with_holes_oriented(
        ctx,
        edges,
        pts,
        cp_refs,
        loop_cycle(offset, 0),
        hole_cycles,
        expected_out,
        reverse~,
      ),
    )
  }

  //
  face_refs
}
