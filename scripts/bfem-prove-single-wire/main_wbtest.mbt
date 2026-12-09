///|
test "parse_args defaults and overrides" {
  match
    parse_args([
      "--numPairs", "8", "--vertTurns=12.5", "--nocage", "--tol-mm", "0.01",
    ]) {
    Ok(Some(opts)) => {
      assert_eq(opts.num_pairs, 8)
      assert_true((opts.vert_turns - 12.5).abs() < 1.0e-12)
      assert_true(opts.nocage)
      assert_true(!opts.nocoil)
      assert_true((opts.tol_mm - 0.01).abs() < 1.0e-12)
    }
    _ => fail("expected valid options")
  }
}

///|
test "build_export_args and build_verify_args" {
  let opts = { ..default_options(), nocage: true, }
  let export_args = build_export_args(opts, "/tmp/test.json")
  assert_true(export_args.contains("--nostep"))
  assert_true(export_args.contains("--export_conductor_network"))
  assert_true(export_args.contains("/tmp/test.json"))
  assert_true(export_args.contains("--nocage"))

  let verify_args = build_verify_args("/tmp/test.json", 0.001)
  inspect(verify_args[0], content="run")
  inspect(verify_args[1], content="scripts/bfem-verify-connectivity")
  inspect(verify_args[2], content="--")
  inspect(verify_args[3], content="/tmp/test.json")
}
