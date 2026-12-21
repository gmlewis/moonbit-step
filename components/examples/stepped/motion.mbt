///|
/// build_motions constructs physically accurate zero-slip compound planetary
/// motion clips matching the layer names and Z-up orientation of the
/// `stepped` component, including the planet snap pins.
fn build_motions(
  params : @comp_stepped.SteppedPlanetaryParams,
  layout : @comp_stepped.SteppedPlanetaryLayout,
) -> Array[@common.MotionClip] {
  let count = params.planet_count
  let planet_patterns : Array[String] = []
  let planet_extra_patterns : Array[Array[String]] = []
  let initial_phases_rad : Array[Double] = []
  let two_pi = 2.0 * @math.PI
  for i in 0..<count {
    planet_patterns.push("planet-\{i + 1}")
    planet_extra_patterns.push(["snap_male_p_\{i}"])
    initial_phases_rad.push(-two_pi * i.to_double() / count.to_double())
  }

  //
  @motion.stepped_planetary_motions(
    sun_teeth=params.sun_teeth,
    planet1_teeth=params.planet_sun_teeth,
    planet2_teeth=params.planet_ring_teeth,
    ring_teeth=layout.ring_teeth,
    num_planets=count,
    orbit_radius_mm=layout.center_distance_mm,
    z_center_mm=0.0,
    axis=(0.0, 0.0, 1.0),
    sun_pattern="sun",
    planet_patterns~,
    planet_extra_patterns~,
    carrier_pattern="",
    ring_pattern="",
    initial_phases_rad~,
    duration_s=4.0,
    fps=30,
  )
}
