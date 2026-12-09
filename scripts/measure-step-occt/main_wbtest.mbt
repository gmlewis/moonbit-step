///|
test "parse_occt_output parses solids, bbox, csv, and center of mass" {
  let stdout =
    #|Draw[1]> pload ALL
    #|Number of shapes in a
    #| VERTEX    : 24
    #| SOLID     : 2
    #| COMPSOLID : 0
    #|Draw[2]> -1.5 -2.0 0.0 1.5 2.0 10.0
    #|Mass : 42.5
    #|Center of gravity :
    #|X = 0.0
    #|Y = 0.25
    #|Z = 5.0
    #|
  let csv =
    #|1,20.5,-1.5,-2.0,0.0,1.5,2.0,5.0
    #|2,22.0,-1.0,-1.0,5.0,1.0,1.0,10.0
    #|
  let res = parse_occt_output("part.step", stdout, csv)
  match res {
    Object(m) => {
      assert_eq(m["solids"].stringify(), "2")
      assert_eq(m["volume"].stringify(), "42.5")
      assert_eq(m["bbox"].stringify(), "[-1.5,1.5,-2,2,0,10]")
      assert_eq(m["center_of_mass"].stringify(), "[0,0.25,5]")
    }
    _ => fail("expected json object")
  }
}

///|
test "parse_center_of_mass handles tuple format" {
  let s = "Center of Mass : (1.25, -0.5, 3.75)"
  assert_eq(parse_center_of_mass(s), Some([1.25, -0.5, 3.75]))
}

///|
test "tcl_escape escapes double quotes" {
  assert_eq(tcl_escape("a\"b"), "a\\\"b")
}
