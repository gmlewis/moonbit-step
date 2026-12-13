///|
test "default StudioState produces valid WolfromParams and layout" {
  let state = StudioState::new()
  let params = match state.to_params() {
    Ok(p) => p
    Err(msg) => fail("default StudioState failed: " + msg)
  }
  let lay = @wolfrom.wolfrom_layout(params)
  assert_true(lay.reduction_ratio > 10.0)
  assert_eq(lay.fixed_ring_teeth, 48)
  assert_eq(lay.output_ring_teeth, 51)
}

///|
test "StudioState supports 2 through 6 planets via select_planet_count" {
  let state = StudioState::new()
  for n in 2..<=6 {
    state.select_planet_count(n)
    assert_eq(state.planet_count, n)
    assert_eq(state.ring_tooth_diff % n, 0)
    match state.to_params() {
      Ok(_) => ()
      Err(msg) => fail("planet count \{n} failed: " + msg)
    }
  }
}

///|
test "all presets produce valid WolfromParams" {
  let state = StudioState::new()
  state.apply_preset("3P", 1.5, 12, 18, 3, 3, 6.0)
  assert_true(state.to_params() is Ok(_))
  state.apply_preset("4P", 1.2, 16, 12, 4, 4, 5.0)
  assert_true(state.to_params() is Ok(_))
  state.apply_preset("6P", 1.0, 24, 12, 6, 6, 5.0)
  assert_true(state.to_params() is Ok(_))
}

///|
test "number of elbows reaches WolfromParams and the generated program" {
  let state = StudioState::new()
  assert_eq(state.num_elbows, 4)
  assert_eq(state.to_params().unwrap().num_elbows, 4)
  let params = state.to_params().unwrap()
  assert_true(state.to_mbt_program(params).contains("num_elbows=4"))
  state.num_elbows = 0
  assert_eq(state.to_params().unwrap().num_elbows, 0)
}
