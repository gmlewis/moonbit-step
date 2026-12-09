///|
/// 04-pip-hyperboloidal
///
/// A captive, print-in-place skew-axis hyperboloidal gear fidget.
///
/// Two rolling hyperboloidal gears (driver on vertical +Z, driven tilted by
/// `shaftAngle` around +X) are permanently captured on twin skew axle posts
/// rising from a flat stadium base cradle (`z = 0`), each retained between a
/// bottom thrust collar and a 45-degree conical top retention cap. Light
/// build-plate support beneath the gears pops off after printing, leaving both
/// gears permanently captured and free to spin against each other.
///
/// Usage (stdout):
///   moon run examples/04-pip-hyperboloidal -- > fidget.step
///
/// Usage (write file, with FDM printing clearance):
///   ./run-example.sh 04 --tolerance 0.3 -o /tmp/pip-hyperboloidal.step
async fn main {
  let base_args_spec = {
    "module": @cli.opt_double(
      2.0,
      short='m',
      help="Normal gear module at the throat (mm)",
      min=0.0,
      min_exclusive=true,
    ),
    "teeth": @cli.opt_int(16, short='n', help="Driver gear tooth count"),
    "mateTeeth": @cli.opt_int(24, short='N', help="Driven gear tooth count"),
    "shaftAngle": @cli.opt_double(
      35.0,
      short='a',
      help="Skew angle between the two shaft axes (degrees, -45..45)",
    ),
    "contactLength": @cli.opt_double(
      38.0,
      short='L',
      help="Active face length along the contact generatrix (mm)",
      min=0.0,
      min_exclusive=true,
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      short='A',
      help="Normal pressure angle (degrees)",
    ),
    "tolerance": @cli.opt_double(
      @step_common.DEFAULT_GEAR_TOLERANCE_MM,
      short='T',
      help="Target minimum clearance between meshing gear tooth flanks (mm)",
    ),
    "axleClearance": @cli.opt_double(
      0.3,
      short='c',
      help="Radial running clearance between each gear bore and its axle post (mm)",
      min=0.0,
      min_exclusive=true,
    ),
    "bore": @cli.opt_double(
      10.0,
      short='b',
      help="Driver bore diameter (mm, >= 4.0)",
      min=4.0,
    ),
    "mateBore": @cli.opt_double(
      12.0,
      short='B',
      help="Driven bore diameter (mm, >= 4.0)",
      min=4.0,
    ),
    "faceted": @cli.flag(
      help="Emit planar facets instead of smooth ruled B-spline side surfaces",
    ),
  }
  let args_spec = @common.with_output_args(base_args_spec)
  guard @cli.parse(
      args_spec,
      prog="04-pip-hyperboloidal",
      description="Generate a captive print-in-place skew-axis hyperboloidal gear fidget.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @gears.HyperboloidPipParams::new(
      module_mm=args.double("module"),
      teeth=args.int("teeth"),
      mate_teeth=args.int("mateTeeth"),
      shaft_angle_deg=args.double("shaftAngle"),
      pressure_angle_deg=args.double("pressureAngle"),
      contact_length_mm=args.double("contactLength"),
      tolerance_mm=args.double("tolerance"),
      axle_clearance_mm=args.double("axleClearance"),
      driver_bore_diameter_mm=args.double("bore"),
      driven_bore_diameter_mm=args.double("mateBore"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let layout = match @gears.hyperboloid_pip_layout(params) {
    Ok(l) => l
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let pair = match
    @gears.hyperboloid_pip_fidget(params, smooth=!args.flag("faceted")) {
    Ok(a) => a
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let output = @common.output_paths(args)
  if output.step is Some(_) {
    print_layout(layout)
  }
  let design = pair.to_design(documentation=args.documentation())
  @common.write_output(design, output)
}

///|
async fn print_layout(layout : @gears.HyperboloidPipLayout) -> Unit {
  @cli.eprintln(
    "04-pip-hyperboloidal: \{layout.driver.teeth}T : \{layout.driven.teeth}T (ratio \{layout.pair.gear_ratio}:1), shaft_angle=\{layout.pair.shaft_angle_deg} deg",
  )
  @cli.eprintln(
    "  center_distance=\{layout.pair.center_distance_mm} mm, throat_z=\{layout.throat_z_mm} mm, base_h=\{layout.base_thickness_mm} mm, gear_tolerance=\{layout.tolerance_mm} mm, axle_clearance=\{layout.radial_clearance_mm} mm (axial=\{layout.axial_clearance_mm} mm)",
  )
  @cli.eprintln(
    "  driver: beta=\{layout.pair.driver.throat_helix_angle_deg} deg, r_throat=\{layout.pair.driver.throat_pitch_radius_mm} mm, waist=\{layout.pair.driver.waist_ratio}x, axial_len=\{layout.pair.driver.axial_length_mm} mm",
  )
  @cli.eprintln(
    "  driven: beta=\{layout.pair.driven.throat_helix_angle_deg} deg, r_throat=\{layout.pair.driven.throat_pitch_radius_mm} mm, waist=\{layout.pair.driven.waist_ratio}x, axial_len=\{layout.pair.driven.axial_length_mm} mm",
  )
}
