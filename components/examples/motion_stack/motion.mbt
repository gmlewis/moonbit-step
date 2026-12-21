///|
/// build_motions constructs physically accurate zero-slip motion clips for the
/// shaft/bearing/spacer stack: the shaft, spacer, and both bearing inner rings
/// rotate together about +Z while the balls orbit and spin in both bearings.
fn build_motions(
  ball_count : Int32,
  pitch_radius_mm : Double,
  ball_diameter_mm : Double,
  bearing_a_z_mm : Double,
  bearing_width_mm : Double,
) -> Array[@common.MotionClip] {
  let rp = pitch_radius_mm
  let rb = ball_diameter_mm / 2.0
  let mid_z = bearing_a_z_mm + bearing_width_mm / 2.0
  let omega_in_mag = 2.0 * @math.PI / 4.0
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_in = sign * omega_in_mag
    let omega_cage = omega_in * (rp - rb) / (2.0 * rp)
    let omega_ball = -omega_in * (rp - rb) / (2.0 * rb)
    let mut rig = @common.MotionRig::new()
      .add_revolute(
        name="shaft",
        target="shaft",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        match_mode=@common.MotionMatchMode::Prefix,
        joint_name="shaft_rad",
        fn(t) { omega_in * t },
      )
      .add_revolute(
        name="spacer",
        target="spacer",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        match_mode=@common.MotionMatchMode::Prefix,
        joint_name="spacer_rad",
        fn(t) { omega_in * t },
      )
      .add_revolute(
        name="inner_rings",
        target="inner-ring",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        match_mode=@common.MotionMatchMode::Contains,
        joint_name="inner_rad",
        fn(t) { omega_in * t },
      )
    for i in 0..<ball_count {
      let phi = 2.0 * @math.PI * i.to_double() / ball_count.to_double()
      let pivot = (rp * @math.cos(phi), rp * @math.sin(phi), mid_z)
      rig = rig.add_orbit_spin(
        name="ball_\{i + 1}",
        target="ball-\{i + 1}",
        orbit_axis=(0.0, 0.0, 1.0),
        orbit_radius_mm=rp,
        initial_phase_rad=phi,
        pivot_mm=pivot,
        match_mode=@common.MotionMatchMode::Contains,
        joint_name="ball_\{i + 1}_rad",
        orbit_angle_fn=fn(t) { omega_cage * t },
        spin_angle_fn=fn(t) { omega_ball * t },
      )
    }

    //
    rig
  }
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let description = "Zero-slip shaft/bearing/spacer stack: the shaft, spacer, and both bearing inner rings rotate together while the balls orbit and spin in the fixed outer rings."
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["bearing", "shaft"],
  )
  let reverse = reverse_rig.to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse input)",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["bearing", "shaft"],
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
