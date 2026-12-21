///|
/// components/examples/planetary
///
/// Generate a herringbone (or straight-spur with `--numElbows 0`) planetary gear set:
///
/// ```bash
/// moon run components/examples/planetary -- \
///   --module 2 --sunTeeth 12 --planetTeeth 12 --planets 3 -o planetary.step
/// ```
///
/// Ring teeth are derived as `sun + 2 * planet`; the equally-spaced-planet
/// condition is enforced.
async fn main {
  let spec = {
    "module": @cli.opt_double(
      2.0,
      short='m',
      help="Gear module in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "sunTeeth": @cli.opt_int(12, short='s', help="Sun tooth count"),
    "planetTeeth": @cli.opt_int(12, short='p', help="Planet tooth count"),
    "planets": @cli.opt_int(
      3,
      short='n',
      help="Number of equally spaced planets",
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      short='A',
      help="Pressure angle in degrees",
    ),
    "faceWidth": @cli.opt_double(
      10.0,
      short='w',
      help="Face width in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "numElbows": @cli.opt_int(
      4,
      short='e',
      help="Herringbone elbow count (0 = straight spur, 4 = herringbone default)",
      min=0,
    ),
    "helixAngle": @cli.opt_double(
      30.0,
      help="Herringbone helix angle in degrees (default 30.0)",
      min=0.0,
      max=45.0,
    ),
    "sunBore": @cli.opt_double(
      6.0,
      short='b',
      help="Sun bore diameter in mm",
      min=0.0,
    ),
    "planetBore": @cli.opt_double(
      4.0,
      short='B',
      help="Planet bore diameter in mm",
      min=0.0,
    ),
    "mode": @cli.opt_string(
      short='M',
      help="Output mode: flat (default) or assembly",
    ),
    "microFissures": @cli.flag(
      help="Enable internal strengthening micro-fissures (recommended for 3D printing / 3MF)",
    ),
    "noMicroFissures": @cli.flag(
      help="Disable internal strengthening micro-fissures",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
    "bbox": @cli.flag(help="Print the assembly bounding box to stderr"),
  }

  // Parse the command line.
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/planetary",
      description="Generate a herringbone (or straight-spur) planetary gear set.",
    )
    is Some(args) else {
    return
  }

  // Solve the gear parameters and build the set.
  let sun_bore_r = args.double("sunBore") / 2.0
  let planet_bore_r = args.double("planetBore") / 2.0
  let hole_type = if planet_bore_r > 0.0 { "Circular" } else { "None" }
  let sun_hole_type = if sun_bore_r > 0.0 { "Circular" } else { "None" }
  let params = match
    @comp_planetary.HerringbonePlanetaryParams::new(
      module_mm=args.double("module"),
      gear_length_mm=args.double("faceWidth"),
      helix_angle_deg=args.double("helixAngle"),
      pressure_angle_deg=args.double("pressureAngle"),
      num_elbows=args.int("numElbows"),
      hole_type~,
      sun_hole_type~,
      sun_hole_radius_mm=sun_bore_r,
      planet_hole_radius_mm=planet_bore_r,
      sun_teeth=args.int("sunTeeth"),
      planet_count=args.int("planets"),
      planet_teeth=args.int("planetTeeth"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let layout = @comp_planetary.herringbone_planetary_layout(params)
  let motions = build_motions(layout)
  if @output.handle_motion_output(args, "planetary", motions) {
    return
  }
  let set = match @comp_planetary.herringbone_planetary_gearbox(params) {
    Ok(c) => c.with_motions(motions)
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  if args.flag("bbox") {
    let (x0, x1, y0, y1, z0, z1) = set.bounding_box()
    @cli.eprintln("bbox: x=[\{x0}, \{x1}] y=[\{y0}, \{y1}] z=[\{z0}, \{z1}]")
  }
  let out_path = args.string_opt("out")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  let build_design = fn() {
    let base = set.to_design(documentation=args.documentation())
    if !use_fissures {
      return base
    }
    let mut d = @cad.Design::new(
      name=base.name,
      description=base.description,
      documentation=args.documentation(),
    )
    for n in base.nodes {
      let updated = if n.name.contains("sun") {
        n.with_extra_holes(
          @cad.micro_fissure_loops(
            params.sun_hole_radius_mm,
            layout.sun.root_radius_mm,
          ),
        )
      } else if n.name.contains("planet") {
        n.with_extra_holes(
          @cad.micro_fissure_loops(
            params.planet_hole_radius_mm,
            layout.planet.root_radius_mm,
          ),
        )
      } else if n.name.contains("ring") {
        n.with_extra_holes(
          @cad.micro_fissure_loops(
            layout.ring.root_radius_mm,
            layout.ring_outer_radius_mm,
          ),
        )
      } else {
        n
      }
      d = d.add(updated)
    }
    d
  }

  // Write the output.
  if @output.write_alternate_output(args, build_design) {
    return
  }
  match args.string_opt("mode").unwrap_or("flat") {
    "flat" | "assembly" =>
      if use_fissures {
        @cad.write_text_file(build_design().to_step_file(), out_path)
        @output.write_connector_sidecar(set, out_path)
      } else {
        set.write_step(out_path, checked=true)
      }
    other => {
      @cli.eprintln("error: unsupported mode: " + other)
      abort("")
    }
  }
}
