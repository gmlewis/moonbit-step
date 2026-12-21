///|
fn assert_near(a : Double, b : Double, tol~ : Double = 1.0e-6) -> Unit raise {
  assert_true((a - b).abs() <= tol)
}

///|
test "planetary gearbox zero-slip pitch-circle kinematics" {
  let zs = 12
  let zp = 18
  let zr = 48
  let mod_mm = 2.0
  let r_s = mod_mm * zs.to_double() / 2.0
  let r_p = mod_mm * zp.to_double() / 2.0
  let r_c = r_s + r_p
  let clips = @motion.planetary_gearbox_motions(
    sun_teeth=zs,
    planet_teeth=zp,
    ring_teeth=zr,
    num_planets=3,
    orbit_radius_mm=r_c,
    carrier_pattern="carrier",
    ring_pattern="ring",
    duration_s=1.0,
    sun_turns_per_cycle=1.0,
  )
  assert_eq(clips.length(), 4)
  assert_eq(clips[0].name(), "drive_forward")
  assert_eq(clips[1].name(), "drive_reverse")
  assert_eq(clips[2].name(), "slow_inspection")
  assert_eq(clips[3].name(), "high_speed")

  // Evaluate at t = 1.0 s (1 full sun turn = 2*pi rad).
  let s = clips[0].evaluate(1.0)
  let omega_s = s.joints.get("sun_rad").unwrap()
  let omega_c = s.joints.get("carrier_rad").unwrap()
  let omega_p = s.joints.get("planet_1_rad").unwrap()
  assert_near(omega_s, 2.0 * @math.PI)
  assert_near(omega_c, 0.2 * omega_s)
  assert_near(omega_p, -omega_s / 3.0)

  // Verify zero slip at BOTH pitch circles:
  // Ring contact velocity: v_ring = omega_c * r_c + omega_p * r_p == 0.
  let v_ring = omega_c * r_c + omega_p * r_p
  assert_near(v_ring, 0.0, tol=1.0e-6)

  // Sun contact velocity: v_sun_from_planet = omega_c * r_c - omega_p * r_p == omega_s * r_s.
  let v_sun = omega_c * r_c - omega_p * r_p
  assert_near(v_sun, omega_s * r_s, tol=1.0e-6)

  // Reverse clip negates velocities.
  let sr = clips[1].evaluate(1.0)
  assert_near(sr.joints.get("sun_rad").unwrap(), -omega_s)
  assert_near(sr.joints.get("carrier_rad").unwrap(), -omega_c)
}

///|
test "stepped planetary zero-slip kinematics" {
  let zs = 14
  let zp1 = 22
  let zp2 = 16
  let zr = 52
  let m1 = 1.5
  let r_s = m1 * zs.to_double() / 2.0
  let r_p1 = m1 * zp1.to_double() / 2.0
  let r_c = r_s + r_p1

  // Stage-2 module chosen so both tiers share center distance r_c = R_r - R_p2.
  let m2 = 2.0 * r_c / (zr - zp2).to_double()
  let r_p2 = m2 * zp2.to_double() / 2.0
  let clips = @motion.stepped_planetary_motions(
    sun_teeth=zs,
    planet1_teeth=zp1,
    planet2_teeth=zp2,
    ring_teeth=zr,
    orbit_radius_mm=r_c,
    duration_s=1.0,
    sun_turns_per_cycle=1.0,
  )
  let s = clips[0].evaluate(1.0)
  let omega_s = s.joints.get("sun_rad").unwrap()
  let omega_c = s.joints.get("carrier_rad").unwrap()
  let omega_p = s.joints.get("planet_1_rad").unwrap()

  // Zero slip at sun-P1 mesh and at fixed ring-P2 mesh.
  assert_near(omega_c * r_c - omega_p * r_p1, omega_s * r_s, tol=1.0e-6)
  assert_near(omega_c * r_c + omega_p * r_p2, 0.0, tol=1.0e-6)
}

