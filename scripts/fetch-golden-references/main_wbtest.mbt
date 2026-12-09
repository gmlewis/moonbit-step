///|
test "is_excluded_part matches explicit ids and prefixes" {
  assert_true(is_excluded_part("iso4032_hex_nut_m4"))
  assert_true(is_excluded_part("iso_2338_dowel_pin_d003_l010"))
  assert_true(is_excluded_part("iso_metric_threaded_rod_m4_l050"))
  assert_false(is_excluded_part("iso4762_socket_head_cap_screw_m3x10"))
}

///|
test "parse_size and size_in_scope handle threads and diameters" {
  let rec : Map[String, Json] = Map([
    ("attributes", Json::object(Map([("thread", Json::string("M2.5"))]))),
  ])
  assert_eq(parse_size(rec, "thread"), Some("M2.5"))
  assert_true(size_in_scope("M2.5", "thread", "core"))
  assert_false(size_in_scope("M8", "thread", "core"))
  assert_true(size_in_scope("M8", "thread", "extended"))
  let rec_d : Map[String, Json] = Map([
    ("attributes", Json::object(Map([("diameterMm", Json::number(3.2))]))),
  ])
  assert_eq(parse_size(rec_d, "diameter"), Some("D3.2"))
  assert_true(size_in_scope("D3.2", "diameter", "core"))
}

///|
test "parse_args handles boolean optional flags and scope" {
  match
    parse_args([
      "--scope", "extended", "--no-include-rods", "--selection", "iso4762", "--list",
    ]) {
    Ok(a) => {
      assert_eq(a.scope, "extended")
      assert_false(a.include_rods)
      assert_true(a.include_bearings)
      assert_true(a.list)
      assert_eq(a.selections, ["iso4762"])
    }
    Err(e) => fail(e)
  }
}

///|
test "url_encode_component encodes spaces and symbols" {
  assert_eq(url_encode_component("ISO 4762"), "ISO+4762")
}
