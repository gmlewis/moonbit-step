///|
test "path helpers" {
  assert_eq(path_parent("/a/b/c.png"), "/a/b")
  assert_eq(path_parent("/c.png"), "/")
  assert_eq(path_parent("c.png"), ".")
  assert_eq(path_basename("/a/b/vectorcraft-cli"), "vectorcraft-cli")
  assert_eq(path_basename("inkscape"), "inkscape")
}

///|
test "apply_svg_template replaces all 4 view placeholders" {
  let tmpl = "<svg><image xlink:href=\"iso.png\"/><image xlink:href=\"top.png\"/><image xlink:href=\"front.png\"/><image xlink:href=\"side.png\"/></svg>"
  let views : Map[String, String] = Map([
    ("iso", "/tmp/iso.png"),
    ("top", "/tmp/top.png"),
    ("front", "/tmp/front.png"),
    ("side", "/tmp/side.png"),
  ])
  let out = apply_svg_template(tmpl, views)
  assert_true(out.contains("xlink:href=\"/tmp/iso.png\""))
  assert_true(out.contains("xlink:href=\"/tmp/top.png\""))
  assert_true(out.contains("xlink:href=\"/tmp/front.png\""))
  assert_true(out.contains("xlink:href=\"/tmp/side.png\""))
  assert_false(out.contains("xlink:href=\"iso.png\""))
}

///|
test "build_occt_draw_commands includes required OCCT sequence" {
  let tcl = build_occt_draw_commands(
    "/tmp/model.step", "/tmp/iso.ppm", "vviewparams -proj 1 -1 1 -up 0 0 1",
  )
  assert_true(tcl.contains("pload ALL"))
  assert_true(tcl.contains("vinit V -width 512 -height 512"))
  assert_true(tcl.contains("ReadStep D /tmp/model.step"))
  assert_true(tcl.contains("XDisplay D"))
  assert_true(tcl.contains("vviewparams -proj 1 -1 1 -up 0 0 1"))
  assert_true(tcl.contains("vdump /tmp/iso.ppm"))
  assert_true(tcl.contains("exit"))
}
