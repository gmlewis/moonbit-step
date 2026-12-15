///|
// Byte-reproducibility needs both header fields pinned: the FILE_NAME
// timestamp and the provenance command line. A pinned timestamp alone leaves
// the command line recording the invoking argument vector.

///|
fn pinned_provenance_design(command : String) -> @cad.Design {
  @cad.Design::new(
    name="provenance",
    documentation="A fixture design.\nCommand: " + command,
  )
  .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("block"))
  .with_timestamp("2025-01-01T00:00:00")
}

///|
test "pinned timestamp and pinned command line are byte-identical" {
  let a = pinned_provenance_design("moon run fixture -- part").to_step_file()
  let b = pinned_provenance_design("moon run fixture -- part").to_step_file()
  assert_eq(a, b)
  assert_true(a.contains("Command:    moon run fixture -- part"))
  assert_true(a.contains("A fixture design."))
}

///|
test "a different pinned command line changes the bytes" {
  let a = pinned_provenance_design("moon run fixture -- part").to_step_file()
  let b = pinned_provenance_design("moon run other -- part").to_step_file()
  assert_true(a != b)
}

///|
test "an unpinned command line records the invoking argument vector" {
  let text = @cad.Design::new(name="provenance")
    .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("block"))
    .with_timestamp("2025-01-01T00:00:00")
    .to_step_file()
  assert_true(text.contains("Command:    " + @env.args().join(" ")))
  assert_true(text.contains("2025-01-01T00:00:00"))
}
