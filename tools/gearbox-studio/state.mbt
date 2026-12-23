///|
/// State, topology parameters, validation, telemetry, STEP/MBTX/3MF export for
/// Gearbox Studio — supporting all 6 coaxial gearbox topologies in
/// `gmlewis/step/components/*`.

///|
#derive(Eq)
enum GearboxKind {
  Planetary
  SteppedPlanetary
  Wolfrom
  Cycloidal
  Harmonic
  FlatHarmonic
}

///|
fn GearboxKind::display_name(self : GearboxKind) -> String {
  match self {
    Planetary => "Planetary"
    SteppedPlanetary => "Stepped"
    Wolfrom => "Wolfrom"
    Cycloidal => "Cycloidal"
    Harmonic => "Harmonic"
    FlatHarmonic => "Flat Harmonic"
  }
}

///|
fn GearboxKind::slug(self : GearboxKind) -> String {
  match self {
    Planetary => "planetary"
    SteppedPlanetary => "stepped"
    Wolfrom => "wolfrom"
    Cycloidal => "cycloidal"
    Harmonic => "harmonic"
    FlatHarmonic => "flat-harmonic"
  }
}

///|
fn GearboxKind::supports_elbows(self : GearboxKind) -> Bool {
  match self {
    Planetary | SteppedPlanetary | Wolfrom => true
    Cycloidal | Harmonic | FlatHarmonic => false
  }
}

///|
priv struct StudioState {
  mut kind : GearboxKind
  /// Herringbone elbows for planetary, stepped planetary, and Wolfrom;
  /// `0` builds straight spur gears.
  mut num_elbows : Int32
  // Planetary params
  mut plan_module_mm : Double
  mut plan_sun_teeth : Int32
  mut plan_planet_teeth : Int32
  mut plan_planet_count : Int32
  mut plan_gear_len_mm : Double
  // Stepped planetary params
  mut step_module_mm : Double
  mut step_sun_teeth : Int32
  mut step_p1_teeth : Int32
  mut step_p2_teeth : Int32
  mut step_planet_count : Int32
  // Wolfrom 3K params
  mut wolf_module_mm : Double
  mut wolf_sun_teeth : Int32
  mut wolf_planet_teeth : Int32
  mut wolf_ring_diff : Int32
  mut wolf_planet_count : Int32
  // Cycloidal params
  mut cyc_lobes : Int32
  mut cyc_pin_circle_mm : Double
  mut cyc_ring_pin_mm : Double
  mut cyc_ecc_mm : Double
  mut cyc_disks : Int32
  // Cup Harmonic params
  mut harm_module_mm : Double
  mut harm_flex_teeth : Int32
  mut harm_tooth_diff : Int32
  mut harm_gear_len_mm : Double
  mut harm_wall_mm : Double
  // Flat Harmonic params
  mut fharm_module_mm : Double
  mut fharm_flex_teeth : Int32
  mut fharm_tooth_diff : Int32
  mut fharm_ring_len_mm : Double
  mut fharm_wall_mm : Double
  // Goal ratio search
  mut goal_text : String
  mut recommendations : Array[GearboxRecommendation]
  // Playback & UI state
  mut playing : Bool
  mut speed_mult : Double
  mut input_angle_rad : Double
  mut status : String
  mut repo_dir : String
  /// Last directory used for a successful file export dialog.
  mut export_dir : String
  /// In-flight background export, `None` when idle.
  mut export_job : ExportJob?
}

