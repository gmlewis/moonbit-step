///|
let two_pi : Double = 2.0 * @math.PI

///|
/// unit_vec normalizes a 3-vector, falling back to `(0, 0, 1)` for a zero
/// vector.
fn unit_vec(v : @cad.Vec3) -> @cad.Vec3 {
  let len = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).sqrt()
  if len < 1.0e-15 {
    (0.0, 0.0, 1.0)
  } else {
    (v.0 / len, v.1 / len, v.2 / len)
  }
}

///|
/// plane_basis returns an orthonormal right-handed pair `(u, v)` perpendicular
/// to `axis` such that `u × v == unit_vec(axis)`.
fn plane_basis(axis : @cad.Vec3) -> (@cad.Vec3, @cad.Vec3) {
  let w = unit_vec(axis)
  let ref_vec : @cad.Vec3 = if w.0.abs() < 0.9 {
    (1.0, 0.0, 0.0)
  } else {
    (0.0, 1.0, 0.0)
  }
  let dot = ref_vec.0 * w.0 + ref_vec.1 * w.1 + ref_vec.2 * w.2
  let u = unit_vec(
    (ref_vec.0 - dot * w.0, ref_vec.1 - dot * w.1, ref_vec.2 - dot * w.2),
  )
  let v : @cad.Vec3 = (
    w.1 * u.2 - w.2 * u.1,
    w.2 * u.0 - w.0 * u.2,
    w.0 * u.1 - w.1 * u.0,
  )

  //
  (u, v)
}

///|
/// orbit_point computes a point at radius `r` and angle `phase_rad` in the
/// plane perpendicular to `axis` centered at `center`.
fn orbit_point(
  center : @cad.Vec3,
  axis : @cad.Vec3,
  r : Double,
  phase_rad : Double,
) -> @cad.Vec3 {
  let (u, v) = plane_basis(axis)
  let c = @math.cos(phase_rad)
  let s = @math.sin(phase_rad)

  //
  (
    center.0 + r * (c * u.0 + s * v.0),
    center.1 + r * (c * u.1 + s * v.1),
    center.2 + r * (c * u.2 + s * v.2),
  )
}

///|
/// standard_gearbox_clip_suite builds the standard four-clip set
/// (`drive_forward`, `drive_reverse`, `slow_inspection`, `high_speed`) from a
/// rig factory parameterized by `(sign, speed_scale)`.
fn standard_gearbox_clip_suite(
  base_duration_s : Double,
  fps : Int32,
  description : String,
  tags : Array[String],
  build_rig : (Double) -> @common.MotionRig,
) -> Array[@common.MotionClip] {
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=base_duration_s,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
  )
  let reverse = reverse_rig.to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse input)",
    duration_s=base_duration_s,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
  )
  let slow = forward.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let fast = forward.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [forward, reverse, slow, fast]
}

