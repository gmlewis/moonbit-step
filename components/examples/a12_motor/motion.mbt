///|
/// build_motions constructs motion clips for the A12 outrunner motor. The bell
/// (face, skirt, hub boss), prop adapter (with its screws), rotor magnets, and
/// shaft rotate together about the motor axis (+X through the origin) while
/// the stator stays fixed.
fn build_motions() -> Array[@common.MotionClip] {
  let omega_mag = 2.0 * @math.PI / 4.0
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega = sign * omega_mag

    //
    @common.MotionRig::new()
    .add_revolute(
      name="bell",
      target="bell",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="bell_rad",
      fn(t) { omega * t },
    )
    .add_revolute(
      name="prop_adapter",
      target="prop-adapter",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="prop_adapter_rad",
      fn(t) { omega * t },
    )
    .add_revolute(
      name="rotor_magnets",
      target="rotor-magnet",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="rotor_magnets_rad",
      fn(t) { omega * t },
    )
    .add_revolute(
      name="shaft",
      target="shaft",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="shaft_rad",
      fn(t) { omega * t },
    )
  }
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let description = "Outrunner motor: the bell, prop adapter, rotor magnets, and shaft rotate together about +X while the stator stays fixed."
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["motor", "rotor"],
  )
  let reverse = reverse_rig.to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse rotation)",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["motor", "rotor"],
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
