///|
/// build_motions constructs physically accurate zero-slip Willis planetary
/// motion clips matching the layer names and Z-up orientation of the
/// `planetary` component.
fn build_motions(
  layout : @comp_planetary.HerringbonePlanetaryLayout,
) -> Array[@common.MotionClip] {
  let count = layout.planets.length()
  let planet_patterns : Array[String] = []
  let initial_phases_rad : Array[Double] = []
  let two_pi = 2.0 * @math.PI
  for i in 0..<count {
    planet_patterns.push("planet-\{i + 1}")
    initial_phases_rad.push(-two_pi * i.to_double() / count.to_double())
  }

  //
  @motion.planetary_gearbox_motions(
    sun_teeth=layout.sun.num_teeth,
    planet_teeth=layout.planet.num_teeth,
    ring_teeth=layout.ring_teeth,
    num_planets=count,
    orbit_radius_mm=layout.center_distance_mm,
    z_center_mm=0.0,
    axis=(0.0, 0.0, 1.0),
    sun_pattern="sun",
    planet_patterns~,
    ring_pattern="ring",
    initial_phases_rad~,
    duration_s=4.0,
    fps=30,
  )
}
