///|
fn instancing_profile(radius : Double, segs : Int32) -> Array[(Double, Double)] {
  let out : Array[(Double, Double)] = []
  for i in 0..<segs {
    let a = 2.0 * @math.PI * i.to_double() / segs.to_double()
    out.push((radius * @math.cos(a), radius * @math.sin(a)))
  }

  //
  out
}

///|
/// Four translated and rotated copies of one multi-face solid.
fn instancing_design() -> @cad.Design {
  let outer = instancing_profile(20.0, 32)
  let hole = instancing_profile(6.0, 24)
  let part = @cad.ExtrudedProfile::new(outer, 10.0, holes=[hole])
  @cad.Design::new(name="instancing")
  .add(part.with_name("part-a"))
  .add(part.with_name("part-b").translate(x=50.0))
  .add(part.with_name("part-c").translate(x=50.0, y=50.0).rotate_z(90.0))

  //
  .add(part.with_name("part-d").translate(y=50.0).rotate_z(180.0))
}

///|
test "instanced assembly shares one brep per unique part" {
  let design = instancing_design()
  let flat = design.to_step_file()
  let instanced = design.to_instanced_step_string(
    assembly_name="instancing-asm",
  )
  let legacy = design.to_assembly_step(assembly_name="instancing-asm")
  inspect(
    instanced.split("ADVANCED_BREP_SHAPE_REPRESENTATION(").count() - 1,
    content="1",
  )
  inspect(
    instanced.split("NEXT_ASSEMBLY_USAGE_OCCURRENCE(").count() - 1,
    content="4",
  )
  inspect(
    instanced.split("ITEM_DEFINED_TRANSFORMATION(").count() - 1,
    content="4",
  )
  assert_true(instanced.length() < flat.length() * 45 / 100)
  assert_true(instanced.length() < legacy.length())
}

///|
test "non-instanced assembly keeps one product per node" {
  let step = instancing_design().to_assembly_step(
    assembly_name="instancing-asm",
  )
  inspect(step.split("PRODUCT(").count() - 1, content="5")
  inspect(
    step.split("NEXT_ASSEMBLY_USAGE_OCCURRENCE(").count() - 1,
    content="4",

    //
  )
}

///|
test "instanced assembly round-trips through the parser" {
  let step = instancing_design().to_instanced_step_string(
    assembly_name="instancing-asm",
  )
  let repo = @parse.parse_repository_from_string(step)
  assert_true(repo.len() > 0)
  assert_true(
    repo.to_step_data_section().contains("NEXT_ASSEMBLY_USAGE_OCCURRENCE"),
  )
}
