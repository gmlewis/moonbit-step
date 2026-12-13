///|
/// Closed-form Goal Ratio parser and multi-topology gearbox recommender for
/// Gearbox Studio. Mirrors `moonbit-19-cad/components/stage-recommend.mbt`
/// directly against `gmlewis/step/components/*` parameter validators.

///|
priv struct GearboxRecommendation {
  kind : GearboxKind
  ratio : Double
  // Topology-specific solved tooth/lobe parameters
  sun_teeth : Int32
  planet_teeth : Int32
  planet_ring_teeth : Int32
  ring_diff : Int32
  planet_count : Int32
  lobes : Int32
  eccentricity_mm : Double
  flex_teeth : Int32
  tooth_diff : Int32
}

///|
fn GearboxRecommendation::label(self : GearboxRecommendation) -> String {
  "\{self.kind.display_name()} \{fmt1(self.ratio)}"
}

///|
fn gr_parse_number(part : StringView) -> Double? {
  Some(@string.parse_double(part.trim().to_owned()) catch { _ => return None })
}

///|
/// Parses a user-entered reduction ratio such as `85`, `85:1`, `1:85`, or
/// `100.5 : 1` (the larger side is the reduction). Returns `None` when not
/// a number or <= 1.
fn parse_goal_ratio(text : String) -> Double? {
  let parts = text.split(":").collect()
  let a = match gr_parse_number(parts[0]) {
    Some(v) => v
    None => return None
  }
  let mut ratio = a
  if parts.length() > 1 {
    let b = match gr_parse_number(parts[1]) {
      Some(v) => v
      None => return None
    }
    if a <= 0.0 || b <= 0.0 {
      return None
    }
    if a < b {
      ratio = b / a
    } else {
      ratio = a / b
    }
  }
  if ratio > 1.0 {
    Some(ratio)
  } else {
    None
  }
}

///|
fn gr_bracket(value : Double) -> Array[Int32] {
  let low = value.floor().to_int()
  let high = value.ceil().to_int()
  let low = if low < 1 { 1 } else { low }
  let high = if high < 1 { 1 } else { high }
  if low == high {
    [low]
  } else {
    [low, high]
  }
}

///|
fn gr_bracket_even(value : Double) -> Array[Int32] {
  let mut low = value.floor().to_int()
  let mut high = value.ceil().to_int()
  if low % 2 != 0 {
    low = low - 1
  }
  if high % 2 != 0 {
    high = high + 1
  }
  let low = if low < 2 { 2 } else { low }
  if low == high {
    [low]
  } else {
    [low, high]
  }
}

///|
fn gr_closeness(ratio : Double, goal : Double) -> Double {
  (ratio - goal).abs() / goal
}

///|
fn gr_tooth_size(rec : GearboxRecommendation) -> Int32 {
  match rec.kind {
    Planetary | Wolfrom => rec.sun_teeth + rec.planet_teeth
    SteppedPlanetary => rec.sun_teeth + rec.planet_teeth + rec.planet_ring_teeth
    Cycloidal => rec.lobes
    Harmonic | FlatHarmonic => rec.flex_teeth
  }
}

///|
fn gr_before(
  a : (GearboxRecommendation, Double),
  b : (GearboxRecommendation, Double),
) -> Bool {
  let (ra, ca) = a
  let (rb, cb) = b
  if (ca - cb).abs() > 1.0e-9 {
    ca < cb
  } else {
    gr_tooth_size(ra) < gr_tooth_size(rb)
  }
}

///|
fn make_rec(
  kind : GearboxKind,
  ratio : Double,
  sun_teeth~ : Int32 = 12,
  planet_teeth~ : Int32 = 18,
  planet_ring_teeth~ : Int32 = 10,
  ring_diff~ : Int32 = 3,
  planet_count~ : Int32 = 3,
  lobes~ : Int32 = 11,
  eccentricity_mm~ : Double = 1.5,
  flex_teeth~ : Int32 = 60,
  tooth_diff~ : Int32 = 2,
) -> GearboxRecommendation {
  {
    kind,
    ratio,
    sun_teeth,
    planet_teeth,
    planet_ring_teeth,
    ring_diff,
    planet_count,
    lobes,
    eccentricity_mm,
    flex_teeth,
    tooth_diff,
  }
}

