///|
/// ChamferedPrism is a convex prism whose outer boundary is a stack of
/// parallel-inset rings, with an optional prismatic through-hole.
///
/// It is the generalization of `CalibrationChamferBlock` needed for real
/// chamfers and fillets on hex nuts, screw heads, washers, and plates: each
/// ring is the base polygon offset inward by `inset`, placed at `z`. Consecutive
/// rings are joined by planar ruled quads (edges stay parallel under a uniform
/// parallel offset), and the ends are planar caps. With a through-hole the caps
/// become annuli and the hole gets vertical walls, so a blind socket is built
/// by placing this shape over a solid floor layer.
pub struct ChamferedPrism {
  base : Array[Vec2]
  levels : Array[(Double, Double)]
  hole : Array[Vec2]?
  /// Optional per-level hole profile. Each entry is `(z, inward_inset)` applied
  /// to `hole`, which is the largest (outermost) hole profile. The first and
  /// last `z` must equal the first and last outer level `z`, so the end caps
  /// close. This is how a real tapered hole (a socket lead-in chamfer or a
  /// countersink) is represented: the hole ring shrinks inward with depth.
  hole_levels : Array[(Double, Double)]?
  /// Optional analytic circular through-bore `(center, diameter)`. Unlike the
  /// polygonal `hole`, this compiles to a real `CYLINDRICAL_SURFACE` with
  /// circular bounding edges, so a hex nut's bore never becomes a polygon.
  round_bore : (Vec2, Double)?
}

///|
/// ChamferedPrism::new stores a ring stack without validating it. `levels` are
/// `(z, inset)` pairs with strictly increasing `z` and non-negative insets.
///
/// `hole_levels` optionally gives a `(z, inward_inset)` ring stack for the
/// hole; it makes a tapered hole such as a socket lead-in chamfer. Without it
/// the hole has vertical walls.
pub fn ChamferedPrism::new(
  base : Array[Vec2],
  levels : Array[(Double, Double)],
  hole? : Array[Vec2],
  hole_levels? : Array[(Double, Double)],
  round_bore? : (Vec2, Double),
) -> ChamferedPrism {
  { base, levels, hole, hole_levels, round_bore, }
}

///|
/// ChamferedPrism::from_chamfer builds a prism of `height` with an optional
/// chamfer at the bottom and top outer edges. `chamfer` is the parallel inset
/// at each face; `chamfer_depth` is the axial length of the chamfer.
pub fn ChamferedPrism::from_chamfer(
  base : Array[Vec2],
  height : Double,
  bottom_chamfer~ : Double = 0.0,
  top_chamfer~ : Double = 0.0,
  chamfer_depth~ : Double = 0.0,
  hole? : Array[Vec2],
  round_bore? : (Vec2, Double),
) -> ChamferedPrism {
  let levels : Array[(Double, Double)] = []
  if bottom_chamfer > 0.0 && chamfer_depth > 0.0 {
    levels.push((0.0, bottom_chamfer))
    levels.push((chamfer_depth, 0.0))
  } else {
    levels.push((0.0, 0.0))
  }
  if top_chamfer > 0.0 && chamfer_depth > 0.0 {
    levels.push((height - chamfer_depth, 0.0))
    levels.push((height, top_chamfer))
  } else {
    levels.push((height, 0.0))
  }

  //
  { base, levels, hole, hole_levels: None, round_bore, }
}

///|
/// PrismError reports why a `ChamferedPrism` cannot be compiled.
pub(all) enum PrismError {
  PrismTooFewVertices
  PrismBadLevels
  PrismInsetTooLarge(Int32)
  PrismSelfIntersection
  PrismBadHole
}

///|
/// PrismError::message returns a human-readable diagnostic.
pub fn PrismError::message(self : PrismError) -> String {
  match self {
    PrismTooFewVertices => "chamfered prism base needs at least three vertices"
    PrismBadLevels => "chamfered prism levels must have increasing z"
    PrismInsetTooLarge(i) => "chamfered prism inset \{i} does not fit the base"
    PrismSelfIntersection => "chamfered prism inset ring self-intersects"
    PrismBadHole => "chamfered prism hole is invalid"
  }
}

