///|
/// build_motions constructs physically accurate zero-slip motion clips for a
/// deep-groove ball bearing with the outer ring fixed and the inner ring
/// driving the cage and balls about +Z.
fn build_motions(
  designation : String,
  ball_count : Int32,
  pitch_radius_mm : Double,
  ball_diameter_mm : Double,
  width_mm : Double,
) -> Array[@common.MotionClip] {
  let rp = pitch_radius_mm
  let rb = ball_diameter_mm / 2.0
  let mid_z = width_mm / 2.0
  let omega_in_mag = 2.0 * @math.PI / 4.0
  let prefix = "deep-groove-bearing-" + designation
  let inner_target = prefix + "/inner-ring"
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_in = sign * omega_in_mag
    let omega_cage = omega_in * (rp - rb) / (2.0 * rp)
    let omega_ball = -omega_in * (rp - rb) / (2.0 * rb)
    let mut rig = @common.MotionRig::new().add_revolute(
      name="inner_ring",
      target=inner_target,
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Exact,
      joint_name="inner_rad",
      fn(t) { omega_in * t },
    )
    for i in 0..<ball_count {
      let phi = 2.0 * @math.PI * i.to_double() / ball_count.to_double()
      let pivot = (rp * @math.cos(phi), rp * @math.sin(phi), mid_z)
      rig = rig.add_orbit_spin(
        name="ball_\{i + 1}",
        target=prefix + "/ball-\{i + 1}",
        orbit_axis=(0.0, 0.0, 1.0),
        orbit_radius_mm=rp,
        initial_phase_rad=phi,
        pivot_mm=pivot,
        match_mode=@common.MotionMatchMode::Exact,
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
  let description = "Zero-slip deep-groove ball bearing: the inner ring drives the ball cage while the outer ring stays fixed."
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["bearing", "rolling-element"],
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
    tags=["bearing", "rolling-element"],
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
