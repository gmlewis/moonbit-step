///|
test "f0_hz and required_c_f roundtrip" {
  let l_h = 1.0e-3
  let target = 10000.0
  let c_req = required_c_f(l_h, target)
  let f0 = f0_hz({ l_h, c_f: c_req, })
  assert_true((f0 - target).abs() < 1.0e-6)
}

///|
test "fmt_g matches python %.6g" {
  inspect(fmt_g(0.0, 6), content="0")
  inspect(fmt_g(10000.0, 6), content="10000")
  inspect(fmt_g(0.00012, 6), content="0.00012")
  inspect(fmt_g(8.0e-10, 6), content="8e-10")
  inspect(fmt_g(513630.0, 6), content="513630")
  inspect(fmt_g(1234567.0, 6), content="1.23457e+06")
}

///|
test "parse_args and run_resonance" {
  match parse_args(["--L-uH", "120", "--C-pF", "800"]) {
    Ok(Some(opts)) => {
      let (lines, err) = run_resonance(opts)
      assert_true(err is None)
      assert_eq(lines.length(), 3)
      inspect(lines[0], content="L = 0.00012 H")
      inspect(lines[1], content="C = 8e-10 F")
      inspect(lines[2], content="f0 = 513670 Hz")
    }
    _ => fail("expected valid options")
  }
}

///|
test "parse_args rejects missing L and mutually exclusive L" {
  assert_true(parse_args(["--C-pF", "100"]) is Err(_))
  assert_true(parse_args(["--L-h", "1", "--L-mH", "1"]) is Err(_))
}

///|
test "run_resonance errors when neither C nor target-f0 given" {
  match parse_args(["--L-mH", "1.0"]) {
    Ok(Some(opts)) => {
      let (lines, err) = run_resonance(opts)
      assert_eq(lines.length(), 1)
      assert_true(err is Some(_))
    }
    _ => fail("expected valid options")
  }
}