///|
/// ChamferedPrism::validate checks the ring stack.
pub fn ChamferedPrism::validate(
  self : ChamferedPrism,
) -> Result[Unit, PrismError] {
  let n = self.base.length()
  if n < 3 || self.levels.length() < 2 {
    return Err(PrismTooFewVertices)
  }
  let mut prev_z = -1.0e300
  for i in 0..<self.levels.length() {
    let (z, inset) = self.levels[i]
    if z < prev_z - @step.TOL_1E12 {
      return Err(PrismBadLevels)
    }
    prev_z = z
    if inset < -@step.TOL_1E12 {
      return Err(PrismInsetTooLarge(i))
    }
    let ring = match chamfer_inset(self.base, inset) {
      Some(r) => r
      None => return Err(PrismInsetTooLarge(i))
    }
    if !Profile2D::is_simple(ring) {
      return Err(PrismSelfIntersection)
    }
  }

  // Validate the polygonal hole, if any.
  match self.hole {
    Some(h) =>
      if h.length() < 3 || !Profile2D::is_simple(h) {
        return Err(PrismBadHole)
      }
    None => ()
  }
  match self.round_bore {
    Some((center, diameter)) => {
      if diameter <= 0.0 || self.hole is Some(_) {
        return Err(PrismBadHole)
      }
      if !is_point_in_polygon(center, self.base) {
        return Err(PrismBadHole)
      }
    }
    None => ()
  }

  // Validate the hole level stack against the outer levels.
  match self.hole_levels {
    Some(hls) =>
      match self.hole {
        None => return Err(PrismBadHole)
        Some(h) => {
          if hls.length() < 2 {
            return Err(PrismBadHole)
          }
          let z_first = self.levels[0].0
          let z_last = self.levels[self.levels.length() - 1].0
          if (hls[0].0 - z_first).abs() > CAD_LENGTH_EPS ||
            (hls[hls.length() - 1].0 - z_last).abs() > CAD_LENGTH_EPS {
            return Err(PrismBadHole)
          }
          let mut prev_z = -1.0e300
          let hccw = if polygon_area_2d(h) < 0.0 { h.rev() } else { h }
          for i in 0..<hls.length() {
            let (z, inset) = hls[i]
            if z < prev_z - @step.TOL_1E12 {
              return Err(PrismBadHole)
            }
            prev_z = z
            if inset < -@step.TOL_1E12 {
              return Err(PrismBadHole)
            }
            match chamfer_inset(hccw, inset) {
              None => return Err(PrismBadHole)
              Some(ring) =>
                if !Profile2D::is_simple(ring) {
                  return Err(PrismBadHole)
                }
            }
          }
        }
      }
    None => ()
  }

  //
  Ok(())
}

///|
/// chamfer_inset offsets a convex polygon inward by `c` along each edge.
fn chamfer_inset(profile : Array[Vec2], c : Double) -> Array[Vec2]? {
  if c <= 0.0 {
    return Some(profile)
  }
  let n = profile.length()
  if n < 3 {
    return None
  }
  let ccw = if polygon_area_2d(profile) < 0.0 { profile.rev() } else { profile }
  let out : Array[Vec2] = []
  for i in 0..<n {
    let prev = ccw[(i + n - 1) % n]
    let cur = ccw[i]
    let next = ccw[(i + 1) % n]
    let u1 = v2_norm(v2_sub(prev, cur))
    let u2 = v2_norm(v2_sub(next, cur))
    let theta = profile_corner_angle(u1, u2)
    if theta <= CAD_LENGTH_EPS || theta >= @math.PI - CAD_LENGTH_EPS {
      return None
    }
    let half = theta / 2.0
    let inset_dist = c / @math.sin(half)
    let bis = v2_norm((u1.0 + u2.0, u1.1 + u2.1))
    out.push((cur.0 + bis.0 * inset_dist, cur.1 + bis.1 * inset_dist))
  }

  // Reject offsets that self-intersect or collapse the polygon.
  if !is_convex_ccw(out) || polygon_area_2d(out) <= 0.0 {
    return None
  }
  // A valid inward offset must shrink the polygon and keep every point inside.
  if polygon_area_2d(out) >= polygon_area_2d(ccw) - @step.TOL_1E12 {
    return None
  }
  for p in out {
    if !is_point_in_polygon(p, ccw) {
      return None
    }
  }

  //
  Some(out)
}

