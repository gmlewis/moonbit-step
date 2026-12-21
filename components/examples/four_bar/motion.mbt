///|
/// wrap_angle wraps an angle in radians into `[-pi, pi]`.
fn wrap_angle(angle_rad : Double) -> Double {
  @math.atan2(@math.sin(angle_rad), @math.cos(angle_rad))
}

///|
/// four_bar_pose closes the linkage at time `t` and returns
/// `(delta_crank_rad, crank_joint, rocker_joint, delta_coupler_rad,
/// delta_rocker_rad)` relative to the rest pose.
fn four_bar_pose(
  ground : Double,
  crank : Double,
  coupler : Double,
  rocker : Double,
  rest_angle_deg : Double,
  rest_layout : @mechanisms.FourBarLayout,
  full_rotation : Bool,
  sign : Double,
  t : Double,
  phi_c0 : Double,
  psi0 : Double,
) -> (Double, (Double, Double), (Double, Double), Double, Double) {
  let theta_deg = if full_rotation {
    rest_angle_deg + sign * 360.0 * t / 4.0
  } else {
    rest_angle_deg + sign * 30.0 * @math.sin(2.0 * @math.PI * t / 4.0)
  }
  let lay = match
    @mechanisms.four_bar_layout(
      ground,
      crank,
      coupler,
      rocker,
      theta_deg,
      branch=1,
    ) {
    Ok(l) => l
    Err(_) => rest_layout
  }
  let b = lay.crank_joint
  let c = lay.rocker_joint
  let phi = @math.atan2(c.1 - b.1, c.0 - b.0)
  let psi = @math.atan2(c.1, c.0 - ground)
  let delta_theta = (theta_deg - rest_angle_deg) * @math.PI / 180.0

  //
  (delta_theta, b, c, wrap_angle(phi - phi_c0), wrap_angle(psi - psi0))
}

///|
/// make_rig builds a four-bar linkage motion rig for one sweep direction.
fn make_rig(
  ground : Double,
  crank : Double,
  coupler : Double,
  rocker : Double,
  rest_angle_deg : Double,
  rest_layout : @mechanisms.FourBarLayout,
  full_rotation : Bool,
  sign : Double,
) -> @common.MotionRig {
  let b0 = rest_layout.crank_joint
  let c0 = rest_layout.rocker_joint
  let phi_c0 = @math.atan2(c0.1 - b0.1, c0.0 - b0.0)
  let psi0 = @math.atan2(c0.1, c0.0 - ground)
  let pose = fn(t) {
    four_bar_pose(
      ground, crank, coupler, rocker, rest_angle_deg, rest_layout, full_rotation,
      sign, t, phi_c0, psi0,
    )
  }

  //
  @common.MotionRig::new()
  .add_revolute(
    name="crank",
    target="crank",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=(0.0, 0.0, 0.0),
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    fn(t) { pose(t).0 },
  )
  .add_node({
    name: "coupler",
    target: "coupler",
    match_mode: @common.MotionMatchMode::Contains,
    pivot_mm: (b0.0, b0.1, 0.0),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(fn(t) {
      let p = pose(t)
      let b = p.1
      let trans = (b.0 - b0.0, b.1 - b0.1, 0.0)
      let rot = @common.Quat::from_axis_angle((0.0, 0.0, 1.0), p.3)

      //
      (trans, rot)
    }),
    joint_name: None,
  })
  .add_revolute(
    name="rocker",
    target="rocker",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=(ground, 0.0, 0.0),
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    fn(t) { pose(t).4 },
  )
  .add_node({
    name: "pin-b",
    target: "pin-b",
    match_mode: @common.MotionMatchMode::Contains,
    pivot_mm: (b0.0, b0.1, 0.0),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(fn(t) {
      let b = pose(t).1
      let trans = (b.0 - b0.0, b.1 - b0.1, 0.0)

      //
      (trans, @common.Quat::identity())
    }),
    joint_name: None,
  })
  .add_node({
    name: "pin-c",
    target: "pin-c",
    match_mode: @common.MotionMatchMode::Contains,
    pivot_mm: (c0.0, c0.1, 0.0),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(fn(t) {
      let c = pose(t).2
      let trans = (c.0 - c0.0, c.1 - c0.1, 0.0)

      //
      (trans, @common.Quat::identity())
    }),
    joint_name: None,
  })
}

///|
/// make_clip wraps a four-bar rig into a 4-second motion clip.
fn make_clip(
  name~ : String,
  label~ : String,
  description~ : String,
  rig : @common.MotionRig,
) -> @common.MotionClip {
  rig.to_clip(
    name~,
    label~,
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["linkage", "four-bar"],
  )
}

///|
/// build_motions constructs four-bar linkage motion clips matching the link
/// and pin instance names of the `four_bar` component.
fn build_motions(
  ground : Double,
  crank : Double,
  coupler : Double,
  rocker : Double,
  crank_angle_deg : Double,
  layout : @mechanisms.FourBarLayout,
) -> Array[@common.MotionClip] {
  // A full crank revolution sweeps the coupler across the fixed ground bar in
  // this layered planar model, which looks self-intersecting. Oscillating the
  // crank keeps the closed four-bar quadrilateral simple and readable.
  let sweep_desc = "an oscillating crank sweep of +/-30 degrees"
  let forward_rig = make_rig(
    ground, crank, coupler, rocker, crank_angle_deg, layout, false, 1.0,
  )
  let reverse_rig = make_rig(
    ground, crank, coupler, rocker, crank_angle_deg, layout, false, -1.0,
  )
  let description = "Planar four-bar linkage driven through \{sweep_desc}: the crank, coupler, rocker, and moving pins follow the closed linkage loop."
  let forward = make_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    forward_rig,
  )
  let reverse = make_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse input)",
    reverse_rig,
  )
  let slow = forward.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let fast = forward.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [forward, reverse, slow, fast]
}
