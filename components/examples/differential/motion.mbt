///|
/// make_rig builds a bevel differential motion rig for world input angles
/// `alpha_fn(t)` (input A) and `beta_fn(t)` (input B) about world +X.
///
/// The carrier pitch angle is `(alpha + beta) / 2`; the output gear spin is
/// `(Zin / Zout) * (alpha - beta) / 2` about its own Z axis after orbiting by
/// the pitch angle about world +X.
fn make_rig(
  zin : Int32,
  zout : Int32,
  alpha_fn : (Double) -> Double,
  beta_fn : (Double) -> Double,
) -> @common.MotionRig {
  let ratio = zin.to_double() / zout.to_double()
  let pitch_fn = fn(t) { 0.5 * (alpha_fn(t) + beta_fn(t)) }
  let roll_fn = fn(t) { 0.5 * ratio * (alpha_fn(t) - beta_fn(t)) }

  //
  @common.MotionRig::new()
  .add_revolute(
    name="input-a",
    target="input-a",
    axis=(1.0, 0.0, 0.0),
    pivot_mm=(0.0, 0.0, 0.0),
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    fn(t) { alpha_fn(t) },
  )
  .add_revolute(
    name="input-b",
    target="input-b",
    axis=(1.0, 0.0, 0.0),
    pivot_mm=(0.0, 0.0, 0.0),
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    fn(t) { beta_fn(t) },
  )
  .add_node({
    name: "output",
    target: "output",
    match_mode: @common.MotionMatchMode::Contains,
    pivot_mm: (0.0, 0.0, 0.0),
    pivot_mode: @common.MotionPivotMode::Local,
    parent: None,
    driver: @common.MotionDriver::Custom(fn(t) {
      let rot = @common.Quat::multiply(
        @common.Quat::from_axis_angle((1.0, 0.0, 0.0), pitch_fn(t)),
        @common.Quat::from_axis_angle((0.0, 0.0, 1.0), roll_fn(t)),
      )

      //
      ((0.0, 0.0, 0.0), rot)
    }),
    joint_name: None,
  })
  .add_revolute(
    name="pitch-spider",
    target="pitch-spider",
    axis=(1.0, 0.0, 0.0),
    pivot_mm=(0.0, 0.0, 0.0),
    match_mode=@common.MotionMatchMode::Contains,
    pivot_mode=@common.MotionPivotMode::Local,
    fn(t) { pitch_fn(t) },
  )
}

///|
/// make_clip builds a single 4-second differential motion clip.
fn make_clip(
  name~ : String,
  label~ : String,
  description~ : String,
  zin : Int32,
  zout : Int32,
  alpha_fn : (Double) -> Double,
  beta_fn : (Double) -> Double,
) -> @common.MotionClip {
  make_rig(zin, zout, alpha_fn, beta_fn).to_clip(
    name~,
    label~,
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["gears", "differential"],
  )
}

///|
/// build_motions constructs bevel differential motion clips matching the layer
/// names of the `differential` component.
fn build_motions(
  input_teeth : Int32,
  output_teeth : Int32,
) -> Array[@common.MotionClip] {
  let omega = 2.0 * @math.PI / 4.0
  let roll_forward = make_clip(
    name="roll_forward",
    label="Roll Forward",
    description="Counter-rotating inputs (A +omega, B -omega) drive pure output roll while the pitch carrier stays stationary.",
    input_teeth,
    output_teeth,
    fn(t) { omega * t },
    fn(t) { -omega * t },
  )
  let roll_reverse = make_clip(
    name="roll_reverse",
    label="Roll Reverse",
    description="Reversed counter-rotating inputs drive pure output roll in the opposite direction.",
    input_teeth,
    output_teeth,
    fn(t) { -omega * t },
    fn(t) { omega * t },
  )
  let pitch_forward = make_clip(
    name="pitch_forward",
    label="Pitch Forward",
    description="Co-rotating inputs (A +omega, B +omega) drive pure pitch of the output bevel and pitch spider.",
    input_teeth,
    output_teeth,
    fn(t) { omega * t },
    fn(t) { omega * t },
  )
  let pitch_reverse = make_clip(
    name="pitch_reverse",
    label="Pitch Reverse",
    description="Reversed co-rotating inputs drive pure pitch in the opposite direction.",
    input_teeth,
    output_teeth,
    fn(t) { -omega * t },
    fn(t) { -omega * t },
  )
  let combined_forward = make_clip(
    name="combined_forward",
    label="Combined Forward",
    description="Input A alone at 2*omega combines carrier pitch and output roll.",
    input_teeth,
    output_teeth,
    fn(t) { 2.0 * omega * t },
    fn(_t) { 0.0 },
  )
  let combined_reverse = make_clip(
    name="combined_reverse",
    label="Combined Reverse",
    description="Reversed single-input drive combines pitch and roll in the opposite direction.",
    input_teeth,
    output_teeth,
    fn(t) { -2.0 * omega * t },
    fn(_t) { 0.0 },
  )
  let slow_inspection = roll_forward.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let high_speed = roll_forward.time_scaled(
    2.5,
    name="high_speed",
    label="High Speed",
  )

  //
  [
    roll_forward, roll_reverse, pitch_forward, pitch_reverse, combined_forward, combined_reverse,
    slow_inspection, high_speed,
  ]
}
