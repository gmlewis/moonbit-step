///|
/// build_motions constructs kinematic motion clips for the default assembled
/// dual-disk cycloidal drive matching the `cycloidal` component layer names.
fn build_motions(
  params : @comp_cycloidal.CycloidalParams,
) -> Array[@common.MotionClip] {
  let disk2_pattern = if params.num_disks >= 2 { "disk-2" } else { "" }
  @motion.cycloidal_gearbox_motions(
    num_lobes=params.num_lobes,
    eccentricity_mm=params.eccentricity_mm,
    z_center_mm=0.0,
    input_pattern="eccentric-cam",
    disk1_pattern="disk-1",
    disk2_pattern~,
    output_pattern="output-pin",
    duration_s=4.0,
    fps=30,
    input_turns_per_cycle=11.0,
  )
}
