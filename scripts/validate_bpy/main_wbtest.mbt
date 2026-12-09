///|
test "build_command without blend" {
  let cmd = build_command("foo.py", None)
  assert_eq(cmd, [
    "blender", "--background", "--factory-startup", "--python", "foo.py",
  ])
}

///|
test "build_command with blend" {
  let cmd = build_command("foo.py", Some("out/scene.blend"))
  assert_eq(cmd.length(), 7)
  assert_eq(cmd[5], "--python-expr")
  assert_true(cmd[6].contains("out/scene.blend"))
}
