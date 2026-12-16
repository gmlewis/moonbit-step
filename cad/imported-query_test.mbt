///|
/// Black-box tests for querying and editing an imported STEP repository.

///|
fn imported_from_design_source() -> @cad.ImportedStep raise {
  let source = @cad.Design::new(name="source")
    .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("vendor-block"))
    .to_step_file()
  match @cad.ImportedStep::from_string(source, source="test") {
    Ok(imported) => imported
    Err(_) => fail("could not parse the generated STEP source")
  }
}

///|
test "imported STEP query summarizes products, colors, and topology" {
  let imported = imported_from_design_source()
  let summary = imported.summary()
  assert_eq(summary.entities, imported.entity_count())
  assert_eq(summary.solids, 1)
  assert_true(summary.shells >= 1)
  assert_true(summary.faces >= 6)
  assert_true(summary.edges >= 12)
  assert_true(summary.vertices >= 8)
  assert_true(summary.points >= 8)
  assert_eq(summary.raw_entities, 0)
  assert_eq(summary.dangling_references, 0)
  assert_eq(summary.products, 1)
  let products = imported.products()
  assert_eq(products.length(), 1)
  assert_eq(products[0].name, "vendor-block")
  assert_eq(imported.entity_type_name(products[0].entity_id), Some("PRODUCT"))
  assert_true(!imported.references_from(products[0].entity_id).is_empty())
  assert_true(!imported.referrers_of(products[0].entity_id).is_empty())
  assert_true(imported.dangling_references().is_empty())
  let colors = imported.colors()
  assert_true(colors.length() >= 1)
  assert_true(imported.entity_ids_of_type("COLOUR_RGB").length() >= 1)
  assert_eq(imported.entity_ids_of_type("NOT_AN_ENTITY").length(), 0)
  assert_true(imported.entity_type_name(1000000) is None)
}

///|
test "imported STEP query exposes planar faces of the imported solid" {
  let imported = imported_from_design_source()
  let faces = imported.planar_faces()
  assert_eq(faces.length(), 6)
  for face in faces.to_array() {
    assert_true((face.area - 100.0).abs() < 1.0e-6)
  }
  let top = faces.aligned_with((0.0, 0.0, 1.0))
  assert_eq(top.length(), 1)
  assert_true((top.to_array()[0].point.2 - 10.0).abs() < 1.0e-6)
}

///|
test "imported STEP query preserves unknown entities through an edit" {
  let source = @cad.Design::new(name="source")
    .add(@cad.Cuboid::new(5.0, 5.0, 5.0).with_name("old-name"))
    .to_step_file()
  let split = match source.find("ENDSEC;\nEND-ISO-10303-21;") {
    Some(index) => index
    None => fail("generated STEP has no ENDSEC")
  }
  let prefix = source[:split].to_owned()
  let suffix = source[split:].to_owned()
  let patched = prefix + "#99999=MY_CUSTOM_ENTITY('meta',#1);\n" + suffix
  let imported = match
    @cad.ImportedStep::from_string(patched, source="unknown") {
    Ok(v) => v
    Err(_) => fail("patched STEP should parse")
  }
  assert_eq(imported.summary().raw_entities, 1)
  let product_id = imported.products()[0].entity_id
  let edited = match imported.with_product_name(product_id, "new-name") {
    Ok(v) => v
    Err(_) => fail("product rename should succeed")
  }
  let out = edited.to_step_file()
  assert_true(out.contains("MY_CUSTOM_ENTITY('meta',#1)"))
  assert_true(out.contains("PRODUCT('new-name'"))
  assert_eq(edited.products()[0].name, "new-name")
  // The unknown entity still references #1, so #1 cannot be removed.
  match imported.without_entity(1) {
    Err(@cad.EntityReferenced(id, referrers)) => {
      assert_eq(id, 1)
      assert_true(referrers.contains(99999))
    }
    _ => fail("removing a referenced entity should be refused")
  }
  // The unreferenced unknown entity can be removed, preserving the rest.
  let cleaned = match edited.without_entity(99999) {
    Ok(v) => v
    Err(_) => fail("unreferenced unknown entity should be removable")
  }
  assert_eq(cleaned.summary().raw_entities, 0)
  assert_true(!cleaned.to_step_file().contains("MY_CUSTOM_ENTITY"))
}

