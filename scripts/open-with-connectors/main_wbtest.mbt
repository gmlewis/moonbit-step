///|
test "expand_tilde and dirname_path" {
  assert_eq(expand_tilde("~/a/b", "/Users/test"), "/Users/test/a/b")
  assert_eq(expand_tilde("~", "/Users/test"), "/Users/test")
  assert_eq(expand_tilde("/abs/path", "/Users/test"), "/abs/path")
  assert_eq(dirname_path("/tmp/foo/bar.step"), "/tmp/foo")
  assert_eq(dirname_path("/bar.step"), "/")
  assert_eq(dirname_path("bar.step"), ".")
}

///|
test "build_connector_payload parses valid TSV row" {
  assert_eq(build_connector_payload("# comment", "comp1"), None)
  assert_eq(build_connector_payload("too\tfew\tcols", "comp1"), None)
  let row = "top\t1\t2\t3\t0\t0\t1\t1\t0\t0"
  let payload = build_connector_payload(row, "comp1").unwrap()
  assert_true(payload.contains("\"name\": \"connector/top\""))
  assert_true(payload.contains("\"occurrence\": \"comp1\""))
  assert_true(payload.contains("\"point\": [1, 2, 3]"))
}

///|
test "parse_component_from_output extracts component JSON" {
  let (comp, err) = parse_component_from_output(
    "log line\n{\"component\": \"root/part1\"}\n",
  )
  assert_eq(comp, Some("root/part1"))
  assert_eq(err, "")
  let (none_comp, err2) = parse_component_from_output("")
  assert_eq(none_comp, None)
  assert_true(err2.contains("no component"))
}
