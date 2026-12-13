///|
/// Unified internal micro-fissure reinforcement channels and local/world-XY
/// hole injection for 3D-printable gearboxes and structural parts.
///
/// Default micro-fissure geometry is a pattern of Ø0.5 mm vertical channels
/// (`MICRO_FISSURE_DIAMETER_MM = 0.5`), matching `gmlewis/cad`'s proven
/// OrcaSlicer reinforcement channels:
/// - 0.5 mm diameter is ~5x larger than OrcaSlicer's default 0.049 mm
///   `slice_closing_radius`, so every channel reliably forces 3-4 concentric
///   solid perimeter loops through the interior web.
/// - Circular channels are isotropic with zero sharp stress-concentrating
///   corners and minimal B-Rep face count.
///
/// Two emitters share the same `micro_fissure_centers` layout solver:
/// 1. `micro_fissure_loops` + `SceneNode::with_extra_holes` /
///    `with_world_xy_holes`: pure analytic B-Rep through-channels on
///    `ExtrudedProfile`, `ExtrudedArcProfile`, and `SweptProfile` with zero
///    CSG booleans and zero external CAD kernel calls (ideal for gears and
///    herringbone sweeps).
/// 2. `micro_fissure_blind_cutters`: Ø0.5 mm blind vertical `Cylinder` nodes
///    inset by `cap_mm` from top and bottom faces for `BodyPart.print_cutters`
///    in `gmlewis/cad` (ideal for cosmetic housings and carrier plates).

///|
/// Default internal micro-fissure channel diameter in mm (matches `gmlewis/cad`).
pub const MICRO_FISSURE_DIAMETER_MM : Double = 0.5

///|
fn mf_polygon_signed_area(pts : Array[Vec2]) -> Double {
  let n = pts.length()
  if n < 3 {
    return 0.0
  }
  let mut area2 = 0.0
  for i in 0..<n {
    let (x0, y0) = pts[i]
    let (x1, y1) = pts[(i + 1) % n]
    area2 = area2 + (x0 * y1 - x1 * y0)
  }
  0.5 * area2
}

///|
fn mf_ensure_ccw(pts : Array[Vec2]) -> Array[Vec2] {
  if mf_polygon_signed_area(pts) < 0.0 {
    pts.rev()
  } else {
    pts
  }
}

///|
fn mf_points_avoid_circles(
  pts : Array[Vec2],
  avoid : Array[(Double, Double, Double)],
) -> Bool {
  for c in avoid {
    let (cx, cy, kr) = c
    let kr2 = kr * kr
    for p in pts {
      let dx = p.0 - cx
      let dy = p.1 - cy
      if dx * dx + dy * dy < kr2 {
        return false
      }
    }
  }
  true
}

///|
fn mf_point_avoids_circles(
  x : Double,
  y : Double,
  extra_r : Double,
  avoid : Array[(Double, Double, Double)],
) -> Bool {
  for c in avoid {
    let (cx, cy, kr) = c
    let limit = kr + extra_r
    let dx = x - cx
    let dy = y - cy
    if dx * dx + dy * dy < limit * limit {
      return false
    }
  }
  true
}

///|
/// Generates a counter-clockwise closed 2D circular hole polygon centered at
/// `(cx, cy)` with radius `radius_mm`.
pub fn circle_hole_loop(
  cx : Double,
  cy : Double,
  radius_mm : Double,
  segments~ : Int32 = 24,
) -> Array[Vec2] {
  let n = if segments < 6 { 6 } else { segments }
  let pts : Array[Vec2] = []
  for i in 0..<n {
    let a = 2.0 * @math.PI * i.to_double() / n.to_double()
    pts.push((cx + radius_mm * @math.cos(a), cy + radius_mm * @math.sin(a)))
  }
  pts
}

