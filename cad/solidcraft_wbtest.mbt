///|
test "sc_solid_names reads imported solid names in order" {
  let text = "#1=MANIFOLD_SOLID_BREP('housing3',#2);\n#3=MANIFOLD_SOLID_BREP('coil (1)',#4);\n"
  assert_eq(sc_solid_names(text), ["housing3", "coil (1)"])
}
