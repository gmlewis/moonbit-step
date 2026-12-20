///|
test "assembly motion attachment and JSON export" {
  let clip = @common.MotionClip::from_joints(
    name="cycle",
    label="Cycle",
    duration_s=1.0,
    fps=4,
    fn(t) { { "q": t } },
  )
  let assembly = @assemblies.Assembly::new(name="test_asm")
    .with_motion(clip)
    .with_motions([clip.reversed(name="cycle_rev")])
  assert_eq(assembly.motions().length(), 2)
  assert_eq(assembly.motions().keys().collect(), ["cycle", "cycle_rev"])
  assert_true(assembly.motions().get("cycle_rev") is Some(_))

  // Duplicate name overwrites cleanly and preserves insertion order.
  let updated = @common.MotionClip::from_joints(
    name="cycle",
    label="Cycle v2",
    duration_s=2.0,
    fps=4,
    fn(t) { { "q": t * 2.0 } },
  )
  let overwritten = assembly.with_motion(updated)
  assert_eq(overwritten.motions().keys().collect(), ["cycle", "cycle_rev"])
  assert_eq(overwritten.motions().get("cycle").unwrap().label(), "Cycle v2")

  //
  let json = assembly.motions_json()
  assert_true(json.contains("\"schema\": \"gmlewis/step/motions@1\""))
  assert_true(json.contains("\"component\": \"test_asm\""))
  assert_true(json.contains("\"name\": \"cycle_rev\""))
}
