///|
/// MotionDriver defines how a `MotionNode` moves relative to its parent at time
/// `t` (seconds).
pub(all) enum MotionDriver {
  /// Stationary relative to parent.
  Fixed
  /// Rotation about `axis` by `angle_fn(t)` radians.
  Revolute(axis~ : @cad.Vec3, angle_fn~ : (Double) -> Double)
  /// Translation along `axis` by `dist_fn(t)` millimeters.
  Prismatic(axis~ : @cad.Vec3, dist_fn~ : (Double) -> Double)
  /// Simultaneous circular orbit of radius `orbit_radius_mm` (starting at
  /// `initial_phase_rad`) about `orbit_axis` and self-spin about `orbit_axis`.
  OrbitSpin(
    orbit_axis~ : @cad.Vec3,
    orbit_radius_mm~ : Double,
    initial_phase_rad~ : Double,
    orbit_angle_fn~ : (Double) -> Double,
    spin_angle_fn~ : (Double) -> Double,
  )
  /// Cycloidal eccentric-disk motion in the XY plane: orbit of radius
  /// `eccentricity_mm` driven by `input_angle_fn(t) + phase_offset_rad`
  /// combined with disk rotation `disk_angle_fn(t)` about +Z.
  EccentricDisk(
    eccentricity_mm~ : Double,
    phase_offset_rad~ : Double,
    input_angle_fn~ : (Double) -> Double,
    disk_angle_fn~ : (Double) -> Double,
  )
  /// Arbitrary user callback returning `(translation_mm, rotation)` at time `t`.
  Custom((Double) -> (@cad.Vec3, Quat))
}

///|
/// MotionNode is one kinematic node in a `MotionRig` tree.
pub(all) struct MotionNode {
  /// Unique node identifier used for parent references.
  name : String
  /// Pattern matching the target body/part name in the scene.
  target : String
  /// How `target` is matched against scene body names.
  match_mode : MotionMatchMode
  /// Pivot point of this node's local motion in millimeters.
  pivot_mm : @cad.Vec3
  /// Coordinate frame of `pivot_mm`.
  pivot_mode : MotionPivotMode
  /// Optional parent node name for forward-kinematics propagation.
  parent : String?
  /// Kinematic driver computing this node's local delta transform at time `t`.
  driver : MotionDriver
  /// Optional joint name emitted into `MotionSample.joints` (angle in radians
  /// for revolute/orbit/eccentric, displacement in mm for prismatic).
  joint_name : String?
}

///|
/// MotionRig is an immutable hierarchical kinematic tree that evaluates
/// parent-to-child forward kinematics and produces `MotionSample` / `MotionClip`
/// values.
pub struct MotionRig {
  priv nodes : Array[MotionNode]
}

///|
/// MotionRig::new creates an empty kinematic rig.
pub fn MotionRig::new() -> MotionRig {
  { nodes: [], }
}

///|
/// MotionRig::nodes returns a copy of the nodes registered on this rig.
pub fn MotionRig::nodes(self : MotionRig) -> Array[MotionNode] {
  self.nodes.copy()
}

///|
/// MotionRig::add_node appends a `MotionNode` and returns a new `MotionRig`.
pub fn MotionRig::add_node(self : MotionRig, node : MotionNode) -> MotionRig {
  let nodes = self.nodes.copy()
  nodes.push(node)

  //
  { nodes, }
}

///|
/// MotionRig::add_revolute appends a revolute joint node rotating about `axis`
/// through `pivot_mm` by `angle_fn(t)` radians.
pub fn MotionRig::add_revolute(
  self : MotionRig,
  name~ : String,
  target~ : String,
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  pivot_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
  parent? : String,
  joint_name? : String,
  angle_fn : (Double) -> Double,
) -> MotionRig {
  self.add_node({
    name,
    target,
    match_mode,
    pivot_mm,
    pivot_mode,
    parent,
    driver: Revolute(axis~, angle_fn~),
    joint_name,
  })
}

///|
/// MotionRig::add_prismatic appends a prismatic joint node translating along
/// `axis` by `dist_fn(t)` millimeters.
pub fn MotionRig::add_prismatic(
  self : MotionRig,
  name~ : String,
  target~ : String,
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  pivot_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
  parent? : String,
  joint_name? : String,
  dist_fn : (Double) -> Double,
) -> MotionRig {
  self.add_node({
    name,
    target,
    match_mode,
    pivot_mm,
    pivot_mode,
    parent,
    driver: Prismatic(axis~, dist_fn~),
    joint_name,
  })
}

