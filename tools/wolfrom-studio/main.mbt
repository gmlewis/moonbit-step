///|
/// Wolfrom Gearbox Studio — native GPU-rendered interactive compound Wolfrom
/// (3K) planetary gearbox designer built with `gmlewis/gpui` and
/// `gmlewis/step/components/wolfrom`.
///
/// Features:
/// - Real involute gear tooth rendering with translucent layered cross-section
///   styling showing exact sun, planet, fixed-ring, and output-ring meshing.
/// - Support for 2 to 6 planets with automatic fit-adjustment and one-click
///   presets (`3P · 85:1`, `4P · 52:1`, `6P · 108:1`).
/// - Instant engineering telemetry: reduction ratio, ring teeth, output module,
///   center distance, outer diameter, total length, planet phasing uniqueness,
///   and undercutting warnings.
/// - Selectable/copyable error diagnostics and status messages.
/// - Native Save File dialog exporting print-ready ISO 10303-21 STEP via
///   `@wolfrom.wolfrom_gearbox`.

///|
const ANIM_TIMER_ID : Int64 = 101L

///|
const SAVE_DIALOG_ID : Int64 = 202L

///|
const SAVE_MBT_ID : Int64 = 203L

///|
const CANVAS_SIZE : Int32 = 560

///|
priv struct StudioState {
  mut module_mm : Double
  mut sun_teeth : Int32
  mut planet_teeth : Int32
  mut ring_tooth_diff : Int32
  mut planet_count : Int32
  mut pressure_angle_deg : Double
  fixed_ring_length_mm : Double
  output_ring_length_mm : Double
  mut outer_wall_mm : Double
  /// Herringbone elbows per gear; `0` builds straight gears.
  mut num_elbows : Int32
  tolerance_mm : Double
  mut playing : Bool
  mut speed_mult : Double
  mut show_pitch_circles : Bool
  mut sun_angle_rad : Double
  mut status : String
  mut repo_dir : String
}

///|
fn StudioState::new() -> StudioState {
  {
    module_mm: 1.5,
    sun_teeth: 12,
    planet_teeth: 18,
    ring_tooth_diff: 3,
    planet_count: 3,
    pressure_angle_deg: 20.0,
    fixed_ring_length_mm: 10.0,
    output_ring_length_mm: 10.0,
    outer_wall_mm: 6.0,
    num_elbows: 4,
    tolerance_mm: 0.12,
    playing: true,
    speed_mult: 1.0,
    show_pitch_circles: true,
    sun_angle_rad: 0.0,
    status: "Ready — adjust parameters or export STEP",
    repo_dir: "",
  }
}

///|
fn fmt1(v : Double) -> String {
  let scaled = (v * 10.0).round().to_int()
  let neg = scaled < 0
  let abs_s = if neg { -scaled } else { scaled }
  let whole = abs_s / 10
  let frac = abs_s % 10
  let prefix = if neg { "-" } else { "" }
  "\{prefix}\{whole}.\{frac}"
}

///|
fn fmt2(v : Double) -> String {
  let scaled = (v * 100.0).round().to_int()
  let neg = scaled < 0
  let abs_s = if neg { -scaled } else { scaled }
  let whole = abs_s / 100
  let frac = abs_s % 100
  let prefix = if neg { "-" } else { "" }
  let frac_str = if frac < 10 { "0\{frac}" } else { "\{frac}" }
  "\{prefix}\{whole}.\{frac_str}"
}

///|
fn StudioState::sync_ring_diff(self : StudioState) -> Unit {
  let n = self.planet_count
  if n >= 2 && (self.ring_tooth_diff == 0 || self.ring_tooth_diff % n != 0) {
    self.ring_tooth_diff = if self.ring_tooth_diff < 0 { -n } else { n }
  }
}

///|
fn StudioState::sync_valid_planet_count(self : StudioState) -> Unit {
  let ring1 = self.sun_teeth + 2 * self.planet_teeth
  let valid = @wolfrom.wolfrom_possible_planets(
    self.sun_teeth,
    self.planet_teeth,
    ring1,
  )
  if valid.length() > 0 && !valid.contains(self.planet_count) {
    self.planet_count = valid[0]
  }
  self.sync_ring_diff()
}

///|
/// Selects `target_n` planets (2..=6). If the current `(Zs, Zp)` cannot fit
/// `target_n` planets, searches for the nearest valid `(Zs, Zp)` combination
/// so clicking any pill `2..6` immediately produces a valid gearbox.
fn StudioState::select_planet_count(
  self : StudioState,
  target_n : Int32,
) -> Unit {
  let ring1 = self.sun_teeth + 2 * self.planet_teeth
  let valid = @wolfrom.wolfrom_possible_planets(
    self.sun_teeth,
    self.planet_teeth,
    ring1,
  )
  if valid.contains(target_n) {
    self.planet_count = target_n
    self.sync_ring_diff()
    self.status = "Switched to \{target_n} planets"
    return
  }
  // Try adjusting Zs first (keeping Zp if possible), then relaxing Zp downward.
  let mut best_zs : Int32 = -1
  let mut best_zp : Int32 = -1
  let mut best_dist : Int32 = 100000
  for zp in 8..<=self.planet_teeth {
    for zs in 8..<=60 {
      let r1 = zs + 2 * zp
      let cand = @wolfrom.wolfrom_possible_planets(zs, zp, r1)
      if cand.contains(target_n) {
        let dist = (zs - self.sun_teeth).abs() +
          3 * (zp - self.planet_teeth).abs()
        if dist < best_dist {
          best_dist = dist
          best_zs = zs
          best_zp = zp
        }
      }
    }
  }
  if best_zs > 0 {
    self.sun_teeth = best_zs
    self.planet_teeth = best_zp
    self.planet_count = target_n
    self.sync_ring_diff()
    self.status = "Adjusted Zs=\{best_zs}, Zp=\{best_zp} to fit \{target_n} planets"
  } else {
    self.status = "Could not fit \{target_n} planets in tooth range"
  }
}

