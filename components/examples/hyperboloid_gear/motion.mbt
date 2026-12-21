///|
/// build_motions constructs skew-axis hyperboloidal gear pair motion clips
/// matching the `hyperboloid_gear` assembly node names and placements.
fn build_motions(
  teeth : Int32,
  mate_teeth : Int32,
  center_distance_mm : Double,
  shaft_angle_deg : Double,
) -> Array[@common.MotionClip] {
  let duration_s = 4.0
  let fps = 30
  let two_pi = 2.0 * @math.PI
  let omega_mag = two_pi / duration_s
  let ratio = -teeth.to_double() / mate_teeth.to_double()
  let shaft_angle_rad = shaft_angle_deg * @math.PI / 180.0
  let driven_axis : @cad.Vec3 = (
    0.0,
    -@math.sin(shaft_angle_rad),
    @math.cos(shaft_angle_rad),
  )
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega = sign * omega_mag
    @common.MotionRig::new()
    .add_revolute(
      name="driver",
      target="driver/",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="driver_rad",
      fn(t) { omega * t },
    )
    .add_revolute(
      name="driven",
      target="driven/",
      axis=driven_axis,
      pivot_mm=(center_distance_mm, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="driven_rad",
      fn(t) { omega * ratio * t },
    )
  }
  let description = "Skew-axis hyperboloidal gear pair (Z=\{teeth}:\{mate_teeth}) meshing kinematics."
  let tags = ["gears", "hyperboloid", "skew-axis"]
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
