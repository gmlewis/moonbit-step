///|
test "normalize_extents converts inches and Y-up to mm Z-up" {
  let bbox = [0.0, 26.0 / 25.4, 0.0, 8.0 / 25.4, 0.0, 26.0 / 25.4]
  let norm = normalize_extents(
    bbox,
    Some(Map([("units", Json::string("inch")), ("up_axis", Json::string("y"))])),
  )
  assert_true((norm[0] - 26.0).abs() < 1.0e-6)
  assert_true((norm[1] - 26.0).abs() < 1.0e-6)
  assert_true((norm[2] - 8.0).abs() < 1.0e-6)
}

///|
test "check_feature_spec handles vertex_radius_present_mm and surface_min" {
  let tol = default_tolerance()
  let feats : Map[String, Json] = Map([
    ("surface_counts", Json::object(Map([("plane", Json::number(3.0))]))),
    (
      "vertex_radius_clusters",
      Json::array([
        Json::object(
          Map([("radius_mm", Json::number(37.5)), ("count", Json::number(40.0))]),
        ),
      ]),
    ),
  ])
  let pass = check_feature_spec(
    Map([
      ("kind", Json::string("vertex_radius_present_mm")),
      ("expected", Json::number(37.5)),
    ]),
    feats,
    tol,
  )
  assert_eq(pass.status, "PASS")
  let fail_chk = check_feature_spec(
    Map([
      ("kind", Json::string("vertex_radius_present_mm")),
      ("expected", Json::number(12.0)),
    ]),
    feats,
    tol,
  )
  assert_eq(fail_chk.status, "FAIL")
}

///|
test "compute_verdict respects FAIL, SKIP, PASS" {
  assert_eq(
    compute_verdict([
      ("generation", mk_check(true, "ok")),
      ("bbox", mk_check(false, "bad")),
    ]),
    "FAIL",
  )
  assert_eq(
    compute_verdict([
      ("generation", mk_check(true, "skip", skipped=true)),
      ("bbox", mk_check(true, "skip", skipped=true)),
    ]),
    "SKIP",
  )
  assert_eq(
    compute_verdict([
      ("checksum", mk_check(true, "skip", skipped=true)),
      ("generation", mk_check(true, "ok")),
    ]),
    "PASS",
  )
}
