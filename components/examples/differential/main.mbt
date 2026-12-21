///|
/// components/examples/differential
///
/// Parameterized bevel differential gearbox (two opposed input bevel gears
/// driving a perpendicular output bevel gear on a pitch spider).
///
/// ```bash
/// ./run-example.sh differential --3mf
/// ./run-example.sh differential --module 2.0 --inputTeeth 20 --outputTeeth 20 --faceWidth 8.0 --3mf
/// ```

///|
fn layer_contains(name : String, token : String) -> Bool {
  name.contains("/" + token) || name.has_prefix(token)
}

///|
async fn main {
  let spec = {
    "module": @cli.opt_double(
      2.0,
      short='m',
      help="Bevel gear module in mm (default 2.0)",
      min=0.5,
    ),
    "inputTeeth": @cli.opt_int(
      20,
      short='i',
      help="Input bevel gear tooth count (default 20)",
      min=10,
    ),
    "outputTeeth": @cli.opt_int(
      20,
      short='z',
      help="Output bevel gear tooth count (default 20)",
      min=10,
    ),
    "faceWidth": @cli.opt_double(
      8.0,
      short='w',
      help="Bevel face width in mm (default 8.0)",
      min=2.0,
    ),
    "inputBore": @cli.opt_double(
      8.0,
      help="Input gear bore diameter in mm (default 8.0)",
      min=2.0,
    ),
    "outputBore": @cli.opt_double(
      8.0,
      help="Output gear bore diameter in mm (default 8.0)",
      min=2.0,
    ),
    "backlash": @cli.opt_double(
      0.1,
      help="Gear mesh backlash in mm (default 0.1)",
      min=0.0,
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), input-a, input-b, output, or spider",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
  }
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/differential",
      description="Parameterized bevel differential gearbox.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @comp_diff.BevelDifferentialParams::new(
      module_mm=args.double("module"),
      input_teeth=args.int("inputTeeth"),
      output_teeth=args.int("outputTeeth"),
      face_width_mm=args.double("faceWidth"),
      input_bore_diameter_mm=args.double("inputBore"),
      output_bore_diameter_mm=args.double("outputBore"),
      backlash_mm=args.double("backlash"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let motions = build_motions(params.input_teeth, params.output_teeth)
  if @output.handle_motion_output(args, "differential", motions) {
    return
  }
  let comp = match
    @comp_diff.bevel_differential(params, detail=@common.DetailLevel::Detailed) {
    Ok(c) => c.with_motions(motions)
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let mut design = @cad.Design::new(
    name="differential-\{part}",
    description="Bevel differential gearbox (\{part})",
    documentation=args.documentation(),
  )
  for node in comp.nodes() {
    let keep = match part {
      "assembled" => true
      "input-a" => layer_contains(node.name, "input-a-")
      "input-b" => layer_contains(node.name, "input-b-")
      "output" => layer_contains(node.name, "output-")
      "spider" => layer_contains(node.name, "pitch-spider")
      other => {
        @cli.eprintln("error: unsupported --part: " + other)
        abort("")
      }
    }
    if keep {
      design = design.add(node)
    }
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
