///|
/// 39-axial-snap-fit
///
/// Concentric Ø32 x 7 mm test pucks (simulating two stacked gears with an
/// 8 mm center bore) joined by N support-free 45-degree revolved split
/// snap-fit connectors.
///
/// Modes (`--part`):
/// - `assembled` (default): coaxial vertical assembly with male pins seated in
///   the mating female undercut sockets (`female_puck` at `z = puckHeight`).
/// - `exploded`: vertical coaxial split (`female_puck` lifted by `--gap` mm)
///   with axial dashed alignment trace lines through every snap pin.
/// - `print`: side-by-side print-bed layout (`x = ±spacing`) for support-free
///   printing of both halves flat on the build plate.
/// - `lower`: export only the male (pin) puck at the origin in its print
///   orientation.
/// - `upper`: export only the female (socket) puck flipped 180 degrees about X
///   and seated on the build plate (`z = 0`), matching the upper-part print
///   orientation of the wolfrom and stepped gearboxes.

///|
/// Flips a part 180 degrees about its X axis and seats it on the build plate
/// (`z = 0`), recentering it in Y.
fn flip_to_bed(node : @cad.SceneNode, total_len : Double) -> @cad.SceneNode {
  let (_, _, y0, y1, _, z1) = node.bounding_box()
  let cy = (y0 + y1) / 2.0
  let flipped = node.rotate_x(180.0)
  let (_, _, fy0, fy1, fz0, _) = flipped.bounding_box()
  let fcy = (fy0 + fy1) / 2.0
  flipped.translate(y=-cy - fcy, z=-fz0 + (total_len - z1))
}

