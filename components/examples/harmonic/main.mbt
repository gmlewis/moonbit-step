///|
/// components/examples/harmonic
///
/// Parameterized strain-wave harmonic drive gearbox (Cup or Flat style) with
/// internal strengthening micro-fissures on the rigid splines and wave generator,
/// and separate printable part exports (`--part assembled|ring|flexspline|wave-gen`).
///
/// ```bash
/// ./run-example.sh harmonic --3mf
/// ./run-example.sh harmonic --style flat --module 0.8 --flexTeeth 60 --3mf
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
    "style": @cli.opt_string(help="Harmonic drive style: cup (default) or flat"),
    "module": @cli.opt_double(
      0.8,
      short='m',
      help="Gear module in mm (default 0.8)",
      min=0.3,
    ),
    "flexTeeth": @cli.opt_int(
      60,
      short='f',
      help="Flexspline tooth count (even, default 60)",
      min=20,
    ),
    "toothDiff": @cli.opt_int(
      2,
      short='d',
      help="Circular spline minus flexspline teeth (even, default 2)",
      min=2,
    ),
    "gearLen": @cli.opt_double(
      12.0,
      short='l',
      help="Active gear engagement length in mm (default 12.0)",
      min=4.0,
    ),
    "cupLen": @cli.opt_double(
      24.0,
      help="Cup flexspline total length in mm (cup style, default 24.0)",
      min=10.0,
    ),
    "ringGap": @cli.opt_double(
      1.5,
      help="Gap between fixed and output rings in mm (flat style, default 1.5)",
      min=0.4,
    ),
    "flexWall": @cli.opt_double(
      1.2,
      help="Flexspline thin-wall thickness in mm (default 1.2)",
      min=0.4,
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      short='A',
      help="Pressure angle in degrees (default 20.0)",
    ),
    "outerWall": @cli.opt_double(
      6.0,
      help="Outer circular spline wall thickness in mm (default 6.0)",
      min=2.0,
    ),
    "inputBore": @cli.opt_double(
      4.0,
      help="Wave generator input bore radius in mm (default 4.0)",
      min=1.0,
    ),
    "deformed": @cli.flag(
      help="Deform flexspline into elliptical meshing state (default unstressed circular for printing)",
    ),
    "inputDeg": @cli.opt_double(
      0.0,
      help="Wave generator input angle in degrees (default 0.0)",
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), ring, flexspline, or wave-gen",
    ),
    "microFissures": @cli.flag(
      help="Enable internal strengthening micro-fissures (recommended for 3D printing / 3MF)",
    ),
    "noMicroFissures": @cli.flag(
      help="Disable internal strengthening micro-fissures on rigid rings and wave generator",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
  }
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/harmonic",
      description="Parameterized strain-wave harmonic drive gearbox (Cup or Flat style).",
    )
    is Some(args) else {
    return
  }
  let style = args.string_opt("style").unwrap_or("cup")
  let part = args.string_opt("part").unwrap_or("assembled")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  // Always print flexspline unstressed when exporting standalone printable parts.
  let deformed = if part == "assembled" { args.flag("deformed") } else { false }
  let motions = if style == "cup" &&
    part == "assembled" &&
    !args.flag("deformed") {
    build_motions(args.int("flexTeeth"), args.int("toothDiff"))
  } else {
    []
  }
  if @output.handle_motion_output(args, "harmonic", motions) {
    return
  }
  let (comp_base, base_layout, out_ring_outer_r) = match style {
    "cup" => {
      let params = match
        @comp_harmonic.HarmonicParams::new(
          module_mm=args.double("module"),
          flexspline_teeth=args.int("flexTeeth"),
          tooth_diff=args.int("toothDiff"),
          gear_length_mm=args.double("gearLen"),
          cup_length_mm=args.double("cupLen"),
          flex_wall_mm=args.double("flexWall"),
          pressure_angle_deg=args.double("pressureAngle"),
          outer_wall_mm=args.double("outerWall"),
          input_bore_radius_mm=args.double("inputBore"),
          deformed~,
        ) {
        Ok(p) => p
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
      let layout = @comp_harmonic.harmonic_layout(params)
      let c = match
        @comp_harmonic.harmonic_gearbox(
          params,
          input_deg=args.double("inputDeg"),
        ) {
        Ok(c) => c
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
      (c, layout, layout.circ_outer_radius_mm)
    }
    "flat" => {
      let params = match
        @comp_harmonic.FlatHarmonicParams::new(
          module_mm=args.double("module"),
          flexspline_teeth=args.int("flexTeeth"),
          tooth_diff=args.int("toothDiff"),
          ring_length_mm=args.double("gearLen"),
          ring_gap_mm=args.double("ringGap"),
          flex_wall_mm=args.double("flexWall"),
          pressure_angle_deg=args.double("pressureAngle"),
          outer_wall_mm=args.double("outerWall"),
          input_bore_radius_mm=args.double("inputBore"),
          deformed~,
        ) {
        Ok(p) => p
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
      let layout = @comp_harmonic.flat_harmonic_layout(params)
      let c = match
        @comp_harmonic.flat_harmonic_gearbox(
          params,
          input_deg=args.double("inputDeg"),
        ) {
        Ok(c) => c
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
      (c, layout.base, layout.output_ring_outer_radius_mm)
    }
    other => {
      @cli.eprintln("error: unsupported --style: " + other)
      abort("")
    }
  }
  let comp = comp_base.with_motions(motions)
  let mut design = @cad.Design::new(
    name="harmonic-\{style}-\{part}",
    description="Harmonic drive gearbox (\{style}, \{part})",
    documentation=args.documentation(),
  )
  let mut ring_idx = 0
  for raw_node in comp.nodes() {
    let is_ring = layer_suffix(raw_node.name, "ring") ||
      layer_suffix(raw_node.name, "ring-fixed") ||
      layer_suffix(raw_node.name, "ring-output")
    let is_flex = layer_contains(raw_node.name, "flexspline")
    let is_wg = layer_suffix(raw_node.name, "wave-generator")
    let keep = match part {
      "assembled" => true
      "ring" => is_ring
      "flexspline" => is_flex
      "wave-gen" => is_wg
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
      if layer_suffix(node.name, "ring") ||
        layer_suffix(node.name, "ring-fixed") {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            base_layout.circ_root_radius_mm,
            base_layout.circ_outer_radius_mm,
          ),
        )
      } else if layer_suffix(node.name, "ring-output") {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            base_layout.circ_root_radius_mm,
            out_ring_outer_r,
          ),
        )
      } else if is_wg {
        node = node.with_extra_holes(
          @cad.micro_fissure_loops(
            args.double("inputBore"),
            base_layout.wave_gen_minor_radius_mm,
          ),
        )
      }
    }
    if part == "ring" && is_ring {
      let pitch = 2.0 * base_layout.circ_outer_radius_mm + 10.0
      node = translate_to_bed(node).translate(x=ring_idx.to_double() * pitch)
      ring_idx = ring_idx + 1
    } else if part == "wave-gen" {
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
