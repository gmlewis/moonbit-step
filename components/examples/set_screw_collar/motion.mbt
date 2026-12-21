///|
/// build_motions constructs a set-screw adjustment clip for the collar. The
/// DIN 916 set screw rotates about its radial +Y axis and backs out along +Y
/// by the ISO metric coarse-thread lead, then reseats.
fn build_motions(
  pitch_mm : Double,
  tip_y_mm : Double,
  radial_z_mm : Double,
  travel_mm : Double,
) -> Array[@common.MotionClip] {
  let duration = 4.0
  let theta_max = 2.0 * @math.PI * travel_mm / pitch_mm
  let screw_fn = fn(t : Double) -> (@cad.Vec3, @common.Quat) {
    let s = 0.5 * (1.0 - @math.cos(2.0 * @math.PI * t / duration))
    let angle = theta_max * s
    let dist = pitch_mm * angle / (2.0 * @math.PI)

    //
    ((0.0, dist, 0.0), @common.Quat::from_axis_angle((0.0, 1.0, 0.0), angle))
  }
  let rig = @common.MotionRig::new().add_node({
    name: "set_screw",
    target: "set-screw-0",
    match_mode: @common.MotionMatchMode::Contains,
    pivot_mm: (0.0, tip_y_mm, radial_z_mm),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(screw_fn),
    joint_name: None,
  })
  let adjust = rig.to_clip(
    name="set_screw_adjust",
    label="Set Screw Adjust",
    description="DIN 916 set screw backed out along the radial +Y axis by \{travel_mm} mm along the \{pitch_mm} mm coarse-thread helix, then reseated.",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["fastener", "screw"],
  )
  let slow_inspection = adjust.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )

  //
  [adjust, slow_inspection]
}