///|
/// MotionRig::add_from_mate appends a node whose pivot and axis are taken from
/// a `MateConnector`.
///
/// Provide `angle_fn` for a revolute mate, `dist_fn` for a prismatic mate, or
/// both for a coupled screw/cylindrical mate. Omitting both creates a `Fixed`
/// node.
pub fn MotionRig::add_from_mate(
  self : MotionRig,
  name~ : String,
  target~ : String,
  mate : MateConnector,
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
  parent? : String,
  joint_name? : String,
  angle_fn? : (Double) -> Double,
  dist_fn? : (Double) -> Double,
) -> MotionRig {
  let axis = normalize_dir(mate.axis)
  let driver = match (angle_fn, dist_fn) {
    (Some(af), None) => Revolute(axis~, angle_fn=af)
    (None, Some(df)) => Prismatic(axis~, dist_fn=df)
    (Some(af), Some(df)) =>
      Custom(fn(t) {
        let d = df(t)
        let trans = (axis.0 * d, axis.1 * d, axis.2 * d)
        let rot = Quat::from_axis_angle(axis, af(t))
        (trans, rot)
      })
    (None, None) => Fixed
  }

  //
  self.add_node({
    name,
    target,
    match_mode,
    pivot_mm: mate.placement.trans,
    pivot_mode,
    parent,
    driver,
    joint_name,
  })
}

///|
/// MotionRig::add_orbit_spin appends an orbiting-and-spinning node (such as a
/// planetary gear).
pub fn MotionRig::add_orbit_spin(
  self : MotionRig,
  name~ : String,
  target~ : String,
  orbit_axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  orbit_radius_mm~ : Double,
  initial_phase_rad~ : Double = 0.0,
  pivot_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
  parent? : String,
  joint_name? : String,
  orbit_angle_fn~ : (Double) -> Double,
  spin_angle_fn~ : (Double) -> Double,
) -> MotionRig {
  self.add_node({
    name,
    target,
    match_mode,
    pivot_mm,
    pivot_mode,
    parent,
    driver: OrbitSpin(
      orbit_axis~,
      orbit_radius_mm~,
      initial_phase_rad~,
      orbit_angle_fn~,
      spin_angle_fn~,
    ),
    joint_name,
  })
}

///|
/// MotionRig::add_eccentric_disk appends a cycloidal eccentric-disk node.
pub fn MotionRig::add_eccentric_disk(
  self : MotionRig,
  name~ : String,
  target~ : String,
  eccentricity_mm~ : Double,
  phase_offset_rad~ : Double = 0.0,
  pivot_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
  parent? : String,
  joint_name? : String,
  input_angle_fn~ : (Double) -> Double,
  disk_angle_fn~ : (Double) -> Double,
) -> MotionRig {
  self.add_node({
    name,
    target,
    match_mode,
    pivot_mm,
    pivot_mode,
    parent,
    driver: EccentricDisk(
      eccentricity_mm~,
      phase_offset_rad~,
      input_angle_fn~,
      disk_angle_fn~,
    ),
    joint_name,
  })
}

///|
/// vec_cross returns the 3D cross product `a × b`.
fn vec_cross(a : @cad.Vec3, b : @cad.Vec3) -> @cad.Vec3 {
  (a.1 * b.2 - a.2 * b.1, a.2 * b.0 - a.0 * b.2, a.0 * b.1 - a.1 * b.0)
}

///|
/// orbit_basis returns an orthonormal right-handed pair `(u, v)` in the plane
/// perpendicular to unit vector `axis` such that `u × v == axis`.
fn orbit_basis(axis : @cad.Vec3) -> (@cad.Vec3, @cad.Vec3) {
  let w = normalize_dir(axis)
  let ref_vec : @cad.Vec3 = if w.0.abs() < 0.9 {
    (1.0, 0.0, 0.0)
  } else {
    (0.0, 1.0, 0.0)
  }
  let dot = dir_dot(ref_vec, w)
  let u = normalize_dir(
    (ref_vec.0 - dot * w.0, ref_vec.1 - dot * w.1, ref_vec.2 - dot * w.2),
  )
  let v = vec_cross(w, u)

  //
  (u, v)
}

