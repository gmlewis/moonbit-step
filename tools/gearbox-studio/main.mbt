///|
/// Gearbox Studio — native GPU-rendered interactive designer for all 6 coaxial
/// gearbox topologies in `gmlewis/step/components/*` (Planetary, Stepped
/// Planetary, Wolfrom 3K, Cycloidal, Cup Harmonic, Flat Harmonic), featuring
/// live kinematic animation, closed-form Goal Ratio search, and direct
/// ISO 10303-21 STEP, OrcaSlicer-ready 3MF, and standalone MoonBit export.

///|
const ANIM_TIMER_ID : Int64 = 101L

///|
/// Repeated 5 Hz layout tick. It repaints while the animation is paused so the
/// canvas picks up new window bounds after a resize.
const LAYOUT_TIMER_ID : Int64 = 108L

///|
const CANVAS_BOX_ID : String = "gearbox-canvas-box"

///|
const SAVE_STEP_ID : Int64 = 202L

///|
const SAVE_3MF_ID : Int64 = 203L

///|
const SAVE_MBT_ID : Int64 = 204L

///|
fn section_header(title : String) -> @gpui.Node {
  @gpui.text_view(title).text_size(10).text_color("#64748b").font_weight(700)
}

///|
fn pill_button(
  label : String,
  active : Bool,
  on_click : () -> Unit,
  grow~ : Bool = false,
) -> @gpui.Node {
  let bg = if active { "#2563eb" } else { "#1e293b" }
  let hover = if active { "#1d4ed8" } else { "#334155" }
  let border_c = if active { "#60a5fa" } else { "#334155" }
  let text_c = if active { "#ffffff" } else { "#cbd5e1" }
  let node = @gpui.div()
    .flex_row()
    .px(9)
    .py(5)
    .rounded(7)
    .bg(bg)
    .hover_bg(hover)
    .border(1, border_c)
    .items_center()
    .justify_center()
    .cursor_pointer()
    .on_click(fn(_) { on_click() })
    .child(@gpui.text(label).text_size(11).text_color(text_c).font_weight(600))
  if grow {
    node.grow(1.0)
  } else {
    node
  }
}

///|
fn step_btn(label : String, on_click : () -> Unit) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .w(26)
  .h(24)
  .rounded(6)
  .bg("#1e293b")
  .hover_bg("#334155")
  .border(1, "#334155")
  .items_center()
  .justify_center()
  .cursor_pointer()
  .on_click(fn(_) { on_click() })
  .child(@gpui.text(label).text_size(13).text_color("#e2e8f0").font_weight(700))
}

///|
fn stepper_row(
  label : String,
  value : String,
  on_dec : () -> Unit,
  on_inc : () -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .w_full()
  .py(3)
  .items_center()
  .justify_between()
  .child(@gpui.text_view(label).text_size(12).text_color("#cbd5e1"))
  .child(
    @gpui.div()
    .flex_row()
    .gap(5)
    .items_center()
    .child(step_btn("−", on_dec))
    .child(
      @gpui.div()
      .flex_row()
      .w(54)
      .items_center()
      .justify_center()
      .child(
        @gpui.text_view(value)
        .text_size(12)
        .text_color("#f8fafc")
        .font_weight(600),
      ),
    )
    .child(step_btn("+", on_inc)),
  )
}

///|
fn metric_row(
  label : String,
  value : String,
  color~ : String = "#e2e8f0",
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .w_full()
  .py(2)
  .items_center()
  .justify_between()
  .child(@gpui.text_view(label).text_size(11).text_color("#94a3b8"))
  .child(
    @gpui.text_view(value).text_size(11).text_color(color).font_weight(600),
  )
}

///|
fn planet_count_bar(
  current : Int32,
  valid_counts : Array[Int32],
  on_select : (Int32) -> Unit,
) -> @gpui.Node {
  let pills = @gpui.div().flex_row().gap(4).items_center()
  for n in 2..<=6 {
    let active = n == current
    let valid = valid_counts.contains(n)
    let bg = if active {
      "#2563eb"
    } else if valid {
      "#1e293b"
    } else {
      "#0f172a"
    }
    let border_c = if active {
      "#60a5fa"
    } else if valid {
      "#475569"
    } else {
      "#1e293b"
    }
    let text_c = if active {
      "#ffffff"
    } else if valid {
      "#e2e8f0"
    } else {
      "#64748b"
    }
    pills.child(
      @gpui.div()
      .flex_row()
      .w(26)
      .h(24)
      .rounded(6)
      .bg(bg)
      .hover_bg(if active { "#1d4ed8" } else { "#334155" })
      .border(1, border_c)
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) { on_select(n) })
      .child(
        @gpui.text(n.to_string())
        .text_size(11)
        .text_color(text_c)
        .font_weight(600),
      ),
    )
    |> ignore
  }
  @gpui.div()
  .flex_row()
  .w_full()
  .py(3)
  .items_center()
  .justify_between()
  .child(@gpui.text_view("Planets").text_size(12).text_color("#cbd5e1"))
  .child(pills)
}

///|
fn goal_button(state : StudioState) -> @gpui.Node {
  pill_button("Enter Goal Ratio…", false, fn() {
    state.refresh_recommendations()
    @gpui.open_window(
      @gpui.RunOptions::new()
      .title("Goal Ratio")
      .size(720, 520)
      .min_size(480, 320)
      .kind(@gpui.WindowKind::Dialog)
      .tag("goal"),
    )
  })
}