///|
/// Computes the `(x, y)` center positions for internal micro-fissure channels
/// inside the annular radial band `[inner_radius_mm + margin_mm, outer_radius_mm - margin_mm]`.
///
/// - Returns an empty array if the radial web is too thin to fit a safe channel
///   without weakening the inner bore or outer tooth root.
/// - Automatically places 1 ring for narrow webs and 2 staggered concentric
///   rings when the available radial band is >= 5.0 mm.
/// - Skips any center that comes within `keepout_radius_mm + diameter_mm / 2`
///   of any `(cx, cy, keepout_radius_mm)` entry in `avoid_circles`.
pub fn micro_fissure_centers(
  inner_radius_mm : Double,
  outer_radius_mm : Double,
  diameter_mm~ : Double = MICRO_FISSURE_DIAMETER_MM,
  margin_mm~ : Double = 1.6,
  count~ : Int32 = 0,
  avoid_circles~ : Array[(Double, Double, Double)] = [],
) -> Array[Vec2] {
  let d = if diameter_mm < 0.2 { 0.2 } else { diameter_mm }
  let half_d = 0.5 * d
  let r_lo = inner_radius_mm + margin_mm
  let r_hi = outer_radius_mm - margin_mm
  let band = r_hi - r_lo
  if band < d + 0.6 || r_lo <= 0.5 {
    return []
  }
  let ring_specs : Array[(Double, Double)] = if band >= 5.0 {
    [(r_lo + band * 0.33, 0.0), (r_lo + band * 0.67, 0.5)]
  } else {
    [(0.5 * (r_lo + r_hi), 0.0)]
  }
  let centers : Array[Vec2] = []
  for spec in ring_specs {
    let (r, phase_frac) = spec
    // Target ~6-8 mm center-to-center spacing along the pitch circle so
    // adjacent 3-wall perimeter sleeves interlock cleanly without overcrowding.
    let auto_n = (2.0 * @math.PI * r / 7.0 + 0.5).to_int()
    let n = if count > 0 {
      count
    } else if auto_n < 4 {
      4
    } else if auto_n > 24 {
      24
    } else {
      auto_n
    }
    let pitch = 2.0 * @math.PI / n.to_double()
    for i in 0..<n {
      let a = (i.to_double() + phase_frac) * pitch
      let cx = r * @math.cos(a)
      let cy = r * @math.sin(a)
      if mf_point_avoids_circles(cx, cy, half_d, avoid_circles) {
        centers.push((cx, cy))
      }
    }
  }
  centers
}

///|
/// Generates counter-clockwise closed 2D Ø0.5 mm circular micro-fissure
/// through-channel loops inside the annular radial band
/// `[inner_radius_mm + margin_mm, outer_radius_mm - margin_mm]`.
///
/// Designed for zero-boolean pure analytic B-Rep injection via
/// `SceneNode::with_extra_holes` or `SceneNode::with_world_xy_holes`.
pub fn micro_fissure_loops(
  inner_radius_mm : Double,
  outer_radius_mm : Double,
  diameter_mm~ : Double = MICRO_FISSURE_DIAMETER_MM,
  margin_mm~ : Double = 1.6,
  count~ : Int32 = 0,
  segments~ : Int32 = 12,
  avoid_circles~ : Array[(Double, Double, Double)] = [],
) -> Array[Array[Vec2]] {
  let d = if diameter_mm < 0.2 { 0.2 } else { diameter_mm }
  let r = 0.5 * d
  let centers = micro_fissure_centers(
    inner_radius_mm,
    outer_radius_mm,
    diameter_mm=d,
    margin_mm~,
    count~,
    avoid_circles~,
  )
  centers.map(fn(c) { circle_hole_loop(c.0, c.1, r, segments~) })
}

///|
/// Generates Ø0.5 mm blind vertical `Cylinder` cutter nodes inset by `cap_mm`
/// from `z_bottom_mm` and `z_top_mm` at each `(x, y)` center in `centers`.
///
/// Matches `gmlewis/cad`'s `BodyPart.print_cutters` convention for cosmetic
/// housings, carrier plates, and VESA mounts where smooth outer skins are
/// preferred and boolean evaluation is performed on standalone print export.
pub fn micro_fissure_blind_cutters(
  centers : Array[Vec2],
  z_bottom_mm : Double,
  z_top_mm : Double,
  diameter_mm~ : Double = MICRO_FISSURE_DIAMETER_MM,
  cap_mm~ : Double = 1.0,
  name_prefix~ : String = "micro_fissure",
) -> Array[SceneNode] {
  let h = z_top_mm - z_bottom_mm - 2.0 * cap_mm
  if h <= 1.0 || centers.is_empty() {
    return []
  }
  let d = if diameter_mm < 0.2 { 0.2 } else { diameter_mm }
  let z0 = z_bottom_mm + cap_mm
  let out : Array[SceneNode] = []
  for i, c in centers {
    out.push(
      Cylinder::new(d, h)
      .with_name("\{name_prefix}_\{i}")
      .translate(x=c.0, y=c.1, z=z0),
    )
  }
  out
}