///|
/// Finds single-stage gearbox configurations across all 6 topologies within
/// `±within` (default 10%) of `goal_ratio`, sorted closest-first and capped
/// at `max_per_kind` per topology.
fn recommend_gearboxes(
  state : StudioState,
  goal_ratio : Double,
  max_per_kind~ : Int32 = 5,
  within~ : Double = 0.1,
) -> Array[GearboxRecommendation] {
  if goal_ratio <= 1.0 || within < 0.0 {
    return []
  }
  let lo = goal_ratio * (1.0 - within)
  let hi = goal_ratio * (1.0 + within)
  let hits : Array[(GearboxRecommendation, Double)] = []
  let push_hit = fn(rec : GearboxRecommendation) {
    if rec.ratio >= lo && rec.ratio <= hi {
      hits.push((rec, gr_closeness(rec.ratio, goal_ratio)))
    }
  }

  // 1. Planetary: ratio = 1 + (zs + 2*zp) / zs => zp = zs * (goal - 2) / 2
  {
    let n = state.plan_planet_count
    for zs in 8..<=60 {
      for zp in gr_bracket(zs.to_double() * (goal_ratio - 2.0) / 2.0) {
        if zp < 8 || zp > 60 {
          continue
        }
        let zr = zs + 2 * zp
        let ratio = 1.0 + zr.to_double() / zs.to_double()
        if ratio < lo || ratio > hi {
          continue
        }
        if (zs + zr) % n != 0 {
          continue
        }
        if !@wolfrom.wolfrom_possible_planets(zs, zp, zr).contains(n) {
          continue
        }
        let ok = @planetary.HerringbonePlanetaryParams::new(
            module_mm=state.plan_module_mm,
            gear_length_mm=state.plan_gear_len_mm,
            num_elbows=state.num_elbows,
            sun_hole_radius_mm=safe_bore_radius(state.plan_module_mm, zs),
            planet_hole_radius_mm=safe_bore_radius(state.plan_module_mm, zp),
            sun_teeth=zs,
            planet_count=n,
            planet_teeth=zp,
            ring_teeth=zr,
          )
          is Ok(_)
        if ok {
          push_hit(
            make_rec(
              Planetary,
              ratio,
              sun_teeth=zs,
              planet_teeth=zp,
              planet_count=n,
            ),
          )
        }
      }
    }
  }

  // 2. Stepped Planetary: ratio = 1 + (zs + zp1 + zp2) * zp1 / (zs * zp2)
  {
    let n = state.step_planet_count
    for zs in 8..<=48 {
      for zp2 in [8, 10, 12, 14, 16, 20, 24, 30] {
        let small_sum = (zs + zp2).to_double()
        let disc = small_sum * small_sum +
          4.0 * zs.to_double() * zp2.to_double() * (goal_ratio - 1.0)
        if disc < 0.0 {
          continue
        }
        let large = (-small_sum + Double::sqrt(disc)) / 2.0
        for zp1 in gr_bracket(large) {
          if zp1 < 10 || zp1 > 60 {
            continue
          }
          if (zs + zp1) % n != 0 {
            continue
          }
          let zr = zs + zp1 + zp2
          let ratio = 1.0 + (zr * zp1).to_double() / (zs * zp2).to_double()
          if ratio < lo || ratio > hi {
            continue
          }
          let min_zp = if zp1 < zp2 { zp1 } else { zp2 }
          let ok = @stepped.SteppedPlanetaryParams::new(
              module_mm=state.step_module_mm,
              sun_teeth=zs,
              planet_sun_teeth=zp1,
              planet_ring_teeth=zp2,
              planet_count=n,
              num_elbows=state.num_elbows,
              sun_bore_radius_mm=safe_bore_radius(state.step_module_mm, zs),
              planet_bore_radius_mm=safe_bore_radius(
                state.step_module_mm,
                min_zp,
              ),
            )
            is Ok(_)
          if ok {
            push_hit(
              make_rec(
                SteppedPlanetary,
                ratio,
                sun_teeth=zs,
                planet_teeth=zp1,
                planet_ring_teeth=zp2,
                planet_count=n,
              ),
            )
          }
        }
      }
    }
  }

  // 3. Wolfrom (3K): ratio = (zs + zr1) * (zr1 + diff) / (zs * diff)
  {
    let n = state.wolf_planet_count
    for zs in 8..<=60 {
      for k in [-3, -2, -1, 1, 2, 3] {
        let diff = k * n
        let zs_d = zs.to_double()
        let d = diff.to_double()
        let disc = (zs_d + d) * (zs_d + d) + 4.0 * zs_d * d * (goal_ratio - 1.0)
        if disc < 0.0 {
          continue
        }
        let fixed = (-(zs_d + d) + Double::sqrt(disc)) / 2.0
        for zp in gr_bracket((fixed - zs_d) / 2.0) {
          if zp < 8 || zp > 48 {
            continue
          }
          let zr1 = zs + 2 * zp
          let zr2 = zr1 + diff
          let ratio = ((zs + zr1) * zr2).to_double() / (zs * diff).to_double()
          let abs_ratio = ratio.abs()
          if abs_ratio < lo || abs_ratio > hi {
            continue
          }
          let ok = @wolfrom.WolfromParams::new(
              module_mm=state.wolf_module_mm,
              sun_teeth=zs,
              planet_teeth=zp,
              ring_tooth_diff=diff,
              planet_count=n,
              num_elbows=state.num_elbows,
              sun_bore_radius_mm=safe_bore_radius(state.wolf_module_mm, zs),
              planet_bore_radius_mm=safe_bore_radius(state.wolf_module_mm, zp),
            )
            is Ok(_)
          if ok {
            push_hit(
              make_rec(
                Wolfrom,
                abs_ratio,
                sun_teeth=zs,
                planet_teeth=zp,
                ring_diff=diff,
                planet_count=n,
              ),
            )
          }
        }
      }
    }
  }

  // 4. Cycloidal: ratio = num_lobes
  {
    let r_pc = state.cyc_pin_circle_mm
    let out_pc = r_pc * 0.56
    let out_pin_r = (r_pc * 0.072).max(2.0)
    for lobes in gr_bracket(goal_ratio) {
      if lobes < 5 || lobes > 60 {
        continue
      }
      let ratio = lobes.to_double()
      if ratio < lo || ratio > hi {
        continue
      }
      let ecc = state.cyc_ecc_mm *
        (state.cyc_lobes + 1).to_double() /
        (lobes + 1).to_double()
      let ecc_bearing_r = (r_pc * 0.24)
        .max(6.0)
        .min(out_pc - out_pin_r - ecc - 2.0)
      let in_bore = (ecc_bearing_r * 0.45).max(2.5)
      let ok = @cycloidal.CycloidalParams::new(
          num_lobes=lobes,
          pin_circle_radius_mm=r_pc,
          ring_pin_radius_mm=state.cyc_ring_pin_mm,
          eccentricity_mm=ecc,
          num_disks=state.cyc_disks,
          output_pin_circle_radius_mm=out_pc,
          output_pin_radius_mm=out_pin_r,
          eccentric_bearing_outer_radius_mm=ecc_bearing_r,
          input_bore_radius_mm=in_bore,
        )
        is Ok(_)
      if ok {
        push_hit(make_rec(Cycloidal, ratio, lobes~, eccentricity_mm=ecc))
      }
    }
  }

  // 5. Cup Harmonic: ratio = flexspline_teeth / tooth_diff
  for diff in [2, 4, 6, 8] {
    for flex in gr_bracket_even(diff.to_double() * goal_ratio) {
      if flex < 30 || flex > 200 {
        continue
      }
      let ratio = flex.to_double() / diff.to_double()
      if ratio < lo || ratio > hi {
        continue
      }
      let ok = @harmonic.HarmonicParams::new(
          module_mm=state.harm_module_mm,
          flexspline_teeth=flex,
          tooth_diff=diff,
          gear_length_mm=state.harm_gear_len_mm,
          flex_wall_mm=state.harm_wall_mm,
        )
        is Ok(_)
      if ok {
        push_hit(make_rec(Harmonic, ratio, flex_teeth=flex, tooth_diff=diff))
      }
    }
  }

  // 6. Flat Harmonic: ratio = flexspline_teeth / tooth_diff
  for diff in [2, 4, 6, 8] {
    for flex in gr_bracket_even(diff.to_double() * goal_ratio) {
      if flex < 30 || flex > 200 {
        continue
      }
      let ratio = flex.to_double() / diff.to_double()
      if ratio < lo || ratio > hi {
        continue
      }
      let ok = @harmonic.FlatHarmonicParams::new(
          module_mm=state.fharm_module_mm,
          flexspline_teeth=flex,
          tooth_diff=diff,
          ring_length_mm=state.fharm_ring_len_mm,
          flex_wall_mm=state.fharm_wall_mm,
        )
        is Ok(_)
      if ok {
        push_hit(
          make_rec(FlatHarmonic, ratio, flex_teeth=flex, tooth_diff=diff),
        )
      }
    }
  }

  // Sort closest first, tie-breaking by smaller total tooth count.
  let ordered : Array[(GearboxRecommendation, Double)] = []
  for hit in hits {
    let mut at = ordered.length()
    while at > 0 && gr_before(hit, ordered[at - 1]) {
      at = at - 1
    }
    ordered.insert(at, hit)
  }

  let kinds : Array[GearboxKind] = []
  let counts : Array[Int32] = []
  let labels : Array[String] = []
  let out : Array[GearboxRecommendation] = []
  for item in ordered {
    let (rec, _) = item
    let mut idx = -1
    for i, k in kinds {
      if k == rec.kind {
        idx = i
      }
    }
    if idx < 0 {
      kinds.push(rec.kind)
      counts.push(0)
      idx = kinds.length() - 1
    }
    let label = rec.label()
    if counts[idx] < max_per_kind && !labels.contains(label) {
      counts[idx] = counts[idx] + 1
      labels.push(label)
      out.push(rec)
    }
  }
  out
}

