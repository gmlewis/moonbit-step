///|
fn assert_near(a : Double, b : Double, tol~ : Double = 1.0e-6) -> Unit raise {
  assert_true((a - b).abs() <= tol)
}

///|
fn assert_vec3_near(
  a : @cad.Vec3,
  b : @cad.Vec3,
  tol~ : Double = 1.0e-6,
) -> Unit raise {
  assert_near(a.0, b.0, tol~)
  assert_near(a.1, b.1, tol~)
  assert_near(a.2, b.2, tol~)
}

///|
test "quat axis-angle, matrix, multiply, rotate_vec, and slerp" {
  let id = @common.Quat::identity()
  assert_vec3_near(id.rotate_vec((1.0, 2.0, 3.0)), (1.0, 2.0, 3.0))

  // 90 deg about +Z rotates +X to +Y.
  let qz90 = @common.Quat::from_axis_angle((0.0, 0.0, 1.0), @math.PI / 2.0)
  assert_vec3_near(qz90.rotate_vec((1.0, 0.0, 0.0)), (0.0, 1.0, 0.0))

  // Two 90 deg rotations equal 180 deg.
  let qz180 = @common.Quat::multiply(qz90, qz90)
  assert_vec3_near(qz180.rotate_vec((1.0, 0.0, 0.0)), (-1.0, 0.0, 0.0))

  // Convert rotation matrices across all Shepperd branches and verify rotate_vec.
  let mats = [
    @common.rotation_matrix_deg(0.0, 0.0, 90.0),
    @common.rotation_matrix_deg(180.0, 0.0, 0.0),
    @common.rotation_matrix_deg(0.0, 180.0, 0.0),
    @common.rotation_matrix_deg(0.0, 0.0, 180.0),
    @common.rotation_matrix_deg(30.0, 45.0, 60.0),
  ]
  for m in mats {
    let q = @common.Quat::from_matrix(m)
    let p = (1.0, -2.0, 0.5)
    let expected = (
      m.m00 * p.0 + m.m01 * p.1 + m.m02 * p.2,
      m.m10 * p.0 + m.m11 * p.1 + m.m12 * p.2,
      m.m20 * p.0 + m.m21 * p.1 + m.m22 * p.2,
    )
    assert_vec3_near(q.rotate_vec(p), expected, tol=1.0e-5)
  }

  // Slerp halfway between 0 and 90 deg about +Z is 45 deg.
  let q45 = @common.Quat::slerp(id, qz90, 0.5)
  let s = 0.5.sqrt()
  assert_vec3_near(q45.rotate_vec((1.0, 0.0, 0.0)), (s, s, 0.0), tol=1.0e-5)
}

///|
test "motion clip evaluation: loop, clamp, reverse, combine, sequence, time_scaled" {
  let clip = @common.MotionClip::from_joints(
    name="sweep",
    label="Sweep",
    duration_s=2.0,
    fps=10,
    default_loop=true,
    reversible=true,
    fn(t) { { "angle": t * 10.0 } },
  )
  assert_eq(clip.name(), "sweep")
  assert_eq(clip.label(), "Sweep")
  assert_eq(clip.sample_count(), 21)

  // Normal and looped evaluation.
  assert_near(clip.evaluate(0.5).joints.get("angle").unwrap(), 5.0)
  assert_near(clip.evaluate(2.0).joints.get("angle").unwrap(), 20.0)
  assert_near(clip.evaluate(2.5).joints.get("angle").unwrap(), 5.0)
  assert_near(
    clip.evaluate(0.5, reversed=true).joints.get("angle").unwrap(),
    15.0,
  )

  // Clamped (non-looping) evaluation.
  let clamped = clip.with_loop(false).with_reversible(false)
  assert_near(clamped.evaluate(5.0).joints.get("angle").unwrap(), 20.0)
  assert_near(clamped.evaluate(-1.0).joints.get("angle").unwrap(), 0.0)
  assert_near(
    clamped.evaluate(0.5, reversed=true).joints.get("angle").unwrap(),
    5.0,
  )

  // Reversed and time-scaled combinators.
  let rev = clip.reversed(name="sweep_rev")
  assert_eq(rev.name(), "sweep_rev")
  assert_near(rev.evaluate(0.5).joints.get("angle").unwrap(), 15.0)

  let fast = clip.time_scaled(2.0, name="sweep_fast")
  assert_near(fast.duration_s(), 1.0)
  assert_near(fast.evaluate(0.5).joints.get("angle").unwrap(), 10.0)

  // Combine superposes parts and joints.
  let clip_a = @common.MotionClip::from_callback(name="a", duration_s=2.0, fn(
    t,
  ) {
    @common.MotionSample::empty()
    .with_part(
      @common.MotionPartTransform::translation("slider", delta_mm=(t, 0.0, 0.0)),
    )
    .with_joint("x", t)
  })
  let clip_b = @common.MotionClip::from_callback(name="b", duration_s=3.0, fn(
    t,
  ) {
    @common.MotionSample::empty()
    .with_part(
      @common.MotionPartTransform::translation(
        "slider",
        delta_mm=(0.0, t * 2.0, 0.0),
      ),
    )
    .with_joint("y", t * 2.0)
  })
  let combined = @common.MotionClip::combine(name="ab", [clip_a, clip_b])
  assert_near(combined.duration_s(), 3.0)
  let s = combined.evaluate(1.0)
  assert_eq(s.parts.length(), 1)
  assert_vec3_near(s.parts[0].translation_mm, (1.0, 2.0, 0.0))
  assert_near(s.joints.get("x").unwrap(), 1.0)
  assert_near(s.joints.get("y").unwrap(), 2.0)

  // Sequence chains clips back-to-back.
  let seq = @common.MotionClip::sequence(name="seq", [clip_a, clip_b])
  assert_near(seq.duration_s(), 5.0)
  assert_near(seq.evaluate(1.0).joints.get("x").unwrap(), 1.0)
  assert_near(seq.evaluate(3.0).joints.get("y").unwrap(), 2.0)
}

