///|
test "Design::to_solidcraft_script emits native box/cylinder/combine commands" {
  let bolts = @cad.PointPattern2D::ring(4, diam_mm=24.0)
  let part = @cad.Cylinder::new(18.0, 6.0)
    .with_name("plate")
    .with_color(@cad.Rgb::blue())
    .drill(bolts, 3.4, depth_mm=8.0)
  let sc = @cad.Design::new(name="bolt_plate")
    .add(part)
    .to_solidcraft_script(leaves_dir="/tmp/sc-test-leaves")
  assert_eq(sc.leaf_files.length(), 0)
  assert_true(sc.script_json.contains("\"file.new\""))
  assert_true(sc.script_json.contains("\"solid.cylinder\""))
  assert_true(sc.script_json.contains("\"solid.combine\""))
  assert_true(sc.script_json.contains("\"cut\""))
  assert_true(sc.script_json.contains("\"appearance.assign\""))
  // Every boolean combine comes after all piece creation and appearance.
  let last_piece = match sc.script_json.rev_find("\"solid.cylinder\"") {
    Some(index) => index
    None => -1
  }
  let first_combine = match sc.script_json.find("\"solid.combine\"") {
    Some(index) => index
    None => -1
  }
  assert_true(last_piece >= 0)
  assert_true(first_combine > last_piece)
  // Verify valid JSON
  let _ = @json.parse(sc.script_json)
}

///|
test "Design::to_solidcraft_script emits leaf STEP for RevolvedProfile" {
  let puck = @cad.RevolvedProfile::chamfered_cylinder(
      30.0,
      8.0,
      bottom_chamfer=0.35,
    )
    .as_shape()
    .with_name("puck")
  let sc = @cad.Design::new(name="revolved_puck")
    .add(puck)
    .to_solidcraft_script(leaves_dir="/tmp/sc-rev-leaves")
  assert_eq(sc.leaf_files.length(), 1)
  assert_true(sc.script_json.contains("\"file.insert_step\""))
  assert_true(sc.script_json.contains("\"reader\": \"cadmpeg\""))
  let _ = @json.parse(sc.script_json)
}

///|
test "Design::to_solidcraft_script pins leaf timestamp and renames imports" {
  let source = @cad.Design::new(name="source")
    .add(@cad.Cuboid::new(5.0, 5.0, 5.0).with_name("vendor-block"))
    .to_step_file()
  let imported = match @cad.ImportedStep::from_string(source, source="test") {
    Ok(imported) => imported
    Err(_) => fail("could not parse the generated STEP source")
  }
  let design = @cad.Design::new(name="imported_view")
    .with_timestamp("2025-01-01T00:00:00")
    .add(imported.as_shape().with_name("board"))
  let sc = design.to_solidcraft_script(leaves_dir="/tmp/sc-import-leaves")
  assert_eq(sc.leaf_files.length(), 1)
  let (leaf_path, leaf_text) = sc.leaf_files[0]
  assert_true(leaf_path.has_suffix("/board_1.step"))
  assert_true(leaf_text.contains("'2025-01-01T00:00:00'"))
  assert_true(leaf_text.contains("Command:    view"))
  assert_true(leaf_text.contains("PRODUCT('board_1','board_1'"))
  assert_true(!leaf_text.contains("PRODUCT('vendor-block'"))
  assert_true(sc.script_json.contains("\"name\": \"board_1\""))
}

///|
test "leaf names avoid SolidCraft's Body/Solid placeholder rename" {
  let puck = @cad.RevolvedProfile::chamfered_cylinder(
      20.0,
      6.0,
      bottom_chamfer=0.35,
    )
    .as_shape()
    .with_name("body")
  let sc = @cad.Design::new(name="placeholder_test")
    .add(puck)
    .to_solidcraft_script(leaves_dir="/tmp/sc-placeholder-leaves")
  assert_eq(sc.leaf_files.length(), 1)
  let (leaf_path, leaf_text) = sc.leaf_files[0]
  assert_true(leaf_path.has_suffix("/part_body_1.step"))
  assert_true(leaf_text.contains("PRODUCT('part_body_1','part_body_1'"))
  assert_true(sc.script_json.contains("\"name\": \"part_body_1\""))
  assert_true(sc.script_json.contains("\"bodies\": [\"part_body_1\"]"))
  assert_true(sc.script_json.contains("\"names\": \"product\""))
}

///|
test "Design::to_solidcraft_script_checked raises ExportError on Fillet and Chamfer" {
  let base = @cad.Cuboid::new(10.0, 10.0, 10.0).with_name("block")
  let fillet_design = @cad.Design::new(name="fillet-sc").add(
    @cad.fillet_edges(base, 1.0, name="rounded-block"),
  )
  let fillet_msg = try {
    let _ = fillet_design.to_solidcraft_script_checked()
    ""
  } catch {
    @cad.ExportError(m) => m
  }
  assert_true(fillet_msg.contains("rounded-block"))
  assert_true(fillet_msg.contains("to_step_evaluated"))
  let chamfer_design = @cad.Design::new(name="chamfer-sc").add(
    @cad.chamfer_edges(base, 0.5, name="beveled-block"),
  )
  let chamfer_msg = try {
    let _ = chamfer_design.to_solidcraft_script_checked()
    ""
  } catch {
    @cad.ExportError(m) => m
  }
  assert_true(chamfer_msg.contains("beveled-block"))
  assert_true(chamfer_msg.contains("to_step_evaluated"))
}