///|
fn StudioState::new() -> StudioState {
  {
    kind: GearboxKind::Planetary,
    num_elbows: 4,
    plan_module_mm: 2.0,
    plan_sun_teeth: 12,
    plan_planet_teeth: 20,
    plan_planet_count: 4,
    plan_gear_len_mm: 10.0,
    step_module_mm: 1.5,
    step_sun_teeth: 12,
    step_p1_teeth: 24,
    step_p2_teeth: 10,
    step_planet_count: 3,
    wolf_module_mm: 1.5,
    wolf_sun_teeth: 12,
    wolf_planet_teeth: 18,
    wolf_ring_diff: 3,
    wolf_planet_count: 3,
    cyc_lobes: 11,
    cyc_pin_circle_mm: 42.0,
    cyc_ring_pin_mm: 3.0,
    cyc_ecc_mm: 1.5,
    cyc_disks: 2,
    harm_module_mm: 1.0,
    harm_flex_teeth: 60,
    harm_tooth_diff: 2,
    harm_gear_len_mm: 12.0,
    harm_wall_mm: 1.2,
    fharm_module_mm: 1.0,
    fharm_flex_teeth: 60,
    fharm_tooth_diff: 2,
    fharm_ring_len_mm: 10.0,
    fharm_wall_mm: 1.2,
    goal_text: "85",
    recommendations: [],
    playing: true,
    speed_mult: 1.0,
    input_angle_rad: 0.0,
    status: "Ready — choose gearbox topology, enter a goal ratio, or export STEP / 3MF",
    repo_dir: "",
    export_dir: "",
    export_job: None,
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
fn fmt3(v : Double) -> String {
  let scaled = (v * 1000.0).round().to_int()
  let neg = scaled < 0
  let abs_s = if neg { -scaled } else { scaled }
  let whole = abs_s / 1000
  let frac = abs_s % 1000
  let prefix = if neg { "-" } else { "" }
  let frac_str = if frac < 10 {
    "00\{frac}"
  } else if frac < 100 {
    "0\{frac}"
  } else {
    "\{frac}"
  }
  "\{prefix}\{whole}.\{frac_str}"
}

///|
fn safe_bore_radius(module_mm : Double, teeth : Int32) -> Double {
  let root_r = module_mm * (teeth.to_double() / 2.0 - 1.25)
  let b = (root_r * 0.42).min(root_r - 1.6)
  if b < 1.2 {
    0.0
  } else {
    b
  }
}

///|
fn StudioState::planetary_params(
  self : StudioState,
) -> Result[@planetary.HerringbonePlanetaryParams, @common.SpecError] {
  let sun_bore = safe_bore_radius(self.plan_module_mm, self.plan_sun_teeth)
  let planet_bore = safe_bore_radius(
    self.plan_module_mm,
    self.plan_planet_teeth,
  )
  let ring_teeth = self.plan_sun_teeth + 2 * self.plan_planet_teeth
  @planetary.HerringbonePlanetaryParams::new(
    module_mm=self.plan_module_mm,
    gear_length_mm=self.plan_gear_len_mm,
    num_elbows=self.num_elbows,
    sun_hole_radius_mm=sun_bore,
    planet_hole_radius_mm=planet_bore,
    sun_teeth=self.plan_sun_teeth,
    planet_count=self.plan_planet_count,
    planet_teeth=self.plan_planet_teeth,
    ring_teeth~,
  )
}

///|
fn StudioState::stepped_params(
  self : StudioState,
) -> Result[@stepped.SteppedPlanetaryParams, @common.SpecError] {
  let sun_bore = safe_bore_radius(self.step_module_mm, self.step_sun_teeth)
  let min_zp = if self.step_p1_teeth < self.step_p2_teeth {
    self.step_p1_teeth
  } else {
    self.step_p2_teeth
  }
  let planet_bore = safe_bore_radius(self.step_module_mm, min_zp)
  @stepped.SteppedPlanetaryParams::new(
    module_mm=self.step_module_mm,
    sun_teeth=self.step_sun_teeth,
    planet_sun_teeth=self.step_p1_teeth,
    planet_ring_teeth=self.step_p2_teeth,
    planet_count=self.step_planet_count,
    num_elbows=self.num_elbows,
    sun_bore_radius_mm=sun_bore,
    planet_bore_radius_mm=planet_bore,
  )
}

///|
fn StudioState::wolfrom_params(
  self : StudioState,
) -> Result[@wolfrom.WolfromParams, @common.SpecError] {
  let sun_bore = safe_bore_radius(self.wolf_module_mm, self.wolf_sun_teeth)
  let planet_bore = safe_bore_radius(
    self.wolf_module_mm,
    self.wolf_planet_teeth,
  )
  @wolfrom.WolfromParams::new(
    module_mm=self.wolf_module_mm,
    sun_teeth=self.wolf_sun_teeth,
    planet_teeth=self.wolf_planet_teeth,
    ring_tooth_diff=self.wolf_ring_diff,
    planet_count=self.wolf_planet_count,
    num_elbows=self.num_elbows,
    sun_bore_radius_mm=sun_bore,
    planet_bore_radius_mm=planet_bore,
  )
}

///|
fn StudioState::cycloidal_params(
  self : StudioState,
) -> Result[@cycloidal.CycloidalParams, @common.SpecError] {
  let r_pc = self.cyc_pin_circle_mm
  let out_pc = r_pc * 0.56
  let out_pin_r = (r_pc * 0.072).max(2.0)
  let ecc_bearing_r = (r_pc * 0.24)
    .max(6.0)
    .min(out_pc - out_pin_r - self.cyc_ecc_mm - 2.0)
  let in_bore = (ecc_bearing_r * 0.45).max(2.5)
  @cycloidal.CycloidalParams::new(
    num_lobes=self.cyc_lobes,
    pin_circle_radius_mm=r_pc,
    ring_pin_radius_mm=self.cyc_ring_pin_mm,
    eccentricity_mm=self.cyc_ecc_mm,
    num_disks=self.cyc_disks,
    output_pin_circle_radius_mm=out_pc,
    output_pin_radius_mm=out_pin_r,
    eccentric_bearing_outer_radius_mm=ecc_bearing_r,
    input_bore_radius_mm=in_bore,
  )
}

///|
fn StudioState::harmonic_params(
  self : StudioState,
) -> Result[@harmonic.HarmonicParams, @common.SpecError] {
  let inner_r = self.harm_module_mm * self.harm_flex_teeth.to_double() / 2.0 -
    1.25 * self.harm_module_mm -
    self.harm_wall_mm
  let in_bore = (inner_r * 0.28).max(2.0).min(inner_r - 3.0)
  @harmonic.HarmonicParams::new(
    module_mm=self.harm_module_mm,
    flexspline_teeth=self.harm_flex_teeth,
    tooth_diff=self.harm_tooth_diff,
    gear_length_mm=self.harm_gear_len_mm,
    flex_wall_mm=self.harm_wall_mm,
    input_bore_radius_mm=if in_bore > 1.0 { in_bore } else { 2.0 },
  )
}

///|
fn StudioState::flat_harmonic_params(
  self : StudioState,
) -> Result[@harmonic.FlatHarmonicParams, @common.SpecError] {
  let inner_r = self.fharm_module_mm * self.fharm_flex_teeth.to_double() / 2.0 -
    1.25 * self.fharm_module_mm -
    self.fharm_wall_mm
  let in_bore = (inner_r * 0.28).max(2.0).min(inner_r - 3.0)
  @harmonic.FlatHarmonicParams::new(
    module_mm=self.fharm_module_mm,
    flexspline_teeth=self.fharm_flex_teeth,
    tooth_diff=self.fharm_tooth_diff,
    ring_length_mm=self.fharm_ring_len_mm,
    flex_wall_mm=self.fharm_wall_mm,
    input_bore_radius_mm=if in_bore > 1.0 { in_bore } else { 2.0 },
  )
}

///|
fn StudioState::current_ratio(self : StudioState) -> Double {
  match self.kind {
    Planetary => {
      let zr = self.plan_sun_teeth + 2 * self.plan_planet_teeth
      1.0 + zr.to_double() / self.plan_sun_teeth.to_double()
    }
    SteppedPlanetary => {
      let zr = self.step_sun_teeth + self.step_p1_teeth + self.step_p2_teeth
      1.0 +
      (zr * self.step_p1_teeth).to_double() /
      (self.step_sun_teeth * self.step_p2_teeth).to_double()
    }
    Wolfrom => {
      let zr1 = self.wolf_sun_teeth + 2 * self.wolf_planet_teeth
      let zr2 = zr1 + self.wolf_ring_diff
      let denom = (self.wolf_sun_teeth * self.wolf_ring_diff).to_double()
      if denom.abs() < 1.0e-9 {
        0.0
      } else {
        ((self.wolf_sun_teeth + zr1) * zr2).to_double() / denom
      }
    }
    Cycloidal => self.cyc_lobes.to_double()
    Harmonic =>
      self.harm_flex_teeth.to_double() / self.harm_tooth_diff.to_double()
    FlatHarmonic =>
      self.fharm_flex_teeth.to_double() / self.fharm_tooth_diff.to_double()
  }
}

///|
fn StudioState::build_component(
  self : StudioState,
) -> Result[@common.Component, String] {
  match self.kind {
    Planetary =>
      match self.planetary_params() {
        Ok(p) =>
          match @planetary.herringbone_planetary_gearbox(p) {
            Ok(c) => Ok(c)
            Err(e) => Err(e.to_string())
          }
        Err(e) => Err(e.to_string())
      }
    SteppedPlanetary =>
      match self.stepped_params() {
        Ok(p) =>
          match @stepped.stepped_planetary_gearbox(p) {
            Ok(c) => Ok(c)
            Err(e) => Err(e.to_string())
          }
        Err(e) => Err(e.to_string())
      }
    Wolfrom =>
      match self.wolfrom_params() {
        Ok(p) =>
          match @wolfrom.wolfrom_gearbox(p) {
            Ok(c) => Ok(c)
            Err(e) => Err(e.to_string())
          }
        Err(e) => Err(e.to_string())
      }
    Cycloidal =>
      match self.cycloidal_params() {
        Ok(p) =>
          match @cycloidal.cycloidal_gearbox(p) {
            Ok(c) => Ok(c)
            Err(e) => Err(e.to_string())
          }
        Err(e) => Err(e.to_string())
      }
    Harmonic =>
      match self.harmonic_params() {
        Ok(p) =>
          match @harmonic.harmonic_gearbox(p) {
            Ok(c) => Ok(c)
            Err(e) => Err(e.to_string())
          }
        Err(e) => Err(e.to_string())
      }
    FlatHarmonic =>
      match self.flat_harmonic_params() {
        Ok(p) =>
          match @harmonic.flat_harmonic_gearbox(p) {
            Ok(c) => Ok(c)
            Err(e) => Err(e.to_string())
          }
        Err(e) => Err(e.to_string())
      }
  }
}

///|
fn StudioState::build_step(self : StudioState) -> Result[String, String] {
  match self.build_component() {
    Ok(comp) => {
      let csg = comp.to_design().to_csg_step()
      evaluate_csg_text(csg, self.repo_dir)
    }
    Err(e) => Err(e)
  }
}

///|
/// Returns the parent directory of `path`, or `""` when it has no separator.
fn export_path_parent(path : String) -> String {
  let mut last_sep = -1
  let mut i = 0
  for ch in path {
    if ch == '/' || ch == '\\' {
      last_sep = i
    }
    i += 1
  }
  if last_sep < 0 {
    ""
  } else if last_sep == 0 {
    "/"
  } else {
    String::unsafe_substring(path, start=0, end=last_sep)
  }
}

///|
/// Directory the next save dialog should open in: the last directory chosen
/// by the user, falling back to the repository root before any export.
fn StudioState::export_directory(self : StudioState) -> String {
  if self.export_dir != "" {
    self.export_dir
  } else {
    self.repo_dir
  }
}

///|
/// Remembers the directory of a chosen export path for subsequent dialogs.
fn StudioState::remember_export_path(self : StudioState, path : String) -> Unit {
  let parent = export_path_parent(path)
  if parent != "" {
    self.export_dir = parent
  }
}

///|
fn StudioState::suggested_stem(self : StudioState) -> String {
  match self.kind {
    Planetary =>
      "planetary-z\{self.plan_sun_teeth}-p\{self.plan_planet_teeth}-n\{self.plan_planet_count}"
    SteppedPlanetary =>
      "stepped-z\{self.step_sun_teeth}-p1\{self.step_p1_teeth}-p2\{self.step_p2_teeth}-n\{self.step_planet_count}"
    Wolfrom =>
      "wolfrom-z\{self.wolf_sun_teeth}-p\{self.wolf_planet_teeth}-d\{self.wolf_ring_diff}-n\{self.wolf_planet_count}"
    Cycloidal => "cycloidal-l\{self.cyc_lobes}-d\{self.cyc_disks}"
    Harmonic => "harmonic-zf\{self.harm_flex_teeth}-dz\{self.harm_tooth_diff}"
    FlatHarmonic =>
      "flat-harmonic-zf\{self.fharm_flex_teeth}-dz\{self.fharm_tooth_diff}"
  }
}

///|
fn StudioState::to_mbt_program(self : StudioState) -> String {
  let stem = self.suggested_stem()
  let package_name = match self.kind {
    Planetary => "planetary"
    SteppedPlanetary => "stepped"
    Wolfrom => "wolfrom"
    Cycloidal => "cycloidal"
    Harmonic => "harmonic"
    FlatHarmonic => "harmonic"
  }
  let buf = StringBuilder()
  buf.write_string("---\n")
  buf.write_string("import {\n")
  buf.write_string("  \"gmlewis/step/cad\",\n")
  buf.write_string("  \"gmlewis/step/components/")
  buf.write_string(package_name)
  buf.write_string("\",\n")
  buf.write_string("  \"moonbitlang/async\",\n")
  buf.write_string("  \"moonbitlang/async/fs\",\n")
  buf.write_string("  \"moonbitlang/async/process\",\n")
  buf.write_string("  \"moonbitlang/core/builtin\",\n")
  buf.write_string("  \"moonbitlang/core/env\",\n")
  buf.write_string("  \"moonbitlang/core/string\",\n")
  buf.write_string("}\n")
  buf.write_string("---\n\n")
  buf.write_string("// Generated by Gearbox Studio (gmlewis/step)\n")
  buf.write_string("// Topology: \{self.kind.display_name()}\n")
  buf.write_string("// Run with: moon run <file>.mbtx -- [options]\n\n")
  buf.write_string(mbtx_runtime_src())
  buf.write_string("\n\n///|\n")
  buf.write_string("fn mbtx_build_design() -> @cad.Design {\n")
  match self.kind {
    Planetary => {
      let sun_bore = safe_bore_radius(self.plan_module_mm, self.plan_sun_teeth)
      let planet_bore = safe_bore_radius(
        self.plan_module_mm,
        self.plan_planet_teeth,
      )
      let zr = self.plan_sun_teeth + 2 * self.plan_planet_teeth
      buf.write_string(
        "  let params = @planetary.HerringbonePlanetaryParams::new(\n",
      )
      buf.write_string("    module_mm=\{fmt2(self.plan_module_mm)},\n")
      buf.write_string("    gear_length_mm=\{fmt1(self.plan_gear_len_mm)},\n")
      buf.write_string("    num_elbows=\{self.num_elbows},\n")
      buf.write_string("    sun_teeth=\{self.plan_sun_teeth},\n")
      buf.write_string("    planet_teeth=\{self.plan_planet_teeth},\n")
      buf.write_string("    ring_teeth=\{zr},\n")
      buf.write_string("    planet_count=\{self.plan_planet_count},\n")
      buf.write_string("    sun_hole_radius_mm=\{fmt2(sun_bore)},\n")
      buf.write_string("    planet_hole_radius_mm=\{fmt2(planet_bore)},\n")
      buf.write_string("  ).unwrap()\n")
      buf.write_string(
        "  let comp = @planetary.herringbone_planetary_gearbox(params).unwrap()\n",
      )
    }
    SteppedPlanetary => {
      let sun_bore = safe_bore_radius(self.step_module_mm, self.step_sun_teeth)
      let min_zp = if self.step_p1_teeth < self.step_p2_teeth {
        self.step_p1_teeth
      } else {
        self.step_p2_teeth
      }
      let planet_bore = safe_bore_radius(self.step_module_mm, min_zp)
      buf.write_string("  let params = @stepped.SteppedPlanetaryParams::new(\n")
      buf.write_string("    module_mm=\{fmt2(self.step_module_mm)},\n")
      buf.write_string("    sun_teeth=\{self.step_sun_teeth},\n")
      buf.write_string("    planet_sun_teeth=\{self.step_p1_teeth},\n")
      buf.write_string("    planet_ring_teeth=\{self.step_p2_teeth},\n")
      buf.write_string("    planet_count=\{self.step_planet_count},\n")
      buf.write_string("    num_elbows=\{self.num_elbows},\n")
      buf.write_string("    sun_bore_radius_mm=\{fmt2(sun_bore)},\n")
      buf.write_string("    planet_bore_radius_mm=\{fmt2(planet_bore)},\n")
      buf.write_string("  ).unwrap()\n")
      buf.write_string(
        "  let comp = @stepped.stepped_planetary_gearbox(params).unwrap()\n",
      )
    }
    Wolfrom => {
      let sun_bore = safe_bore_radius(self.wolf_module_mm, self.wolf_sun_teeth)
      let planet_bore = safe_bore_radius(
        self.wolf_module_mm,
        self.wolf_planet_teeth,
      )
      buf.write_string("  let params = @wolfrom.WolfromParams::new(\n")
      buf.write_string("    module_mm=\{fmt2(self.wolf_module_mm)},\n")
      buf.write_string("    sun_teeth=\{self.wolf_sun_teeth},\n")
      buf.write_string("    planet_teeth=\{self.wolf_planet_teeth},\n")
      buf.write_string("    ring_tooth_diff=\{self.wolf_ring_diff},\n")
      buf.write_string("    planet_count=\{self.wolf_planet_count},\n")
      buf.write_string("    num_elbows=\{self.num_elbows},\n")
      buf.write_string("    sun_bore_radius_mm=\{fmt2(sun_bore)},\n")
      buf.write_string("    planet_bore_radius_mm=\{fmt2(planet_bore)},\n")
      buf.write_string("  ).unwrap()\n")
      buf.write_string(
        "  let comp = @wolfrom.wolfrom_gearbox(params).unwrap()\n",
      )
    }
    Cycloidal => {
      let r_pc = self.cyc_pin_circle_mm
      let out_pc = r_pc * 0.56
      let out_pin_r = (r_pc * 0.072).max(2.0)
      buf.write_string("  let params = @cycloidal.CycloidalParams::new(\n")
      buf.write_string("    num_lobes=\{self.cyc_lobes},\n")
      buf.write_string("    pin_circle_radius_mm=\{fmt1(r_pc)},\n")
      buf.write_string(
        "    ring_pin_radius_mm=\{fmt1(self.cyc_ring_pin_mm)},\n",
      )
      buf.write_string("    eccentricity_mm=\{fmt2(self.cyc_ecc_mm)},\n")
      buf.write_string("    num_disks=\{self.cyc_disks},\n")
      buf.write_string("    output_pin_circle_radius_mm=\{fmt1(out_pc)},\n")
      buf.write_string("    output_pin_radius_mm=\{fmt2(out_pin_r)},\n")
      buf.write_string("  ).unwrap()\n")
      buf.write_string(
        "  let comp = @cycloidal.cycloidal_gearbox(params).unwrap()\n",
      )
    }
    Harmonic => {
      buf.write_string("  let params = @harmonic.HarmonicParams::new(\n")
      buf.write_string("    module_mm=\{fmt2(self.harm_module_mm)},\n")
      buf.write_string("    flexspline_teeth=\{self.harm_flex_teeth},\n")
      buf.write_string("    tooth_diff=\{self.harm_tooth_diff},\n")
      buf.write_string("    gear_length_mm=\{fmt1(self.harm_gear_len_mm)},\n")
      buf.write_string("    flex_wall_mm=\{fmt1(self.harm_wall_mm)},\n")
      buf.write_string("  ).unwrap()\n")
      buf.write_string(
        "  let comp = @harmonic.harmonic_gearbox(params).unwrap()\n",
      )
    }
    FlatHarmonic => {
      buf.write_string("  let params = @harmonic.FlatHarmonicParams::new(\n")
      buf.write_string("    module_mm=\{fmt2(self.fharm_module_mm)},\n")
      buf.write_string("    flexspline_teeth=\{self.fharm_flex_teeth},\n")
      buf.write_string("    tooth_diff=\{self.fharm_tooth_diff},\n")
      buf.write_string("    ring_length_mm=\{fmt1(self.fharm_ring_len_mm)},\n")
      buf.write_string("    flex_wall_mm=\{fmt1(self.fharm_wall_mm)},\n")
      buf.write_string("  ).unwrap()\n")
      buf.write_string(
        "  let comp = @harmonic.flat_harmonic_gearbox(params).unwrap()\n",
      )
    }
  }
  buf.write_string(
    "  comp.to_design(documentation=\"Generated by Gearbox Studio (gmlewis/step)\")\n",
  )
  buf.write_string("}\n\n")
  buf.write_string("///|\n")
  buf.write_string("async fn main {\n")
  buf.write_string("  mbtx_run_design_cli(\n")
  buf.write_string("    @env.args()[1:].to_owned(),\n")
  buf.write_string("    \"\{stem}\",\n")
  buf.write_string("    \"Gearbox Studio: \{self.kind.display_name()}\",\n")
  buf.write_string("    \"\{stem}\",\n")
  buf.write_string("    \"\{self.repo_dir}\",\n")
  buf.write_string("    mbtx_build_design,\n")
  buf.write_string("  )\n")
  buf.write_string("}\n")
  buf.to_string()
}

///|
/// Searches for the nearest `(zs, zp)` around the current teeth that permits
/// `target_n` equally spaced planets.
fn fit_planets(zs0 : Int32, zp0 : Int32, target_n : Int32) -> (Int32, Int32) {
  let mut best_zs = zs0
  let mut best_zp = zp0
  let mut best_cost = 999999
  for dzs in -8..<=8 {
    let zs = zs0 + dzs
    if zs < 8 {
      continue
    }
    for dzp in -8..<=8 {
      let zp = zp0 + dzp
      if zp < 8 {
        continue
      }
      let zr = zs + 2 * zp
      if (zs + zr) % target_n != 0 {
        continue
      }
      if !@wolfrom.wolfrom_possible_planets(zs, zp, zr).contains(target_n) {
        continue
      }
      let cost = dzs.abs() * 2 + dzp.abs()
      if cost < best_cost {
        best_cost = cost
        best_zs = zs
        best_zp = zp
      }
    }
  }
  (best_zs, best_zp)
}

///|
/// Searches for the nearest `(zs, zp1)` for a Stepped Planetary stage that
/// allows `target_n` planets without tip interference.
fn fit_stepped_planets(state : StudioState, target_n : Int32) -> (Int32, Int32) {
  let zs0 = state.step_sun_teeth
  let zp1_0 = state.step_p1_teeth
  let mut best_zs = zs0
  let mut best_zp1 = zp1_0
  let mut best_cost = 999999
  for dzs in -8..<=8 {
    let zs = zs0 + dzs
    if zs < 8 {
      continue
    }
    for dzp in -8..<=8 {
      let zp1 = zp1_0 + dzp
      if zp1 < 10 {
        continue
      }
      if (zs + zp1) % target_n != 0 {
        continue
      }
      let min_zp = if zp1 < state.step_p2_teeth {
        zp1
      } else {
        state.step_p2_teeth
      }
      let ok = @stepped.SteppedPlanetaryParams::new(
          module_mm=state.step_module_mm,
          sun_teeth=zs,
          planet_sun_teeth=zp1,
          planet_ring_teeth=state.step_p2_teeth,
          planet_count=target_n,
          sun_bore_radius_mm=safe_bore_radius(state.step_module_mm, zs),
          planet_bore_radius_mm=safe_bore_radius(state.step_module_mm, min_zp),
        )
        is Ok(_)
      if !ok {
        continue
      }
      let cost = dzs.abs() * 2 + dzp.abs()
      if cost < best_cost {
        best_cost = cost
        best_zs = zs
        best_zp1 = zp1
      }
    }
  }
  (best_zs, best_zp1)
}

///|
#borrow(cmd)
extern "C" fn c_system(cmd : Bytes) -> Int32 = "system"

///|
fn shell_quote(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('\'')
  for ch in s {
    if ch == '\'' {
      buf.write_string("'\"'\"'")
    } else {
      buf.write_char(ch)
    }
  }
  buf.write_char('\'')
  buf.to_string()
}

///|
fn run_shell_command(cmd : String) -> Int32 {
  let bytes = @utf8.encode(cmd + "\u0000")
  c_system(bytes)
}

///|
fn first_line_of_text(text : String) -> String {
  match text.split("\n").next() {
    Some(line) => line.trim().to_owned()
    None => ""
  }
}

///|
/// The user-facing STEP is always baked: a CSG tree is evaluated to a flat,
/// trimmed B-Rep with `scripts/csg_eval.py`. Boolean-free designs pass through.
fn evaluate_csg_text(
  text : String,
  repo_dir : String,
) -> Result[String, String] {
  if !text.contains("BOOLEAN_RESULT(") {
    return Ok(text)
  }
  let repo = if repo_dir != "" { repo_dir } else { "." }
  let script = repo + "/scripts/csg_eval.py"
  if !@fs.path_exists(script) {
    return Err(
      "CSG evaluator not found at \{script}; pass --repo-root with the repository root",
    )
  }
  let in_path = "/tmp/gearbox-studio-csg-in.step"
  let out_path = "/tmp/gearbox-studio-csg-out.step"
  let log_path = "/tmp/gearbox-studio-csg.log"
  @fs.write_string_to_file(in_path, text) catch {
    _ => return Err("Write failed for " + in_path)
  }
  let cmd = "PATH=\"$HOME/.venvs/ocp/bin:/opt/homebrew/bin:/usr/local/bin:$PATH\" python3 " +
    shell_quote(script) +
    " " +
    shell_quote(in_path) +
    " -o " +
    shell_quote(out_path) +
    " >" +
    shell_quote(log_path) +
    " 2>&1"
  let code = run_shell_command(cmd)
  let _ = @fs.remove_file(in_path) catch { _ => () }
  if code != 0 || !@fs.path_exists(out_path) {
    let detail = @fs.read_file_to_string(log_path) catch { _ => "" }
    return Err(
      "CSG evaluation failed (exit \{code}): \{first_line_of_text(detail)}",
    )
  }
  let flat = @fs.read_file_to_string(out_path) catch {
    _ => return Err("Cannot read " + out_path)
  }
  let _ = @fs.remove_file(out_path) catch { _ => () }
  Ok(flat)
}

///|
/// Exports the current gearbox as an OrcaSlicer-ready 3MF file by generating
/// its ISO 10303-21 STEP file and converting it via `scripts/step-to-3mf`
/// (OCCT tessellation + native MoonBit 3MF XML/ZIP packager).
fn StudioState::export_3mf(
  self : StudioState,
  out_path : String,
) -> Result[String, String] {
  let step_text = match self.build_step() {
    Ok(text) => text
    Err(e) => return Err("Cannot build STEP: " + e)
  }
  let tmp_step = "/tmp/gearbox-studio-\{self.kind.slug()}-export.step"
  let log_path = "/tmp/gearbox-studio-3mf.log"
  @fs.write_string_to_file(tmp_step, step_text) catch {
    _ => return Err("Failed to write temporary STEP file " + tmp_step)
  }
  let repo = if self.repo_dir != "" { self.repo_dir } else { "." }
  let prebuilt = repo +
    "/_build/native/release/build/scripts/step-to-3mf/step-to-3mf.exe"
  let provenance_cmd = "gearbox-studio --kind \{self.kind.slug()} --export-3mf \{out_path}"
  let path_env = "PATH=\"$HOME/.moon/bin:$HOME/.venvs/ocp/bin:/opt/homebrew/bin:/usr/local/bin:$PATH\""
  let cmd = if @fs.path_exists(prebuilt) {
    "\{path_env} \{shell_quote(prebuilt)} --repo-dir \{shell_quote(repo)} --command \{shell_quote(provenance_cmd)} \{shell_quote(tmp_step)} \{shell_quote(out_path)} >\{shell_quote(log_path)} 2>&1"
  } else {
    "cd \{shell_quote(repo)} && \{path_env} moon run --release scripts/step-to-3mf -- --repo-dir \{shell_quote(repo)} --command \{shell_quote(provenance_cmd)} \{shell_quote(tmp_step)} \{shell_quote(out_path)} >\{shell_quote(log_path)} 2>&1"
  }
  let code = run_shell_command(cmd)
  let _ = @fs.remove_file(tmp_step) catch { _ => () }
  if code != 0 || !@fs.path_exists(out_path) {
    let detail = @fs.read_file_to_string(log_path) catch { _ => "" }
    let first_line = match detail.split("\n").next() {
      Some(line) => line.trim().to_owned()
      None => ""
    }
    let msg = if first_line != "" {
      "3MF export failed: " + first_line
    } else {
      "3MF export failed (exit \{code}); check \{log_path}"
    }
    return Err(msg)
  }
  Ok("Exported 3MF -> " + out_path)
}
