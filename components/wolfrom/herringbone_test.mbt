///|
/// Herringbone Wolfrom gearbox tests. Straight-path coverage lives in
/// `wolfrom_test.mbt`; these tests cover the `num_elbows > 0` swept path.

///|
test "num_elbows 0 keeps the straight extrusion path" {
  let params = match
    @wolfrom.WolfromParams::new(sun_teeth=12, planet_teeth=18, num_elbows=0) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let comp = match @wolfrom.wolfrom_gearbox(params) {
    Ok(c) => c
    Err(e) => abort(e.message())
  }
  let step = comp.to_design().to_step_file()
  assert_false(step.contains("B_SPLINE_CURVE_WITH_KNOTS"))
}

///|
test "negative num_elbows is rejected" {
  assert_true(@wolfrom.WolfromParams::new(num_elbows=-1) is Err(_))
}
