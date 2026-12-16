///|
/// scripts/gear-clearance — clearance between the gears of a planetary, stepped
/// planetary, or Wolfrom stage, without OCCT.
///
/// The stage is built with the library's own builder, cut into horizontal
/// slices, and every pair of layers close enough to touch is measured. The
/// reported clearance is the smallest gap between the two materials in a slice;
/// a negative value is an overlap. Use it to see whether gears mesh and how
/// much backlash a design has left, in seconds and with no Python or OCCT.
///
/// ```bash
/// moon run scripts/gear-clearance -- --gearbox stepped
/// moon run scripts/gear-clearance -- --gearbox wolfrom --num-elbows 0 --tolerance 0.1
/// moon run scripts/gear-clearance -- --gearbox planetary --planet-count 4 --slices 5
/// ```
///
/// This is a pre-filter. Slices are polygons, so a small negative value may be
/// a sampling artifact and a small positive one may hide contact on the true
/// curved surfaces. Confirm the result on the real solids, for example with
/// `--step` and `python3 scripts/check-interference.py <file>`.
///
/// Only the assembled pose is checked. Exit status is 1 when any pair overlaps.

///|
/// One measured pair of layers.
struct PairResult {
  a : String
  b : String
  mut clearance_mm : Double
  mut z_mm : Double
}

///|
fn help_text() -> String {
  [
    "scripts/gear-clearance — clearance between the gears of a planetary stage (no OCCT)",
    "", "Stage (required):", "  --gearbox NAME     planetary | stepped | wolfrom",
    "  --num-elbows N     Herringbone elbows per gear; 0 = straight (default 4 for",
    "                     planetary, 0 for stepped and wolfrom)", "  --helix DEG        Helix angle for herringbone gears (default 30)",
    "  --module MM        Gear module (default: the builder's default)", "  --sun-teeth N      Sun tooth count",
    "  --planet-teeth N   Planet tooth count (planetary, wolfrom)", "  --planet-sun-teeth N    Large planet tier, stepped only",
    "  --planet-ring-teeth N  Small planet tier, stepped only", "  --planet-count N   Number of planets",
    "  --tolerance MM     Flank backlash in mm", "", "Measurement:", "  --slices N         Number of horizontal slices (default 9)",
    "  --margin MM        Report pairs closer than this; others are counted (default 1.0)",
    "  --step PATH        Also write the stage as a STEP file", "  --help, -h         Show this help",
    "", "Output: one line per pair of layers closer than the margin with the smallest",
    "clearance over all slices and where it occurs. Negative = overlap.",
  ].join("\n")
}

///|
fn get_opt(args : Array[String], name : String) -> String? {
  for i, a in args {
    if a == "--" + name && i + 1 < args.length() {
      return Some(args[i + 1])
    }
    let prefix = "--" + name + "="
    if a.has_prefix(prefix) {
      return Some(a[prefix.length():].to_owned())
    }
  }
  None
}

///|
fn opt_double(args : Array[String], name : String) -> Double? {
  match get_opt(args, name) {
    Some(s) =>
      Some(
        @string.parse_double(s.trim().to_owned()) catch {
          _ => @cli.die("error: --" + name + " needs a number, got '" + s + "'")
        },
      )
    None => None
  }
}

///|
fn opt_int(args : Array[String], name : String) -> Int32? {
  match get_opt(args, name) {
    Some(s) =>
      Some(
        @string.parse_int(s.trim().to_owned()) catch {
          _ =>
            @cli.die("error: --" + name + " needs an integer, got '" + s + "'")
        },
      )
    None => None
  }
}

///|
fn opt_int_or(args : Array[String], name : String, fallback : Int32) -> Int32 {
  match opt_int(args, name) {
    Some(v) => v
    None => fallback
  }
}

///|
fn opt_double_or(
  args : Array[String],
  name : String,
  fallback : Double,
) -> Double {
  match opt_double(args, name) {
    Some(v) => v
    None => fallback
  }
}

