///|
test "parse_args defaults and flags" {
  let opts = match
    parse_args([
      "manage_examples", "12", "--validate", "--no-mesh", "--gmsh", "--planarity-tol",
      "0.05", "--render", "--readme",
    ]) {
    Ok(o) => o
    Err(e) => abort("unexpected error: \{e}")
  }
  assert_eq(opts.target, "12")
  assert_true(opts.validate)
  assert_true(opts.no_mesh)
  assert_true(opts.gmsh)
  assert_eq(opts.planarity_tol, "0.05")
  assert_true(opts.render)
  assert_true(opts.readme)
  assert_false(opts.bpy)
  assert_false(opts.blend)
}

///|
test "zfill2 and old preview filter" {
  assert_eq(zfill2("3"), "03")
  assert_eq(zfill2("12"), "12")
  assert_true(is_old_multi_view_preview("preview-1-iso.png"))
  assert_false(is_old_multi_view_preview("preview-1.png"))
  assert_false(is_old_multi_view_preview("other-1-2.png"))
}

///|
test "build_validate_args invokes moon run scripts/validate_step" {
  let args = build_validate_args("/tmp/a.step", false, true, "0.02")
  assert_eq(args, [
    "run", "scripts/validate_step", "--", "--no-mesh", "--gmsh", "--planarity-tol",
    "0.02", "/tmp/a.step",
  ])
}

///|
test "format_readme_update preserves header before marker" {
  let existing = "# Example 38\n\nPlanetary gears.\n\n---\nold stuff\n"
  let variants : Array[VariantData] = [
    { config: ["--numTeeth", "12"], preview: Some("preview-1.png"), },
    { config: [], preview: None, },
  ]
  let updated = format_readme_update(existing, "38-planetary-gears", variants)
  assert_true(updated.has_prefix("# Example 38\n\nPlanetary gears.\n\n---\n"))
  assert_true(updated.contains("### Variant 1"))
  assert_true(
    updated.contains("Command line: `./run-example.sh 38 --numTeeth 12`"),
  )
  assert_true(updated.contains("![](preview-1.png)"))
  assert_true(updated.contains("### Variant 2"))
  assert_true(updated.contains("_[Render Failed]_"))
  assert_false(updated.contains("old stuff"))
}
