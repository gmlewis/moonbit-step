///|
/// build_motions constructs external-mesh spur gear pair motion clips matching
/// the `gear_pair` component assembly node names and placement.
fn build_motions(
  teeth : Int32,
  mate_teeth : Int32,
  center_mm : Double,
) -> Array[@common.MotionClip] {
  let duration_s = 4.0
  let fps = 30
  let two_pi = 2.0 * @math.PI
  let omega_mag = two_pi / duration_s
  let ratio = -teeth.to_double() / mate_teeth.to_double()
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega = sign * omega_mag
    @common.MotionRig::new()
    .add_revolute(
      name="driver",
      target="driver",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(0.0, 0.0, 0.0),
      joint_name="driver_rad",
      fn(t) { omega * t },
    )
    .add_revolute(
      name="driven",
      target="driven",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(center_mm, 0.0, 0.0),
      joint_name="driven_rad",
      fn(t) { omega * ratio * t },
    )
  }
  let description = "External involute spur gear pair (Z=\{teeth}:\{mate_teeth}) zero-backlash kinematics."
  let tags = ["gears", "spur"]
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
  )
  let reverse = reverse_rig.to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse input)",
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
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
