///|
/// make_rig builds the clevis-pin swing rig for the rod-end assembly.
///
/// The rod-end, shank hardware, and retainer collar rotate together about the
/// +Z pin axis through the eye center at `(0, 0, 17)` mm.
fn make_rig() -> @common.MotionRig {
  let duration = 4.0
  let amplitude = @math.PI / 4.0
  let angle_fn = fn(t) { amplitude * @math.sin(2.0 * @math.PI * t / duration) }
  let pivot = (0.0, 0.0, 17.0)

  //
  @common.MotionRig::new()
  .add_revolute(
    name="rod-end",
    target="rod-end",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=pivot,
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    angle_fn,
  )
  .add_revolute(
    name="shank-jam-nut",
    target="shank-jam-nut",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=pivot,
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    angle_fn,
  )
  .add_revolute(
    name="shank-washer",
    target="shank-washer",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=pivot,
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    angle_fn,
  )
  .add_revolute(
    name="shank-return-spring",
    target="shank-return-spring",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=pivot,
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    angle_fn,
  )
  .add_revolute(
    name="shank-retainer-collar",
    target="shank-retainer-collar",
    axis=(0.0, 0.0, 1.0),
    pivot_mm=pivot,
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    angle_fn,
  )
}

///|
/// build_motions constructs the clevis rod-end pivot swing motion clips for
/// the `mechanism_assembly` component.
fn build_motions() -> Array[@common.MotionClip] {
  let rig = make_rig()
  let swing = rig.to_clip(
    name="swing",
    label="Pivot Swing",
    description="The rod end and shank hardware oscillate +/-45 degrees about the clevis pin axis through the eye center.",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["clevis", "revolute"],
  )
  let slow_inspection = swing.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let high_speed = swing.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [swing, slow_inspection, high_speed]
}
