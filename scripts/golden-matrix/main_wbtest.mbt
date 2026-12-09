///|
test "expected_bbox and expected_outer_radius match ISO tables" {
  let b4762 = expected_bbox("iso4762", "M3", 10.0)
  assert_eq(b4762, [5.5, 5.5, 13.0])
  assert_true((expected_outer_radius("iso4762", "M3") - 2.75).abs() < 1.0e-9)
  let b7089 = expected_bbox("iso7089", "M4", 0.0)
  assert_eq(b7089, [9.0, 9.0, 0.8])
}

///|
test "expected_solids accounts for detail and ISO 4014 thread length" {
  assert_eq(expected_solids("iso4762", "M3", 10.0, "detailed"), 1)
  assert_eq(expected_solids("iso4762", "M3", 10.0, "full"), 2)
  assert_eq(expected_solids("iso4014", "M3", 12.0, "full"), 3)
  assert_eq(expected_solids("iso4014", "M3", 30.0, "full"), 4)
}

///|
test "parse_args handles --family, --size, --detail, --js, --tolerance" {
  match
    parse_args([
      "--family", "iso4762", "--size", "M4", "--detail", "detailed", "--js", "--tolerance",
      "0.05",
    ]) {
    Ok(a) => {
      assert_eq(a.families, ["iso4762"])
      assert_eq(a.sizes, ["M4"])
      assert_eq(a.details, ["detailed"])
      assert_true(a.js)
      assert_true((a.tolerance - 0.05).abs() < 1.0e-9)
    }
    Err(e) => fail(e)
  }
}
