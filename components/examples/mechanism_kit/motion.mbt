///|
let two_pi : Double = 2.0 * @math.PI

///|
/// cam_roller_dx gives the roller-follower center displacement along +X for a
/// cam rotation angle `theta_rad`, starting from the rest pose with 0.2 mm
/// clearance between cam nose and roller.
fn cam_roller_dx(theta_rad : Double) -> Double {
  let sin_t = @math.sin(theta_rad)

  //
  5.0 * (@math.cos(theta_rad) - 1.0) +
  (729.0 - 25.0 * sin_t * sin_t).sqrt() -
  27.0
}

///|
/// cam_roller_spin gives the roller rotation angle about +Z (radians) for pure
/// rolling contact with the rotating eccentric cam at angle `theta_rad`.
fn cam_roller_spin(theta_rad : Double) -> Double {
  let arg = 5.0 * @math.sin(theta_rad) / 27.0

  //
  -(20.0 * theta_rad + 27.0 * @math.asin(arg)) / 7.0
}

///|
/// build_showcase_rig builds the combined kinematic rig for the showcase bench:
/// barrel hinge leaf B, eccentric cam, roller follower and pin, Oldham
/// coupling, and sprocket.
fn build_showcase_rig() -> @common.MotionRig {
  let omega = two_pi / 4.0
  let mut rig = @common.MotionRig::new().add_revolute(
    name="hinge_leaf_b",
    target="leaf-b",
    axis=(1.0, 0.0, 0.0),
    pivot_mm=(-76.0, -48.0, 2.0),
    joint_name="hinge_rad",
    fn(t) { @math.PI / 4.0 * @math.sin(omega * t) },
  )
  rig = rig.add_revolute(
    name="cam",
    target="eccentric-cam",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=(10.0, 26.0, 6.0),
    joint_name="cam_rad",
    fn(t) { omega * t },
  )
  rig = rig.add_node({
    name: "roller",
    target: "mechanism-kit-showcase/roller-follower-roller-follower-14x8/roller",
    match_mode: @common.MotionMatchMode::Exact,
    pivot_mm: (42.2, 26.0, 6.0),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(fn(t) {
      let theta = omega * t

      //
      (
        (cam_roller_dx(theta), 0.0, 0.0),
        @common.Quat::from_axis_angle((0.0, 0.0, 1.0), cam_roller_spin(theta)),
      )
    }),
    joint_name: None,
  })
  rig = rig.add_prismatic(
    name="roller_pin",
    target="mechanism-kit-showcase/roller-follower-roller-follower-14x8/pin",
    axis=(1.0, 0.0, 0.0),
    pivot_mm=(42.2, 26.0, 6.0),
    match_mode=@common.MotionMatchMode::Exact,
    joint_name="roller_lift_mm",
    fn(t) { cam_roller_dx(omega * t) },
  )
  rig = rig.add_revolute(
    name="oldham_coupling",
    target="oldham-coupling",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=(92.0, 26.0, 15.0),
    joint_name="oldham_rad",
    fn(t) { omega * t },
  )
  rig = rig.add_revolute(
    name="sprocket",
    target="sprocket-sprocket-p12.7-z16",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=(-80.0, 24.0, 0.0),
    joint_name="sprocket_rad",
    fn(t) { omega * t },
  )

  //
  rig
}

///|
/// build_motions constructs kinematic motion clips for the showcase bench of
/// `components/examples/mechanism_kit`.
fn build_motions() -> Array[@common.MotionClip] {
  let operate = build_showcase_rig().to_clip(
    name="operate",
    label="Operate",
    description="Showcase bench stations driven together: barrel hinge, eccentric cam with roller follower, Oldham coupling, and sprocket.",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["mechanisms", "showcase"],
  )
  let slow = operate.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let fast = operate.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [operate, slow, fast]
}