///|
/// Alternative arc-slit micro-fissure generator producing thin concentric
/// annular arc loops inside `[inner_radius_mm + margin_mm, outer_radius_mm - margin_mm]`.
pub fn micro_fissure_arc_loops(
  inner_radius_mm : Double,
  outer_radius_mm : Double,
  fissure_width_mm~ : Double = 0.08,
  margin_mm~ : Double = 1.6,
  count~ : Int32 = 0,
  avoid_circles~ : Array[(Double, Double, Double)] = [],
) -> Array[Array[Vec2]] {
  let w = if fissure_width_mm < 0.04 { 0.04 } else { fissure_width_mm }
  let half_w = 0.5 * w
  let r_lo = inner_radius_mm + margin_mm
  let r_hi = outer_radius_mm - margin_mm
  let band = r_hi - r_lo
  if band < w + 0.6 || r_lo <= 0.5 {
    return []
  }
  let ring_specs : Array[(Double, Double)] = if band >= 5.0 {
    [(r_lo + band * 0.33, 0.0), (r_lo + band * 0.67, 0.5)]
  } else {
    [(0.5 * (r_lo + r_hi), 0.0)]
  }
  let loops : Array[Array[Vec2]] = []
  for spec in ring_specs {
    let (r, phase_frac) = spec
    let auto_n = (2.0 * @math.PI * r / 12.0 + 0.5).to_int()
    let n = if count > 0 {
      count
    } else if auto_n < 3 {
      3
    } else if auto_n > 12 {
      12
    } else {
      auto_n
    }
    let pitch = 2.0 * @math.PI / n.to_double()
    let span = pitch * 0.60
    let arc_segs = 6
    let r_in = r - half_w
    let r_out = r + half_w
    if r_in <= 0.2 {
      continue
    }
    for i in 0..<n {
      let a0 = (i.to_double() + phase_frac) * pitch
      let a1 = a0 + span
      let pts : Array[Vec2] = []
      for s in 0..<=arc_segs {
        let a = a0 + (a1 - a0) * s.to_double() / arc_segs.to_double()
        pts.push((r_out * @math.cos(a), r_out * @math.sin(a)))
      }
      for s in 0..<=arc_segs {
        let a = a1 - (a1 - a0) * s.to_double() / arc_segs.to_double()
        pts.push((r_in * @math.cos(a), r_in * @math.sin(a)))
      }
      if mf_points_avoid_circles(pts, avoid_circles) {
        loops.push(mf_ensure_ccw(pts))
      }
    }
  }
  loops
}

///|
fn mf_polygon_to_arc_segments(pts : Array[Vec2]) -> Array[ProfileSegment] {
  let ccw = mf_ensure_ccw(pts)
  let n = ccw.length()
  let segs : Array[ProfileSegment] = []
  if n < 3 {
    return segs
  }
  for i in 0..<n {
    segs.push(SegmentLine(ccw[i], ccw[(i + 1) % n]))
  }
  segs
}

///|
fn mf_apply_rot_transpose(m : Matrix3x3, v : Vec3) -> Vec3 {
  (
    m.m00 * v.0 + m.m10 * v.1 + m.m20 * v.2,
    m.m01 * v.0 + m.m11 * v.1 + m.m21 * v.2,
    m.m02 * v.0 + m.m12 * v.1 + m.m22 * v.2,
  )
}

///|
fn mf_sweep_frame(
  sp : SweptProfile,
) -> (Vec3, Vec3, Vec3, Vec3, Vec3, Vec3, Double)? {
  if sp.path.points.length() == 0 ||
    sp.path.tangents.length() == 0 ||
    sp.path.normals.length() == 0 ||
    sp.profile.vertices.length() < 3 {
    return None
  }
  let prof_z = v_norm(sp.profile.normal_dir)
  let prof_x = v_norm(sp.profile.right_dir)
  let prof_y = v_cross(prof_z, prof_x)
  let t0 = v_norm(sp.path.tangents[0])
  let n0 = v_norm(sp.path.normals[0])
  let r0 = v_norm(v_cross(t0, n0))
  // Determine outer-loop signed area in (u, v) profile coordinates so added
  // holes always wind opposite to the outer boundary.
  let outer_uv : Array[Vec2] = sp.profile.vertices.map(fn(v) {
    let rel = v_sub(v, sp.profile.center)
    (v_dot(rel, prof_x), v_dot(rel, prof_y))
  })
  let outer_area = mf_polygon_signed_area(outer_uv)
  Some(
    (prof_x, prof_y, r0, n0, sp.path.points[0], sp.profile.center, outer_area),
  )
}