///|
async fn main {
  let spec = @output.with_output_args(
    {
      "count": @cli.opt_int(
        3,
        help="Number of snap-fit pins on the bolt circle (3–6, default 3)",
        min=1,
      ),
      "bcd": @cli.opt_double(
        20.0,
        help="Bolt circle diameter for snap pins in mm (default 20.0)",
        min=8.0,
      ),
      "puckDiam": @cli.opt_double(
        32.0,
        help="Test puck outer diameter in mm (default 32.0)",
        min=16.0,
      ),
      "puckHeight": @cli.opt_double(
        7.0,
        help="Test puck thickness in mm (default 7.0)",
        min=4.0,
      ),
      "boreDiam": @cli.opt_double(
        8.0,
        help="Central shaft bore diameter in mm (default 8.0)",
        min=0.0,
      ),
      "baseRadius": @cli.opt_double(
        3.0,
        help="Snap pin base radius at mating face in mm (default 3.0)",
        min=1.0,
      ),
      "neckRadius": @cli.opt_double(
        2.5,
        help="Snap pin neck radius in mm (default 2.5)",
        min=0.8,
      ),
      "neckHeight": @cli.opt_double(
        4.0,
        help="Snap pin neck height in mm (default 4.0)",
        min=1.5,
      ),
      "undercut": @cli.opt_double(
        0.30,
        help="Radial barb undercut in mm (default 0.30)",
        min=0.05,
      ),
      "tipRadius": @cli.opt_double(
        1.8,
        help="Flat tip radius in mm (default 1.8)",
        min=0.5,
      ),
      "clearance": @cli.opt_double(
        0.10,
        help="Radial clearance between male pin and female void in mm (default 0.10)",
        min=0.0,
      ),
      "slots": @cli.opt_int(
        2,
        help="Number of vertical flex slots (mandatory >= 1; 1=split, 2=cross, default 2)",
        min=1,
      ),
      "slotWidth": @cli.opt_double(
        0.9,
        help="Vertical flex slot width in mm (default 0.9)",
        min=0.3,
      ),
      "part": @cli.opt_string(
        help="Layout/export mode: assembled (default), exploded, print (side-by-side), lower, or upper",
      ),
      "gap": @cli.opt_double(
        18.0,
        help="Vertical explode separation in mm for --part exploded (default 18.0)",
        min=2.0,
      ),
      "scScript": @cli.opt_string(
        help="Write a native SolidCraft JSON command script (sub-second, for live GUI streaming or solidcraft-cli run)",
      ),
    },
    out_help="Output evaluated STEP path (default /tmp/39-axial-snap-fit.step)",
  )
  guard @cli.parse(
      spec,
      prog="39-axial-snap-fit",
      description="Support-free 45-degree revolved axial snap-fit test pair.",
    )
    is Some(args) else {
    return
  }

  let count = args.int("count")
  let bcd = args.double("bcd")
  let puck_diam = args.double("puckDiam")
  let puck_h = args.double("puckHeight")
  let bore_diam = args.double("boreDiam")
  let out_path = args.string_opt("out").unwrap_or("/tmp/39-axial-snap-fit.step")

  let params = match
    @fasteners.AxialSnapPinParams::new(
      base_radius_mm=args.double("baseRadius"),
      neck_radius_mm=args.double("neckRadius"),
      neck_height_mm=args.double("neckHeight"),
      undercut_mm=args.double("undercut"),
      tip_radius_mm=args.double("tipRadius"),
      clearance_mm=args.double("clearance"),
      num_slots=args.int("slots"),
      slot_width_mm=args.double("slotWidth"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }

  let spacing = puck_diam / 2.0 + 4.0
  let part_mode = args.string_opt("part").unwrap_or("assembled").to_lower()
  let gap_mm = args.double("gap")
  let single_lower = part_mode == "lower"
  let single_upper = part_mode == "upper"
  let include_lower = single_lower ||
    part_mode == "assembled" ||
    part_mode == "exploded" ||
    part_mode == "print"
  let include_upper = single_upper ||
    part_mode == "assembled" ||
    part_mode == "exploded" ||
    part_mode == "print"

  // Helper to build a test puck with a 0.35 mm bottom elephant-foot chamfer.
  // RevolvedProfile::chamfered_tube / chamfered_cylinder take outer/inner diameters.
  let make_puck_blank = fn(label : String, color : @cad.Rgb) -> @cad.SceneNode {
    let body = if bore_diam > 0.5 {
      @cad.RevolvedProfile::chamfered_tube(
        puck_diam,
        bore_diam,
        puck_h,
        outer_bottom_chamfer=0.35,
        inner_bottom_chamfer=0.35,
      )
    } else {
      @cad.RevolvedProfile::chamfered_cylinder(
        puck_diam,
        puck_h,
        bottom_chamfer=0.35,
      )
    }
    body.as_shape().with_name(label).with_color(color)
  }

  // Define the snap-fit ring once and apply both halves with zero for-loops!
  let snap = @fasteners.AxialSnapFit::ring(
    params,
    count~,
    bolt_circle_diam_mm=bcd,
  )
  let (male_puck, female_puck) = snap.join_pair(
    make_puck_blank("snap_fit_male_puck", @cad.Rgb::orange()),
    make_puck_blank("snap_fit_female_puck", @cad.Rgb::blue()),
    base_z_mm=puck_h,
    mating_z_mm=0.0,
  )

  let (male_placement, female_placement, add_traces) = match part_mode {
    "print" =>
      (
        @common.Placement::translation(-spacing, 0.0, 0.0),
        @common.Placement::translation(spacing, 0.0, 0.0),
        false,
      )
    "exploded" =>
      (
        @common.Placement::identity(),
        @common.Placement::translation(0.0, 0.0, puck_h + gap_mm),
        true,
      )
    "assembled" =>
      (
        @common.Placement::identity(),
        @common.Placement::translation(0.0, 0.0, puck_h),
        false,
      )
    "lower" | "upper" =>
      (@common.Placement::identity(), @common.Placement::identity(), false)
    _ => {
      @cli.eprintln(
        "error: unknown --part '\{part_mode}' (expected assembled, exploded, print, lower, or upper)",
      )
      abort("")
    }
  }

  let design_name = if single_lower || single_upper {
    "39-axial-snap-fit-\{part_mode}"
  } else {
    "39-axial-snap-fit"
  }
  let mut design = @cad.Design::new(
    name=design_name,
    description="Support-free 45-deg revolved axial snap-fit test pair",
  )
  if include_lower {
    design = design.add(
      male_puck.translate(
        x=male_placement.trans.0,
        y=male_placement.trans.1,
        z=male_placement.trans.2,
      ),
    )
  }
  let female_export_flip = if single_upper {
    @common.Placement::at(0.0, 0.0, puck_h, rx=180.0)
  } else {
    @common.Placement::identity()
  }
  if include_upper {
    let placed = female_puck.translate(
      x=female_placement.trans.0,
      y=female_placement.trans.1,
      z=female_placement.trans.2,
    )
    design = design.add(
      if single_upper {
        flip_to_bed(placed, puck_h)
      } else {
        placed
      },
    )
  }

  // In exploded mode, emit one axial trace rod per snap pin so `step_to_glb.py`
  // exports dashed snap-alignment lines into `explode.json` for the web viewer.
  if add_traces {
    let r_bcd = bcd / 2.0
    let trace_color = @cad.Rgb::new(0.38, 0.65, 0.98)
    for k in 0..<count {
      let theta = 2.0 * @math.PI * k.to_double() / count.to_double()
      let px = r_bcd * @math.cos(theta)
      let py = r_bcd * @math.sin(theta)
      let trace_node = @cad.Cylinder::new(0.35, gap_mm)
        .with_name("explode_trace_snap_\{k + 1}")
        .with_color(trace_color)
        .translate(x=px, y=py, z=puck_h)
      design = design.add(trace_node)
    }
  }

  let connectors : Array[@common.MateConnector] = []
  if include_lower {
    connectors.push_iter(
      snap
      .male_connectors(prefix="male-pin", z_mm=puck_h)
      .map(fn(c) { c.transformed(male_placement) })
      .iter(),
    )
  }
  if include_upper {
    let female_connector_placement = female_export_flip.compose(
      female_placement,
    )
    connectors.push_iter(
      snap
      .female_connectors(prefix="female-socket", z_mm=0.0)
      .map(fn(c) { c.transformed(female_connector_placement) })
      .iter(),
    )
  }
  if bore_diam > 0.5 {
    if include_lower {
      connectors.push(
        @common.MateConnector::new(
          "male-puck-bore",
          placement=@common.Placement::translation(0.0, 0.0, puck_h).compose(
            male_placement,
          ),
          axis=(0.0, 0.0, 1.0),
          kind=@common.MateKind::CylindricalBore,
          gender=@common.MateGender::Female,
          diameter_mm=bore_diam,
          depth_mm=puck_h,
          description="male puck center bore",
        ),
      )
    }
    if include_upper {
      connectors.push(
        @common.MateConnector::new(
          "female-puck-bore",
          placement=female_export_flip.compose(female_placement),
          axis=if single_upper { (0.0, 0.0, 1.0) } else { (0.0, 0.0, -1.0) },
          kind=@common.MateKind::CylindricalBore,
          gender=@common.MateGender::Female,
          diameter_mm=bore_diam,
          depth_mm=puck_h,
          description="female puck center bore",
        ),
      )
    }
  }
  match args.string_opt("scScript") {
    Some(sc_path) => {
      @output.write_connectors_sidecar(design_name, connectors, Some(sc_path))
      design.write_solidcraft_script(sc_path)
      if @output.verbose_enabled() {
        println("Wrote SolidCraft script: " + sc_path)
      }
      return
    }
    None => ()
  }
  @output.write_output_evaluated_for(
    args,
    design,
    default_step=Some(out_path),
    connectors~,
  )
}