///|
/// is_convex_ccw reports whether a counter-clockwise polygon is convex.
fn is_convex_ccw(pts : Array[Vec2]) -> Bool {
  let n = pts.length()
  if n < 3 {
    return false
  }
  for i in 0..<n {
    let a = pts[i]
    let b = pts[(i + 1) % n]
    let c = pts[(i + 2) % n]
    if profile_vertex_cross(a, b, c) < -CAD_LENGTH_EPS {
      return false
    }
  }

  //
  true
}

///|
/// compile_chamfered_prism emits the ring-stack prism as one closed solid.
pub fn compile_chamfered_prism(
  ctx : StepContext,
  node : SceneNode,
  prism : ChamferedPrism,
  reverse~ : Bool = false,
  parent~ : Transform? = None,
) -> Array[@step.Ref] {
  let xform = node_transform(node, parent)
  match prism.validate() {
    Err(_) => return []
    Ok(_) => ()
  }
  match prism.round_bore {
    Some((center, diameter)) =>
      return compile_chamfered_prism_round_bore(
        ctx,
        node,
        prism,
        center,
        diameter,
        reverse~,
        parent~,
      )
    None => ()
  }
  let base_raw = prism.base
  let base = if polygon_area_2d(base_raw) < 0.0 {
    base_raw.rev()
  } else {
    base_raw
  }
  let nc = base.length()
  let nl = prism.levels.length()
  // Build points: every level ring, then the hole rings at the first/last z.
  let pts_raw : Array[Vec3] = []
  let rings : Array[Array[Int32]] = []
  for li in 0..<nl {
    let (z, inset) = prism.levels[li]
    let ring = match chamfer_inset(base, inset) {
      Some(r) => r
      None => return []
    }
    let idxs : Array[Int32] = []
    for p in ring {
      idxs.push(pts_raw.length())
      pts_raw.push((p.0, p.1, z))
    }
    rings.push(idxs)
  }
  let z0 = prism.levels[0].0
  let z1 = prism.levels[nl - 1].0
  let hole_rings : Array[Array[Int32]] = []
  match prism.hole {
    Some(h) =>
      match prism.hole_levels {
        Some(hls) => {
          let hccw = if polygon_area_2d(h) < 0.0 { h.rev() } else { h }
          for level in hls {
            let (z, inset) = level
            let ring = match chamfer_inset(hccw, inset) {
              Some(r) => r.rev()
              None => return []
            }
            let idxs : Array[Int32] = []
            for p in ring {
              idxs.push(pts_raw.length())
              pts_raw.push((p.0, p.1, z))
            }
            hole_rings.push(idxs)
          }
        }
        None => {
          let hcw = if polygon_area_2d(h) > 0.0 { h.rev() } else { h }
          let idx0 : Array[Int32] = []
          for p in hcw {
            idx0.push(pts_raw.length())
            pts_raw.push((p.0, p.1, z0))
          }
          let idx1 : Array[Int32] = []
          for p in hcw {
            idx1.push(pts_raw.length())
            pts_raw.push((p.0, p.1, z1))
          }
          hole_rings.push(idx0)
          hole_rings.push(idx1)
        }
      }
    None => ()
  }

  // Transform the rings into world space.
  let pts = pts_raw.map(fn(pt) { xform.apply(pt) })
  let cp_refs = pts.map(fn(pt) {
    let (px, py, pz) = pt
    ctx.cartesian_point(px, py, pz)
  })
  let vp_refs = cp_refs.map(fn(cp) { ctx.vertex_point(cp) })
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
  let connect_ring = fn(a : Array[Int32], b : Array[Int32]) -> Unit {
    let n = a.length()
    for k in 0..<n {
      add_edge(a[k], a[(k + 1) % n])
      add_edge(b[k], b[(k + 1) % n])
      add_edge(a[k], b[k])
    }
  }
  // Outer side edges between consecutive levels.
  for li in 0..<(nl - 1) {
    connect_ring(rings[li], rings[li + 1])
  }
  // Hole rings and vertical/ruled hole edges (one ring chain per level).
  let has_hole = prism.hole is Some(_)
  if has_hole {
    for hi in 0..<hole_rings.length() {
      let ring = hole_rings[hi]
      let nh = ring.length()
      for k in 0..<nh {
        add_edge(ring[k], ring[(k + 1) % nh])
      }
      if hi > 0 {
        let prev = hole_rings[hi - 1]
        for k in 0..<nh {
          add_edge(prev[k], ring[k])
        }
      }
    }
  }

  // Emit faces: end caps first, then walls.
  let face_refs : Array[@step.Ref] = []
  let down = xform.apply_dir((0.0, 0.0, -1.0))
  let up = xform.apply_dir((0.0, 0.0, 1.0))
  // End caps.
  if has_hole {
    let hole_bottom = hole_rings[0]
    let hole_top = hole_rings[hole_rings.length() - 1]
    face_refs.push(
      add_plane_face_with_holes_oriented(
        ctx,
        edges,
        pts,
        cp_refs,
        rings[0],
        [hole_bottom],
        down,
        reverse~,
      ),
    )
    face_refs.push(
      add_plane_face_with_holes_oriented(
        ctx,
        edges,
        pts,
        cp_refs,
        rings[nl - 1],
        [hole_top],
        up,
        reverse~,
      ),
    )
  } else {
    face_refs.push(
      add_plane_face_oriented(
        ctx,
        edges,
        pts,
        cp_refs,
        rings[0],
        down,
        reverse~,
      ),
    )
    face_refs.push(
      add_plane_face_oriented(
        ctx,
        edges,
        pts,
        cp_refs,
        rings[nl - 1],
        up,
        reverse~,
      ),
    )
  }
  // Outer side quads; the plane normal is computed in local prism space around
  // the base centroid, then transformed so translation and rotation never flip
  // face orientation.
  let base_center = polygon_centroid_2d(base)
  for li in 0..<(nl - 1) {
    let a = rings[li]
    let b = rings[li + 1]
    for k in 0..<nc {
      let k2 = (k + 1) % nc
      let cycle = [a[k], a[k2], b[k2], b[k]]
      let normal = xform.apply_dir(
        prism_face_normal_local(pts_raw, cycle, base_center, false),
      )
      face_refs.push(
        add_plane_face_oriented(
          ctx,
          edges,
          pts,
          cp_refs,
          cycle,
          normal,
          reverse~,
        ),
      )
    }
  }
  // Hole walls; the plane normal points inward toward the hole center in local
  // prism space. Consecutive hole rings are joined by ruled quads, so a tapered
  // hole (socket lead-in) is a chain of planar ruled facets.
  match prism.hole {
    Some(h) => {
      let hole_center = polygon_centroid_2d(h)
      for hi in 1..<hole_rings.length() {
        let a = hole_rings[hi - 1]
        let b = hole_rings[hi]
        let nh = a.length()
        for k in 0..<nh {
          let k2 = (k + 1) % nh
          let cycle = [a[k], a[k2], b[k2], b[k]]
          let normal = xform.apply_dir(
            prism_face_normal_local(pts_raw, cycle, hole_center, true),
          )
          face_refs.push(
            add_plane_face_oriented(
              ctx,
              edges,
              pts,
              cp_refs,
              cycle,
              normal,
              reverse~,
            ),
          )
        }
      }
    }
    None => ()
  }

  //
  face_refs
}

