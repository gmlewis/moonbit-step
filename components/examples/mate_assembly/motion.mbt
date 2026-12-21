///|
/// build_motions constructs the screw-and-nut thread cycle motion clips for
/// the `mate_assembly` example.
///
/// The ISO 4762 screw rotates about +Z and advances along +Z by
/// `pitch_mm * angle / (2 * pi)` following a right-hand thread. The cycle is a
/// non-negative raised-cosine unscrew and reseat so the screw tip stays clear
/// of the nut bottom.
fn build_motions(pitch_mm : Double) -> Array[@common.MotionClip] {
  let theta_max = 10.0 * @math.PI
  let duration = 4.0
  let screw_fn = fn(t : Double) -> (@cad.Vec3, @common.Quat) {
    let s = 0.5 * (1.0 - @math.cos(2.0 * @math.PI * t / duration))
    let angle = theta_max * s
    let z = pitch_mm * angle / (2.0 * @math.PI)

    //
    ((0.0, 0.0, z), @common.Quat::from_axis_angle((0.0, 0.0, 1.0), angle))
  }
  let rig = @common.MotionRig::new().add_node({
    name: "screw",
    target: "screw/",
    match_mode: @common.MotionMatchMode::Prefix,
    pivot_mm: (0.0, 0.0, 0.0),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(screw_fn),
    joint_name: None,
  })
  let thread_cycle = rig.to_clip(
    name="thread_cycle",
    label="Thread Cycle",
    description="5-turn unscrew and reseat of the ISO 4762 cap screw in the ISO 4032 nut at \{pitch_mm} mm coarse pitch, rotating about +Z while advancing along the thread helix.",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["fastener", "screw"],
  )
  let slow_inspection = thread_cycle.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )

  //
  [thread_cycle, slow_inspection]
}