///|
test "motion rig FK parent-child propagation, orbit-spin, and eccentric disk" {
  // Parent rotates 90 deg about +Z at origin; child is pivoted at (10, 0, 0)
  // and rotates another 90 deg about +Z.
  let rig = @common.MotionRig::new()
    .add_revolute(
      name="shoulder",
      target="upper_arm",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(0.0, 0.0, 0.0),
      joint_name="q1",
      fn(t) { t * @math.PI / 2.0 },
    )
    .add_revolute(
      name="elbow",
      target="forearm",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(10.0, 0.0, 0.0),
      parent="shoulder",
      joint_name="q2",
      fn(t) { t * @math.PI / 2.0 },
    )
  let sample = rig.evaluate(1.0)
  assert_eq(sample.parts.length(), 2)
  let forearm = sample.parts[1]

  // A point p = (15, 0, 0) on the forearm (5 mm beyond elbow along +X):
  // After elbow +90 deg: (10, 5, 0). After shoulder +90 deg: (-5, 10, 0).
  let p = (15.0, 0.0, 0.0)
  let rel = (
    p.0 - forearm.pivot_mm.0,
    p.1 - forearm.pivot_mm.1,
    p.2 - forearm.pivot_mm.2,
  )
  let rot_rel = forearm.rotation.rotate_vec(rel)
  let p_world = (
    forearm.pivot_mm.0 + forearm.translation_mm.0 + rot_rel.0,
    forearm.pivot_mm.1 + forearm.translation_mm.1 + rot_rel.1,
    forearm.pivot_mm.2 + forearm.translation_mm.2 + rot_rel.2,
  )
  assert_vec3_near(p_world, (-5.0, 10.0, 0.0), tol=1.0e-5)

  // OrbitSpin: radius 20 mm starting at phase 0, orbiting +90 deg moves from
  // (20, 0, 0) to (0, 20, 0), so delta = (-20, 20, 0).
  let orbit_rig = @common.MotionRig::new().add_orbit_spin(
    name="p1",
    target="planet-1",
    orbit_axis=(0.0, 0.0, 1.0),
    orbit_radius_mm=20.0,
    initial_phase_rad=0.0,
    pivot_mm=(20.0, 0.0, 0.0),
    orbit_angle_fn=fn(t) { t * @math.PI / 2.0 },
    spin_angle_fn=fn(t) { -t * @math.PI },
  )
  let os = orbit_rig.evaluate(1.0)
  assert_vec3_near(os.parts[0].translation_mm, (-20.0, 20.0, 0.0), tol=1.0e-5)

  // EccentricDisk: eccentricity 2 mm, phase 0, input angle pi/2 -> delta = (-2, 2, 0).
  let ecc_rig = @common.MotionRig::new().add_eccentric_disk(
    name="disk1",
    target="cycloid_disk_1",
    eccentricity_mm=2.0,
    phase_offset_rad=0.0,
    input_angle_fn=fn(t) { t * @math.PI / 2.0 },
    disk_angle_fn=fn(t) { -t * 0.1 },
  )
  let es = ecc_rig.evaluate(1.0)
  assert_vec3_near(es.parts[0].translation_mm, (-2.0, 2.0, 0.0), tol=1.0e-5)
}