///|
/// eval_driver evaluates a single `MotionDriver` at `time_s` and returns
/// `(translation_mm, rotation, optional_joint_value)`.
fn eval_driver(
  driver : MotionDriver,
  time_s : Double,
) -> (@cad.Vec3, Quat, Double?) {
  match driver {
    Fixed => ((0.0, 0.0, 0.0), Quat::identity(), None)
    Revolute(axis~, angle_fn~) => {
      let angle = angle_fn(time_s)
      ((0.0, 0.0, 0.0), Quat::from_axis_angle(axis, angle), Some(angle))
    }
    Prismatic(axis~, dist_fn~) => {
      let dist = dist_fn(time_s)
      let u = normalize_dir(axis)
      ((u.0 * dist, u.1 * dist, u.2 * dist), Quat::identity(), Some(dist))
    }
    OrbitSpin(
      orbit_axis~,
      orbit_radius_mm~,
      initial_phase_rad~,
      orbit_angle_fn~,
      spin_angle_fn~,
    ) => {
      let (u, v) = orbit_basis(orbit_axis)
      let theta = orbit_angle_fn(time_s)
      let spin = spin_angle_fn(time_s)
      let c0 = @math.cos(initial_phase_rad)
      let s0 = @math.sin(initial_phase_rad)
      let c1 = @math.cos(initial_phase_rad + theta)
      let s1 = @math.sin(initial_phase_rad + theta)
      let dc = c1 - c0
      let ds = s1 - s0
      let dx = orbit_radius_mm * (dc * u.0 + ds * v.0)
      let dy = orbit_radius_mm * (dc * u.1 + ds * v.1)
      let dz = orbit_radius_mm * (dc * u.2 + ds * v.2)
      ((dx, dy, dz), Quat::from_axis_angle(orbit_axis, spin), Some(spin))
    }
    EccentricDisk(
      eccentricity_mm~,
      phase_offset_rad~,
      input_angle_fn~,
      disk_angle_fn~,
    ) => {
      let alpha = input_angle_fn(time_s)
      let beta = disk_angle_fn(time_s)
      let dx = eccentricity_mm *
        (@math.cos(alpha + phase_offset_rad) - @math.cos(phase_offset_rad))
      let dy = eccentricity_mm *
        (@math.sin(alpha + phase_offset_rad) - @math.sin(phase_offset_rad))
      ((dx, dy, 0.0), Quat::from_axis_angle((0.0, 0.0, 1.0), beta), Some(beta))
    }
    Custom(f) => {
      let (trans, rot) = f(time_s)
      (trans, rot, None)
    }
  }
}

///|
/// MotionRig::evaluate evaluates every node at `time_s` seconds, propagating
/// parent transforms to children via forward kinematics.
pub fn MotionRig::evaluate(self : MotionRig, time_s : Double) -> MotionSample {
  let by_name : Map[String, Int32] = Map([])
  for i in 0..<self.nodes.length() {
    by_name.set(self.nodes[i].name, i)
  }

  // Evaluate local transforms and joint values first.
  let local_trans : Array[@cad.Vec3] = []
  let local_rot : Array[Quat] = []
  let joints : Map[String, Double] = Map([])
  for node in self.nodes {
    let (t, r, jval) = eval_driver(node.driver, time_s)
    local_trans.push(t)
    local_rot.push(r)
    match (node.joint_name, jval) {
      (Some(jname), Some(v)) => joints.set(jname, v)
      _ => ()
    }
  }

  // Resolve world transforms with memoization and cycle protection.
  let resolved : Array[Bool] = Array::make(self.nodes.length(), false)
  let visiting : Array[Bool] = Array::make(self.nodes.length(), false)
  let world_trans : Array[@cad.Vec3] = Array::make(
    self.nodes.length(),
    (0.0, 0.0, 0.0),
  )
  let world_rot : Array[Quat] = Array::make(
    self.nodes.length(),
    Quat::identity(),
  )
  fn resolve(idx : Int32) -> (@cad.Vec3, Quat) {
    if resolved[idx] {
      return (world_trans[idx], world_rot[idx])
    }
    if visiting[idx] {
      return (local_trans[idx], local_rot[idx])
    }
    visiting[idx] = true
    let node = self.nodes[idx]
    let (wt, wr) = match node.parent {
      Some(parent_name) =>
        match by_name.get(parent_name) {
          Some(pidx) => {
            let (pt, pr) = resolve(pidx)
            let p_pivot = self.nodes[pidx].pivot_mm
            let c_pivot = node.pivot_mm
            let lt = local_trans[idx]
            let lr = local_rot[idx]
            let rel = (
              c_pivot.0 - p_pivot.0 + lt.0,
              c_pivot.1 - p_pivot.1 + lt.1,
              c_pivot.2 - p_pivot.2 + lt.2,
            )
            let rot_rel = pr.rotate_vec(rel)
            let combined_t = (
              p_pivot.0 - c_pivot.0 + pt.0 + rot_rel.0,
              p_pivot.1 - c_pivot.1 + pt.1 + rot_rel.1,
              p_pivot.2 - c_pivot.2 + pt.2 + rot_rel.2,
            )
            let combined_r = Quat::multiply(pr, lr).normalize()
            (combined_t, combined_r)
          }
          None => (local_trans[idx], local_rot[idx])
        }
      None => (local_trans[idx], local_rot[idx])
    }
    visiting[idx] = false
    resolved[idx] = true
    world_trans[idx] = wt
    world_rot[idx] = wr
    (wt, wr)
  }

  // Collect resolved part transforms in node registration order.
  let parts : Array[MotionPartTransform] = []
  for i in 0..<self.nodes.length() {
    let (wt, wr) = resolve(i)
    let node = self.nodes[i]
    if node.target != "" {
      parts.push({
        target: node.target,
        match_mode: node.match_mode,
        pivot_mm: node.pivot_mm,
        pivot_mode: node.pivot_mode,
        translation_mm: wt,
        rotation: wr,
      })
    }
  }

  //
  { parts, joints, }
}

