///|
/// components/examples/hyperboloid_gear
///
/// Generate a parametric skew-axis hyperboloidal gear or meshing gear pair,
/// with optional multi-elbow herringbone teeth (`--numElbows 4` by default).
///
/// ```bash
/// # Default: 16T:24T 4-elbow herringbone hyperboloidal gear pair at 45 deg skew
/// moon run components/examples/hyperboloid_gear -- -o /tmp/hyperboloid-pair.step
///
/// # Classic straight-generatrix hyperboloidal gear pair at 45 deg skew
/// moon run components/examples/hyperboloid_gear -- \
///   --shaftAngle 45 --numElbows 0 -o /tmp/hyperboloid-straight.step
///
/// # Parallel-axis (0 deg) 4-elbow herringbone cylindrical gear pair
/// moon run components/examples/hyperboloid_gear -- \
///   --shaftAngle 0 --numElbows 4 -o /tmp/hyperboloid-parallel.step
///
/// # Single asymmetric (hypoid-shifted) hyperboloidal gear
/// moon run components/examples/hyperboloid_gear -- \
///   --single --axialOffset 10 --shaftAngle 40 -o /tmp/hyperboloid-single.step
/// ```
async fn main {
  let spec = {
    "module": @cli.opt_double(
      2.0,
      short='m',
      help="Normal module at the throat in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "teeth": @cli.opt_int(16, short='n', help="Driver tooth count"),
    "mateTeeth": @cli.opt_int(24, short='N', help="Driven tooth count"),
    "shaftAngle": @cli.opt_double(
      45.0,
      short='a',
      help="Skew angle between the two shaft axes in degrees (0 = parallel)",
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      short='A',
      help="Normal pressure angle in degrees",
    ),
    "contactLength": @cli.opt_double(
      52.0,
      short='L',
      help="Active face length along the contact generatrix in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "axialOffset": @cli.opt_double(
      0.0,
      help="Axial offset along the contact generatrix relative to the throat in mm",
    ),
    "numElbows": @cli.opt_int(
      4,
      short='e',
      help="Number of herringbone elbows (0 = straight generatrix teeth, 4 = 4-elbow herringbone)",
    ),
    "herringboneAngle": @cli.opt_double(
      -1.0,
      help="Herringbone chevron angle in degrees (< 0 uses default: 0 for 0 elbows, 25 for > 0 elbows)",
    ),
    "bore": @cli.opt_double(
      8.0,
      short='b',
      help="Driver straight through-bore diameter in mm (0 = no bore)",
      min=0.0,
    ),
    "mateBore": @cli.opt_double(
      12.0,
      short='B',
      help="Driven straight through-bore diameter in mm (0 = no bore)",
      min=0.0,
    ),
    "backlash": @cli.opt_double(
      0.05,
      help="Per-gear normal tooth-thickness reduction at the throat in mm",
      min=0.0,
    ),
    "offset": @cli.opt_double(
      0.0,
      help="Additional centre-distance offset in mm",
    ),
    "involutePoints": @cli.opt_int(6, help="Sample points per involute flank"),
    "arcPoints": @cli.opt_int(3, help="Sample points per tip/root arc"),
    "single": @cli.flag(help="Write only the driver gear instead of the pair"),
    "faceted": @cli.flag(
      help="Emit planar facets instead of smooth ruled B-spline side surfaces",
    ),
    "mode": @cli.opt_string(
      short='M',
      help="Output mode: flat (default) or assembly",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
    "info": @cli.flag(
      help="Print derived hyperboloid gear geometry summary to stderr",
    ),
    "bbox": @cli.flag(help="Print the bounding box to stderr"),
  }
  @output.add_output_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/hyperboloid_gear",
      description="Generate a parametric skew-axis hyperboloidal gear or meshing pair with optional multi-elbow herringbone teeth.",
    )
    is Some(args) else {
    return
  }
  let module_mm = args.double("module")
  let teeth = args.int("teeth")
  let mate_teeth = args.int("mateTeeth")
  let shaft_angle_deg = args.double("shaftAngle")
  let pressure_angle_deg = args.double("pressureAngle")
  let contact_length_mm = args.double("contactLength")
  let axial_offset_mm = args.double("axialOffset")
  let num_elbows = args.int("numElbows")
  let hb_raw = args.double("herringboneAngle")
  let herringbone_angle_deg : Double? = if hb_raw < 0.0 {
    None
  } else {
    Some(hb_raw)
  }
  let bore_diameter_mm = args.double("bore")
  let mate_bore_diameter_mm = args.double("mateBore")
  let backlash_mm = args.double("backlash")
  let offset_mm = args.double("offset")
  let involute_points = args.int("involutePoints")
  let arc_points = args.int("arcPoints")
  let smooth = !args.flag("faceted")
  let driver = match
    @gears.HyperboloidGearParams::new(
      module_mm~,
      teeth~,
      mate_teeth~,
      shaft_angle_deg~,
      pressure_angle_deg~,
      contact_length_mm~,
      axial_offset_mm~,
      num_elbows~,
      herringbone_angle_deg~,
      bore_diameter_mm~,
      backlash_mm~,
      involute_points~,
      arc_points~,
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let driven = match
    @gears.HyperboloidGearParams::new(
      module_mm~,
      teeth=mate_teeth,
      mate_teeth=teeth,
      shaft_angle_deg~,
      pressure_angle_deg~,
      contact_length_mm~,
      axial_offset_mm~,
      num_elbows~,
      herringbone_angle_deg~,
      bore_diameter_mm=mate_bore_diameter_mm,
      backlash_mm~,
      involute_points~,
      arc_points~,
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  if args.flag("info") {
    let pg = match
      @gears.hyperboloid_pair_geometry(driver, driven, offset_mm~) {
      Ok(g) => g
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    @cli.eprintln(
      "hyperboloid pair: \{teeth}T : \{mate_teeth}T (ratio \{@cad.fmt_double(pg.gear_ratio, None)}:1), shaftAngle=\{@cad.fmt_double(pg.shaft_angle_deg, None)} deg, centerDistance=\{@cad.fmt_double(pg.center_distance_mm, None)} mm, elbows=\{num_elbows}, hbAngle=\{@cad.fmt_double(driver.herringbone_angle_deg, None)} deg",
    )
    @cli.eprintln(
      "  driver: beta=\{@cad.fmt_double(pg.driver.throat_helix_angle_deg, None)} deg, r_throat=\{@cad.fmt_double(pg.driver.throat_pitch_radius_mm, None)} mm, r_end=\{@cad.fmt_double(pg.driver.end_pitch_radius_mm, None)} mm (waist=\{@cad.fmt_double(pg.driver.waist_ratio, None)}x), axialLen=\{@cad.fmt_double(pg.driver.axial_length_mm, None)} mm",
    )
    @cli.eprintln(
      "  driven: beta=\{@cad.fmt_double(pg.driven.throat_helix_angle_deg, None)} deg, r_throat=\{@cad.fmt_double(pg.driven.throat_pitch_radius_mm, None)} mm, r_end=\{@cad.fmt_double(pg.driven.end_pitch_radius_mm, None)} mm (waist=\{@cad.fmt_double(pg.driven.waist_ratio, None)}x), axialLen=\{@cad.fmt_double(pg.driven.axial_length_mm, None)} mm",
    )
  }
  let out_path = args.string_opt("out")
  if args.flag("single") {
    let gear = match @gears.hyperboloid_gear(driver, smooth~) {
      Ok(c) => c
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    if args.flag("bbox") {
      let (x0, x1, y0, y1, z0, z1) = gear.bounding_box()
      @cli.eprintln("bbox: x=[\{x0}, \{x1}] y=[\{y0}, \{y1}] z=[\{z0}, \{z1}]")
    }
    if @output.write_alternate_output(args, fn() { gear.to_design() }) {
      return
    }
    gear.write_step(out_path, checked=true)
    return
  }
  let pair = match
    @gears.hyperboloid_gear_pair(driver, driven, offset_mm~, smooth~) {
    Ok(a) => a
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  if args.flag("bbox") {
    let (x0, x1, y0, y1, z0, z1) = pair.bounding_box()
    @cli.eprintln("bbox: x=[\{x0}, \{x1}] y=[\{y0}, \{y1}] z=[\{z0}, \{z1}]")
  }
  if @output.write_alternate_output(args, fn() { pair.to_design() }) {
    return
  }
  match args.string_opt("mode").unwrap_or("flat") {
    "assembly" => pair.write_assembly_step(out_path)
    "flat" => pair.write_step(out_path, checked=true)
    other => {
      @cli.eprintln("error: unsupported mode: " + other)
      abort("")
    }
  }
}
