///|
/// build_motions constructs kinematic motion clips for the default cup-style
/// assembled harmonic drive matching the `harmonic` component layer names.
fn build_motions(
  flex_teeth : Int32,
  tooth_diff : Int32,
) -> Array[@common.MotionClip] {
  @motion.harmonic_gearbox_motions(
    flexspline_teeth=flex_teeth,
    circular_spline_teeth=flex_teeth + tooth_diff,
    z_center_mm=0.0,
    axis=(0.0, 0.0, 1.0),
    wave_generator_pattern="wave-generator",
    flexspline_pattern="flexspline",
    circular_spline_pattern="ring",
    duration_s=4.0,
    fps=30,
    input_turns_per_cycle=2.0,
  )
}