///|
/// MotionRig::to_clip wraps this rig into a reusable `MotionClip`.
pub fn MotionRig::to_clip(
  self : MotionRig,
  name~ : String,
  label~ : String = "",
  description~ : String = "",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  default_loop~ : Bool = true,
  reversible~ : Bool = true,
  supports_exploded~ : Bool = true,
  tags~ : Array[String] = [],
) -> MotionClip {
  MotionClip::from_callback(
    name~,
    label~,
    description~,
    duration_s~,
    fps~,
    default_loop~,
    reversible~,
    supports_exploded~,
    tags~,
    fn(t) { self.evaluate(t) },
  )
}

///|
/// solve_two_link_ik solves planar 2-link inverse kinematics for link lengths
/// `l1` and `l2` reaching `(target_x, target_y)`.
///
/// Returns `Some((theta1_rad, theta2_rad))` where `theta1_rad` is the shoulder
/// angle from `+X` and `theta2_rad` is the relative elbow angle, such that:
/// `x = l1 * cos(theta1) + l2 * cos(theta1 + theta2)` and
/// `y = l1 * sin(theta1) + l2 * sin(theta1 + theta2)`.
/// Returns `None` when link lengths are non-positive or the target is outside
/// the reachable annulus `[|l1 - l2|, l1 + l2]`.
pub fn solve_two_link_ik(
  l1 : Double,
  l2 : Double,
  target_x : Double,
  target_y : Double,
  elbow_up~ : Bool = true,
) -> (Double, Double)? {
  if l1 <= 0.0 || l2 <= 0.0 {
    return None
  }

  // Check reachability against [|l1 - l2|, l1 + l2].
  let d2 = target_x * target_x + target_y * target_y
  let d = d2.sqrt()
  let max_reach = l1 + l2
  let min_reach = (l1 - l2).abs()
  if d > max_reach + 1.0e-9 || d < min_reach - 1.0e-9 {
    return None
  }

  // Solve elbow angle via the law of cosines.
  let raw_cos = (d2 - l1 * l1 - l2 * l2) / (2.0 * l1 * l2)
  let cos_q2 = if raw_cos > 1.0 {
    1.0
  } else if raw_cos < -1.0 {
    -1.0
  } else {
    raw_cos
  }
  let q2_mag = @math.acos(cos_q2)
  let q2 = if elbow_up { -q2_mag } else { q2_mag }

  // Solve shoulder angle.
  let k1 = l1 + l2 * @math.cos(q2)
  let k2 = l2 * @math.sin(q2)
  let q1 = @math.atan2(target_y, target_x) - @math.atan2(k2, k1)

  //
  Some((q1, q2))
}
