///|
/// build_motions constructs motion clips for the 90-degree worm gear drive.
/// The worm input rotates about +X through `(0, -center_distance, width/2)`
/// and drives the wheel about +Z at the `worm_starts / wheel_teeth` ratio.
///
/// The worm thread is a left-hand helix about +X, so a positive rotation about
/// +X advances the thread toward +X at the wheel contact (the wheel's -Y
/// side), which turns the wheel positively about +Z.
fn build_motions(
  params : @comp_worm.WormGearParams,
  layout : @comp_worm.WormGearLayout,
) -> Array[@common.MotionClip] {
  let prefix = "worm-m\{@cad.fmt_double(params.module_mm, None)}-z\{params.worm_starts}-\{params.wheel_teeth}"
  let wheel_target = prefix + "/wheel"
  let worm_target = prefix + "/worm"
  let worm_pivot = (
    0.0,
    -layout.center_distance_mm,
    params.wheel_width_mm / 2.0,
  )
  let worm_turns_per_cycle = 6.0
  let omega_worm_mag = 2.0 * @math.PI * worm_turns_per_cycle / 4.0
  let ratio = params.worm_starts.to_double() / params.wheel_teeth.to_double()
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_worm = sign * omega_worm_mag
    let omega_wheel = ratio * omega_worm

    //
    @common.MotionRig::new()
    .add_revolute(
      name="worm",
      target=worm_target,
      axis=(1.0, 0.0, 0.0),
      pivot_mm=worm_pivot,
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="worm_rad",
      fn(t) { omega_worm * t },
    )
    .add_revolute(
      name="wheel",
      target=wheel_target,
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Exact,
      joint_name="wheel_rad",
      fn(t) { omega_wheel * t },
    )
  }
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let lock_note = if layout.is_self_locking {
    "The drive is self-locking, so the reverse clip simply reverses the worm input."
  } else {
    "The reverse clip simply reverses the worm input."
  }
  let description = "90-degree worm gear drive: the helical worm rotates about +X and drives the wheel about +Z at the reduction ratio. " +
    lock_note
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["worm", "gears"],
  )
  let reverse = reverse_rig.to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse worm input)",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["worm", "gears"],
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
