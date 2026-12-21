///|
/// build_motions constructs external-mesh herringbone gear motion clips. The
/// driver rotates about +Z through `(0, 0, 0)` and the driven gear
/// counter-rotates about +Z through `(center_dist, 0, 0)` with
/// `omega_driven = -(teeth1 / teeth2) * omega_driver`.
fn build_motions(
  teeth1 : Int32,
  teeth2 : Int32,
  center_dist : Double,
) -> Array[@common.MotionClip] {
  let omega_driver_mag = 2.0 * @math.PI / 4.0
  let ratio = teeth1.to_double() / teeth2.to_double()
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_driver = sign * omega_driver_mag
    let omega_driven = -ratio * omega_driver

    //
    @common.MotionRig::new()
    .add_revolute(
      name="driver",
      target="herringbone-driver",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="driver_rad",
      fn(t) { omega_driver * t },
    )
    .add_revolute(
      name="driven",
      target="herringbone-driven",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(center_dist, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Prefix,
      joint_name="driven_rad",
      fn(t) { omega_driven * t },
    )
  }
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let description = "External-mesh herringbone gear pair: the driver turns about +Z and drives the driven gear in the opposite direction at the tooth-count ratio."
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["gears", "herringbone"],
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
    tags=["gears", "herringbone"],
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