///|
fn render_goal_window(state : StudioState) -> @gpui.Node {
  let hint = match parse_goal_ratio(state.goal_text) {
    Some(_) =>
      if state.recommendations.is_empty() {
        "No single-stage gearbox topology comes within 10% of that ratio."
      } else {
        "Click a button to load its topology and tooth/lobe counts."
      }
    None => "Enter a reduction ratio such as 85, 30:1, or 1:100."
  }
  let buttons = @gpui.div().flex_row().flex_wrap().gap(5).w_full()
  let current = state.current_ratio().abs()
  for rec in state.recommendations {
    let loaded = rec.kind == state.kind && (current - rec.ratio).abs() < 0.05
    buttons.child(
      pill_button(rec.label(), loaded, fn() {
        state.apply_recommendation(rec)
        @gpui.close_window()
      }),
    )
    |> ignore
  }
  @gpui.div()
  .flex_col()
  .w_full()
  .h_full()
  .bg("#0f172a")
  .gap(10)
  .p(16)
  .child(section_header("GOAL RATIO"))
  .child(
    @gpui.input(
      state.goal_text,
      "85 or 85:1",
      on_change=Some(fn(event) {
        state.goal_text = event.value
        state.refresh_recommendations()
      }),
    )
    .px(11)
    .py(7)
    .bg("#0b1220")
    .border(1, "#334155")
    .rounded(8),
  )
  .child(@gpui.text_view(hint).text_size(11).text_color("#94a3b8"))
  .child(buttons)
  .child(pill_button("Cancel", false, fn() { @gpui.close_window() }))
}

///|
fn render_elbows_row(state : StudioState) -> @gpui.Node {
  if !state.kind.supports_elbows() {
    return @gpui.div()
  }
  let label = if state.num_elbows == 0 {
    "0 (straight)"
  } else {
    state.num_elbows.to_string()
  }
  stepper_row(
    "Number of elbows",
    label,
    fn() { if state.num_elbows > 0 { state.num_elbows = state.num_elbows - 1 } },
    fn() {
      if state.num_elbows < 10 {
        state.num_elbows = state.num_elbows + 1
      }
    },
  )
}