///|
test "imported STEP edit updates points, directions, colors, and products" {
  let source = @cad.Design::new(name="source")
    .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("vendor-block"))
    .to_step_file()
  let imported = match @cad.ImportedStep::from_string(source, source="test") {
    Ok(v) => v
    Err(_) => fail("could not parse the generated STEP source")
  }
  let before_entities = imported.entity_count()
  let product_id = imported.products()[0].entity_id
  let color_id = imported.colors()[0].entity_id
  let direction_id = imported.entity_ids_of_type("DIRECTION")[0]
  let point_id = imported.entity_ids_of_type("CARTESIAN_POINT")[0]
  let renamed = match imported.with_product_name(product_id, "renamed") {
    Ok(v) => v
    Err(_) => fail("product rename should succeed")
  }
  assert_eq(renamed.entity_count(), before_entities)
  let recolored = match renamed.with_color_rgb(color_id, 0.25, 0.5, 0.75) {
    Ok(v) => v
    Err(_) => fail("color edit should succeed")
  }
  assert_true((recolored.colors()[0].red - 0.25).abs() < 1.0e-9)
  assert_true((recolored.colors()[0].green - 0.5).abs() < 1.0e-9)
  assert_true((recolored.colors()[0].blue - 0.75).abs() < 1.0e-9)
  let redirected = match
    recolored.with_direction(direction_id, [0.0, 1.0, 0.0]) {
    Ok(v) => v
    Err(_) => fail("direction edit should succeed")
  }
  assert_true(redirected.to_step_file().contains("DIRECTION('',(0.0,1.0,0.0))"))
  let moved = match redirected.with_cartesian_point(point_id, [1.0, 2.0, 3.0]) {
    Ok(v) => v
    Err(_) => fail("point edit should succeed")
  }
  assert_eq(moved.entity_count(), before_entities)
  let out = moved.to_step_file()
  assert_true(out.contains("PRODUCT('renamed'"))
  assert_true(
    out.contains("0.25") && out.contains("0.5") && out.contains("0.75"),
  )
  assert_true(out.contains("CARTESIAN_POINT('',(1.0,2.0,3.0))"))
  let reparsed = match @cad.ImportedStep::from_string(out, source="roundtrip") {
    Ok(v) => v
    Err(_) => fail("edited STEP should re-parse")
  }
  assert_eq(reparsed.products()[0].name, "renamed")
  assert_eq(reparsed.entity_count(), before_entities)
}

///|
test "imported STEP edit rejects missing, wrong-kind, and dangling edits" {
  let imported = imported_from_design_source()
  let point_id = imported.entity_ids_of_type("CARTESIAN_POINT")[0]
  let product_id = imported.products()[0].entity_id
  match imported.with_cartesian_point(999999, [1.0, 2.0, 3.0]) {
    Err(@cad.EntityNotFound(id)) => assert_eq(id, 999999)
    _ => fail("missing entity should report EntityNotFound")
  }
  match imported.with_color_rgb(point_id, 1.0, 0.5, 0.25) {
    Err(@cad.WrongEntityKind(id, kind)) => {
      assert_eq(id, point_id)
      assert_eq(kind, "COLOUR_RGB")
    }
    _ => fail("wrong entity kind should be reported")
  }
  match imported.with_cartesian_point(point_id, [1.0]) {
    Err(@cad.InvalidLength(id, length)) => {
      assert_eq(id, point_id)
      assert_eq(length, 1)
    }
    _ => fail("one-coordinate point should be rejected")
  }
  let bad = @repository.any_entity_raw_entity(
    @step.RawEntity::new("BAD_ENTITY", "(#123456)"),
  )
  match imported.with_entity(product_id, bad) {
    Err(@cad.DanglingReference(_, to_id)) => assert_eq(to_id, 123456)
    _ => fail("dangling replacement should be refused")
  }
  assert_eq(imported.products()[0].name, "vendor-block")
  match
    imported.with_added_entity(
      @repository.any_entity_raw_entity(
        @step.RawEntity::new("BAD_ENTITY", "(#123456)"),
      ),
    ) {
    Err(@cad.DanglingReference(_, to_id)) => assert_eq(to_id, 123456)
    _ => fail("dangling added entity should be refused")
  }
  let (added, new_id) = match
    imported.with_added_entity(
      @repository.any_entity_raw_entity(
        @step.RawEntity::new("EXTRA_META", "(#1)"),
      ),
    ) {
    Ok(v) => v
    Err(_) => fail("valid added entity should succeed")
  }
  assert_eq(new_id, imported.entity_count() + 1)
  assert_true(added.to_step_file().contains("EXTRA_META(#1)"))
  match imported.without_entity(999999) {
    Err(@cad.EntityNotFound(id)) => assert_eq(id, 999999)
    _ => fail("removing a missing entity should report EntityNotFound")
  }
  match imported.without_entity(product_id) {
    Err(@cad.EntityReferenced(_, referrers)) =>
      assert_true(!referrers.is_empty())
    _ => fail("removing a referenced entity should be refused")
  }
}

