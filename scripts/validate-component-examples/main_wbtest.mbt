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

///|
test "parse_shard validates ranges and select_shard round-robins" {
  match parse_shard("1/3") {
    Ok((index, count)) => {
      assert_eq(index, 1)
      assert_eq(count, 3)
    }
    Err(_) => fail("expected valid shard")
  }
  assert_true(parse_shard("3/3") is Err(_))
  assert_true(parse_shard("bad") is Err(_))
  let dirs = ["a", "b", "c", "d", "e"]
  assert_eq(select_shard(dirs, Some((0, 2))), ["a", "c", "e"])
  assert_eq(select_shard(dirs, Some((1, 2))), ["b", "d"])
  assert_eq(select_shard(dirs, None), dirs)
}