///|
fn StudioState::apply_preset(
  self : StudioState,
  label : String,
  module_mm : Double,
  sun_teeth : Int32,
  planet_teeth : Int32,
  ring_tooth_diff : Int32,
  planet_count : Int32,
  outer_wall_mm : Double,
) -> Unit {
  self.module_mm = module_mm
  self.sun_teeth = sun_teeth
  self.planet_teeth = planet_teeth
  self.ring_tooth_diff = ring_tooth_diff
  self.planet_count = planet_count
  self.outer_wall_mm = outer_wall_mm
  self.status = "Loaded preset: " + label
}

///|
fn StudioState::to_params(
  self : StudioState,
) -> Result[@wolfrom.WolfromParams, String] {
  let r1_t = self.sun_teeth + 2 * self.planet_teeth
  let r2_t = r1_t + self.ring_tooth_diff
  let m2 = if r2_t > self.planet_teeth {
    self.module_mm *
    (r1_t - self.planet_teeth).to_double() /
    (r2_t - self.planet_teeth).to_double()
  } else {
    self.module_mm
  }
  let min_m = if self.module_mm < m2 { self.module_mm } else { m2 }
  let sun_root = self.module_mm * (self.sun_teeth.to_double() / 2.0 - 1.25)
  let planet_root = min_m * (self.planet_teeth.to_double() / 2.0 - 1.25)
  let sun_bore = (sun_root - 1.5).min(4.1).max(0.5)
  let planet_bore = (planet_root - 1.5).min(4.0).max(0.5)
  match
    @wolfrom.WolfromParams::new(
      module_mm=self.module_mm,
      sun_teeth=self.sun_teeth,
      planet_teeth=self.planet_teeth,
      ring_tooth_diff=self.ring_tooth_diff,
      planet_count=self.planet_count,
      fixed_ring_length_mm=self.fixed_ring_length_mm,
      output_ring_length_mm=self.output_ring_length_mm,
      pressure_angle_deg=self.pressure_angle_deg,
      sun_bore_radius_mm=sun_bore,
      planet_bore_radius_mm=planet_bore,
      outer_wall_mm=self.outer_wall_mm,
      tolerance_mm=self.tolerance_mm,
      num_elbows=self.num_elbows,
    ) {
    Ok(p) => Ok(p)
    Err(e) => Err(e.message())
  }
}

///|
/// Formats a Double so that it is always a valid MoonBit Double literal.
fn dbl_lit(v : Double) -> String {
  let s = v.to_string()
  if s.contains(".") || s.contains("e") || s.contains("E") {
    s
  } else {
    s + ".0"
  }
}

///|
/// Generates a standalone example MoonBit program that, when run, writes the
/// same STEP file as the "Export STEP…" button for the current parameters.
fn StudioState::to_mbt_program(
  self : StudioState,
  params : @wolfrom.WolfromParams,
) -> String {
  let step_name = "wolfrom-z\{self.sun_teeth}-p\{self.planet_teeth}-d\{self.ring_tooth_diff}-n\{self.planet_count}.step"
  let _ = params
  let r1_t = self.sun_teeth + 2 * self.planet_teeth
  let r2_t = r1_t + self.ring_tooth_diff
  let m2 = if r2_t > self.planet_teeth {
    self.module_mm *
    (r1_t - self.planet_teeth).to_double() /
    (r2_t - self.planet_teeth).to_double()
  } else {
    self.module_mm
  }
  let min_m = if self.module_mm < m2 { self.module_mm } else { m2 }
  let sun_root = self.module_mm * (self.sun_teeth.to_double() / 2.0 - 1.25)
  let planet_root = min_m * (self.planet_teeth.to_double() / 2.0 - 1.25)
  let sun_bore = (sun_root - 1.5).min(4.1).max(0.5)
  let planet_bore = (planet_root - 1.5).min(4.0).max(0.5)
  let lines : Array[String] = [
    "///|",
    "/// Generated by Wolfrom Gearbox Studio (\"Export MBT…\").",
    "///",
    "/// Place this file as `main.mbt` in an executable package (for example",
    "/// `examples/NN-my-wolfrom/`) whose `moon.pkg` contains:",
    "///",
    "///   import {",
    "///     \"gmlewis/step/components/wolfrom\",",
    "///     \"moonbitlang/core/env\",",
    "///     \"moonbitlang/x/fs\",",
    "///   }",
    "///",
    "///   pkgtype(kind: \"executable\")",
    "///",
    "/// Running it writes `\{step_name}` (or the path given as the first",
    "/// command-line argument), identical to the studio's \"Export STEP…\" output.",
    "",
    "///|",
    "fn main {",
    "  let params = match",
    "    @wolfrom.WolfromParams::new(",
    "      module_mm=\{dbl_lit(self.module_mm)},",
    "      sun_teeth=\{self.sun_teeth},",
    "      planet_teeth=\{self.planet_teeth},",
    "      ring_tooth_diff=\{self.ring_tooth_diff},",
    "      planet_count=\{self.planet_count},",
    "      fixed_ring_length_mm=\{dbl_lit(self.fixed_ring_length_mm)},",
    "      output_ring_length_mm=\{dbl_lit(self.output_ring_length_mm)},",
    "      pressure_angle_deg=\{dbl_lit(self.pressure_angle_deg)},",
    "      sun_bore_radius_mm=\{dbl_lit(sun_bore)},",
    "      planet_bore_radius_mm=\{dbl_lit(planet_bore)},",
    "      outer_wall_mm=\{dbl_lit(self.outer_wall_mm)},",
    "      tolerance_mm=\{dbl_lit(self.tolerance_mm)},",
    "      num_elbows=\{self.num_elbows},",
    "    ) {",
    "    Ok(p) => p",
    "    Err(e) => abort(\"Invalid parameters: \" + e.message())",
    "  }",
    "  let comp = match @wolfrom.wolfrom_gearbox(params) {",
    "    Ok(c) => c",
    "    Err(e) => abort(\"Build error: \" + e.message())",
    "  }",
    "  let step_text = comp.to_design().to_step_file()",
    "  let args = @env.args()",
    "  let out = if args.length() > 1 { args[1] } else { \"\{step_name}\" }",
    "  @fs.write_string_to_file(out, step_text) catch {",
    "    _ => abort(\"Write failed for \" + out)",
    "  }",
    "  println(\"Wrote \" + out)",
    "}",
    "",
  ]
  lines.join("\n")
}

