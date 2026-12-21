///|
/// components/examples/cycloidal
///
/// Parameterized cycloidal drive gearbox with optional internal strengthening
/// micro-fissures and separate printable part exports (`--part assembled|ring|disks|eccentric`).
///
/// ```bash
/// ./run-example.sh cycloidal --3mf
/// ./run-example.sh cycloidal --lobes 15 --pinCircle 32 --eccentricity 1.5 --disks 2 --3mf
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
    "lobes": @cli.opt_int(
      11,
      short='l',
      help="Number of cycloidal disk lobes (reduction ratio, default 11)",
      min=3,
    ),
    "pinCircle": @cli.opt_double(
      26.0,
      short='R',
      help="Outer ring pin circle radius in mm (default 26.0)",
      min=8.0,
    ),
    "pinRadius": @cli.opt_double(
      2.0,
      help="Outer ring pin radius in mm (default 2.0)",
      min=0.5,
    ),
    "eccentricity": @cli.opt_double(
      1.2,
      short='e',
      help="Input cam eccentricity in mm (default 1.2)",
      min=0.2,
    ),
    "disks": @cli.opt_int(
      2,
      short='d',
      help="Number of phased cycloidal disks (1 or 2, default 2)",
      min=1,
      max=2,
    ),
    "diskThickness": @cli.opt_double(
      8.0,
      short='t',
      help="Axial thickness of each cycloidal disk in mm (default 8.0)",
      min=2.0,
    ),
    "diskGap": @cli.opt_double(
      1.0,
      help="Axial clearance gap between dual disks in mm (default 1.0)",
      min=0.0,
    ),
    "outputPins": @cli.opt_int(
      6,
      help="Number of output drive pins (default 6)",
      min=3,
    ),
    "outputPinCircle": @cli.opt_double(
      14.0,
      help="Output pin circle radius in mm (default 14.0)",
      min=4.0,
    ),
    "outputPinRadius": @cli.opt_double(
      2.0,
      help="Output pin radius in mm (default 2.0)",
      min=0.5,
    ),
    "inputBore": @cli.opt_double(
      4.0,
      help="Input shaft bore radius in mm (default 4.0)",
      min=1.0,
    ),
    "eccentricRadius": @cli.opt_double(
      7.0,
      help="Eccentric bearing outer radius in mm (default 7.0)",
      min=2.0,
    ),
    "outerWall": @cli.opt_double(
      5.0,
      help="Outer housing ring wall thickness in mm (default 5.0)",
      min=1.5,
    ),
    "inputDeg": @cli.opt_double(
      0.0,
      help="Input cam rotation angle in degrees (default 0.0)",
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), ring, disks, or eccentric",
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
      prog="components/examples/cycloidal",
      description="Parameterized cycloidal drive gearbox with internal strengthening micro-fissures.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @comp_cycloidal.CycloidalParams::new(
      num_lobes=args.int("lobes"),
      pin_circle_radius_mm=args.double("pinCircle"),
      ring_pin_radius_mm=args.double("pinRadius"),
      eccentricity_mm=args.double("eccentricity"),
      num_disks=args.int("disks"),
      disk_thickness_mm=args.double("diskThickness"),
      disk_gap_mm=args.double("diskGap"),
      output_pin_count=args.int("outputPins"),
      output_pin_circle_radius_mm=args.double("outputPinCircle"),
      output_pin_radius_mm=args.double("outputPinRadius"),
      input_bore_radius_mm=args.double("inputBore"),
      eccentric_bearing_outer_radius_mm=args.double("eccentricRadius"),
      outer_wall_mm=args.double("outerWall"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let motions = if part == "assembled" &&
    params.num_disks <= 2 &&
    args.double("inputDeg") == 0.0 {
    build_motions(params)
  } else {
    []
  }
  if @output.handle_motion_output(args, "cycloidal", motions) {
    return
  }
  let layout = @comp_cycloidal.cycloidal_layout(params)
  let comp = match
    @comp_cycloidal.cycloidal_gearbox(params, input_deg=args.double("inputDeg")) {
    Ok(c) => c.with_motions(motions)
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  let disk_avoid : Array[(Double, Double, Double)] = []
  for i in 0..<params.output_pin_count {
    let a = 2.0 * @math.PI * i.to_double() / params.output_pin_count.to_double()
    disk_avoid.push(
      (
        params.output_pin_circle_radius_mm * @math.cos(a),
        params.output_pin_circle_radius_mm * @math.sin(a),
        layout.output_hole_radius_mm + 1.0,
      ),
    )
  }
  let mut design = @cad.Design::new(
    name="cycloidal-\{part}",
    description="Cycloidal drive gearbox (\{part})",
    documentation=args.documentation(),
  )
  let mut disk_idx = 0
  for raw_node in comp.nodes() {
    let is_ring = layer_suffix(raw_node.name, "ring") ||
      layer_contains(raw_node.name, "ring-pin-")
    let is_disk = layer_contains(raw_node.name, "disk-")
    let is_ecc = layer_contains(raw_node.name, "eccentric-cam-")
    let is_out_pin = layer_contains(raw_node.name, "output-pin-")
    let keep = match part {
      "assembled" => true
      "ring" => is_ring
      "disks" => is_disk
      "eccentric" => is_ecc || is_out_pin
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
      if layer_suffix(node.name, "ring") {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            layout.ring_inner_radius_mm,
            layout.ring_outer_radius_mm,
          ),
        )
      } else if is_disk {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            params.eccentric_bearing_outer_radius_mm,
            layout.disk_valley_radius_mm,
            avoid_circles=disk_avoid,
          ),
        )
      }
    }
    if part == "disks" && is_disk {
      let pitch = 2.0 * layout.disk_crest_radius_mm + 8.0
      node = translate_to_bed(node).translate(x=disk_idx.to_double() * pitch)
      disk_idx = disk_idx + 1
    } else if part != "assembled" {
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