///|
/// compile_chamfered_prism_round_bore emits a ring-stack prism whose hole is a
/// single analytic circular through-bore. The outer boundary keeps the planar
/// ruled facets of the ring stack (correct for a hexagonal body), while the
/// bore is a real `CYLINDRICAL_SURFACE` bounded by `CIRCLE` edges and a seam
/// line, with annular planar caps. This is how a hex nut gets a true round
/// bore instead of a many-sided polygon hole.
fn compile_chamfered_prism_round_bore(
  ctx : StepContext,
  node : SceneNode,
  prism : ChamferedPrism,
  center : Vec2,
  diameter : Double,
  reverse~ : Bool = false,
  parent~ : Transform? = None,
) -> Array[@step.Ref] {
  let xform = node_transform(node, parent)
  let base_raw = prism.base
  let base = if polygon_area_2d(base_raw) < 0.0 {
    base_raw.rev()
  } else {
    base_raw
  }
  let nc = base.length()
  let nl = prism.levels.length()
  let pts_raw : Array[Vec3] = []
  let rings : Array[Array[Int32]] = []
  for li in 0..<nl {
    let (z, inset) = prism.levels[li]
    let ring = match chamfer_inset(base, inset) {
      Some(r) => r
      None => return []
    }
    let idxs : Array[Int32] = []
    for p in ring {
      idxs.push(pts_raw.length())
      pts_raw.push((p.0, p.1, z))
    }
    rings.push(idxs)
  }

  // Transform the rings into world space.
  let pts = pts_raw.map(fn(pt) { xform.apply(pt) })
  let cp_refs = pts.map(fn(pt) {
    let (px, py, pz) = pt
    ctx.cartesian_point(px, py, pz)
  })
  let vp_refs = cp_refs.map(fn(cp) { ctx.vertex_point(cp) })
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
  let connect_ring = fn(a : Array[Int32], b : Array[Int32]) -> Unit {
    let n = a.length()
    for k in 0..<n {
      add_edge(a[k], a[(k + 1) % n])
      add_edge(b[k], b[(k + 1) % n])
      add_edge(a[k], b[k])
    }
  }
  for li in 0..<(nl - 1) {
    connect_ring(rings[li], rings[li + 1])
  }
  let z0 = prism.levels[0].0
  let z1 = prism.levels[nl - 1].0
  let rb = diameter / 2.0
  let up = xform.apply_dir((0.0, 0.0, 1.0))
  let right = xform.apply_dir((1.0, 0.0, 0.0))
  let down = xform.apply_dir((0.0, 0.0, -1.0))
  let up_ref = ctx.direction(up.0, up.1, up.2)
  let right_ref = ctx.direction(right.0, right.1, right.2)
  let p_b = xform.apply((center.0, center.1, z0))
  let p_t = xform.apply((center.0, center.1, z1))
  let cp_b = ctx.cartesian_point(p_b.0, p_b.1, p_b.2)
  let cp_t = ctx.cartesian_point(p_t.0, p_t.1, p_t.2)
  let band = compile_cylindrical_band(
    ctx,
    cp_b,
    cp_t,
    up_ref,
    right_ref,
    rb,
    xform.apply((center.0 + rb, center.1, z0)),
    xform.apply((center.0 + rb, center.1, z1)),
    inner=true,
  )
  // A hole wall's natural cylinder normal points radially outward; the face
  // normal must point toward the axis, so `same_sense` is the reverse flag.
  let face_refs : Array[@step.Ref] = [
    cylindrical_band_face(ctx, band, inner=true, reverse~),
  ]
  // The lateral loop traverses the bottom circle forward (`true`) and the top
  // circle backward (`false`); each cap must traverse the same circle in the
  // opposite direction so every shared edge is used twice with opposite sense.
  let bottom_hole = ctx.edge_loop([ctx.oriented_edge(band.bottom_edge, true)])
  let top_hole = ctx.edge_loop([ctx.oriented_edge(band.top_edge, false)])
  face_refs.push(
    add_plane_face_with_edge_loops(
      ctx,
      edges,
      pts,
      cp_refs,
      rings[0],
      [bottom_hole],
      down,
      reverse~,
    ),
  )
  face_refs.push(
    add_plane_face_with_edge_loops(
      ctx,
      edges,
      pts,
      cp_refs,
      rings[nl - 1],
      [top_hole],
      up,
      reverse~,
    ),
  )
  let base_center = polygon_centroid_2d(base)
  for li in 0..<(nl - 1) {
    let a = rings[li]
    let b = rings[li + 1]
    for k in 0..<nc {
      let k2 = (k + 1) % nc
      let cycle = [a[k], a[k2], b[k2], b[k]]
      let normal = xform.apply_dir(
        prism_face_normal_local(pts_raw, cycle, base_center, false),
      )
      face_refs.push(
        add_plane_face_oriented(
          ctx,
          edges,
          pts,
          cp_refs,
          cycle,
          normal,
          reverse~,
        ),
      )
    }
  }

  //
  face_refs
}

