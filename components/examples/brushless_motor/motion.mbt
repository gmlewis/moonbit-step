///|
/// build_motions constructs motion clips for the outrunner brushless motor.
///
/// The published SolidCore-evaluated GLB names its two solids `=>[0:1:1:2]`
/// (stator hub + shaft, fixed) and `=>[0:1:1:3]` (bell rotor, moving) under an
/// `evaluated` root, so the rotor target is the brittle `=>[0:1:1:3]` node
/// name. The `bell` track is a dormant fallback for any export that preserves
/// component names; the two patterns are disjoint, so at most one matches a
/// given node.
fn build_motions() -> Array[@common.MotionClip] {
  let omega_mag = 2.0 * @math.PI / 4.0
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega = sign * omega_mag

    //
    @common.MotionRig::new()
    .add_revolute(
      name="rotor_evaluated",
      target="=>[0:1:1:3]",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Exact,
      joint_name="rotor_rad",
      fn(t) { omega * t },
    )
    .add_revolute(
      name="rotor_bell_named",
      target="bell",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="bell_rad",
      fn(t) { omega * t },
    )
  }
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let description = "Outrunner brushless motor: the bell rotor spins about +X while the stator hub and shaft stay fixed."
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