///|
fn circle_path(
  cx : Double,
  cy : Double,
  r : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.5,
  dash~ : Array[Double] = [],
  segs~ : Int32 = 64,
) -> @gpui.CanvasPath {
  let cmds : Array[@json.Json] = []
  for i in 0..<=segs {
    let a = 2.0 * @math.PI * i.to_double() / segs.to_double()
    let x = cx + r * @math.cos(a)
    let y = cy + r * @math.sin(a)
    if i == 0 {
      cmds.push(@gpui.path_move(x, y))
    } else {
      cmds.push(@gpui.path_line(x, y))
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~, dash~)
}

///|
fn spoke_path(
  cx : Double,
  cy : Double,
  r0 : Double,
  r1 : Double,
  angle : Double,
  stroke : String,
  width~ : Double = 2.0,
) -> @gpui.CanvasPath {
  let ca = @math.cos(angle)
  let sa = @math.sin(angle)
  @gpui.canvas_path(
    [
      @gpui.path_move(cx + r0 * ca, cy + r0 * sa),
      @gpui.path_line(cx + r1 * ca, cy + r1 * sa),
    ],
    stroke~,
    width~,
  )
}

///|
fn push_pt(
  cmds : Array[@json.Json],
  first : Ref[Bool],
  cx : Double,
  cy : Double,
  r : Double,
  a : Double,
) -> Unit {
  let x = cx + r * @math.cos(a)
  let y = cy + r * @math.sin(a)
  if first.val {
    cmds.push(@gpui.path_move(x, y))
    first.val = false
  } else {
    cmds.push(@gpui.path_line(x, y))
  }
}

///|
/// Generates a closed involute polygon for an external spur gear with tooth `0`
/// centered at `rotation`. Coordinates are normalized canvas fractions.
fn external_gear_path(
  cx : Double,
  cy : Double,
  module_mm : Double,
  teeth : Int32,
  pressure_angle_deg : Double,
  rotation : Double,
  scale : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.6,
) -> @gpui.CanvasPath {
  let z = teeth.to_double()
  let alpha = pressure_angle_deg * @math.PI / 180.0
  let rp = module_mm * z / 2.0
  let rb = rp * @math.cos(alpha)
  let ra = rp + 0.95 * module_mm
  let rf = (rp - 1.2 * module_mm).max(0.2 * module_mm)
  let inv_a = @math.tan(alpha) - alpha
  let half_tooth_base = @math.PI / (2.0 * z) + inv_a
  let r_start = if rb > rf { rb } else { rf }
  let flank_steps = 3
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }

  for k in 0..<teeth {
    let center_a = rotation + 2.0 * @math.PI * k.to_double() / z
    // Left root corner
    let root_half = half_tooth_base + 0.08 / z
    if rf < rb {
      push_pt(cmds, first, cx, cy, rf * scale, center_a - root_half)
    }
    // Left involute flank (bottom -> tip)
    for s in 0..<=flank_steps {
      let t = s.to_double() / flank_steps.to_double()
      let r = r_start + (ra - r_start) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_tooth_base - inv_phi
      push_pt(cmds, first, cx, cy, r * scale, center_a - da)
    }
    // Right involute flank (tip -> bottom)
    for s in 0..<=flank_steps {
      let t = 1.0 - s.to_double() / flank_steps.to_double()
      let r = r_start + (ra - r_start) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_tooth_base - inv_phi
      push_pt(cmds, first, cx, cy, r * scale, center_a + da)
    }
    // Right root corner
    if rf < rb {
      push_pt(cmds, first, cx, cy, rf * scale, center_a + root_half)
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~)
}

///|
/// Generates a closed involute polygon for an internal ring gear's tooth
/// contour with internal tooth `0` centered at `rotation`.
fn internal_ring_teeth_path(
  cx : Double,
  cy : Double,
  module_mm : Double,
  teeth : Int32,
  pressure_angle_deg : Double,
  rotation : Double,
  scale : Double,
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 1.6,
) -> @gpui.CanvasPath {
  let z = teeth.to_double()
  let alpha = pressure_angle_deg * @math.PI / 180.0
  let rp = module_mm * z / 2.0
  let rb = rp * @math.cos(alpha)
  let r_tip = (rp - 0.8 * module_mm).max(rb + 0.05 * module_mm)
  let r_root = rp + 1.2 * module_mm
  let inv_a = @math.tan(alpha) - alpha
  // For an internal gear, teeth point INWARD: tooth space is wider near r_tip
  // and narrower near r_root, so the internal tooth itself is narrower at
  // r_tip and widens as r approaches r_root.
  let half_space_base = @math.PI / (2.0 * z) + inv_a
  let pitch_step = 2.0 * @math.PI / z
  let flank_steps = 3
  let cmds : Array[@json.Json] = []
  let first : Ref[Bool] = { val: true, }

  for k in 0..<teeth {
    // Center of tooth k is at `tooth_a`; center of space k (between tooth k and k+1)
    // is at `space_a = tooth_a + pitch_step / 2`.
    let space_a = rotation + (k.to_double() + 0.5) * pitch_step
    // Left flank of space (goes from r_tip outward to r_root)
    for s in 0..<=flank_steps {
      let t = s.to_double() / flank_steps.to_double()
      let r = r_tip + (r_root - r_tip) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_space_base - inv_phi
      push_pt(cmds, first, cx, cy, r * scale, space_a - da)
    }
    // Right flank of space (goes from r_root inward to r_tip)
    for s in 0..<=flank_steps {
      let t = 1.0 - s.to_double() / flank_steps.to_double()
      let r = r_tip + (r_root - r_tip) * t
      let cos_phi = (rb / r).min(1.0).max(-1.0)
      let phi = @math.acos(cos_phi)
      let inv_phi = @math.tan(phi) - phi
      let da = half_space_base - inv_phi
      push_pt(cmds, first, cx, cy, r * scale, space_a + da)
    }
  }
  cmds.push(@gpui.path_close())
  @gpui.canvas_path(cmds, fill~, stroke~, width~)
}

///|
fn render_gear_canvas(
  state : StudioState,
  layout : @wolfrom.WolfromLayout?,
) -> @gpui.Node {
  let paths : Array[@gpui.CanvasPath] = []
  let cx = 0.5
  let cy = 0.5
  match layout {
    None => ()
    Some(lay) => {
      let max_r = if lay.ring_outer_radius_mm > lay.output_ring_outer_radius_mm {
        lay.ring_outer_radius_mm
      } else {
        lay.output_ring_outer_radius_mm
      }
      let scale = 0.435 / max_r
      let m = lay.params.module_mm
      let alpha = lay.params.pressure_angle_deg
      let zs = lay.params.sun_teeth
      let zp = lay.params.planet_teeth
      let zr1 = lay.fixed_ring_teeth
      let zr2 = lay.output_ring_teeth
      let m2 = lay.output_ring_module_mm

      let r_sun_pitch = m * zs.to_double() / 2.0
      let r_planet_pitch = m * zp.to_double() / 2.0
      let r_ring1_pitch = m * zr1.to_double() / 2.0
      let r_ring2_pitch = m2 * zr2.to_double() / 2.0

      // Exact Wolfrom kinematics
      let sun_a = state.sun_angle_rad
      let carrier_ratio = zs.to_double() / (zs + zr1).to_double()
      let carrier_a = sun_a * carrier_ratio
      let out_a = if lay.signed_reduction.abs() > 1.0e-6 {
        sun_a / lay.signed_reduction
      } else {
        0.0
      }

      // Phase offsets so internal teeth align cleanly with meshing planets
      let ring1_phase = if zp % 2 == 0 {
        0.0
      } else {
        @math.PI / zr1.to_double()
      }
      let ring2_phase = if zp % 2 == 0 {
        0.0
      } else {
        @math.PI / zr2.to_double()
      }

      // 1. Subtle crosshair guides
      paths.push(
        @gpui.canvas_path(
          [@gpui.path_move(0.03, cy), @gpui.path_line(0.97, cy)],
          stroke="#1e293b55",
          width=1.0,
        ),
      )
      paths.push(
        @gpui.canvas_path(
          [@gpui.path_move(cx, 0.03), @gpui.path_line(cx, 0.97)],
          stroke="#1e293b55",
          width=1.0,
        ),
      )

      // 2. Fixed Ring 1 outer housing + cyan internal involute teeth
      paths.push(
        circle_path(
          cx,
          cy,
          lay.ring_outer_radius_mm * scale,
          fill="#0c2238cc",
          stroke="#38bdf888",
          width=2.0,
          segs=72,
        ),
      )
      paths.push(
        internal_ring_teeth_path(
          cx,
          cy,
          m,
          zr1,
          alpha,
          ring1_phase,
          scale,
          fill="#070b14",
          stroke="#38bdf8cc",
          width=1.5,
        ),
      )

      // 3. Output Ring 2 translucent amber overlay + lug (teeth drawn after planets)
      paths.push(
        circle_path(
          cx,
          cy,
          lay.output_ring_outer_radius_mm * scale,
          fill="#f59e0b14",
          stroke="#f59e0b66",
          width=1.5,
          dash=[6.0, 4.0],
          segs=72,
        ),
      )
      // Glowing output ring indicator lug on the outer rim
      let lug_r0 = (r_ring2_pitch + 0.6 * m2) * scale
      let lug_r1 = (lay.ring_outer_radius_mm + 1.4 * m) * scale
      paths.push(
        spoke_path(cx, cy, lug_r0, lug_r1, out_a, "#fbbf24ff", width=4.0),
      )
      paths.push(
        circle_path(
          cx + lug_r1 * @math.cos(out_a),
          cy + lug_r1 * @math.sin(out_a),
          0.011,
          fill="#fbbf24ff",
          stroke="#fef3c7ff",
          width=1.2,
          segs=16,
        ),
      )

      // 4. Carrier orbit circle (translucent slate)
      paths.push(
        circle_path(
          cx,
          cy,
          lay.center_distance_mm * scale,
          stroke="#47556966",
          width=1.0,
          dash=[3.0, 5.0],
          segs=64,
        ),
      )

      // 5. Optional subtle pitch circles
      if state.show_pitch_circles {
        paths.push(
          circle_path(
            cx,
            cy,
            r_ring1_pitch * scale,
            stroke="#38bdf844",
            width=1.0,
            dash=[5.0, 4.0],
            segs=64,
          ),
        )
        paths.push(
          circle_path(
            cx,
            cy,
            r_ring2_pitch * scale,
            stroke="#fbbf2444",
            width=1.0,
            dash=[3.0, 4.0],
            segs=64,
          ),
        )
      }

      // 6. Sun gear — translucent coral-orange involute teeth + hub + 3 spokes
      paths.push(
        external_gear_path(
          cx,
          cy,
          m,
          zs,
          alpha,
          sun_a,
          scale,
          fill="#ea580c66",
          stroke="#fb923cff",
          width=1.7,
        ),
      )
      if state.show_pitch_circles {
        paths.push(
          circle_path(
            cx,
            cy,
            r_sun_pitch * scale,
            stroke="#fed7aa55",
            width=1.0,
            dash=[3.0, 3.0],
            segs=48,
          ),
        )
      }
      let sun_hub_r = (
          lay.params.sun_bore_radius_mm +
          (r_sun_pitch - lay.params.sun_bore_radius_mm) * 0.45
        ) *
        scale
      for s in 0..<3 {
        let sa = sun_a + 2.0 * @math.PI * s.to_double() / 3.0
        paths.push(
          spoke_path(
            cx,
            cy,
            lay.params.sun_bore_radius_mm * scale,
            sun_hub_r,
            sa,
            "#fdba74cc",
            width=2.0,
          ),
        )
      }
      paths.push(
        circle_path(
          cx,
          cy,
          lay.params.sun_bore_radius_mm * scale,
          fill="#070b14",
          stroke="#fb923cff",
          width=1.5,
          segs=32,
        ),
      )

      // 7. N Planet gears — translucent emerald involute teeth meshing with sun & rings
      let n = lay.params.planet_count
      for i in 0..<n {
        let base_a = 2.0 * @math.PI * i.to_double() / n.to_double()
        let a = base_a + carrier_a
        let px = cx + lay.center_distance_mm * scale * @math.cos(a)
        let py = cy + lay.center_distance_mm * scale * @math.sin(a)
        // Exact meshing rotation in world coordinates
        let p_rot = a -
          zs.to_double() / zp.to_double() * (sun_a - a) +
          @math.PI +
          @math.PI / zp.to_double()

        paths.push(
          external_gear_path(
            px,
            py,
            m,
            zp,
            alpha,
            p_rot,
            scale,
            fill="#16a34a44",
            stroke="#4ade80aa",
            width=1.4,
          ),
        )
        paths.push(
          external_gear_path(
            px,
            py,
            m2,
            zp,
            alpha,
            p_rot,
            scale,
            fill="#0d948855",
            stroke="#2dd4bfee",
            width=1.6,
          ),
        )
        if state.show_pitch_circles {
          paths.push(
            circle_path(
              px,
              py,
              r_planet_pitch * scale,
              stroke="#bbf7d044",
              width=1.0,
              dash=[3.0, 3.0],
              segs=40,
            ),
          )
        }
        // Bearing race & phase indicator spoke
        let p_bore_r = lay.params.planet_bore_radius_mm * scale
        let p_mid_r = (
            lay.params.planet_bore_radius_mm +
            (m2 * zp.to_double() / 2.0 - lay.params.planet_bore_radius_mm) *
            0.55
          ) *
          scale
        paths.push(
          spoke_path(px, py, p_bore_r, p_mid_r, p_rot, "#99f6e4dd", width=2.2),
        )
        paths.push(
          circle_path(
            px + p_mid_r * @math.cos(p_rot),
            py + p_mid_r * @math.sin(p_rot),
            0.006,
            fill="#ccfbf1ff",
            segs=12,
          ),
        )
        paths.push(
          circle_path(
            px,
            py,
            p_bore_r,
            fill="#070b14",
            stroke="#2dd4bfcc",
            width=1.4,
            segs=28,
          ),
        )
      }
      // Output Ring 2 internal teeth (module m2), meshing with teal Tier-2 planets.
      paths.push(
        internal_ring_teeth_path(
          cx,
          cy,
          m2,
          zr2,
          alpha,
          ring2_phase + out_a,
          scale,
          fill="#00000000",
          stroke="#fbbf24ee",
          width=1.6,
        ),
      )
    }
  }
  let canvas_box = @gpui.div()
    .flex_col()
    .relative()
    .w(CANVAS_SIZE)
    .h(CANVAS_SIZE)
    .bg("#070b14")
    .rounded(14)
    .border(1, "#1e293b")
    .items_center()
    .justify_center()
  match layout {
    Some(_) =>
      canvas_box.child(@gpui.canvas_paths(paths, CANVAS_SIZE, CANVAS_SIZE))
      |> ignore
    None =>
      canvas_box.child(
        @gpui.text_view("Invalid parameter combination")
        .text_size(15)
        .text_color("#f87171")
        .font_weight(600),
      )
      |> ignore
  }
  canvas_box
}

///|
fn section_header(title : String) -> @gpui.Node {
  @gpui.text_view(title).text_size(10).text_color("#64748b").font_weight(700)
}

///|
fn pill_button(
  label : String,
  active : Bool,
  on_click : () -> Unit,
  dimmed~ : Bool = false,
) -> @gpui.Node {
  let bg = if active {
    "#2563eb"
  } else if dimmed {
    "#0f172a"
  } else {
    "#1e293b"
  }
  let hover = if active {
    "#1d4ed8"
  } else if dimmed {
    "#1e293b"
  } else {
    "#334155"
  }
  let border_c = if active {
    "#60a5fa"
  } else if dimmed {
    "#1e293b"
  } else {
    "#334155"
  }
  let txt_c = if active {
    "#ffffff"
  } else if dimmed {
    "#64748b"
  } else {
    "#e2e8f0"
  }
  @gpui.div()
  .flex_row()
  .items_center()
  .justify_center()
  .px(10)
  .py(5)
  .rounded(7)
  .bg(bg)
  .hover_bg(hover)
  .border(1, border_c)
  .cursor_pointer()
  .on_click(fn(_) { on_click() })
  .child(@gpui.text(label).text_size(12).text_color(txt_c).font_weight(600))
}

///|
fn stepper_row(
  label : String,
  value_text : String,
  on_dec : () -> Unit,
  on_inc : () -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .items_center()
  .justify_between()
  .w_full()
  .py(2)
  .child(@gpui.text_view(label).text_size(12).text_color("#cbd5e1"))
  .child(
    @gpui.div()
    .flex_row()
    .items_center()
    .gap(5)
    .child(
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
      .on_click(fn(_) { on_dec() })
      .child(
        @gpui.text("−").text_size(13).text_color("#e2e8f0").font_weight(700),
      ),
    )
    .child(
      @gpui.div()
      .flex_row()
      .w(56)
      .items_center()
      .justify_center()
      .child(
        @gpui.text_view(value_text)
        .text_size(12)
        .text_color("#f8fafc")
        .font_weight(600),
      ),
    )
    .child(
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
      .on_click(fn(_) { on_inc() })
      .child(
        @gpui.text("+").text_size(13).text_color("#e2e8f0").font_weight(700),
      ),
    ),
  )
}

///|
fn metric_row(
  label : String,
  val : String,
  color~ : String = "#f8fafc",
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .justify_between()
  .w_full()
  .py(2)
  .child(@gpui.text_view(label).text_size(12).text_color("#94a3b8"))
  .child(@gpui.text_view(val).text_size(12).text_color(color).font_weight(600))
}

///|
fn render_view(state : StudioState) -> @gpui.Node {
  let params_res = state.to_params()
  let layout = match params_res {
    Ok(p) => Some(@wolfrom.wolfrom_layout(p))
    Err(_) => None
  }
  let ring1 = state.sun_teeth + 2 * state.planet_teeth
  let ring2 = ring1 + state.ring_tooth_diff
  let valid_planets = @wolfrom.wolfrom_possible_planets(
    state.sun_teeth,
    state.planet_teeth,
    ring1,
  )
  let (sun_uc, min_t) = @wolfrom.wolfrom_check_undercutting(
    state.sun_teeth,
    state.pressure_angle_deg,
  )
  let (planet_uc, _) = @wolfrom.wolfrom_check_undercutting(
    state.planet_teeth,
    state.pressure_angle_deg,
  )
  let (_, phasing_desc) = @wolfrom.wolfrom_planet_uniqueness(
    state.planet_count,
    ring1,
    state.planet_teeth,
    ring2,
    state.planet_teeth,
  )

  // Always render planet count buttons 2..=6; valid ones are bright, others auto-fit on click.
  let planet_pills = @gpui.div().flex_row().gap(6).w_full()
  for n in 2..<=6 {
    let active = n == state.planet_count
    let is_valid = valid_planets.contains(n)
    planet_pills.child(
      @gpui.div()
      .flex_row()
      .grow(1.0)
      .py(5)
      .rounded(7)
      .bg(
        if active {
          "#2563eb"
        } else if is_valid {
          "#1e293b"
        } else {
          "#0b1220"
        },
      )
      .hover_bg(if active { "#1d4ed8" } else { "#334155" })
      .border(
        1,
        if active {
          "#60a5fa"
        } else if is_valid {
          "#334155"
        } else {
          "#1e293b"
        },
      )
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) { state.select_planet_count(n) })
      .child(
        @gpui.text(n.to_string())
        .text_size(12)
        .text_color(
          if active {
            "#ffffff"
          } else if is_valid {
            "#e2e8f0"
          } else {
            "#475569"
          },
        )
        .font_weight(700),
      ),
    )
    |> ignore
  }

  let presets_row = @gpui.div()
    .flex_row()
    .gap(6)
    .w_full()
    .child(
      @gpui.div()
      .flex_row()
      .grow(1.0)
      .py(5)
      .rounded(7)
      .bg("#1e293b")
      .hover_bg("#334155")
      .border(1, "#334155")
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) {
        state.apply_preset("3P · 85:1", 1.5, 12, 18, 3, 3, 6.0)
      })
      .child(
        @gpui.text("3P · 85:1")
        .text_size(11)
        .text_color("#e2e8f0")
        .font_weight(600),
      ),
    )
    .child(
      @gpui.div()
      .flex_row()
      .grow(1.0)
      .py(5)
      .rounded(7)
      .bg("#1e293b")
      .hover_bg("#334155")
      .border(1, "#334155")
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) {
        state.apply_preset("4P · 52:1", 1.2, 16, 12, 4, 4, 5.0)
      })
      .child(
        @gpui.text("4P · 52:1")
        .text_size(11)
        .text_color("#e2e8f0")
        .font_weight(600),
      ),
    )
    .child(
      @gpui.div()
      .flex_row()
      .grow(1.0)
      .py(5)
      .rounded(7)
      .bg("#1e293b")
      .hover_bg("#334155")
      .border(1, "#334155")
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) {
        state.apply_preset("6P · 108:1", 1.0, 24, 12, 6, 6, 5.0)
      })
      .child(
        @gpui.text("6P · 108:1")
        .text_size(11)
        .text_color("#e2e8f0")
        .font_weight(600),
      ),
    )

  let telemetry = @gpui.div()
    .flex_col()
    .w_full()
    .p(12)
    .rounded(10)
    .bg("#0b1220")
    .border(1, "#1e293b")
    .gap(2)
  match layout {
    Some(lay) =>
      telemetry
      .child(
        metric_row(
          "Reduction Ratio",
          "\{fmt2(lay.reduction_ratio)} : 1",
          color="#38bdf8",
        ),
      )
      .child(
        metric_row(
          "Fixed / Output Ring",
          "\{lay.fixed_ring_teeth}T / \{lay.output_ring_teeth}T",
        ),
      )
      .child(
        metric_row("Output Module m2", "\{fmt2(lay.output_ring_module_mm)} mm"),
      )
      .child(
        metric_row("Center Distance", "\{fmt2(lay.center_distance_mm)} mm"),
      )
      .child(
        metric_row(
          "Outer Diameter",
          "\{fmt1(2.0 * lay.ring_outer_radius_mm)} mm",
        ),
      )
      .child(metric_row("Total Length", "\{fmt1(lay.total_length_mm)} mm"))
      .child(
        metric_row(
          "Planet Phasing",
          phasing_desc,
          color=if phasing_desc == "All identical" {
            "#4ade80"
          } else {
            "#fbbf24"
          },
        ),
      )
      .child(
        metric_row(
          "Undercut (min \{fmt1(min_t)}T)",
          if !sun_uc && !planet_uc {
            "None"
          } else if sun_uc && planet_uc {
            "Sun + Planet"
          } else if sun_uc {
            "Sun (< \{fmt1(min_t)}T)"
          } else {
            "Planet (< \{fmt1(min_t)}T)"
          },
          color=if !sun_uc && !planet_uc { "#4ade80" } else { "#fbbf24" },
        ),
      )
      |> ignore
    None =>
      match params_res {
        Err(msg) => {
          let full_err = "Error: " + msg
          telemetry
          .child(
            @gpui.input("error-copy", full_err)
            .w_full()
            .text_size(12)
            .text_color("#fca5a5")
            .bg("#1f1215")
            .border(1, "#7f1d1d")
            .rounded(6)
            .px(8)
            .py(6),
          )
          .child(
            @gpui.div()
            .flex_row()
            .justify_end()
            .pt(6)
            .child(
              @gpui.div()
              .flex_row()
              .items_center()
              .justify_center()
              .px(12)
              .py(5)
              .rounded(6)
              .bg("#7f1d1d")
              .hover_bg("#991b1b")
              .border(1, "#b91c1c")
              .cursor_pointer()
              .on_click(fn(_) {
                @gpui.write_clipboard(full_err)
                state.status = "Copied error to clipboard"
              })
              .child(
                @gpui.text("Copy Error")
                .text_size(11)
                .text_color("#fee2e2")
                .font_weight(600),
              ),
            ),
          )
          |> ignore
        }
        Ok(_) => ()
      }
  }

  let sidebar = @gpui.div()
    .flex_col()
    .w(332)
    .h_full()
    .p(16)
    .gap(9)
    .bg("#0f172a")
    .border_right(1)
    .border_color("#1e293b")
    .child(
      @gpui.div()
      .flex_col()
      .gap(2)
      .child(
        @gpui.text_view("Wolfrom Gearbox Studio")
        .text_size(18)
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
      .gap(4)
      .w_full()
      .child(section_header("PRESETS"))
      .child(presets_row),
    )
    .child(
      @gpui.div()
      .flex_col()
      .gap(3)
      .w_full()
      .child(section_header("PARAMETERS"))
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.module_mm),
          fn() {
            if state.module_mm > 0.45 {
              state.module_mm = (state.module_mm - 0.1).max(0.4)
            }
          },
          fn() { state.module_mm = (state.module_mm + 0.1).min(4.0) },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.sun_teeth.to_string(),
          fn() {
            if state.sun_teeth > 8 {
              state.sun_teeth = state.sun_teeth - 1
              state.sync_valid_planet_count()
            }
          },
          fn() {
            if state.sun_teeth < 60 {
              state.sun_teeth = state.sun_teeth + 1
              state.sync_valid_planet_count()
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Teeth (Zp)",
          state.planet_teeth.to_string(),
          fn() {
            if state.planet_teeth > 8 {
              state.planet_teeth = state.planet_teeth - 1
              state.sync_valid_planet_count()
            }
          },
          fn() {
            if state.planet_teeth < 48 {
              state.planet_teeth = state.planet_teeth + 1
              state.sync_valid_planet_count()
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Ring Diff (dZr)",
          state.ring_tooth_diff.to_string(),
          fn() {
            let step = state.planet_count
            let next = state.ring_tooth_diff - step
            let next = if next == 0 { -step } else { next }
            if next >= -3 * step {
              state.ring_tooth_diff = next
            }
          },
          fn() {
            let step = state.planet_count
            let next = state.ring_tooth_diff + step
            let next = if next == 0 { step } else { next }
            if next <= 3 * step {
              state.ring_tooth_diff = next
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Pressure Angle (deg)",
          fmt1(state.pressure_angle_deg),
          fn() {
            if state.pressure_angle_deg > 14.5 {
              state.pressure_angle_deg = state.pressure_angle_deg - 1.0
            }
          },
          fn() {
            if state.pressure_angle_deg < 28.0 {
              state.pressure_angle_deg = state.pressure_angle_deg + 1.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Outer Wall (mm)",
          fmt1(state.outer_wall_mm),
          fn() {
            if state.outer_wall_mm > 2.0 {
              state.outer_wall_mm = state.outer_wall_mm - 0.5
            }
          },
          fn() { state.outer_wall_mm = (state.outer_wall_mm + 0.5).min(12.0) },
        ),
      )
      .child(
        stepper_row(
          "Number of elbows",
          state.num_elbows.to_string(),
          fn() {
            if state.num_elbows > 0 {
              state.num_elbows = state.num_elbows - 1
            }
          },
          fn() {
            // Keep at least 2 mm of face per herringbone section.
            let max_elbows = (state.fixed_ring_length_mm / 2.0).to_int()
            if state.num_elbows < max_elbows {
              state.num_elbows = state.num_elbows + 1
            }
          },
        ),
      ),
    )
    .child(
      @gpui.div()
      .flex_col()
      .gap(4)
      .w_full()
      .child(section_header("PLANET COUNT (2–6)"))
      .child(planet_pills),
    )
    .child(telemetry)
    .child(
      @gpui.div()
      .flex_row()
      .gap(8)
      .w_full()
      .pt(2)
      .child(
        @gpui.div()
        .flex_row()
        .grow(1.0)
        .py(9)
        .rounded(9)
        .bg("#1e293b")
        .hover_bg("#334155")
        .border(1, "#475569")
        .items_center()
        .justify_center()
        .cursor_pointer()
        .on_click(fn(_) {
          let suggested = "wolfrom-z\{state.sun_teeth}-p\{state.planet_teeth}-d\{state.ring_tooth_diff}-n\{state.planet_count}.mbt"
          @gpui.new_path(
            request_id=SAVE_MBT_ID,
            directory=state.repo_dir,
            suggested_name=suggested,
          )
        })
        .child(
          @gpui.text("Export MBT…")
          .text_size(13)
          .text_color("#e2e8f0")
          .font_weight(700),
        ),
      )
      .child(
        @gpui.div()
        .flex_row()
        .grow(1.0)
        .py(9)
        .rounded(9)
        .bg("#10b981")
        .hover_bg("#059669")
        .border(1, "#34d399")
        .items_center()
        .justify_center()
        .cursor_pointer()
        .on_click(fn(_) {
          let suggested = "wolfrom-z\{state.sun_teeth}-p\{state.planet_teeth}-d\{state.ring_tooth_diff}-n\{state.planet_count}.step"
          @gpui.new_path(
            request_id=SAVE_DIALOG_ID,
            directory=state.repo_dir,
            suggested_name=suggested,
          )
        })
        .child(
          @gpui.text("Export STEP…")
          .text_size(13)
          .text_color("#022c22")
          .font_weight(700),
        ),
      ),
    )

  let legend = @gpui.div()
    .flex_row()
    .gap(16)
    .items_center()
    .justify_center()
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
      pill_button("Pitch", state.show_pitch_circles, fn() {
        state.show_pitch_circles = !state.show_pitch_circles
      }),
    )
    .child(pill_button("↺ Reset", false, fn() { state.sun_angle_rad = 0.0 }))

  let main_pane = @gpui.div()
    .flex_col()
    .grow(1.0)
    .h_full()
    .p(18)
    .gap(10)
    .items_center()
    .justify_center()
    .bg("#020617")
    .child(legend)
    .child(render_gear_canvas(state, layout))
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
fn main {
  let state = StudioState::new()
  let args = @env.args()
  for i in 1..<args.length() {
    if args[i] == "--repo-root" && i + 1 < args.length() {
      state.repo_dir = args[i + 1]
    }
  }
  @gpui.after(16UL, ANIM_TIMER_ID)
  @gpui.run(
    fn() { render_view(state) },
    fn(event) {
      if event.type_ == "timer" && event.timer_id == ANIM_TIMER_ID {
        if state.playing {
          state.sun_angle_rad = state.sun_angle_rad + 0.035 * state.speed_mult
          if state.sun_angle_rad > 200.0 * @math.PI {
            state.sun_angle_rad = 0.0
          }
          @gpui.after(16UL, ANIM_TIMER_ID)
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_MBT_ID {
        if event.cancelled || event.path == "" {
          state.status = "Export cancelled"
        } else {
          match state.to_params() {
            Err(msg) => state.status = "Cannot export: " + msg
            Ok(params) => {
              @fs.write_string_to_file(event.path, state.to_mbt_program(params)) catch {
                _ => {
                  state.status = "Write failed for " + event.path
                  return
                }
              }
              state.status = "Exported MBT -> " + event.path
            }
          }
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_DIALOG_ID {
        if event.cancelled || event.path == "" {
          state.status = "Export cancelled"
        } else {
          match state.to_params() {
            Err(msg) => state.status = "Cannot export: " + msg
            Ok(params) =>
              match @wolfrom.wolfrom_gearbox(params) {
                Err(e) => state.status = "Build error: " + e.message()
                Ok(comp) => {
                  let step_text = comp.to_design().to_step_file()
                  @fs.write_string_to_file(event.path, step_text) catch {
                    _ => {
                      state.status = "Write failed for " + event.path
                      return
                    }
                  }
                  state.status = "Exported STEP -> " + event.path
                }
              }
          }
        }
      }
    },
    title="Wolfrom Gearbox Studio",
    width=960,
    height=720,
  )
}