///|
fn polygon_centroid_2d(pts : Array[Vec2]) -> Vec2 {
  let n = pts.length()
  if n == 0 {
    return (0.0, 0.0)
  }
  let mut x = 0.0
  let mut y = 0.0
  for p in pts {
    x = x + p.0
    y = y + p.1
  }
  let d = n.to_double()

  //
  (x / d, y / d)
}

///|
/// prism_face_normal_local returns the quad's outward normal in local prism
/// space: away from `center_xy` for an outer face, toward `center_xy` for a
/// hole wall. Callers transform the result with `xform.apply_dir`.
fn prism_face_normal_local(
  pts_raw : Array[Vec3],
  cycle : Array[Int32],
  center_xy : Vec2,
  toward_axis : Bool,
) -> Vec3 {
  let centroid = ring_quad_centroid(pts_raw, cycle)
  let av = cycle_area_3d(pts_raw, cycle)
  let mut n = v_norm(av)
  let radial_dot = n.0 * (centroid.0 - center_xy.0) +
    n.1 * (centroid.1 - center_xy.1)
  let want_outward = !toward_axis
  if want_outward && radial_dot < 0.0 {
    n = (-n.0, -n.1, -n.2)
  } else if !want_outward && radial_dot > 0.0 {
    n = (-n.0, -n.1, -n.2)
  }

  //
  n
}