///|
test "wolfrom 3K differential zero-slip kinematics matches -18.2:1 split-ring preset" {
  let zs = 20
  let zp1 = 14
  let zr1 = 48
  let zp2 = 18
  let zr2 = 52
  let m = 1.25
  let r_s = m * zs.to_double() / 2.0
  let r_p1 = m * zp1.to_double() / 2.0
  let r_c = r_s + r_p1
  let r_p2 = m * zp2.to_double() / 2.0
  let r_r2 = m * zr2.to_double() / 2.0
  let clips = @motion.wolfrom_gearbox_motions(
    sun_teeth=zs,
    planet1_teeth=zp1,
    ring1_teeth=zr1,
    planet2_teeth=zp2,
    ring2_teeth=zr2,
    num_planets=4,
    orbit_radius_mm=r_c,
    duration_s=1.0,
    sun_turns_per_cycle=1.0,
  )
  let s = clips[0].evaluate(1.0)
  let omega_s = s.joints.get("sun_rad").unwrap()
  let omega_p = s.joints.get("planet_1_rad").unwrap()
  let omega_r2 = s.joints.get("output_ring_rad").unwrap()
  let omega_c = omega_s * zs.to_double() / (zs + zr1).to_double()

  // Overall ratio = omega_s / omega_r2 == -18.2.
  assert_near(omega_s / omega_r2, -18.2, tol=1.0e-6)

  // Zero slip at all three pitch circles:
  // 1) sun-P1, 2) P1-fixed ring1, 3) P2-rotating output ring2.
  assert_near(omega_c * r_c - omega_p * r_p1, omega_s * r_s, tol=1.0e-6)
  assert_near(omega_c * r_c + omega_p * r_p1, 0.0, tol=1.0e-6)
  assert_near(omega_c * r_c + omega_p * r_p2, omega_r2 * r_r2, tol=1.0e-6)
}

///|
test "cycloidal gearbox dual-disk 180-deg phase and reduction ratio" {
  let n_lobes = 11
  let ecc = 1.5
  let clips = @motion.cycloidal_gearbox_motions(
    num_lobes=n_lobes,
    eccentricity_mm=ecc,
    duration_s=1.0,
    input_turns_per_cycle=1.0,
  )
  let s = clips[0].evaluate(0.25)
  let omega_in = s.joints.get("input_rad").unwrap()
  let omega_out = s.joints.get("output_rad").unwrap()
  assert_near(omega_in, @math.PI / 2.0)
  assert_near(omega_out, -omega_in / n_lobes.to_double())

  // Disk 1 (phase 0) and Disk 2 (phase pi) have opposite eccentric translations.
  let d1 = s.parts[1].translation_mm
  let d2 = s.parts[2].translation_mm
  assert_near(d1.0 + d2.0, 0.0, tol=1.0e-6)
  assert_near(d1.1 + d2.1, 0.0, tol=1.0e-6)
}

///|
test "harmonic drive strain-wave reduction ratio" {
  let zf = 100
  let zc = 102
  let clips = @motion.harmonic_gearbox_motions(
    flexspline_teeth=zf,
    circular_spline_teeth=zc,
    duration_s=1.0,
    input_turns_per_cycle=1.0,
  )
  let s = clips[0].evaluate(1.0)
  let omega_in = s.joints.get("wave_generator_rad").unwrap()
  let omega_out = s.joints.get("output_rad").unwrap()
  assert_near(omega_in / omega_out, -50.0, tol=1.0e-6)
}

///|
test "stepped planetary extra planet patterns share the planet motion" {
  let clips = @motion.stepped_planetary_motions(
    sun_teeth=12,
    planet1_teeth=24,
    planet2_teeth=10,
    ring_teeth=46,
    planet_patterns=["planet-1"],
    planet_extra_patterns=[["snap_male_p_0"]],
    orbit_radius_mm=27.0,
    duration_s=4.0,
  )
  let s = clips[0].evaluate(1.0)
  let planets = s.parts.filter(fn(p) { p.target == "planet-1" })
  let extras = s.parts.filter(fn(p) { p.target == "snap_male_p_0" })
  assert_eq(planets.length(), 1)
  assert_eq(extras.length(), 1)
  let p = planets[0]
  let e = extras[0]
  assert_eq(p.pivot_mm, e.pivot_mm)
  assert_eq(p.translation_mm, e.translation_mm)
  assert_eq(p.rotation, e.rotation)
}