///|
/// planetary_gearbox_motions builds physically accurate, zero-slip kinematic
/// motion clips for a single-stage planetary gearbox with a fixed ring gear.
///
/// Uses the exact Willis equation:
/// - `omega_carrier = omega_sun * Z_s / (Z_s + Z_r)`
/// - `omega_planet_world = omega_carrier - (omega_sun - omega_carrier) * Z_s / Z_p`
///
/// Returns four clips: `drive_forward`, `drive_reverse`, `slow_inspection`,
/// and `high_speed`.
pub fn planetary_gearbox_motions(
  sun_teeth~ : Int32,
  planet_teeth~ : Int32,
  ring_teeth~ : Int32,
  num_planets~ : Int32 = 3,
  orbit_radius_mm~ : Double,
  z_center_mm~ : Double = 0.0,
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  sun_pattern~ : String = "sun",
  planet_patterns~ : Array[String] = [],
  planet_extra_patterns~ : Array[Array[String]] = [],
  carrier_pattern~ : String = "",
  ring_pattern~ : String = "",
  initial_phases_rad~ : Array[Double] = [],
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  sun_turns_per_cycle~ : Double = 1.0,
) -> Array[@common.MotionClip] {
  let zs = sun_teeth.to_double()
  let zp = planet_teeth.to_double()
  let zr = ring_teeth.to_double()
  let carrier_ratio = zs / (zs + zr)
  let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
  let omega_sun_mag = two_pi * sun_turns_per_cycle / duration_s
  let center : @cad.Vec3 = (0.0, 0.0, z_center_mm)
  let count = if planet_patterns.is_empty() {
    num_planets
  } else {
    planet_patterns.length()
  }

  // Build rig factory parameterized by input direction (+1 or -1).
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_s = sign * omega_sun_mag
    let omega_c = omega_s * carrier_ratio
    let omega_p = omega_s * planet_world_ratio
    let mut rig = @common.MotionRig::new().add_revolute(
      name="sun",
      target=sun_pattern,
      axis~,
      pivot_mm=center,
      joint_name="sun_rad",
      fn(t) { omega_s * t },
    )
    for i in 0..<count {
      let pattern = if i < planet_patterns.length() {
        planet_patterns[i]
      } else {
        "planet-\{i + 1}"
      }
      let phase = if i < initial_phases_rad.length() {
        initial_phases_rad[i]
      } else {
        two_pi * i.to_double() / count.to_double()
      }
      let pivot = orbit_point(center, axis, orbit_radius_mm, phase)
      rig = rig.add_orbit_spin(
        name="planet_\{i + 1}",
        target=pattern,
        orbit_axis=axis,
        orbit_radius_mm~,
        initial_phase_rad=phase,
        pivot_mm=pivot,
        joint_name="planet_\{i + 1}_rad",
        orbit_angle_fn=fn(t) { omega_c * t },
        spin_angle_fn=fn(t) { omega_p * t },
      )
      let extras : Array[String] = if i < planet_extra_patterns.length() {
        planet_extra_patterns[i]
      } else {
        []
      }
      for extra_target in extras {
        rig = rig.add_orbit_spin(
          name="planet_\{i + 1}_extra_\{extra_target}",
          target=extra_target,
          orbit_axis=axis,
          orbit_radius_mm~,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
      }
    }
    if carrier_pattern != "" {
      rig = rig.add_revolute(
        name="carrier",
        target=carrier_pattern,
        axis~,
        pivot_mm=center,
        joint_name="carrier_rad",
        fn(t) { omega_c * t },
      )
    }
    if ring_pattern != "" {
      rig = rig.add_node({
        name: "ring",
        target: ring_pattern,
        match_mode: @common.MotionMatchMode::Contains,
        pivot_mm: center,
        pivot_mode: @common.MotionPivotMode::Local,
        parent: None,
        driver: @common.MotionDriver::Fixed,
        joint_name: None,
      })
    }
    rig
  }

  //
  standard_gearbox_clip_suite(
    duration_s,
    fps,
    "Planetary gearbox (Zs=\{sun_teeth}, Zp=\{planet_teeth}, Zr=\{ring_teeth}) zero-slip Willis kinematics.",
    ["gearbox", "planetary"],
    build_rig,
  )
}

