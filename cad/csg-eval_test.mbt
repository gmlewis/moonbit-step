///|
/// Black-box tests for the SolidCore-backed evaluated CSG export.

///|
test "csg eval script path resolves from a repository root" {
  inspect(
    @cad.csg_eval_script_path(Some("/repo")),
    content="/repo/scripts/csg_eval.py",
  )
  inspect(
    @cad.csg_eval_script_path(Some("/repo/")),
    content="/repo/scripts/csg_eval.py",
  )
  inspect(@cad.csg_eval_script_path(None), content="./scripts/csg_eval.py")
}

///|
async test "find csg eval script honors the repository root" {
  let dir = @fs.tmpdir(prefix="csg-find-")
  defer @fs.rmdir(dir, recursive=true)
  assert_true(@cad.find_csg_eval_script(Some(dir)) is None)
  @fs.mkdir(dir + "/scripts", recursive=true)
  @fs.write_file(dir + "/scripts/csg_eval.py", b"", permission=0o644)
  let found = @cad.find_csg_eval_script(Some(dir))
  assert_true(found == Some(dir + "/scripts/csg_eval.py"))
}

///|
fn cut_design() -> @cad.Design {
  let base = @cad.Cuboid::new(20.0, 20.0, 5.0).with_name("base")
  let cutter = @cad.Cylinder::new(6.0, 10.0)
    .with_name("hole")
    .translate(x=10.0, y=10.0, z=-2.0)

  //
  @cad.Design::new(name="cut").add(@cad.difference(base, [cutter], name="cut"))
}

///|
async test "evaluated export evaluates a boolean locally with SolidCore" {
  let text = cut_design().to_step_evaluated()
  assert_true(text.contains("MANIFOLD_SOLID_BREP"))
  assert_false(text.contains("BOOLEAN_RESULT("))
  assert_false(text.contains("CSG_SOLID("))
}

///|
test "flat writer refuses edge fillet with a typed diagnostic" {
  let base = @cad.Cuboid::new(10.0, 10.0, 10.0).with_name("block")
  let design = @cad.Design::new(name="fillet-flat").add(
    @cad.fillet_edges(base, 2.0, name="rounded-block"),
  )
  let diags = design.diagnostics()
  assert_true(diags.any(fn(d) { d is @cad.EdgeFeatureRequiresKernel(_) }))
  assert_true(design.has_errors())
  let messages = diags.map(fn(d) { d.message() }).join(" ")
  assert_true(messages.contains("rounded-block"))
  assert_true(messages.contains("evaluated"))
  // The intent carries the fillet radius and selector.
  match @cad.fillet_edges(base, 2.0).shape {
    @cad.Shape::Fillet(f) => {
      assert_true(f.size_mm == 2.0)
      assert_true(f.selector is @cad.EdgeSelector::AllEdges)
    }
    _ => abort("expected a Fillet shape")
  }
}

///|
test "flat writer refuses edge chamfer with a typed diagnostic" {
  let base = @cad.Cylinder::new(10.0, 8.0).with_name("cyl")
  let design = @cad.Design::new(name="chamfer-flat").add(
    @cad.chamfer_edges(
      base,
      1.0,
      selector=@cad.EdgeSelector::EdgesNearPoint((0.0, 0.0, 8.0), 1.0),
    ),
  )
  assert_true(
    design.diagnostics().any(fn(d) { d is @cad.EdgeFeatureRequiresKernel(_) }),
  )
  assert_true(design.has_errors())
}

///|
async test "evaluated export passes boolean-free design through without csg_eval.py" {
  let dir = @fs.tmpdir(prefix="csg-passthrough-")
  defer @fs.rmdir(dir, recursive=true)
  let design = @cad.Design::new(name="plain")
    .with_timestamp("2025-01-01T00:00:00")
    .add(@cad.Cuboid::new(10.0, 10.0, 10.0).with_name("cube"))
  let evaluated = design.to_step_evaluated(root=Some(dir))
  assert_eq(evaluated, design.to_step_file())
}

///|
async test "evaluated export passes boolean-free imported step design through without csg_eval.py" {
  let dir = @fs.tmpdir(prefix="csg-import-passthrough-")
  defer @fs.rmdir(dir, recursive=true)
  let source = @cad.Design::new(name="vendor")
    .with_timestamp("2025-01-01T00:00:00")
    .add(@cad.Cuboid::new(6.0, 6.0, 6.0).with_name("vendor-cube"))
    .to_step_file()
  let imported = match
    @cad.ImportedStep::from_string(source, source="vendor.step") {
    Ok(imp) => imp
    Err(_) => fail("could not parse vendor STEP")
  }
  let design = @cad.Design::new(name="import-only")
    .with_timestamp("2025-01-01T00:00:00")
    .add(imported.as_shape().with_name("motor").translate(x=15.0))
    .add(@cad.Cuboid::new(10.0, 10.0, 2.0).with_name("plate"))
  let evaluated = design.to_step_evaluated(root=Some(dir))
  assert_eq(evaluated, design.to_step_file())
}
