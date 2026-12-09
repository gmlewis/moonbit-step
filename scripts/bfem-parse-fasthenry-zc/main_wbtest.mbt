///|
test "floats_in_line extracts signed and scientific numbers" {
  let nums = floats_in_line("  1.25e-02  +3.4e-5j  -0.5  ")
  assert_eq(nums.length(), 3)
  assert_true((nums[0] - 0.0125).abs() < 1.0e-12)
  assert_true((nums[1] - 3.4e-5).abs() < 1.0e-12)
  assert_true((nums[2] + 0.5).abs() < 1.0e-12)
}

///|
test "parse_zpoints_from_text skips header and parses multiple frequencies" {
  let sample =
    #|Row 1: bfem_in_out 0 10823
    #|Impedance matrix for frequency = 1 1 x 1
    #| 0.25 6.283185307179586e-4j
    #|Impedance matrix for frequency = 1000 1 x 1
    #| 0.30 6.283185307179586e-1j
    #|
  let pts = parse_zpoints_from_text(sample)
  assert_eq(pts.length(), 2)
  assert_true((pts[0].f_hz - 1.0).abs() < 1.0e-12)
  assert_true((pts[0].r_ohm - 0.25).abs() < 1.0e-12)
  let lines = format_table(pts)
  assert_eq(lines.length(), 3)
  inspect(lines[0], content="f_Hz\tR_ohm\tX_ohm\tL_H")
  assert_true(lines[1].has_prefix("1\t0.25\t"))
}

///|
test "parse_zpoints_from_text errors on empty input" {
  let res = Some(parse_zpoints_from_text("Row 1: 0 10823\n")) catch {
    _ => None
  }
  assert_true(res is None)
}
