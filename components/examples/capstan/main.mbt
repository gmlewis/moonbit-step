///|
/// components/examples/capstan
///
/// Parameterized zero-backlash capstan cable drive with internal strengthening
/// micro-fissures in both drums and separate printable part exports
/// (`--part assembled|capstan|driven`).
///
/// ```bash
/// ./run-example.sh capstan --3mf
/// ./run-example.sh capstan --capstanRadius 8 --drivenRadius 48 --cableDiam 1.2 --crossed --3mf
/// ```

///|
fn layer_suffix(name : String, suffix : String) -> Bool {
  name == suffix || name.has_suffix("/" + suffix)
}

///|
fn translate_to_bed(node : @cad.SceneNode) -> @cad.SceneNode {
  let (_, _, _, _, z0, _) = node.bounding_box()
  node.translate(z=-z0)
}

///|
async fn main {
  let spec = {
    "capstanRadius": @cli.opt_double(
      8.0,
      short='r',
      help="Input capstan drum radius in mm (default 8.0)",
      min=3.0,
    ),
    "drivenRadius": @cli.opt_double(
      40.0,
      short='R',
      help="Output driven drum radius in mm (default 40.0)",
      min=8.0,
    ),
    "cableDiam": @cli.opt_double(
      1.0,
      short='c',
      help="Tendon cable diameter in mm (default 1.0)",
      min=0.2,
    ),
    "drumWidth": @cli.opt_double(
      14.0,
      short='w',
      help="Axial drum face width in mm (default 14.0)",
      min=4.0,
    ),
    "travelDeg": @cli.opt_double(
      180.0,
      help="Output drum travel range in degrees (default 180.0)",
      min=15.0,
    ),
    "clearance": @cli.opt_double(
      2.0,
      help="Radial clearance between drums in mm (default 2.0)",
      min=0.5,
    ),
    "capstanBore": @cli.opt_double(
      3.0,
      help="Capstan shaft bore radius in mm (default 3.0)",
      min=0.0,
    ),
    "drivenBore": @cli.opt_double(
      6.0,
      help="Driven drum bore radius in mm (default 6.0)",
      min=0.0,
    ),
    "crossed": @cli.flag(
      help="Use figure-8 crossed cable routing (reverses output direction)",
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), capstan, or driven",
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
  guard @cli.parse(
      spec,
      prog="components/examples/capstan",
      description="Parameterized zero-backlash capstan cable drive with internal micro-fissures.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @comp_capstan.CapstanParams::new(
      capstan_radius_mm=args.double("capstanRadius"),
      driven_radius_mm=args.double("drivenRadius"),
      cable_diameter_mm=args.double("cableDiam"),
      drum_width_mm=args.double("drumWidth"),
      travel_deg=args.double("travelDeg"),
      clearance_mm=args.double("clearance"),
      capstan_bore_radius_mm=args.double("capstanBore"),
      driven_bore_radius_mm=args.double("drivenBore"),
      crossed=args.flag("crossed"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let comp = match @comp_capstan.capstan_drive(params) {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  let mut design = @cad.Design::new(
    name="capstan-\{part}",
    description="Capstan cable drive (\{part})",
    documentation=args.documentation(),
  )
  for raw_node in comp.nodes() {
    let is_capstan = layer_suffix(raw_node.name, "capstan-drum")
    let is_driven = layer_suffix(raw_node.name, "driven-drum")
    let keep = match part {
      "assembled" => true
      "capstan" => is_capstan
      "driven" => is_driven
      other => {
        @cli.eprintln("error: unsupported --part: " + other)
        abort("")
      }
    }
    if !keep {
      continue
    }
    let mut node = raw_node
    if use_fissures {
      if is_capstan {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            params.capstan_bore_radius_mm,
            params.capstan_radius_mm,
          ),
        )
      } else if is_driven {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            params.driven_bore_radius_mm,
            params.driven_radius_mm,
          ),
        )
      }
    }
    if part != "assembled" {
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