///|
fn render_params_section(state : StudioState) -> @gpui.Node {
  let box = @gpui.div().flex_col().w_full().gap(1)
  match state.kind {
    Planetary => {
      let zr = state.plan_sun_teeth + 2 * state.plan_planet_teeth
      let valid = @wolfrom.wolfrom_possible_planets(
        state.plan_sun_teeth,
        state.plan_planet_teeth,
        zr,
      )
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.plan_module_mm),
          fn() {
            if state.plan_module_mm > 0.65 {
              state.plan_module_mm = (state.plan_module_mm - 0.1).max(0.6)
            }
          },
          fn() {
            if state.plan_module_mm < 3.5 {
              state.plan_module_mm = state.plan_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.plan_sun_teeth.to_string(),
          fn() {
            if state.plan_sun_teeth > 8 {
              state.plan_sun_teeth = state.plan_sun_teeth - 1
            }
          },
          fn() {
            if state.plan_sun_teeth < 48 {
              state.plan_sun_teeth = state.plan_sun_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Teeth (Zp)",
          state.plan_planet_teeth.to_string(),
          fn() {
            if state.plan_planet_teeth > 8 {
              state.plan_planet_teeth = state.plan_planet_teeth - 1
            }
          },
          fn() {
            if state.plan_planet_teeth < 40 {
              state.plan_planet_teeth = state.plan_planet_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Gear Length (mm)",
          fmt1(state.plan_gear_len_mm),
          fn() {
            if state.plan_gear_len_mm > 6.0 {
              state.plan_gear_len_mm = state.plan_gear_len_mm - 1.0
            }
          },
          fn() {
            if state.plan_gear_len_mm < 24.0 {
              state.plan_gear_len_mm = state.plan_gear_len_mm + 1.0
            }
          },
        ),
      )
      .child(
        planet_count_bar(state.plan_planet_count, valid, fn(n) {
          state.plan_planet_count = n
          let zr_now = state.plan_sun_teeth + 2 * state.plan_planet_teeth
          if !@wolfrom.wolfrom_possible_planets(
              state.plan_sun_teeth,
              state.plan_planet_teeth,
              zr_now,
            ).contains(n) {
            let (zs, zp) = fit_planets(
              state.plan_sun_teeth,
              state.plan_planet_teeth,
              n,
            )
            state.plan_sun_teeth = zs
            state.plan_planet_teeth = zp
            state.status = "Auto-fitted Zs=\{zs}, Zp=\{zp} for \{n} planets"
          }
        }),
      )
      |> ignore
    }
    SteppedPlanetary => {
      let valid : Array[Int32] = []
      for n in 2..<=6 {
        if (state.step_sun_teeth + state.step_p1_teeth) % n == 0 {
          valid.push(n)
        }
      }
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.step_module_mm),
          fn() {
            if state.step_module_mm > 0.65 {
              state.step_module_mm = (state.step_module_mm - 0.1).max(0.6)
            }
          },
          fn() {
            if state.step_module_mm < 3.0 {
              state.step_module_mm = state.step_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.step_sun_teeth.to_string(),
          fn() {
            if state.step_sun_teeth > 8 {
              state.step_sun_teeth = state.step_sun_teeth - 1
            }
          },
          fn() {
            if state.step_sun_teeth < 36 {
              state.step_sun_teeth = state.step_sun_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Tier-1 Planet (Zp1)",
          state.step_p1_teeth.to_string(),
          fn() {
            if state.step_p1_teeth > 10 {
              state.step_p1_teeth = state.step_p1_teeth - 1
            }
          },
          fn() {
            if state.step_p1_teeth < 36 {
              state.step_p1_teeth = state.step_p1_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Tier-2 Planet (Zp2)",
          state.step_p2_teeth.to_string(),
          fn() {
            if state.step_p2_teeth > 8 {
              state.step_p2_teeth = state.step_p2_teeth - 1
            }
          },
          fn() {
            if state.step_p2_teeth < 30 {
              state.step_p2_teeth = state.step_p2_teeth + 1
            }
          },
        ),
      )
      .child(
        planet_count_bar(state.step_planet_count, valid, fn(n) {
          state.step_planet_count = n
          if (state.step_sun_teeth + state.step_p1_teeth) % n != 0 {
            let (zs, zp1) = fit_stepped_planets(state, n)
            state.step_sun_teeth = zs
            state.step_p1_teeth = zp1
            state.status = "Auto-fitted Zs=\{zs}, Zp1=\{zp1} for \{n} planets"
          }
        }),
      )
      |> ignore
    }
    Wolfrom => {
      let zr1 = state.wolf_sun_teeth + 2 * state.wolf_planet_teeth
      let valid = @wolfrom.wolfrom_possible_planets(
        state.wolf_sun_teeth,
        state.wolf_planet_teeth,
        zr1,
      )
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.wolf_module_mm),
          fn() {
            if state.wolf_module_mm > 0.65 {
              state.wolf_module_mm = (state.wolf_module_mm - 0.1).max(0.6)
            }
          },
          fn() {
            if state.wolf_module_mm < 3.0 {
              state.wolf_module_mm = state.wolf_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.wolf_sun_teeth.to_string(),
          fn() {
            if state.wolf_sun_teeth > 8 {
              state.wolf_sun_teeth = state.wolf_sun_teeth - 1
            }
          },
          fn() {
            if state.wolf_sun_teeth < 48 {
              state.wolf_sun_teeth = state.wolf_sun_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Teeth (Zp)",
          state.wolf_planet_teeth.to_string(),
          fn() {
            if state.wolf_planet_teeth > 8 {
              state.wolf_planet_teeth = state.wolf_planet_teeth - 1
            }
          },
          fn() {
            if state.wolf_planet_teeth < 36 {
              state.wolf_planet_teeth = state.wolf_planet_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Ring Diff (dZr)",
          state.wolf_ring_diff.to_string(),
          fn() {
            let n = state.wolf_planet_count
            let next = state.wolf_ring_diff - n
            let next2 = if next == 0 { -n } else { next }
            if next2 >= -3 * n {
              state.wolf_ring_diff = next2
            }
          },
          fn() {
            let n = state.wolf_planet_count
            let next = state.wolf_ring_diff + n
            let next2 = if next == 0 { n } else { next }
            if next2 <= 3 * n {
              state.wolf_ring_diff = next2
            }
          },
        ),
      )
      .child(
        planet_count_bar(state.wolf_planet_count, valid, fn(n) {
          state.wolf_planet_count = n
          if state.wolf_ring_diff % n != 0 {
            state.wolf_ring_diff = if state.wolf_ring_diff < 0 { -n } else { n }
          }
          let zr1_now = state.wolf_sun_teeth + 2 * state.wolf_planet_teeth
          if !@wolfrom.wolfrom_possible_planets(
              state.wolf_sun_teeth,
              state.wolf_planet_teeth,
              zr1_now,
            ).contains(n) {
            let (zs, zp) = fit_planets(
              state.wolf_sun_teeth,
              state.wolf_planet_teeth,
              n,
            )
            state.wolf_sun_teeth = zs
            state.wolf_planet_teeth = zp
            state.status = "Auto-fitted Zs=\{zs}, Zp=\{zp} for \{n} planets"
          }
        }),
      )
      |> ignore
    }
    Cycloidal =>
      box
      .child(
        stepper_row(
          "Lobes (Ratio N)",
          state.cyc_lobes.to_string(),
          fn() {
            if state.cyc_lobes > 5 {
              state.cyc_lobes = state.cyc_lobes - 1
            }
          },
          fn() {
            if state.cyc_lobes < 29 {
              state.cyc_lobes = state.cyc_lobes + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Pin Circle R (mm)",
          fmt1(state.cyc_pin_circle_mm),
          fn() {
            if state.cyc_pin_circle_mm > 22.0 {
              state.cyc_pin_circle_mm = state.cyc_pin_circle_mm - 2.0
            }
          },
          fn() {
            if state.cyc_pin_circle_mm < 64.0 {
              state.cyc_pin_circle_mm = state.cyc_pin_circle_mm + 2.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Eccentricity (mm)",
          fmt2(state.cyc_ecc_mm),
          fn() {
            if state.cyc_ecc_mm > 0.55 {
              state.cyc_ecc_mm = (state.cyc_ecc_mm - 0.1).max(0.5)
            }
          },
          fn() {
            if state.cyc_ecc_mm < 3.5 {
              state.cyc_ecc_mm = state.cyc_ecc_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Ring Pin R (mm)",
          fmt1(state.cyc_ring_pin_mm),
          fn() {
            if state.cyc_ring_pin_mm > 1.5 {
              state.cyc_ring_pin_mm = state.cyc_ring_pin_mm - 0.5
            }
          },
          fn() {
            if state.cyc_ring_pin_mm < 6.0 {
              state.cyc_ring_pin_mm = state.cyc_ring_pin_mm + 0.5
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Disks",
          state.cyc_disks.to_string(),
          fn() { state.cyc_disks = 1 },
          fn() { state.cyc_disks = 2 },
        ),
      )
      |> ignore
    Harmonic =>
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.harm_module_mm),
          fn() {
            if state.harm_module_mm > 0.45 {
              state.harm_module_mm = (state.harm_module_mm - 0.1).max(0.4)
            }
          },
          fn() {
            if state.harm_module_mm < 2.0 {
              state.harm_module_mm = state.harm_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flexspline Teeth",
          state.harm_flex_teeth.to_string(),
          fn() {
            if state.harm_flex_teeth > 36 {
              state.harm_flex_teeth = state.harm_flex_teeth - 2
            }
          },
          fn() {
            if state.harm_flex_teeth < 120 {
              state.harm_flex_teeth = state.harm_flex_teeth + 2
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Tooth Diff (dZ)",
          state.harm_tooth_diff.to_string(),
          fn() { state.harm_tooth_diff = 2 },
          fn() { state.harm_tooth_diff = 4 },
        ),
      )
      .child(
        stepper_row(
          "Gear Width (mm)",
          fmt1(state.harm_gear_len_mm),
          fn() {
            if state.harm_gear_len_mm > 6.0 {
              state.harm_gear_len_mm = state.harm_gear_len_mm - 1.0
            }
          },
          fn() {
            if state.harm_gear_len_mm < 24.0 {
              state.harm_gear_len_mm = state.harm_gear_len_mm + 1.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flex Wall (mm)",
          fmt1(state.harm_wall_mm),
          fn() {
            if state.harm_wall_mm > 0.7 {
              state.harm_wall_mm = state.harm_wall_mm - 0.2
            }
          },
          fn() {
            if state.harm_wall_mm < 3.0 {
              state.harm_wall_mm = state.harm_wall_mm + 0.2
            }
          },
        ),
      )
      |> ignore
    FlatHarmonic =>
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.fharm_module_mm),
          fn() {
            if state.fharm_module_mm > 0.45 {
              state.fharm_module_mm = (state.fharm_module_mm - 0.1).max(0.4)
            }
          },
          fn() {
            if state.fharm_module_mm < 2.0 {
              state.fharm_module_mm = state.fharm_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flexspline Teeth",
          state.fharm_flex_teeth.to_string(),
          fn() {
            if state.fharm_flex_teeth > 36 {
              state.fharm_flex_teeth = state.fharm_flex_teeth - 2
            }
          },
          fn() {
            if state.fharm_flex_teeth < 120 {
              state.fharm_flex_teeth = state.fharm_flex_teeth + 2
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Tooth Diff (dZ)",
          state.fharm_tooth_diff.to_string(),
          fn() { state.fharm_tooth_diff = 2 },
          fn() { state.fharm_tooth_diff = 4 },
        ),
      )
      .child(
        stepper_row(
          "Ring Length (mm)",
          fmt1(state.fharm_ring_len_mm),
          fn() {
            if state.fharm_ring_len_mm > 6.0 {
              state.fharm_ring_len_mm = state.fharm_ring_len_mm - 1.0
            }
          },
          fn() {
            if state.fharm_ring_len_mm < 22.0 {
              state.fharm_ring_len_mm = state.fharm_ring_len_mm + 1.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flex Wall (mm)",
          fmt1(state.fharm_wall_mm),
          fn() {
            if state.fharm_wall_mm > 0.7 {
              state.fharm_wall_mm = state.fharm_wall_mm - 0.2
            }
          },
          fn() {
            if state.fharm_wall_mm < 3.0 {
              state.fharm_wall_mm = state.fharm_wall_mm + 0.2
            }
          },
        ),
      )
      |> ignore
  }
  box
}

///|
fn render_telemetry_card(state : StudioState) -> @gpui.Node {
  let card = @gpui.div()
    .flex_col()
    .w_full()
    .p(10)
    .rounded(10)
    .bg("#0b1220")
    .border(1, "#1e293b")
    .gap(1)
  let is_pip = state.kind.supports_elbows() && state.num_elbows > 0
  let build_style = if is_pip { "Print-in-Place" } else { "Axially Assembled" }
  let build_color = if is_pip { "#fbbf24" } else { "#4ade80" }
  match state.kind {
    Planetary =>
      match state.planetary_params() {
        Ok(p) => {
          let lay = @planetary.herringbone_planetary_layout(p)
          card
          .child(
            metric_row(
              "Reduction Ratio",
              "\{fmt2(state.current_ratio())} : 1",
              color="#38bdf8",
            ),
          )
          .child(metric_row("Ring Teeth (Zr)", lay.ring_teeth.to_string()))
          .child(
            metric_row("Center Distance", "\{fmt2(lay.center_distance_mm)} mm"),
          )
          .child(
            metric_row(
              "Outer Diameter",
              "\{fmt1(lay.ring_outer_radius_mm * 2.0)} mm",
            ),
          )
          .child(metric_row("Gear Length", "\{fmt1(lay.gear_length_mm)} mm"))
          .child(metric_row("Build Style", build_style, color=build_color))
          |> ignore
        }
        Err(e) =>
          card.child(
            @gpui.text_view("Invalid: " + e.to_string())
            .text_size(11)
            .text_color("#f87171"),
          )
          |> ignore
      }
    SteppedPlanetary =>
      match state.stepped_params() {
        Ok(p) => {
          let lay = @stepped.stepped_planetary_layout(p)
          card
          .child(
            metric_row(
              "Reduction Ratio",
              "\{fmt2(lay.signed_reduction)} : 1",
              color="#38bdf8",
            ),
          )
          .child(metric_row("Ring Teeth (Zr)", lay.ring_teeth.to_string()))
          .child(
            metric_row("Center Distance", "\{fmt2(lay.center_distance_mm)} mm"),
          )
          .child(
            metric_row(
              "Outer Diameter",
              "\{fmt1(lay.ring_outer_radius_mm * 2.0)} mm",
            ),
          )
          .child(metric_row("Total Length", "\{fmt1(lay.total_length_mm)} mm"))
          .child(metric_row("Build Style", build_style, color=build_color))
          |> ignore
        }
        Err(e) =>
          card.child(
            @gpui.text_view("Invalid: " + e.to_string())
            .text_size(11)
            .text_color("#f87171"),
          )
          |> ignore
      }
    Wolfrom =>
      match state.wolfrom_params() {
        Ok(p) => {
          let lay = @wolfrom.wolfrom_layout(p)
          let (_, uniq_msg) = @wolfrom.wolfrom_planet_uniqueness(
            p.sun_teeth,
            p.planet_teeth,
            lay.fixed_ring_teeth,
            lay.output_ring_teeth,
            p.planet_count,
          )
          card
          .child(
            metric_row(
              "Reduction Ratio",
              "\{fmt2(lay.signed_reduction)} : 1",
              color="#38bdf8",
            ),
          )
          .child(
            metric_row(
              "Fixed / Out Ring",
              "\{lay.fixed_ring_teeth} / \{lay.output_ring_teeth} T",
            ),
          )
          .child(
            metric_row(
              "Output Module (m2)",
              "\{fmt3(lay.output_ring_module_mm)} mm",
            ),
          )
          .child(
            metric_row(
              "Outer Diameter",
              "\{fmt1(lay.ring_outer_radius_mm * 2.0)} mm",
            ),
          )
          .child(metric_row("Total Length", "\{fmt1(lay.total_length_mm)} mm"))
          .child(metric_row("Build Style", build_style, color=build_color))
          .child(@gpui.text_view(uniq_msg).text_size(10).text_color("#94a3b8"))
          |> ignore
        }
        Err(e) =>
          card.child(
            @gpui.text_view("Invalid: " + e.to_string())
            .text_size(11)
            .text_color("#f87171"),
          )
          |> ignore
      }
    Cycloidal =>
      match state.cycloidal_params() {
        Ok(p) => {
          let lay = @cycloidal.cycloidal_layout(p)
          card
          .child(
            metric_row(
              "Reduction Ratio",
              "\{fmt2(lay.signed_reduction)} : 1",
              color="#38bdf8",
            ),
          )
          .child(metric_row("Ring Pins", lay.ring_pin_count.to_string()))
          .child(
            metric_row(
              "Outer Diameter",
              "\{fmt1(lay.ring_outer_radius_mm * 2.0)} mm",
            ),
          )
          .child(metric_row("Stack Length", "\{fmt1(lay.stack_length_mm)} mm"))
          .child(metric_row("Build Style", build_style, color=build_color))
          |> ignore
        }
        Err(e) =>
          card.child(
            @gpui.text_view("Invalid: " + e.to_string())
            .text_size(11)
            .text_color("#f87171"),
          )
          |> ignore
      }
    Harmonic =>
      match state.harmonic_params() {
        Ok(p) => {
          let lay = @harmonic.harmonic_layout(p)
          card
          .child(
            metric_row(
              "Reduction Ratio",
              "\{fmt2(lay.signed_reduction)} : 1",
              color="#38bdf8",
            ),
          )
          .child(
            metric_row("Circular Spline", "\{lay.circular_spline_teeth} T"),
          )
          .child(
            metric_row(
              "Radial Deflection",
              "\{fmt2(lay.radial_deflection_mm)} mm",
            ),
          )
          .child(
            metric_row(
              "Outer Diameter",
              "\{fmt1(lay.circ_outer_radius_mm * 2.0)} mm",
            ),
          )
          .child(metric_row("Total Length", "\{fmt1(lay.total_length_mm)} mm"))
          .child(metric_row("Build Style", build_style, color=build_color))
          |> ignore
        }
        Err(e) =>
          card.child(
            @gpui.text_view("Invalid: " + e.to_string())
            .text_size(11)
            .text_color("#f87171"),
          )
          |> ignore
      }
    FlatHarmonic =>
      match state.flat_harmonic_params() {
        Ok(p) => {
          let lay = @harmonic.flat_harmonic_layout(p)
          card
          .child(
            metric_row(
              "Reduction Ratio",
              "\{fmt2(lay.base.signed_reduction)} : 1",
              color="#38bdf8",
            ),
          )
          .child(
            metric_row("Circular Spline", "\{lay.base.circular_spline_teeth} T"),
          )
          .child(
            metric_row(
              "Radial Deflection",
              "\{fmt2(lay.base.radial_deflection_mm)} mm",
            ),
          )
          .child(
            metric_row(
              "Outer Diameter",
              "\{fmt1(lay.output_ring_outer_radius_mm * 2.0)} mm",
            ),
          )
          .child(metric_row("Total Length", "\{fmt1(lay.total_length_mm)} mm"))
          .child(metric_row("Build Style", build_style, color=build_color))
          |> ignore
        }
        Err(e) =>
          card.child(
            @gpui.text_view("Invalid: " + e.to_string())
            .text_size(11)
            .text_color("#f87171"),
          )
          |> ignore
      }
  }
  card
}

///|
fn render_legend(kind : GearboxKind) -> @gpui.Node {
  let row = @gpui.div().flex_row().gap(14).items_center().justify_center()
  match kind {
    Planetary =>
      row
      .child(
        @gpui.text_view("● Sun")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Planets")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Ring")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Carrier Out")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    SteppedPlanetary =>
      row
      .child(
        @gpui.text_view("● Sun")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Tier-1")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Tier-2")
        .text_size(12)
        .text_color("#2dd4bf")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Ring")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Out")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    Wolfrom =>
      row
      .child(
        @gpui.text_view("● Sun")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Planets")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Ring")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Output Ring")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    Cycloidal =>
      row
      .child(
        @gpui.text_view("● Ecc. Cam")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Cycloid Disk")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Ring Pins")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Output Pins")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    Harmonic =>
      row
      .child(
        @gpui.text_view("● Wave Gen")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Flexspline")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Circular Spline")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Out")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    FlatHarmonic =>
      row
      .child(
        @gpui.text_view("● Wave Gen")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Flexspline")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Spline")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Output Spline")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
  }
  row
}

///|
fn render_view(state : StudioState) -> @gpui.Node {
  let topo_row1 = @gpui.div()
    .flex_row()
    .gap(5)
    .w_full()
    .child(
      pill_button(
        "Planetary",
        state.kind == GearboxKind::Planetary,
        fn() {
          state.kind = GearboxKind::Planetary
          state.status = "Topology: Standard Planetary"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Stepped",
        state.kind == GearboxKind::SteppedPlanetary,
        fn() {
          state.kind = GearboxKind::SteppedPlanetary
          state.status = "Topology: Stepped Compound Planetary"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Wolfrom",
        state.kind == GearboxKind::Wolfrom,
        fn() {
          state.kind = GearboxKind::Wolfrom
          state.status = "Topology: Wolfrom (3K) Differential"
        },
        grow=true,
      ),
    )

  let topo_row2 = @gpui.div()
    .flex_row()
    .gap(5)
    .w_full()
    .child(
      pill_button(
        "Cycloidal",
        state.kind == GearboxKind::Cycloidal,
        fn() {
          state.kind = GearboxKind::Cycloidal
          state.status = "Topology: Cycloidal Drive"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Harmonic",
        state.kind == GearboxKind::Harmonic,
        fn() {
          state.kind = GearboxKind::Harmonic
          state.status = "Topology: Cup Harmonic Strain-Wave"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Flat Harm.",
        state.kind == GearboxKind::FlatHarmonic,
        fn() {
          state.kind = GearboxKind::FlatHarmonic
          state.status = "Topology: Flat / Pancake Harmonic"
        },
        grow=true,
      ),
    )

  let export_section = @gpui.div()
    .flex_col()
    .gap(6)
    .w_full()
    .pt(2)
    .child(
      @gpui.div()
      .flex_row()
      .gap(6)
      .w_full()
      .child(
        @gpui.div()
        .flex_row()
        .grow(1.0)
        .py(8)
        .rounded(8)
        .bg("#10b981")
        .hover_bg("#059669")
        .border(1, "#34d399")
        .items_center()
        .justify_center()
        .cursor_pointer()
        .on_click(fn(_) {
          @gpui.new_path(
            request_id=SAVE_STEP_ID,
            directory=state.export_directory(),
            suggested_name=state.suggested_stem() + ".step",
          )
        })
        .child(
          @gpui.text("Export STEP…")
          .text_size(12)
          .text_color("#022c22")
          .font_weight(700),
        ),
      )
      .child(
        @gpui.div()
        .flex_row()
        .grow(1.0)
        .py(8)
        .rounded(8)
        .bg("#0284c7")
        .hover_bg("#0369a1")
        .border(1, "#38bdf8")
        .items_center()
        .justify_center()
        .cursor_pointer()
        .on_click(fn(_) {
          @gpui.new_path(
            request_id=SAVE_3MF_ID,
            directory=state.export_directory(),
            suggested_name=state.suggested_stem() + ".3mf",
          )
        })
        .child(
          @gpui.text("Export 3MF…")
          .text_size(12)
          .text_color("#f0f9ff")
          .font_weight(700),
        ),
      ),
    )
    .child(
      @gpui.div()
      .flex_row()
      .w_full()
      .py(7)
      .rounded(8)
      .bg("#1e293b")
      .hover_bg("#334155")
      .border(1, "#475569")
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) {
        @gpui.new_path(
          request_id=SAVE_MBT_ID,
          directory=state.export_directory(),
          suggested_name=state.suggested_stem() + ".mbtx",
        )
      })
      .child(
        @gpui.text("Export MBTX…")
        .text_size(12)
        .text_color("#e2e8f0")
        .font_weight(600),
      ),
    )

  let sidebar = @gpui.div()
    .flex_col()
    .w(348)
    .h_full()
    .p(15)
    .gap(9)
    .bg("#0f172a")
    .border_right(1)
    .border_color("#1e293b")
    .child(
      @gpui.div()
      .flex_col()
      .gap(1)
      .child(
        @gpui.text_view("Gearbox Studio")
        .text_size(19)
        .text_color("#f8fafc")
        .font_weight(700),
      )
      .child(
        @gpui.text_view("Native MoonBit GPUI · gmlewis/step")
        .text_size(11)
        .text_color("#64748b"),
      ),
    )
    .child(
      @gpui.div()
      .flex_col()
      .gap(5)
      .w_full()
      .child(section_header("GEARBOX TOPOLOGY"))
      .child(topo_row1)
      .child(topo_row2)
      .child(goal_button(state)),
    )
    .child(
      @gpui.div()
      .flex_col()
      .gap(2)
      .w_full()
      .child(section_header("STAGE PARAMETERS"))
      .child(render_params_section(state))
      .child(render_elbows_row(state)),
    )
    .child(render_telemetry_card(state))
    .child(export_section)

  let transport_bar = @gpui.div()
    .flex_row()
    .gap(6)
    .items_center()
    .justify_center()
    .child(
      pill_button(
        if state.playing {
          "⏸ Pause"
        } else {
          "▶ Spin"
        },
        !state.playing,
        fn() {
          state.playing = !state.playing
          if state.playing {
            @gpui.after(16UL, ANIM_TIMER_ID)
          }
        },
      ),
    )
    .child(
      pill_button("0.5×", state.speed_mult == 0.5, fn() {
        state.speed_mult = 0.5
      }),
    )
    .child(
      pill_button("1×", state.speed_mult == 1.0, fn() {
        state.speed_mult = 1.0
      }),
    )
    .child(
      pill_button("2×", state.speed_mult == 2.0, fn() {
        state.speed_mult = 2.0
      }),
    )
    .child(
      pill_button("↺ Reset", false, fn() { state.input_angle_rad = 0.0 }),
    )

  let canvas_bounds = @gpui.node_bounds(CANVAS_BOX_ID)
  let side = if canvas_bounds.width < canvas_bounds.height {
    canvas_bounds.width
  } else {
    canvas_bounds.height
  }
  let canvas_size = if side > 0.0 {
    let fitting = (side - 8.0).to_int()
    if fitting < 8 {
      8
    } else {
      fitting
    }
  } else {
    CANVAS_SIZE
  }

  let main_pane = @gpui.div()
    .flex_col()
    .grow(1.0)
    .h_full()
    .p(16)
    .gap(10)
    .items_center()
    .justify_center()
    .bg("#020617")
    .child(render_legend(state.kind))
    .child(
      @gpui.div()
      .named(CANVAS_BOX_ID)
      .capture_bounds()
      .w_full()
      .grow(1.0)
      .flex_row()
      .items_center()
      .justify_center()
      .child(render_stage_canvas(state, canvas_size)),
    )
    .child(transport_bar)
    .child(
      @gpui.div()
      .flex_row()
      .gap(8)
      .items_center()
      .justify_center()
      .child(@gpui.text_view(state.status).text_size(11).text_color("#94a3b8"))
      .child(
        @gpui.div()
        .flex_row()
        .items_center()
        .justify_center()
        .px(8)
        .py(3)
        .rounded(6)
        .bg("#1e293b")
        .hover_bg("#334155")
        .border(1, "#334155")
        .cursor_pointer()
        .on_click(fn(_) { @gpui.write_clipboard(state.status) })
        .child(
          @gpui.text("Copy")
          .text_size(11)
          .text_color("#cbd5e1")
          .font_weight(600),
        ),
      ),
    )

  @gpui.div()
  .flex_row()
  .w_full()
  .h_full()
  .bg("#020617")
  .child(sidebar)
  .child(main_pane)
}

///|
fn gearbox_studio_help() -> String {
  let lines : Array[String] = [
    "Gearbox Studio — interactive designer for 6 coaxial gearbox topologies.",
    "", "Usage:", "  tools/gearbox-studio/run.sh [options]", "", "Options:", "  -h, --help              Show this help and exit",
    "  --kind <topology>       planetary, stepped, wolfrom, cycloidal, harmonic, or flat-harmonic",
    "  --angle <radians>       Initial input angle in radians", "  --export-step <file>    Write assembled ISO 10303-21 STEP",
    "  --export-3mf <file>     Write OrcaSlicer-ready 3MF", "  --export-mbtx <file>    Write standalone MoonBit .mbtx script",
    "  --export-svg <file>     Write canvas SVG", "  --export-gifs           Capture and export topology GIFs (requires a GUI session)",
    "  --out-dir <dir>         Output directory for --export-gifs", "  --target-mb <mb>        GIF size budget in MiB for --export-gifs",
    "  --repo-root <dir>       Repository root (set automatically by run.sh)",
    "  --export-dir <dir>      Initial save-dialog directory (set by run.sh to the caller's pwd)",
  ]
  lines.join("\n")
}

///|
fn main {
  let state = StudioState::new()
  let args = @env.args()
  let mut show_help = false
  for i in 1..<args.length() {
    if args[i] == "-h" || args[i] == "--help" {
      show_help = true
    }
  }
  if show_help {
    println(gearbox_studio_help())
    return
  }
  let exe_path = if args.length() > 0 { args[0] } else { "" }
  let mut run_job_path = ""
  let mut job_result_path = ""
  let mut export_step = ""
  let mut export_3mf = ""
  let mut export_mbt = ""
  let mut export_svg = ""
  let mut export_gifs = false
  let mut out_dir = ""
  let mut target_mb = 3.0
  let mut kind_given = false
  for i in 1..<args.length() {
    if args[i] == "--kind" && i + 1 < args.length() {
      kind_given = true
      match args[i + 1] {
        "planetary" => state.kind = GearboxKind::Planetary
        "stepped" => state.kind = GearboxKind::SteppedPlanetary
        "wolfrom" => state.kind = GearboxKind::Wolfrom
        "cycloidal" => state.kind = GearboxKind::Cycloidal
        "harmonic" => state.kind = GearboxKind::Harmonic
        "flat-harmonic" => state.kind = GearboxKind::FlatHarmonic
        _ => ()
      }
    } else if args[i] == "--angle" && i + 1 < args.length() {
      let parsed = @json.parse(args[i + 1]) catch { _ => @json.Json::null() }
      match parsed {
        @json.Json::Number(v, ..) => state.input_angle_rad = v
        _ => ()
      }
    } else if args[i] == "--repo-root" && i + 1 < args.length() {
      state.repo_dir = args[i + 1]
    } else if args[i] == "--export-dir" && i + 1 < args.length() {
      state.export_dir = args[i + 1]
    } else if args[i] == "--export-gifs" {
      export_gifs = true
    } else if args[i] == "--out-dir" && i + 1 < args.length() {
      out_dir = args[i + 1]
    } else if args[i] == "--target-mb" && i + 1 < args.length() {
      let parsed = @json.parse(args[i + 1]) catch { _ => @json.Json::null() }
      match parsed {
        @json.Json::Number(v, ..) => target_mb = v
        _ => ()
      }
    } else if args[i] == "--export-svg" && i + 1 < args.length() {
      export_svg = args[i + 1]
    } else if args[i] == "--export-step" && i + 1 < args.length() {
      export_step = args[i + 1]
    } else if args[i] == "--export-3mf" && i + 1 < args.length() {
      export_3mf = args[i + 1]
    } else if (args[i] == "--export-mbtx" || args[i] == "--export-mbt") &&
      i + 1 < args.length() {
      export_mbt = args[i + 1]
    } else if args[i] == "--run-export-job" && i + 1 < args.length() {
      run_job_path = args[i + 1]
    } else if args[i] == "--result" && i + 1 < args.length() {
      job_result_path = args[i + 1]
    }
  }
  if run_job_path != "" {
    let result_path = if job_result_path != "" {
      job_result_path
    } else {
      EXPORT_RESULT_PATH
    }
    run_export_job(run_job_path, result_path)
    return
  }
  if export_svg != "" {
    @fs.write_string_to_file(export_svg, canvas_to_svg(state)) catch {
      _ => abort("Write failed for " + export_svg)
    }
    println("Wrote " + export_svg)
    return
  }
  if export_mbt != "" {
    @fs.write_string_to_file(export_mbt, state.to_mbt_program()) catch {
      _ => abort("Write failed for " + export_mbt)
    }
    println("Wrote " + export_mbt)
    return
  }
  if export_step != "" {
    match state.build_step() {
      Ok(step_text) => {
        @fs.write_string_to_file(export_step, step_text) catch {
          _ => abort("Write failed for " + export_step)
        }
        println("Wrote " + export_step)
      }
      Err(e) => abort("STEP build failed: " + e)
    }
    return
  }
  if export_3mf != "" {
    match state.export_3mf(export_3mf) {
      Ok(msg) => println(msg)
      Err(e) => abort(e)
    }
    return
  }
  if export_gifs {
    let queue = if kind_given { [state.kind] } else { gif_all_kinds() }
    let resolved_out = if out_dir != "" {
      out_dir
    } else if state.repo_dir != "" {
      state.repo_dir + "/assets"
    } else {
      "assets"
    }
    let session = GifCaptureSession::new(queue, resolved_out, target_mb)
    gif_capture_begin(state, session)
    @gpui.run(
      fn() {
        if !session.armed {
          session.armed = true
          @gpui.after(200UL, GIF_CAPTURE_TIMER_ID)
        }
        render_view(state)
      },
      fn(event) {
        if event.type_ == "timer" && event.timer_id == GIF_CAPTURE_TIMER_ID {
          gif_advance_capture(state, session)
        }
      },
      title="Gearbox Studio",
      width=980,
      height=740,
    )
    gif_finish_export(state, session)
    return
  }
  @gpui.after(16UL, ANIM_TIMER_ID)
  @gpui.tick(LAYOUT_TIMER_ID, 200)
  @gpui.run(
    fn() {
      if @gpui.window_tag() == "goal" {
        render_goal_window(state)
      } else {
        render_view(state)
      }
    },
    fn(event) {
      if event.type_ == "timer" && event.timer_id == EXPORT_POLL_TIMER_ID {
        poll_export_job(state)
      } else if event.type_ == "timer" && event.timer_id == ANIM_TIMER_ID {
        if state.playing {
          state.input_angle_rad = state.input_angle_rad +
            0.035 * state.speed_mult
          if state.input_angle_rad > 200.0 * @math.PI {
            state.input_angle_rad = 0.0
          }
          @gpui.after(16UL, ANIM_TIMER_ID)
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_MBT_ID {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          start_export_job(state, exe_path, "MBTX", "mbtx", event.path)
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_STEP_ID {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          start_export_job(state, exe_path, "STEP", "step", event.path)
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_3MF_ID {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          start_export_job(state, exe_path, "3MF", "3mf", event.path)
        }
      }
    },
    title="Gearbox Studio",
    width=980,
    height=740,
  )
}