///|
fn StudioState::refresh_recommendations(self : StudioState) -> Unit {
  match parse_goal_ratio(self.goal_text) {
    Some(goal) => self.recommendations = recommend_gearboxes(self, goal)
    None => self.recommendations = []
  }
}

///|
fn StudioState::apply_recommendation(
  self : StudioState,
  rec : GearboxRecommendation,
) -> Unit {
  self.kind = rec.kind
  match rec.kind {
    Planetary => {
      self.plan_sun_teeth = rec.sun_teeth
      self.plan_planet_teeth = rec.planet_teeth
      self.plan_planet_count = rec.planet_count
    }
    SteppedPlanetary => {
      self.step_sun_teeth = rec.sun_teeth
      self.step_p1_teeth = rec.planet_teeth
      self.step_p2_teeth = rec.planet_ring_teeth
      self.step_planet_count = rec.planet_count
    }
    Wolfrom => {
      self.wolf_sun_teeth = rec.sun_teeth
      self.wolf_planet_teeth = rec.planet_teeth
      self.wolf_ring_diff = rec.ring_diff
      self.wolf_planet_count = rec.planet_count
    }
    Cycloidal => {
      self.cyc_lobes = rec.lobes
      self.cyc_ecc_mm = rec.eccentricity_mm
    }
    Harmonic => {
      self.harm_flex_teeth = rec.flex_teeth
      self.harm_tooth_diff = rec.tooth_diff
    }
    FlatHarmonic => {
      self.fharm_flex_teeth = rec.flex_teeth
      self.fharm_tooth_diff = rec.tooth_diff
    }
  }
  self.status = "Loaded \{rec.label()} : 1"
}
