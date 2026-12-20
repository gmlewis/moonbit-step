///|
/// build_motions constructs physically accurate zero-slip Wolfrom 3K
/// differential motion clips matching the layer names of
/// `40-split-ring-planetary`.
fn build_motions(
  params : @planetary.SplitRingPlanetaryParams,
  layout : @planetary.SplitRingPlanetaryLayout,
) -> Array[@common.MotionClip] {
  let count = params.planet_count
  let planet1_patterns : Array[String] = []
  let planet2_patterns : Array[String] = []
  let initial_phases_rad : Array[Double] = []
  let two_pi = 2.0 * @math.PI
  for i in 0..<count {
    planet1_patterns.push("lower_planet_\{i + 1}")
    planet2_patterns.push("upper_planet_\{i + 1}")
    initial_phases_rad.push(-two_pi * i.to_double() / count.to_double())
  }

  //
  @motion.wolfrom_gearbox_motions(
    sun_teeth=params.sun_teeth,
    planet1_teeth=params.planet1_teeth,
    ring1_teeth=params.ring1_teeth,
    planet2_teeth=params.planet2_teeth,
    ring2_teeth=params.ring2_teeth,
    num_planets=count,
    orbit_radius_mm=layout.stage1.center_distance_mm,
    z_center_mm=0.0,
    axis=(0.0, 0.0, 1.0),
    sun_pattern="lower_sun",
    planet1_patterns~,
    planet2_patterns~,
    ring1_pattern="lower_ring",
    ring2_pattern="upper_ring",
    initial_phases_rad~,
    duration_s=4.0,
    fps=30,
  )
}
