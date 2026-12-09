///|
test "section_area sharp and rounded" {
  let a2020 = section_area("2020").unwrap()
  assert_true(a2020 > 150.0 && a2020 < 250.0)
  let a2020_r = section_area("2020", corner_radius=1.5, corner_segments=8).unwrap()
  assert_true(a2020_r < a2020)
  assert_true(section_area("2020", corner_radius=6.0) is Err(_))
  assert_true(
    section_area("2020", corner_radius=1.0, corner_segments=0) is Err(_),
  )
  assert_true(section_area("2040").unwrap() > a2020)
  assert_true(section_area("3030").unwrap() > a2020)
  assert_true(section_area("4040").unwrap() > section_area("3030").unwrap())
}

///|
test "expected_members has 12 non-overlapping members" {
  let members = expected_members(400.0, 300.0, 500.0, "2020")
  assert_eq(members.length(), 12)
  assert_eq(members[0].ident, "post-ws")
  assert_eq(members[4].ident, "rail-x-bottom-s")
  assert_eq(members[8].ident, "rail-y-bottom-w")
  for i in 0..<members.length() {
    for j in (i + 1)..<members.length() {
      assert_eq(box_intersection_volume(members[i].bbox, members[j].bbox), 0.0)
    }
  }
}

///|
test "bbox helpers and CSV parsing" {
  let a : BBox = (0.0, 10.0, 0.0, 10.0, 0.0, 10.0)
  let b : BBox = (5.0, 15.0, 0.0, 10.0, 0.0, 10.0)
  assert_eq(box_intersection_volume(a, b), 500.0)
  assert_eq(bbox_distance(a, b), 5.0)
  let parsed = parse_solids_csv("1,123.5,-10,-20,0,10,20,50\n").unwrap()
  assert_eq(parsed.length(), 1)
  assert_eq(parsed[0].index, 1)
  assert_eq(parsed[0].volume, 123.5)
  assert_eq(parsed[0].bbox, (-10.0, 10.0, -20.0, 20.0, 0.0, 50.0))
}