///|
/// stepped_planetary_motions builds physically accurate, zero-slip kinematic
/// motion clips for a compound two-tier stepped planetary gearbox (input sun
/// `Z_s` meshes with tier-1 planet `Z_p1`; coupled tier-2 planet `Z_p2` meshes
/// with fixed ring `Z_r`; carrier is the output).
///
/// Uses the exact compound Willis equation:
/// - `omega_carrier = omega_sun * (Z_s * Z_p2) / (Z_s * Z_p2 + Z_p1 * Z_r)`
/// - `omega_planet_world = omega_carrier - (omega_sun - omega_carrier) * Z_s / Z_p1`
pub fn stepped_planetary_motions(
  sun_teeth~ : Int32,
  planet1_teeth~ : Int32,
  planet2_teeth~ : Int32,
  ring_teeth~ : Int32,
  num_planets~ : Int32 = 3,
  orbit_radius_mm~ : Double,
  z_center_mm~ : Double = 0.0,
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  sun_pattern~ : String = "sun",
  planet_patterns~ : Array[String] = [],
  planet_extra_patterns~ : Array[Array[String]] = [],
  carrier_pattern~ : String = "carrier",
  ring_pattern~ : String = "",
  initial_phases_rad~ : Array[Double] = [],
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  sun_turns_per_cycle~ : Double = 1.0,
) -> Array[@common.MotionClip] {
  let zs = sun_teeth.to_double()
  let zp1 = planet1_teeth.to_double()
  let zp2 = planet2_teeth.to_double()
  let zr = ring_teeth.to_double()
  let carrier_ratio = zs * zp2 / (zs * zp2 + zp1 * zr)
  let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp1)
  let omega_sun_mag = two_pi * sun_turns_per_cycle / duration_s
  let center : @cad.Vec3 = (0.0, 0.0, z_center_mm)
  let count = if planet_patterns.is_empty() {
    num_planets
  } else {
    planet_patterns.length()
  }

  // Build rig factory parameterized by input direction.
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_s = sign * omega_sun_mag
    let omega_c = omega_s * carrier_ratio
    let omega_p = omega_s * planet_world_ratio
    let mut rig = @common.MotionRig::new().add_revolute(
      name="sun",
      target=sun_pattern,
      axis~,
      pivot_mm=center,
      joint_name="sun_rad",
      fn(t) { omega_s * t },
    )
    for i in 0..<count {
      let pattern = if i < planet_patterns.length() {
        planet_patterns[i]
      } else {
        "planet-\{i + 1}"
      }
      let phase = if i < initial_phases_rad.length() {
        initial_phases_rad[i]
      } else {
        two_pi * i.to_double() / count.to_double()
      }
      let pivot = orbit_point(center, axis, orbit_radius_mm, phase)
      rig = rig.add_orbit_spin(
        name="planet_\{i + 1}",
        target=pattern,
        orbit_axis=axis,
        orbit_radius_mm~,
        initial_phase_rad=phase,
        pivot_mm=pivot,
        joint_name="planet_\{i + 1}_rad",
        orbit_angle_fn=fn(t) { omega_c * t },
        spin_angle_fn=fn(t) { omega_p * t },
      )
      let extras : Array[String] = if i < planet_extra_patterns.length() {
        planet_extra_patterns[i]
      } else {
        []
      }
      for extra_target in extras {
        rig = rig.add_orbit_spin(
          name="planet_\{i + 1}_extra_\{extra_target}",
          target=extra_target,
          orbit_axis=axis,
          orbit_radius_mm~,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
      }
    }
    if carrier_pattern != "" {
      rig = rig.add_revolute(
        name="carrier",
        target=carrier_pattern,
        axis~,
        pivot_mm=center,
        joint_name="carrier_rad",
        fn(t) { omega_c * t },
      )
    }
    if ring_pattern != "" {
      rig = rig.add_node({
        name: "ring",
        target: ring_pattern,
        match_mode: @common.MotionMatchMode::Contains,
        pivot_mm: center,
        pivot_mode: @common.MotionPivotMode::Local,
        parent: None,
        driver: @common.MotionDriver::Fixed,
        joint_name: None,
      })
    }
    rig
  }

  //
  standard_gearbox_clip_suite(
    duration_s,
    fps,
    "Stepped planetary gearbox (Zs=\{sun_teeth}, Zp1=\{planet1_teeth}, Zp2=\{planet2_teeth}, Zr=\{ring_teeth}) zero-slip Willis kinematics.",
    ["gearbox", "stepped-planetary"],
    build_rig,
  )
}