///|
/// Builds the stage with the library's own builders, so its poses are the
/// ones the exported STEP file has.
fn build_gearbox(args : Array[String]) -> @common.Component {
  let kind = match get_opt(args, "gearbox") {
    Some(k) => k
    None =>
      @cli.die(
        "error: --gearbox planetary|stepped|wolfrom is required; see --help",
      )
  }
  let helix = opt_double_or(args, "helix", 30.0)
  match kind {
    "planetary" => {
      let elbows = opt_int_or(args, "num-elbows", 4)
      let params = match
        @planetary.HerringbonePlanetaryParams::new(
          module_mm=opt_double_or(args, "module", 1.5),
          gear_length_mm=opt_double_or(args, "gear-length", 10.0),
          helix_angle_deg=helix,
          num_elbows=elbows,
          tolerance_mm=opt_double_or(
            args,
            "tolerance",
            @common.DEFAULT_GEAR_TOLERANCE_MM,
          ),
          sun_teeth=opt_int_or(args, "sun-teeth", 12),
          planet_teeth=opt_int_or(args, "planet-teeth", 18),
          planet_count=opt_int_or(args, "planet-count", 3),
        ) {
        Ok(p) => p
        Err(e) => @cli.die("error: " + e.message())
      }
      match @planetary.herringbone_planetary_gearbox(params) {
        Ok(c) => c
        Err(e) => @cli.die("error: " + e.message())
      }
    }
    "stepped" => {
      let params = match
        @stepped.SteppedPlanetaryParams::new(
          module_mm=opt_double_or(args, "module", 1.5),
          sun_teeth=opt_int_or(args, "sun-teeth", 12),
          planet_sun_teeth=opt_int_or(args, "planet-sun-teeth", 24),
          planet_ring_teeth=opt_int_or(args, "planet-ring-teeth", 10),
          planet_count=opt_int_or(args, "planet-count", 3),
          num_elbows=opt_int_or(args, "num-elbows", 0),
          helix_angle_deg=helix,
          tolerance_mm=opt_double_or(
            args,
            "tolerance",
            @common.DEFAULT_GEAR_TOLERANCE_MM,
          ),
        ) {
        Ok(p) => p
        Err(e) => @cli.die("error: " + e.message())
      }
      match @stepped.stepped_planetary_gearbox(params) {
        Ok(c) => c
        Err(e) => @cli.die("error: " + e.message())
      }
    }
    "wolfrom" => {
      let params = match
        @wolfrom.WolfromParams::new(
          module_mm=opt_double_or(args, "module", 1.5),
          sun_teeth=opt_int_or(args, "sun-teeth", 12),
          planet_teeth=opt_int_or(args, "planet-teeth", 18),
          ring_tooth_diff=opt_int_or(args, "ring-tooth-diff", 3),
          planet_count=opt_int_or(args, "planet-count", 3),
          num_elbows=opt_int_or(args, "num-elbows", 0),
          helix_angle_deg=helix,
          tolerance_mm=opt_double_or(
            args,
            "tolerance",
            @common.DEFAULT_GEAR_TOLERANCE_MM,
          ),
        ) {
        Ok(p) => p
        Err(e) => @cli.die("error: " + e.message())
      }
      match @wolfrom.wolfrom_gearbox(params) {
        Ok(c) => c
        Err(e) => @cli.die("error: " + e.message())
      }
    }
    other =>
      @cli.die(
        "error: unknown --gearbox '" +
        other +
        "' (use planetary, stepped, or wolfrom)",
      )
  }
}

///|
/// Layer name without the component-name prefix.
fn short_name(name : String) -> String {
  let mut cut = 0
  for i in 0..<name.length() {
    if name[i] == '/' {
      cut = i + 1
    }
  }
  name[cut:].to_owned()
}

///|
/// World heights of the two ends of a layer's extrusion or sweep axis,
/// `(one end, other end)`; `None` for shapes without such an axis.
fn axis_end_heights(
  shape : @cad.Shape,
  placement : @common.Placement,
) -> (Double, Double)? {
  let (origin, axis, length) = match shape.section_axis() {
    Ok(a) => a
    Err(_) => return None
  }
  let top = (
    origin.0 + axis.0 * length,
    origin.1 + axis.1 * length,
    origin.2 + axis.2 * length,
  )
  Some((placement.apply_point(origin).2, placement.apply_point(top).2))
}

///|
/// World heights the component's material spans, `(lowest, highest)`.
fn z_range(component : @common.Component) -> (Double, Double) {
  let mut lo = 1.0e30
  let mut hi = -1.0e30
  for layer in component.layers() {
    match axis_end_heights(layer.shape, layer.placement) {
      Some((z0, z1)) => {
        lo = lo.min(z0.min(z1))
        hi = hi.max(z0.max(z1))
      }
      None => ()
    }
  }
  (lo, hi)
}

