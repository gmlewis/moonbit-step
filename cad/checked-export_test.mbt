///|
let nominal_notice : String = "NOMINAL BOOLEANS: difference()/union_all() concatenate faces; they do not trim or subtract."

///|
fn count_occurrences(haystack : String, needle : String) -> Int32 {
  haystack.split(needle).count() - 1
}

///|
test "checked export rejects dropped nested booleans" {
  let base = @cad.Cuboid::new(20.0, 20.0, 5.0).with_name("base")
  let cutter = @cad.Cuboid::new(2.0, 2.0, 10.0).with_name("cutter")
  let inner = @cad.difference(base, [cutter], name="inner")
  let other = @cad.Cuboid::new(3.0, 3.0, 3.0).with_name("other")
  let design = @cad.Design::new(name="nested").add(
    @cad.union_all([inner, other], name="outer"),
  )
  assert_true(design.has_errors())
}

///|
test "checked export accepts a plain cuboid" {
  let design = @cad.Design::new(name="plain").add(
    @cad.Cuboid::new(10.0, 10.0, 10.0).with_name("cube"),
  )
  assert_false(design.has_errors())
  let step = design.to_step_file_checked()
  assert_true(step.contains("MANIFOLD_SOLID_BREP"))
}

///|
test "checked_result returns Ok for a clean design" {
  // Pin the header timestamp: comparing two separate exports is otherwise
  // flaky when they straddle a second boundary (this is what broke CI).
  let design = @cad.Design::new(name="plain")
    .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("cube"))
    .with_timestamp("2025-01-01T00:00:00")
  match design.to_step_file_checked_result() {
    Ok(text) => assert_eq(text, design.to_step_file())
    Err(_) => fail("clean design should not produce an error diagnostic")
  }
}

///|
test "checked option leaves clean non-flat exporters unchanged" {
  let design = @cad.Design::new(name="checked")
    .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("cube"))
    .with_timestamp("2025-01-01T00:00:00")
  assert_eq(
    design.to_assembly_step(assembly_name="asm", checked=true),
    design.to_assembly_step(assembly_name="asm"),
  )
  assert_eq(
    design.to_instanced_step_string(assembly_name="asm", checked=true),
    design.to_instanced_step_string(assembly_name="asm"),
  )
  assert_eq(design.to_csg_step(checked=true), design.to_csg_step())
}

///|
test "checked_result returns the error diagnostic instead of aborting" {
  let base = @cad.Cuboid::new(20.0, 20.0, 5.0).with_name("base")
  let cutter = @cad.Cuboid::new(2.0, 2.0, 10.0).with_name("cutter")
  let inner = @cad.difference(base, [cutter], name="inner")
  let other = @cad.Cuboid::new(3.0, 3.0, 3.0).with_name("other")
  let design = @cad.Design::new(name="nested")
    .add(@cad.union_all([inner, other], name="outer"))
    .with_timestamp("2025-01-01T00:00:00")
  match design.to_step_file_checked_result() {
    Ok(_) => fail("nested boolean must be rejected")
    Err(d) => {
      assert_true(d.severity().is_error())
      assert_true(d.message().contains("nested"))
    }
  }
}

///|
test "header carries the nominal-boolean notice" {
  let base = @cad.Cuboid::new(20.0, 20.0, 5.0).with_name("base")
  let cutter = @cad.Cuboid::new(2.0, 2.0, 10.0).with_name("cutter")
  let design = @cad.Design::new(name="cut").add(
    @cad.difference(base, [cutter], name="cut"),
  )
  assert_false(design.has_errors())
  inspect(count_occurrences(design.to_step_file(), nominal_notice), content="1")
}

///|
test "plain designs do not carry the notice" {
  let design = @cad.Design::new(name="plain").add(
    @cad.Cuboid::new(10.0, 10.0, 10.0).with_name("cube"),
  )
  inspect(count_occurrences(design.to_step_file(), nominal_notice), content="0")
}

///|
test "to_gltf_checked raises ExportError on Fillet" {
  let base = @cad.Cuboid::new(10.0, 10.0, 10.0).with_name("block")
  let design = @cad.Design::new(name="fillet-gltf").add(
    @cad.fillet_edges(base, 1.0, name="rounded-block"),
  )
  let msg = try {
    let _ = design.to_gltf_checked()
    ""
  } catch {
    @cad.ExportError(m) => m
  }
  assert_true(msg.contains("rounded-block"))
  assert_true(msg.contains("to_step_evaluated"))
}

///|
test "to_gltf_checked raises ExportError on Chamfer" {
  let base = @cad.Cylinder::new(10.0, 8.0).with_name("cyl")
  let design = @cad.Design::new(name="chamfer-gltf").add(
    @cad.chamfer_edges(base, 0.5, name="beveled-cyl"),
  )
  let msg = try {
    let _ = design.to_gltf_checked()
    ""
  } catch {
    @cad.ExportError(m) => m
  }
  assert_true(msg.contains("beveled-cyl"))
  assert_true(msg.contains("to_step_evaluated"))
}

///|
test "to_gltf_checked raises ExportError on ImportedStep" {
  let source = @cad.Design::new(name="vendor")
    .add(@cad.Cuboid::new(5.0, 5.0, 5.0).with_name("vendor-block"))
    .to_step_file()
  let imported = match
    @cad.ImportedStep::from_string(source, source="vendor.step") {
    Ok(imp) => imp
    Err(_) => fail("could not parse vendor STEP")
  }
  let design = @cad.Design::new(name="import-gltf").add(
    imported.as_shape().with_name("motor-body"),
  )
  let msg = try {
    let _ = design.to_gltf_checked()
    ""
  } catch {
    @cad.ExportError(m) => m
  }
  assert_true(msg.contains("motor-body"))
  assert_true(
    msg.contains("step_to_glb.py") || msg.contains("to_step_evaluated"),
  )
}