///|
test "imported STEP edit point moves the bounding box" {
  let step_src = "ISO-10303-21;\nHEADER;\nFILE_DESCRIPTION(('test'),'2;1');\nFILE_NAME('point.step','2026-11-19T00:00:00',(''),(''),'','','');\nFILE_SCHEMA(('AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }'));\nENDSEC;\nDATA;\n#1=CARTESIAN_POINT('p',(0.,0.,0.));\n#2=DIRECTION('',(0.,0.,1.));\n#3=DIRECTION('',(1.,0.,0.));\n#4=AXIS2_PLACEMENT_3D('',#1,#2,#3);\n#5=PLANE('p',#4);\n#6=MY_CUSTOM('meta',#1);\nENDSEC;\nEND-ISO-10303-21;\n"
  let imported = match
    @cad.ImportedStep::from_string(step_src, source="point") {
    Ok(v) => v
    Err(_) => fail("point fixture should parse")
  }
  let (x0, x1, y0, y1, z0, z1) = imported.bounding_box()
  assert_eq((x0, x1, y0, y1, z0, z1), (0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
  let moved = match imported.with_cartesian_point(1, [10.0, 20.0, 30.0]) {
    Ok(v) => v
    Err(_) => fail("point edit should succeed")
  }
  let (nx0, nx1, ny0, ny1, nz0, nz1) = moved.bounding_box()
  assert_eq(
    (nx0, nx1, ny0, ny1, nz0, nz1),
    (10.0, 10.0, 20.0, 20.0, 30.0, 30.0),
  )
  assert_eq(moved.entity_count(), imported.entity_count())
  assert_true(
    imported.to_step_file().contains("CARTESIAN_POINT('p',(0.0,0.0,0.0))"),
  )
  match moved.without_entity(1) {
    Err(@cad.EntityReferenced(id, referrers)) => {
      assert_eq(id, 1)
      assert_true(referrers.contains(4))
      assert_true(referrers.contains(6))
    }
    _ => fail("referenced point should not be removable")
  }
}

///|
test "imported STEP edits survive a merged design export" {
  let source_a = @cad.Design::new(name="a")
    .add(@cad.Cuboid::new(5.0, 5.0, 5.0).with_name("box-a"))
    .to_step_file()
  let source_b = @cad.Design::new(name="b")
    .add(@cad.Cuboid::new(4.0, 4.0, 4.0).with_name("box-b"))
    .to_step_file()
  let ia = match @cad.ImportedStep::from_string(source_a, source="a") {
    Ok(v) => v
    Err(_) => fail("could not parse a")
  }
  let ib = match @cad.ImportedStep::from_string(source_b, source="b") {
    Ok(v) => v
    Err(_) => fail("could not parse b")
  }
  let product_b = ib.products()[0].entity_id
  let ib_edited = match ib.with_product_name(product_b, "box-b-edited") {
    Ok(v) => v
    Err(_) => fail("product rename should succeed")
  }
  let design = @cad.Design::new(name="merged")
    .add(ia.as_shape().with_name("a"))
    .add(ib_edited.as_shape().with_name("b").translate(x=20.0))
  assert_true(!design.has_errors())
  let out = design.to_step_file()
  assert_true(out.contains("PRODUCT('box-a'"))
  assert_true(out.contains("PRODUCT('box-b-edited'"))
  let roundtrip = match @cad.ImportedStep::from_string(out, source="rt") {
    Ok(v) => v
    Err(_) => fail("merged edited output should re-parse")
  }
  let (x0, x1, _, _, _, _) = roundtrip.bounding_box()
  assert_true((x0 - 0.0).abs() < 1.0e-6)
  assert_true((x1 - 24.0).abs() < 1.0e-6)
}

///|
test "imported STEP placed at two transforms keeps its entity count" {
  let step_src = "ISO-10303-21;\nHEADER;\nFILE_DESCRIPTION(('test'),'2;1');\nFILE_NAME('place.step','2026-11-19T00:00:00',(''),(''),'','','');\nFILE_SCHEMA(('AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }'));\nENDSEC;\nDATA;\n#1=CARTESIAN_POINT('p',(0.,0.,0.));\n#2=DIRECTION('',(0.,0.,1.));\n#3=DIRECTION('',(1.,0.,0.));\n#4=AXIS2_PLACEMENT_3D('',#1,#2,#3);\n#5=PLANE('p',#4);\nENDSEC;\nEND-ISO-10303-21;\n"
  let imported = match
    @cad.ImportedStep::from_string(step_src, source="place") {
    Ok(v) => v
    Err(_) => fail("placement fixture should parse")
  }
  let count = imported.entity_count()
  let a = imported.transformed(
    @cad.Transform::from_node(
      imported.as_shape().with_name("a").translate(x=10.0),
    ),
  )
  let b = imported.transformed(
    @cad.Transform::from_node(
      imported.as_shape().with_name("b").translate(x=40.0),
    ),
  )
  assert_eq(a.entity_count(), count)
  assert_eq(b.entity_count(), count)
  let text_a = a.to_step_file()
  let text_b = b.to_step_file()
  assert_true(text_a != text_b)
  let (ax0, ax1, ay0, _, _, _) = a.bounding_box()
  let (bx0, bx1, by0, _, _, _) = b.bounding_box()
  assert_true((ax0 - 10.0).abs() < 1.0e-9)
  assert_true((ax1 - 10.0).abs() < 1.0e-9)
  assert_true((bx0 - 40.0).abs() < 1.0e-9)
  assert_true((bx1 - 40.0).abs() < 1.0e-9)
  assert_true((ay0 - 0.0).abs() < 1.0e-9)
  assert_true((by0 - 0.0).abs() < 1.0e-9)
}