///|
/// Slice heights across the stage, inset a hair from the end faces.
fn slice_heights(lo : Double, hi : Double, count : Int32) -> Array[Double] {
  let n = if count < 2 { 2 } else { count }
  let inset = (hi - lo).abs() * 1.0e-6 + 1.0e-6
  let out : Array[Double] = []
  for k in 0..<n {
    let t = k.to_double() / (n - 1).to_double()
    out.push(lo + inset + (hi - lo - 2.0 * inset) * t)
  }
  out
}

///|
/// Runs the measurement. Returns the pairs closer than `margin` and the
/// number of pairs that are farther away at every slice.
fn measure(
  component : @common.Component,
  slices : Int32,
  margin : Double,
) -> (Array[PairResult], Int32) {
  let (lo, hi) = z_range(component)
  let best : Array[PairResult] = []
  let seen_pairs : Array[String] = []
  let mut far_away = 0
  for z in slice_heights(lo, hi, slices) {
    let sections = match component.xy_section(z) {
      Ok(s) => s
      Err(e) => @cli.die("error at z=\{z}: " + e.message())
    }
    for i in 0..<sections.length() {
      for j in (i + 1)..<sections.length() {
        let a = sections[i]
        let b = sections[j]
        if !boxes_near(
            @collision.section_bounds(a),
            @collision.section_bounds(b),
            margin,
          ) {
          continue
        }
        let clearance = @collision.layer_clearance(a, b)
        let name_a = short_name(a.name)
        let name_b = short_name(b.name)
        let mut known = -1
        for k, p in best {
          if p.a == name_a && p.b == name_b {
            known = k
          }
        }
        if known < 0 && clearance >= margin {
          // Not close at this slice; remembered once it is close anywhere.
          if !seen_pairs.contains(name_a + "/" + name_b) {
            far_away = far_away + 1
            seen_pairs.push(name_a + "/" + name_b)
          }
          continue
        }
        if known < 0 {
          best.push({ a: name_a, b: name_b, clearance_mm: clearance, z_mm: z, })
        } else if clearance < best[known].clearance_mm {
          best[known].clearance_mm = clearance
          best[known].z_mm = z
        }
      }
    }
  }
  (best, far_away)
}

///|
fn boxes_near(
  a : (Double, Double, Double, Double),
  b : (Double, Double, Double, Double),
  margin : Double,
) -> Bool {
  a.0 <= b.2 + margin &&
  b.0 <= a.2 + margin &&
  a.1 <= b.3 + margin &&
  b.1 <= a.3 + margin
}

///|
fn format_clearance(value : Double) -> String {
  if value < 0.0 {
    "OVERLAP " + (-value).to_string()
  } else {
    value.to_string()
  }
}

///|
fn run(args : Array[String]) -> (@common.Component, Bool) {
  let component = build_gearbox(args)
  let slices = opt_int_or(args, "slices", 9)
  let margin = opt_double_or(args, "margin", 1.0)
  let (pairs, far_away) = measure(component, slices, margin)
  let (lo, hi) = z_range(component)
  println("component: \{component.name()}")
  println(
    "slices: \{slices} between z=\{lo} mm and z=\{hi} mm; margin \{margin} mm",
  )
  println("clearance in mm; negative means the two layers overlap")
  if pairs.is_empty() {
    println("no layer pair comes within \{margin} mm")
  }
  for p in pairs {
    println(
      "\{format_clearance(p.clearance_mm)}  \{p.a} / \{p.b}  (at z=\{p.z_mm})",
    )
  }
  if far_away > 0 {
    println("(\{far_away} pair-slice checks were \{margin} mm or more apart)")
  }
  (component, pairs.any(fn(p) { p.clearance_mm < 0.0 }))
}

///|
async fn main {
  let args = @env.args().iter().drop(1).collect()
  if args.contains("--help") || args.contains("-h") || args.is_empty() {
    println(help_text())
    return
  }
  let (component, overlaps) = run(args)
  match get_opt(args, "step") {
    Some(path) => component.write_step(Some(path), checked=true)
    None => ()
  }
  if overlaps {
    @cli.eprintln("error: at least one layer pair overlaps")
    abort("")
  }
}
