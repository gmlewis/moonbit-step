///|
/// components/examples/worm
///
/// Parameterized worm and worm-wheel gearset with internal strengthening
/// micro-fissures on the worm wheel and separate printable part exports
/// (`--part assembled|worm|wheel`).
///
/// ```bash
/// ./run-example.sh worm --3mf
/// ./run-example.sh worm --module 2.0 --starts 1 --wheelTeeth 30 --3mf
/// ```

///|
fn layer_suffix(name : String, suffix : String) -> Bool {
  name == suffix || name.has_suffix("/" + suffix)
}

///|
fn layer_contains(name : String, token : String) -> Bool {
  name.contains("/" + token) || name.has_prefix(token)
}

///|
fn translate_to_bed(node : @cad.SceneNode) -> @cad.SceneNode {
  let (_, _, _, _, z0, _) = node.bounding_box()
  node.translate(z=-z0)
}

///|
async fn main {
  let spec = {
    "module": @cli.opt_double(
      2.0,
      short='m',
      help="Axial module in mm (default 2.0)",
      min=0.5,
    ),
    "starts": @cli.opt_int(
      1,
      short='s',
      help="Number of worm thread starts (default 1)",
      min=1,
      max=6,
    ),
    "wheelTeeth": @cli.opt_int(
      24,
      short='z',
      help="Worm wheel tooth count (default 24)",
      min=10,
    ),
    "wormRadius": @cli.opt_double(
      8.0,
      short='r',
      help="Worm pitch radius in mm (default 8.0)",
      min=3.0,
    ),
    "wormLen": @cli.opt_double(
      36.0,
      short='l',
      help="Worm axial length in mm (default 36.0)",
      min=10.0,
    ),
    "wheelWidth": @cli.opt_double(
      12.0,
      short='w',
      help="Worm wheel face width in mm (default 12.0)",
      min=4.0,
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      short='A',
      help="Pressure angle in degrees (default 20.0)",
    ),
    "wormBore": @cli.opt_double(
      3.0,
      help="Worm shaft bore radius in mm (default 3.0)",
      min=0.0,
    ),
    "wheelBore": @cli.opt_double(
      5.0,
      help="Worm wheel bore radius in mm (default 5.0)",
      min=0.0,
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), worm, or wheel",
    ),
    "microFissures": @cli.flag(
      help="Enable internal strengthening micro-fissures (recommended for 3D printing / 3MF)",
    ),
    "noMicroFissures": @cli.flag(
      help="Disable internal strengthening micro-fissures",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
  }
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/worm",
      description="Parameterized worm and worm-wheel gearset with internal micro-fissures.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @comp_worm.WormGearParams::new(
      module_mm=args.double("module"),
      worm_starts=args.int("starts"),
      wheel_teeth=args.int("wheelTeeth"),
      worm_pitch_radius_mm=args.double("wormRadius"),
      worm_length_mm=args.double("wormLen"),
      wheel_width_mm=args.double("wheelWidth"),
      pressure_angle_deg=args.double("pressureAngle"),
      worm_bore_radius_mm=args.double("wormBore"),
      wheel_bore_radius_mm=args.double("wheelBore"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let layout = @comp_worm.worm_gear_layout(params)
  let motions = build_motions(params, layout)
  if @output.handle_motion_output(args, "worm", motions) {
    return
  }
  let comp = match @comp_worm.worm_gear_drive(params) {
    Ok(c) => c.with_motions(motions)
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  let wheel_root_r = layout.wheel_pitch_radius_mm - 1.25 * params.module_mm
  let mut design = @cad.Design::new(
    name="worm-\{part}",
    description="Worm gear drive (\{part})",
    documentation=args.documentation(),
  )
  for raw_node in comp.nodes() {
    let is_wheel = layer_suffix(raw_node.name, "wheel")
    let is_worm = layer_suffix(raw_node.name, "worm") ||
      layer_suffix(raw_node.name, "worm-core") ||
      layer_contains(raw_node.name, "worm-thread-")
    let keep = match part {
      "assembled" => true
      "wheel" => is_wheel
      "worm" => is_worm
      other => {
        @cli.eprintln("error: unsupported --part: " + other)
        abort("")
      }
    }
    if !keep {
      continue
    }
    let mut node = raw_node
    if use_fissures && is_wheel {
      node = node.with_extra_holes(
        @cad.micro_fissure_loops(params.wheel_bore_radius_mm, wheel_root_r),
      )
    }
    if part == "wheel" {
      node = translate_to_bed(node)
    }
    design = design.add(node)
  }
  let out_path = args.string_opt("out")
  if @output.write_alternate_output(args, fn() { design }) {
    return
  }
  @cad.write_text_file(design.to_step_file(), out_path)
  if part == "assembled" {
    @output.write_connector_sidecar(comp, out_path)
  }
}
