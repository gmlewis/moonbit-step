///|
test "dirname_path" {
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
