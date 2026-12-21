///|
/// build_motions constructs physically accurate zero-slip Wolfrom 3K
/// differential motion clips matching the layer names and Z-up orientation of
/// the `wolfrom` component, including the planet snap pins.
fn build_motions(
  params : @comp_wolfrom.WolfromParams,
  layout : @comp_wolfrom.WolfromLayout,
) -> Array[@common.MotionClip] {
  let count = params.planet_count
  let planet1_patterns : Array[String] = []
  let planet2_patterns : Array[String] = []
  let planet_extra_patterns : Array[Array[String]] = []
  let initial_phases_rad : Array[Double] = []
  let two_pi = 2.0 * @math.PI
  for i in 0..<count {
    planet1_patterns.push("planet-\{i + 1}-fixed")
    planet2_patterns.push("planet-\{i + 1}-output")
    planet_extra_patterns.push(["snap_male_\{i}"])
    initial_phases_rad.push(-two_pi * i.to_double() / count.to_double())
  }

  //
  @motion.wolfrom_gearbox_motions(
    sun_teeth=params.sun_teeth,
    planet1_teeth=params.planet_teeth,
    ring1_teeth=layout.fixed_ring_teeth,
    planet2_teeth=params.planet_teeth,
    ring2_teeth=layout.output_ring_teeth,
    num_planets=count,
    orbit_radius_mm=layout.center_distance_mm,
    z_center_mm=0.0,
    axis=(0.0, 0.0, 1.0),
    sun_pattern="sun",
    planet1_patterns~,
    planet2_patterns~,
    planet_extra_patterns~,
    ring1_pattern="ring-fixed",
    ring2_pattern="ring-output",
    initial_phases_rad~,
    duration_s=4.0,
    fps=30,
    sun_turns_per_cycle=3.0,
  )
}