///|
/// wolfrom_gearbox_motions builds physically accurate, zero-slip kinematic
/// motion clips for a 3K differential Wolfrom / split-ring compound planetary
/// gearbox (input sun `Z_s` meshes with stage-1 planet `Z_p1` and fixed ring
/// `Z_r1`; coupled stage-2 planet `Z_p2` meshes with rotating output ring
/// `Z_r2`).
///
/// Uses the exact 3K differential Willis equation:
/// - `omega_carrier = omega_sun * Z_s / (Z_s + Z_r1)`
/// - `omega_planet_world = omega_carrier * (1 - Z_r1 / Z_p1)`
/// - `omega_ring2 = omega_carrier * (1 - (Z_r1 * Z_p2) / (Z_p1 * Z_r2))`
pub fn wolfrom_gearbox_motions(
  sun_teeth~ : Int32,
  planet1_teeth~ : Int32,
  ring1_teeth~ : Int32,
  planet2_teeth~ : Int32,
  ring2_teeth~ : Int32,
  num_planets~ : Int32 = 4,
  orbit_radius_mm~ : Double,
  z_center_mm~ : Double = 0.0,
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  sun_pattern~ : String = "lower_sun",
  planet1_patterns~ : Array[String] = [],
  planet2_patterns~ : Array[String] = [],
  planet_extra_patterns~ : Array[Array[String]] = [],
  ring1_pattern~ : String = "lower_ring",
  ring2_pattern~ : String = "upper_ring",
  initial_phases_rad~ : Array[Double] = [],
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  sun_turns_per_cycle~ : Double = 1.0,
) -> Array[@common.MotionClip] {
  let zs = sun_teeth.to_double()
  let zp1 = planet1_teeth.to_double()
  let zr1 = ring1_teeth.to_double()
  let zp2 = planet2_teeth.to_double()
  let zr2 = ring2_teeth.to_double()
  let carrier_ratio = zs / (zs + zr1)
  let planet_world_ratio = carrier_ratio * (1.0 - zr1 / zp1)
  let ring2_ratio = carrier_ratio * (1.0 - zr1 * zp2 / (zp1 * zr2))
  let omega_sun_mag = two_pi * sun_turns_per_cycle / duration_s
  let center : @cad.Vec3 = (0.0, 0.0, z_center_mm)
  let count = if planet1_patterns.is_empty() {
    num_planets
  } else {
    planet1_patterns.length()
  }

  // Build rig factory parameterized by input direction.
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_s = sign * omega_sun_mag
    let omega_c = omega_s * carrier_ratio
    let omega_p = omega_s * planet_world_ratio
    let omega_r2 = omega_s * ring2_ratio
    let mut rig = @common.MotionRig::new().add_revolute(
      name="sun",
      target=sun_pattern,
      axis~,
      pivot_mm=center,
      joint_name="sun_rad",
      fn(t) { omega_s * t },
    )
    for i in 0..<count {
      let phase = if i < initial_phases_rad.length() {
        initial_phases_rad[i]
      } else {
        two_pi * i.to_double() / count.to_double()
      }
      let pivot = orbit_point(center, axis, orbit_radius_mm, phase)
      let p1_pat = if i < planet1_patterns.length() {
        planet1_patterns[i]
      } else {
        "lower_planet_\{i + 1}"
      }
      rig = rig.add_orbit_spin(
        name="planet1_\{i + 1}",
        target=p1_pat,
        orbit_axis=axis,
        orbit_radius_mm~,
        initial_phase_rad=phase,
        pivot_mm=pivot,
        joint_name="planet_\{i + 1}_rad",
        orbit_angle_fn=fn(t) { omega_c * t },
        spin_angle_fn=fn(t) { omega_p * t },
      )
      if i < planet2_patterns.length() {
        rig = rig.add_orbit_spin(
          name="planet2_\{i + 1}",
          target=planet2_patterns[i],
          orbit_axis=axis,
          orbit_radius_mm~,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
      }
      let extras : Array[String] = if i < planet_extra_patterns.length() {
        planet_extra_patterns[i]
      } else {
        []
      }
      for extra_target in extras {
        rig = rig.add_orbit_spin(
          name="planet_\{i + 1}_extra_\{extra_target}",
          target=extra_target,
          orbit_axis=axis,
          orbit_radius_mm~,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
      }
    }
    if ring1_pattern != "" {
      rig = rig.add_node({
        name: "ring1_fixed",
        target: ring1_pattern,
        match_mode: @common.MotionMatchMode::Contains,
        pivot_mm: center,
        pivot_mode: @common.MotionPivotMode::Local,
        parent: None,
        driver: @common.MotionDriver::Fixed,
        joint_name: None,
      })
    }
    if ring2_pattern != "" {
      rig = rig.add_revolute(
        name="ring2_output",
        target=ring2_pattern,
        axis~,
        pivot_mm=center,
        joint_name="output_ring_rad",
        fn(t) { omega_r2 * t },
      )
    }
    rig
  }

  //
  standard_gearbox_clip_suite(
    duration_s,
    fps,
    "Wolfrom 3K differential gearbox (Zs=\{sun_teeth}, Zp1=\{planet1_teeth}, Zr1=\{ring1_teeth}, Zp2=\{planet2_teeth}, Zr2=\{ring2_teeth}) zero-slip Willis kinematics.",
    ["gearbox", "wolfrom", "split-ring"],
    build_rig,
  )
}

///|
/// cycloidal_gearbox_motions builds kinematic motion clips for a dual-disk
/// cycloidal drive with `num_lobes` lobes and eccentricity `eccentricity_mm`.
///
/// - Input eccentric shaft rotates at `omega_in`.
/// - Dual cycloidal disks (180 degrees out of phase) orbit at radius
///   `eccentricity_mm` at `omega_in` and counter-rotate at `-omega_in / num_lobes`.
/// - Output hub/pins rotate at `-omega_in / num_lobes`.
pub fn cycloidal_gearbox_motions(
  num_lobes~ : Int32,
  eccentricity_mm~ : Double,
  z_center_mm~ : Double = 0.0,
  input_pattern~ : String = "eccentric_shaft",
  disk1_pattern~ : String = "cycloid_disk_1",
  disk2_pattern~ : String = "cycloid_disk_2",
  output_pattern~ : String = "output_hub",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@common.MotionClip] {
  let n = num_lobes.to_double()
  let out_ratio = -1.0 / n
  let omega_in_mag = two_pi * input_turns_per_cycle / duration_s
  let center : @cad.Vec3 = (0.0, 0.0, z_center_mm)

  // Build rig factory parameterized by input direction.
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_in = sign * omega_in_mag
    let omega_out = omega_in * out_ratio
    let mut rig = @common.MotionRig::new().add_revolute(
      name="input_shaft",
      target=input_pattern,
      axis=(0.0, 0.0, 1.0),
      pivot_mm=center,
      joint_name="input_rad",
      fn(t) { omega_in * t },
    )
    if disk1_pattern != "" {
      rig = rig.add_eccentric_disk(
        name="disk1",
        target=disk1_pattern,
        eccentricity_mm~,
        phase_offset_rad=0.0,
        pivot_mm=(eccentricity_mm, 0.0, z_center_mm),
        joint_name="disk1_rad",
        input_angle_fn=fn(t) { omega_in * t },
        disk_angle_fn=fn(t) { omega_out * t },
      )
    }
    if disk2_pattern != "" {
      rig = rig.add_eccentric_disk(
        name="disk2",
        target=disk2_pattern,
        eccentricity_mm~,
        phase_offset_rad=@math.PI,
        pivot_mm=(-eccentricity_mm, 0.0, z_center_mm),
        joint_name="disk2_rad",
        input_angle_fn=fn(t) { omega_in * t },
        disk_angle_fn=fn(t) { omega_out * t },
      )
    }
    if output_pattern != "" {
      rig = rig.add_revolute(
        name="output",
        target=output_pattern,
        axis=(0.0, 0.0, 1.0),
        pivot_mm=center,
        joint_name="output_rad",
        fn(t) { omega_out * t },
      )
    }
    rig
  }

  //
  standard_gearbox_clip_suite(
    duration_s,
    fps,
    "Cycloidal drive (N=\{num_lobes}, e=\{eccentricity_mm} mm) dual-disk eccentric kinematics.",
    ["gearbox", "cycloidal"],
    build_rig,
  )
}

