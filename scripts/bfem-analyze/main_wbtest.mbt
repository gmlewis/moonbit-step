///|
test "parse_report_stderr extracts required and optional keys" {
  let stderr =
    #|some info line
    #|bfem:report:wire_width_mm=1.0
    #|bfem:report:area_mm2=1.0
    #|bfem:report:area_m2=1e-6
    #|bfem:report:helix_length_mm=15000
    #|bfem:report:helix_length_m=15
    #|bfem:report:rho_ohm_m=1.724e-8
    #|bfem:report:rdc_est_ohm=0.2586
    #|bfem:report:cage_length_mm=500
    #|bfem:report:cage_volume_mm3=500
    #|bfem:report:cage_segments=20
    #|bfem:report:cage_rdc_est_ohm=0.00862
    #|
  let r = parse_report_stderr(stderr)
  assert_true((r.helix_length_m - 15.0).abs() < 1.0e-12)
  assert_true((r.rdc_est_ohm - 0.2586).abs() < 1.0e-12)
  assert_eq(r.cage_segments, Some(20))
  assert_true(r.exit_length_mm is None)
}

///|
test "fmt_si formats across SI prefixes" {
  inspect(fmt_si(0.0, "F"), content="0 F")
  inspect(fmt_si(1.0e-3, "H"), content="1 mH")
  inspect(fmt_si(10000.0, "Hz"), content="10 kHz")
  inspect(fmt_si(253.303e-9, "F"), content="253.303 nF")
}

///|
test "format_sweep_results sorts by c_proxy desc then rdc asc" {
  let rows : Array[SweepRow] = [
    {
      num_pairs: 8,
      vert_turns: 10.0,
      wire_width: 1.0,
      wire_gap: 0.2,
      helix_length_m: 10.0,
      rdc_ohm: 0.2,
      c_proxy: 50000.0,
      cage_rdc_ohm: 0.01,
      exit_rdc_ohm: 0.005,
    },
    {
      num_pairs: 10,
      vert_turns: 15.0,
      wire_width: 1.0,
      wire_gap: 0.1,
      helix_length_m: 15.0,
      rdc_ohm: 0.3,
      c_proxy: 150000.0,
      cage_rdc_ohm: 0.01,
      exit_rdc_ohm: 0.005,
    },
  ]
  let lines = format_sweep_results(rows, 10)
  assert_eq(lines.length(), 5)
  assert_true(lines[3].contains("10"))
  assert_true(lines[4].contains("8"))
}
