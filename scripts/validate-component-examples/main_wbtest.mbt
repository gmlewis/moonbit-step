///|
test "occt-only example classification" {
  assert_true(is_occt_only("clamp_shaft_collar"))
  assert_true(is_occt_only("hiwin_guide"))
  assert_true(is_occt_only("set_screw_collar"))
  assert_true(is_occt_only("tire_mount"))
  assert_false(is_occt_only("bearing"))
}

///|
test "diagnose drops stack frames" {
  let log = "fatal: bad geometry\n    at foo (a.mbt:10)\n    at bar (b.mbt:20)\n    ..."
  assert_eq(diagnose(log), "fatal: bad geometry")
}

///|
test "tail_output keeps last non-empty lines" {
  let log = "a\n\nb\nc\nd\n"
  assert_eq(tail_output(log, limit=2), "c\nd")
  assert_eq(tail_output("   \n  "), "(no output)")
}

///|
test "filter_examples handles valid and unknown names" {
  let all = ["bearing", "gear", "pvc"]
  match filter_examples(all, Some("pvc, bearing")) {
    Ok(res) => assert_eq(res, ["bearing", "pvc"])
    Err(_) => fail("expected Ok")
  }
  match filter_examples(all, Some("nope")) {
    Ok(_) => fail("expected Err")
    Err(msg) => assert_true(msg.contains("nope"))
  }
}