///|
/// harmonic_gearbox_motions builds kinematic motion clips for a strain-wave
/// (harmonic) drive with `flexspline_teeth` and `circular_spline_teeth`
/// (fixed circular spline, rotating flexspline output).
///
/// - Wave generator rotates at `omega_in`.
/// - Output flexspline rotates at `-omega_in * (Z_c - Z_f) / Z_f`.
pub fn harmonic_gearbox_motions(
  flexspline_teeth~ : Int32,
  circular_spline_teeth~ : Int32,
  z_center_mm~ : Double = 0.0,
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  wave_generator_pattern~ : String = "wave_generator",
  flexspline_pattern~ : String = "flexspline",
  circular_spline_pattern~ : String = "circular_spline",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@common.MotionClip] {
  let zf = flexspline_teeth.to_double()
  let zc = circular_spline_teeth.to_double()
  let out_ratio = -(zc - zf) / zf
  let omega_in_mag = two_pi * input_turns_per_cycle / duration_s
  let center : @cad.Vec3 = (0.0, 0.0, z_center_mm)

  // Build rig factory parameterized by input direction.
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega_in = sign * omega_in_mag
    let omega_out = omega_in * out_ratio
    let mut rig = @common.MotionRig::new().add_revolute(
      name="wave_generator",
      target=wave_generator_pattern,
      axis~,
      pivot_mm=center,
      joint_name="wave_generator_rad",
      fn(t) { omega_in * t },
    )
    if flexspline_pattern != "" {
      rig = rig.add_revolute(
        name="flexspline",
        target=flexspline_pattern,
        axis~,
        pivot_mm=center,
        joint_name="output_rad",
        fn(t) { omega_out * t },
      )
    }
    if circular_spline_pattern != "" {
      rig = rig.add_node({
        name: "circular_spline",
        target: circular_spline_pattern,
        match_mode: @common.MotionMatchMode::Contains,
        pivot_mm: center,
        pivot_mode: @common.MotionPivotMode::Local,
        parent: None,
        driver: @common.MotionDriver::Fixed,
        joint_name: None,
      })
    }
    rig
  }

  //
  let description = "Harmonic drive (Zf=" +
    flexspline_teeth.to_string() +
    ", Zc=" +
    circular_spline_teeth.to_string() +
    ") strain-wave kinematics."
  standard_gearbox_clip_suite(
    duration_s,
    fps,
    description,
    ["gearbox", "harmonic"],
    build_rig,
  )
}
