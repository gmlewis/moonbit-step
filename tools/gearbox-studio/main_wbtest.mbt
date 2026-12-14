///|
test "all 6 gearbox topologies build valid STEP, MBT, and SVG" {
  let state = StudioState::new()
  let kinds : Array[GearboxKind] = [
    Planetary,
    SteppedPlanetary,
    Wolfrom,
    Cycloidal,
    Harmonic,
    FlatHarmonic,
  ]
  for k in kinds {
    state.kind = k
    match state.build_step() {
      Ok(step_text) => {
        assert_true(step_text.contains("ISO-10303-21;"))
        assert_true(step_text.contains("END-ISO-10303-21;"))
      }
      Err(e) => fail("STEP build failed for \{k.display_name()}: \{e}")
    }
    let mbt = state.to_mbt_program()
    assert_true(mbt.contains("async fn main"))
    assert_true(mbt.contains("write_csg_step"))
    let svg = canvas_to_svg(state)
    assert_true(svg.contains("<svg"))
    assert_true(svg.contains("</svg>"))
  }
}

///|
test "num_elbows propagates to straight and herringbone gearboxes" {
  let state = StudioState::new()
  state.num_elbows = 0
  for k in [GearboxKind::Planetary, SteppedPlanetary, Wolfrom] {
    state.kind = k
    assert_true(state.build_step() is Ok(_))
    assert_true(state.to_mbt_program().contains("num_elbows=0"))
  }
  state.num_elbows = 4
  for k in [GearboxKind::Planetary, SteppedPlanetary, Wolfrom] {
    state.kind = k
    assert_true(state.build_step() is Ok(_))
    assert_true(state.to_mbt_program().contains("num_elbows=4"))
  }
}

///|
test "fit_planets finds valid assembly counts for 2..=6 planets" {
  for n in 2..<=6 {
    let (zs, zp) = fit_planets(12, 18, n)
    let zr = zs + 2 * zp
    assert_true(@wolfrom.wolfrom_possible_planets(zs, zp, zr).contains(n))
  }
}

///|
test "fit_stepped_planets finds valid counts for 2..=6 planets" {
  let state = StudioState::new()
  for n in 2..<=6 {
    let (zs, zp1) = fit_stepped_planets(state, n)
    assert_eq((zs + zp1) % n, 0)
  }
}

///|
test "parse_goal_ratio handles plain numbers, N:1, 1:N, and invalid input" {
  assert_true(parse_goal_ratio("85") == Some(85.0))
  assert_true(parse_goal_ratio("85:1") == Some(85.0))
  assert_true(parse_goal_ratio("1:85") == Some(85.0))
  assert_true(parse_goal_ratio("30.5 : 1") == Some(30.5))
  assert_true(parse_goal_ratio("0.5") == None)
  assert_true(parse_goal_ratio("1") == None)
  assert_true(parse_goal_ratio("invalid") == None)
}

///|
test "recommend_gearboxes finds accurate candidates and applies cleanly" {
  let state = StudioState::new()
  let at_85 = recommend_gearboxes(state, 85.0)
  assert_true(at_85.length() > 0)
  assert_true(at_85.any(fn(r) { r.label() == "Wolfrom 85.0" }))

  let at_30 = recommend_gearboxes(state, 30.0)
  assert_true(at_30.any(fn(r) { r.kind == GearboxKind::Harmonic }))
  assert_true(at_30.any(fn(r) { r.kind == GearboxKind::FlatHarmonic }))

  let at_11 = recommend_gearboxes(state, 11.0)
  assert_true(at_11.any(fn(r) { r.kind == GearboxKind::Cycloidal }))

  for rec in at_85 {
    state.apply_recommendation(rec)
    assert_true(state.build_component() is Ok(_))
  }
}