///|
/// Appends local 2D hole loops (in the node's own local cross-section plane)
/// directly into an `ExtrudedProfile`, `ExtrudedArcProfile`, or `SweptProfile`
/// node without invoking any CSG boolean or external CAD kernel.
pub fn SceneNode::with_extra_holes(
  self : SceneNode,
  holes : Array[Array[Vec2]],
) -> SceneNode {
  if holes.length() == 0 {
    return self
  }
  let valid = holes.filter(fn(h) { h.length() >= 3 })
  if valid.length() == 0 {
    return self
  }
  let new_shape : Shape = match self.shape {
    ExtrudedProfile(ep) => {
      let merged : Array[Array[Vec2]] = [..ep.profile.holes, ..valid]
      ExtrudedProfile({
        ..ep,
        profile: { outer: ep.profile.outer, holes: merged, },
      })
    }
    ExtrudedArcProfile(eap) => {
      let extra_segs = valid.map(mf_polygon_to_arc_segments)
      let merged : Array[Array[ProfileSegment]] = [..eap.holes, ..extra_segs]
      ExtrudedArcProfile({ ..eap, holes: merged, })
    }
    SweptProfile(sp) =>
      match mf_sweep_frame(sp) {
        None => self.shape
        Some((prof_x, prof_y, _r0, _n0, _p0, center, outer_area)) => {
          let extra_3d : Array[Array[Vec3]] = []
          for h in valid {
            let mut uv = h
            let a = mf_polygon_signed_area(uv)
            if (outer_area >= 0.0 && a > 0.0) || (outer_area < 0.0 && a < 0.0) {
              uv = uv.rev()
            }
            let pts3 : Array[Vec3] = uv.map(fn(pt) {
              v_add(center, v_add(v_scale(prof_x, pt.0), v_scale(prof_y, pt.1)))
            })
            extra_3d.push(pts3)
          }
          let base_idx = sp.profile.holes.length()
          let straight_indices : Array[Int32] = [..sp.straight_hole_indices]
          for k in 0..<extra_3d.length() {
            straight_indices.push(base_idx + k)
          }
          let merged : Array[Array[Vec3]] = [..sp.profile.holes, ..extra_3d]
          SweptProfile({
            ..sp,
            straight_hole_indices: straight_indices,
            profile: { ..sp.profile, holes: merged, },
          })
        }
      }
    _ => self.shape
  }
  { ..self, shape: new_shape, }
}

///|
/// Appends world-XY 2D hole loops directly into an `ExtrudedProfile`,
/// `ExtrudedArcProfile`, or `SweptProfile` node whose extrusion/sweep axis is
/// aligned with world Z. Each world `(wx, wy)` point is inverted through the
/// node's rigid transform into its local 2D profile plane.
pub fn SceneNode::with_world_xy_holes(
  self : SceneNode,
  world_holes : Array[Array[Vec2]],
) -> SceneNode {
  if world_holes.length() == 0 {
    return self
  }
  let valid = world_holes.filter(fn(h) { h.length() >= 3 })
  if valid.length() == 0 {
    return self
  }
  let tr = Transform::from_node(self)
  match self.shape {
    ExtrudedProfile(_) | ExtrudedArcProfile(_) => {
      let local_holes : Array[Array[Vec2]] = valid.map(fn(h) {
        let pts = h.map(fn(pt) {
          let d = (pt.0 - tr.trans.0, pt.1 - tr.trans.1, 0.0)
          let lp = mf_apply_rot_transpose(tr.rot, d)
          (lp.0, lp.1)
        })
        mf_ensure_ccw(pts)
      })
      self.with_extra_holes(local_holes)
    }
    SweptProfile(sp) =>
      match mf_sweep_frame(sp) {
        None => self
        Some((prof_x, prof_y, r0, n0, p0, center, outer_area)) => {
          let extra_3d : Array[Array[Vec3]] = []
          for h in valid {
            let mut uv : Array[Vec2] = h.map(fn(pt) {
              let d = (pt.0 - tr.trans.0, pt.1 - tr.trans.1, 0.0)
              let lp = mf_apply_rot_transpose(tr.rot, d)
              let rel = v_sub(lp, p0)
              (v_dot(rel, r0), v_dot(rel, n0))
            })
            let a = mf_polygon_signed_area(uv)
            if (outer_area >= 0.0 && a > 0.0) || (outer_area < 0.0 && a < 0.0) {
              uv = uv.rev()
            }
            let pts3 : Array[Vec3] = uv.map(fn(pt) {
              v_add(center, v_add(v_scale(prof_x, pt.0), v_scale(prof_y, pt.1)))
            })
            extra_3d.push(pts3)
          }
          let base_idx = sp.profile.holes.length()
          let straight_indices : Array[Int32] = [..sp.straight_hole_indices]
          for k in 0..<extra_3d.length() {
            straight_indices.push(base_idx + k)
          }
          let merged : Array[Array[Vec3]] = [..sp.profile.holes, ..extra_3d]
          {
            ..self,
            shape: SweptProfile({
              ..sp,
              straight_hole_indices: straight_indices,
              profile: { ..sp.profile, holes: merged, },
            }),
          }
        }
      }
    _ => self
  }
}