///|
fn ring_quad_centroid(pts : Array[Vec3], cycle : Array[Int32]) -> Vec3 {
  let n = cycle.length()
  let mut x = 0.0
  let mut y = 0.0
  let mut z = 0.0
  for i in cycle {
    let p = pts[i]
    x = x + p.0
    y = y + p.1
    z = z + p.2
  }
  let d = n.to_double()

  //
  (x / d, y / d, z / d)
}

///|
/// chamfered_prism_mesh builds a watertight polygonal mesh approximation for
/// Blender and visualization. STEP output uses the analytic compiler, not
/// this mesh. Holes (including tapered hole stacks and round bores) cut real
/// openings through the caps and have their own walls.
pub fn chamfered_prism_mesh(
  prism : ChamferedPrism,
) -> (Array[Vec3], Array[Array[Int32]]) {
  let base = force_ccw(prism.base)
  let nc = base.length()
  let verts : Array[Vec3] = []
  let rings : Array[Array[Int32]] = []
  let ring_pts : Array[Array[Vec2]] = []
  for level in prism.levels {
    let (z, inset) = level
    let ring = match chamfer_inset(base, inset) {
      Some(r) => r
      None => base
    }
    let idxs : Array[Int32] = []
    for p in ring {
      idxs.push(verts.length())
      verts.push((p.0, p.1, z))
    }
    rings.push(idxs)
    ring_pts.push(ring)
  }
  let faces : Array[Array[Int32]] = []
  let nl = rings.length()
  for li in 0..<(nl - 1) {
    let a = rings[li]
    let b = rings[li + 1]
    for k in 0..<nc {
      let k2 = (k + 1) % nc
      faces.push([a[k], a[k2], b[k2], b[k]])
    }
  }

  // Hole ring stack: polygonal hole/hole_levels or an analytic round bore.
  let hole_rings : Array[Array[Int32]] = []
  let hole_ring_pts : Array[Array[Vec2]] = []
  let z0 = prism.levels[0].0
  let z1 = prism.levels[nl - 1].0
  match prism.hole {
    Some(h) =>
      match prism.hole_levels {
        Some(hls) => {
          let hccw = force_ccw(h)
          for level in hls {
            let (z, inset) = level
            let ring = match chamfer_inset(hccw, inset) {
              Some(r) => force_cw(r)
              None => return ([], [])
            }
            let idxs : Array[Int32] = []
            for p in ring {
              idxs.push(verts.length())
              verts.push((p.0, p.1, z))
            }
            hole_rings.push(idxs)
            hole_ring_pts.push(ring)
          }
        }
        None => {
          let hcw = force_cw(h)
          let idx0 : Array[Int32] = []
          for p in hcw {
            idx0.push(verts.length())
            verts.push((p.0, p.1, z0))
          }
          let idx1 : Array[Int32] = []
          for p in hcw {
            idx1.push(verts.length())
            verts.push((p.0, p.1, z1))
          }
          hole_rings.push(idx0)
          hole_rings.push(idx1)
          hole_ring_pts.push(hcw)
          hole_ring_pts.push(hcw)
        }
      }
    None =>
      match prism.round_bore {
        Some((center, diameter)) => {
          let rb = diameter / 2.0
          let count = 48
          let circle : Array[Vec2] = []
          for i in 0..<count {
            let th = 2.0 * @math.PI * i.to_double() / count.to_double()
            circle.push(
              (center.0 + rb * @math.cos(th), center.1 + rb * @math.sin(th)),
            )
          }
          let hcw = force_cw(circle)
          let idx0 : Array[Int32] = []
          for p in hcw {
            idx0.push(verts.length())
            verts.push((p.0, p.1, z0))
          }
          let idx1 : Array[Int32] = []
          for p in hcw {
            idx1.push(verts.length())
            verts.push((p.0, p.1, z1))
          }
          hole_rings.push(idx0)
          hole_rings.push(idx1)
          hole_ring_pts.push(hcw)
          hole_ring_pts.push(hcw)
        }
        None => ()
      }
  }

  //
  if hole_rings.is_empty() {
    // Bottom cap faces -Z (reversed CCW); top cap faces +Z.
    faces.push(rings[0].rev())
    faces.push(rings[nl - 1])
  } else {
    for hi in 0..<(hole_rings.length() - 1) {
      let a = hole_rings[hi]
      let b = hole_rings[hi + 1]
      let nh = a.length()
      for k in 0..<nh {
        let k2 = (k + 1) % nh
        faces.push([a[k], a[k2], b[k2], b[k]])
      }
    }
    let add_annulus = fn(
      outer_2d : Array[Vec2],
      outer_3d : Array[Int32],
      hole_2d : Array[Vec2],
      hole_3d : Array[Int32],
      flip : Bool,
    ) -> Unit {
      let pts2 : Array[Vec2] = []
      let outer_idx : Array[Int32] = []
      for p in outer_2d {
        outer_idx.push(pts2.length())
        pts2.push(p)
      }
      let hole_idx : Array[Int32] = []
      for p in hole_2d {
        hole_idx.push(pts2.length())
        pts2.push(p)
      }
      let tris = triangulate_face_2d(pts2, outer_idx, [hole_idx])
      let map : Array[Int32] = []
      for i in 0..<outer_3d.length() {
        map.push(outer_3d[i])
      }
      for i in 0..<hole_3d.length() {
        map.push(hole_3d[i])
      }
      for tri in tris {
        let (a, b, c) = tri
        if flip {
          faces.push([map[a], map[c], map[b]])
        } else {
          faces.push([map[a], map[b], map[c]])
        }
      }
    }
    add_annulus(ring_pts[0], rings[0], hole_ring_pts[0], hole_rings[0], true)
    add_annulus(
      ring_pts[nl - 1],
      rings[nl - 1],
      hole_ring_pts[hole_ring_pts.length() - 1],
      hole_rings[hole_rings.length() - 1],
      false,
    )
  }

  //
  (verts, faces)
}

///|
/// ChamferedPrism::as_shape wraps the prism as a `Shape`.
pub fn ChamferedPrism::as_shape(self : ChamferedPrism) -> Shape {
  Shape::ChamferedPrism(self)
}
