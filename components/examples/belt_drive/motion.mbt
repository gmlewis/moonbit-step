///|
/// build_motions constructs open-belt drive motion clips. Both GT2 pulleys
/// rotate in the same direction about +Z with
/// `omega_b = omega_a * teeth_a / teeth_b`; the smooth belt envelope stays
/// fixed.
fn build_motions(
  center_mm : Double,
  teeth_a : Int32,
  teeth_b : Int32,
) -> Array[@common.MotionClip] {
  let omega_a_mag = 2.0 * @math.PI / 4.0
  let ratio = teeth_a.to_double() / teeth_b.to_double()
  let pivot_a = (-center_mm / 2.0, 0.0, 0.0)
  let pivot_b = (center_mm / 2.0, 0.0, 0.0)
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_a = sign * omega_a_mag
    let omega_b = omega_a * ratio

    //
    @common.MotionRig::new()
    .add_revolute(
      name="pulley_a",
      target="pulley-a",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=pivot_a,
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="pulley_a_rad",
      fn(t) { omega_a * t },
    )
    .add_revolute(
      name="pulley_b",
      target="pulley-b",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=pivot_b,
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="pulley_b_rad",
      fn(t) { omega_b * t },
    )
  }
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let description = "Open GT2 belt drive: both pulleys turn the same way about +Z at the tooth-count ratio while the belt envelope stays fixed."
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["belt", "pulley"],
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
    tags=["belt", "pulley"],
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