///|
test "solve_two_link_ik round-trip and unreachable detection" {
  let l1 = 100.0
  let l2 = 80.0
  let tx = 110.0
  let ty = 60.0
  for elbow_up in [true, false] {
    let sol = @common.solve_two_link_ik(l1, l2, tx, ty, elbow_up~)
    assert_true(sol is Some(_))
    let (q1, q2) = sol.unwrap()
    let fx = l1 * @math.cos(q1) + l2 * @math.cos(q1 + q2)
    let fy = l1 * @math.sin(q1) + l2 * @math.sin(q1 + q2)
    assert_near(fx, tx, tol=1.0e-6)
    assert_near(fy, ty, tol=1.0e-6)
  }

  // Beyond max reach or inside inner hole returns None.
  assert_true(@common.solve_two_link_ik(l1, l2, 200.0, 0.0) is None)
  assert_true(@common.solve_two_link_ik(l1, l2, 5.0, 0.0) is None)
}

///|
test "component motion attachment and motions_to_json schema" {
  let mate = @common.MateConnector::new(
    "shaft",
    placement=@common.Placement::translation(0.0, 0.0, 10.0),
    axis=(0.0, 0.0, 1.0),
    kind=@common.MateKind::CylindricalShaft,
    gender=@common.MateGender::Male,
    diameter_mm=8.0,
  )
  let rig = @common.MotionRig::new().add_from_mate(
    name="rotor",
    target="sun",
    mate,
    joint_name="input_rad",
    angle_fn=fn(t) { t * @math.PI },
  )
  let clip = rig.to_clip(
    name="spin",
    label="Spin",
    description="Rotates sun gear",
    duration_s=1.0,
    fps=4,
    tags=["gearbox", "demo"],
  )
  let comp = @common.Component::new(
    name="demo_box",
    metadata=@common.Metadata::new(designation="Demo"),
  ).with_motion(clip)
  assert_eq(comp.motions().keys().collect(), ["spin"])
  assert_true(comp.motions().get("spin") is Some(_))

  // Verify JSON parses cleanly and matches schema gmlewis/step/motions@1.
  let text = comp.motions_json()
  let parsed = @json.parse(text)
  guard parsed is Object(root) else { fail("expected JSON object") }
  assert_eq(root.get("schema"), Some(Json::string("gmlewis/step/motions@1")))
  assert_eq(root.get("component"), Some(Json::string("demo_box")))
  guard root.get("motions") is Some(Array(motions)) else {
    fail("expected motions array")
  }
  assert_eq(motions.length(), 1)
  guard motions[0] is Object(m0) else { fail("expected motion object") }
  assert_eq(m0.get("name"), Some(Json::string("spin")))
  assert_eq(m0.get("sample_count"), Some(Json::number(5.0)))
  guard m0.get("tracks") is Some(Array(tracks)) else {
    fail("expected tracks array")
  }
  assert_eq(tracks.length(), 1)
  guard m0.get("joint_tracks") is Some(Object(jtracks)) else {
    fail("expected joint_tracks object")
  }
  assert_true(jtracks.get("input_rad") is Some(_))
}

///|
test "component motions enforce uniqueness and preserve insertion order" {
  let first = @common.MotionClip::from_joints(
    name="alpha",
    label="Alpha v1",
    duration_s=1.0,
    fps=4,
    fn(t) { { "q": t } },
  )
  let second = @common.MotionClip::from_joints(
    name="beta",
    label="Beta",
    duration_s=1.0,
    fps=4,
    fn(t) { { "q": t } },
  )
  let updated = @common.MotionClip::from_joints(
    name="alpha",
    label="Alpha v2",
    duration_s=2.0,
    fps=4,
    fn(t) { { "q": t * 2.0 } },
  )

  //
  let comp = @common.Component::new(
      name="order_box",
      metadata=@common.Metadata::new(designation="Order"),
    )
    .with_motions([first, second])
    .with_motion(updated)
  let clips = comp.motions()
  assert_eq(clips.keys().collect(), ["alpha", "beta"])
  assert_eq(clips.get("alpha").unwrap().label(), "Alpha v2")

  // Mutating the returned map copy must not affect the component.
  clips.remove("alpha")
  assert_eq(comp.motions().keys().collect(), ["alpha", "beta"])
}
