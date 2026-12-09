///|
fn wrap(data : String) -> String {
  "ISO-10303-21;\nHEADER;\nFILE_DESCRIPTION((''),'2;1');\nENDSEC;\nDATA;\n\{data}\nENDSEC;\nEND-ISO-10303-21;\n"
}

///|
fn cylinder(
  seam_down~ : String = "F",
  bottom_lateral~ : String = "T",
) -> String {
  let lines = [
    "#1=CARTESIAN_POINT('',(5.0,0.0,0.0));",
    "#2=CARTESIAN_POINT('',(5.0,0.0,10.0));",
    "#3=CARTESIAN_POINT('',(0.0,0.0,0.0));",
    "#4=CARTESIAN_POINT('',(0.0,0.0,10.0));",
    "#5=DIRECTION('',(0.0,0.0,1.0));",
    "#6=DIRECTION('',(1.0,0.0,0.0));",
    "#7=AXIS2_PLACEMENT_3D('',#3,#5,#6);",
    "#8=AXIS2_PLACEMENT_3D('',#4,#5,#6);",
    "#9=VERTEX_POINT('',#1);",
    "#10=VERTEX_POINT('',#2);",
    "#11=CIRCLE('',#7,5.0);",
    "#12=CIRCLE('',#8,5.0);",
    "#13=VECTOR('',#5,1.0);",
    "#14=LINE('',#1,#13);",
    "#20=EDGE_CURVE('',#9,#10,#14,.T.);",
    "#21=EDGE_CURVE('',#9,#9,#11,.T.);",
    "#22=EDGE_CURVE('',#10,#10,#12,.T.);",
    "#30=ORIENTED_EDGE('',*,*,#20,.T.);",
    "#31=ORIENTED_EDGE('',*,*,#22,.F.);",
    "#32=ORIENTED_EDGE('',*,*,#20,.\{seam_down}.);",
    "#33=ORIENTED_EDGE('',*,*,#21,.\{bottom_lateral}.);",
    "#34=ORIENTED_EDGE('',*,*,#21,.F.);",
    "#35=ORIENTED_EDGE('',*,*,#22,.T.);",
    "#40=EDGE_LOOP('',(#30,#31,#32,#33));",
    "#41=EDGE_LOOP('',(#34));",
    "#42=EDGE_LOOP('',(#35));",
    "#50=FACE_OUTER_BOUND('',#40,.T.);",
    "#51=FACE_OUTER_BOUND('',#41,.T.);",
    "#52=FACE_OUTER_BOUND('',#42,.T.);",
    "#60=CYLINDRICAL_SURFACE('',#7,5.0);",
    "#61=PLANE('',#7);",
    "#62=PLANE('',#8);",
    "#70=ADVANCED_FACE('',(#50),#60,.T.);",
    "#71=ADVANCED_FACE('',(#51),#61,.T.);",
    "#72=ADVANCED_FACE('',(#52),#62,.T.);",
    "#80=CLOSED_SHELL('',(#70,#71,#72));",
    "#81=MANIFOLD_SOLID_BREP('',#80);",
  ]
  wrap(lines.join("\n"))
}

///|
test "valid reals" {
  let text = wrap("#1=CARTESIAN_POINT('',(1.0E-9,2.,3.0));")
  assert_true(check_reals(text).ok)
}

///|
test "lowercase exponent fails" {
  let text = wrap("#1=CARTESIAN_POINT('',(1.0e-9,2.,3.0));")
  assert_false(check_reals(text).ok)
}

///|
test "exponent needs decimal point" {
  let text = wrap("#1=CARTESIAN_POINT('',(1E-9,2.,3.0));")
  assert_false(check_reals(text).ok)
}

///|
test "real needs leading digit" {
  let text = wrap("#1=CARTESIAN_POINT('',(.5,2.,3.0));")
  assert_false(check_reals(text).ok)
}

///|
test "strings and comments are ignored" {
  let text = wrap(
    "#1=CARTESIAN_POINT('name 1.0e-9',(0.0,0.0,0.0)); /* 1.0e-9 */",
  )
  assert_true(check_reals(text).ok)
}

///|
test "envelope check" {
  assert_true(check_envelope(wrap("")).ok)
  assert_false(check_envelope("DATA;").ok)
}

///|
test "seam edge is valid topology" {
  let checks = check_topology(parse_entities(cylinder()))
  for c in checks {
    assert_true(c.ok)
  }
}

///|
test "seam with same orientation fails" {
  let checks = check_topology(parse_entities(cylinder(seam_down="T")))
  let mut found_orientation_fail = false
  for c in checks {
    if !c.ok && c.name == "orientation" {
      found_orientation_fail = true
    }
  }
  assert_true(found_orientation_fail)
}

///|
test "bottom edge used same direction fails orientation" {
  let checks = check_topology(parse_entities(cylinder(bottom_lateral="F")))
  let mut found_orientation_fail = false
  for c in checks {
    if !c.ok && c.name == "orientation" {
      found_orientation_fail = true
    }
  }
  assert_true(found_orientation_fail)
}

///|
test "reversed face bound flips loop direction" {
  let mut text = cylinder()
  let replacements = [
    ("#50=FACE_OUTER_BOUND('',#40,.T.);", "#50=FACE_OUTER_BOUND('',#40,.F.);"),
    ("#30=ORIENTED_EDGE('',*,*,#20,.T.);", "#30=ORIENTED_EDGE('',*,*,#20,.F.);"),
    ("#31=ORIENTED_EDGE('',*,*,#22,.F.);", "#31=ORIENTED_EDGE('',*,*,#22,.T.);"),
    ("#32=ORIENTED_EDGE('',*,*,#20,.F.);", "#32=ORIENTED_EDGE('',*,*,#20,.T.);"),
    ("#33=ORIENTED_EDGE('',*,*,#21,.T.);", "#33=ORIENTED_EDGE('',*,*,#21,.F.);"),
  ]
  for pair in replacements {
    let (old_s, new_s) = pair
    assert_true(text.contains(old_s))
    text = text.replace(old=old_s, new=new_s)
  }
  let checks = check_topology(parse_entities(text))
  for c in checks {
    assert_true(c.ok)
  }
}

///|
test "assembly marker detected" {
  assert_false(is_assembly_document(wrap("")))
  let text = wrap("#1=NEXT_ASSEMBLY_USAGE_OCCURRENCE('1','a','b',#2,#3,$);")
  assert_true(is_assembly_document(text))
  assert_false(
    is_assembly_document(wrap("/* NEXT_ASSEMBLY_USAGE_OCCURRENCE */")),
  )
}
