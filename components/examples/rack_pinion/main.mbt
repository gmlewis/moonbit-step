///|
/// components/examples/rack_pinion
///
/// Build a rack-and-pinion layout with the basic rack and an involute spur
/// pinion:
///
/// ```bash
/// moon run components/examples/rack_pinion -- \
///   --module 2 --pinionTeeth 20 --rackTeeth 20 -o rack-pinion.step
/// moon run components/examples/rack_pinion -- --mode assembly \
///   -o rack-pinion-assembly.step
/// ./run-example.sh rack_pinion --view       # owner
/// ./run-example.sh --headless rack_pinion    # agents
/// ```
///
/// The rack pitch plane is taken from `rack_pinion_layout`; the pinion is placed
/// at the pitch-radius center distance with a half-pitch phase. This is a
/// static layout, not a kinematic or contact solver. The rack flanks are exact
/// straight basic-rack flanks; the pinion uses the smooth arc-run extrusion
/// (`spur_gear(..., smooth=true)`), one extrusion of its tooth profile with
/// wide cylindrical flank/root faces rather than one planar facet per segment.
/// The two tooth forms do not claim exact conjugacy.
async fn main {
  let spec = {
    "module": @cli.opt_double(
      2.0,
      help="Gear module in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "pinionTeeth": @cli.opt_int(20, help="Pinion tooth count"),
    "rackTeeth": @cli.opt_int(20, help="Rack tooth count"),
    "faceWidth": @cli.opt_double(
      10.0,
      help="Pinion face width in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "thickness": @cli.opt_double(
      10.0,
      help="Rack thickness in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "baseThickness": @cli.opt_double(
      6.0,
      help="Rack base thickness in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "bore": @cli.opt_double(8.0, help="Pinion bore in mm", min=0.0),
    "backlash": @cli.opt_double(
      0.1,
      help="Pinion tooth-thickness backlash in mm",
      min=0.0,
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
    "mode": @cli.opt_string(
      short='M',
      help="Output mode: flat (default) or assembly",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
  }

  // Parse the command line.
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/rack_pinion",
      description="Build a rack-and-pinion layout from the basic rack and an involute pinion.",
    )
    is Some(args) else {
    return
  }

  // Solve the layout and build the rack and pinion.
  let module_mm = args.double("module")
  let pinion_teeth = args.int("pinionTeeth")
  let rack_teeth = args.int("rackTeeth")
  let num_elbows = args.int("numElbows")
  let helix_angle_deg = args.double("helixAngle")
  let face_width = args.double("faceWidth")
  let bore_diam = args.double("bore")
  let backlash = args.double("backlash")
  let layout = match
    @mechanisms.rack_pinion_layout(module_mm, rack_teeth, pinion_teeth) {
    Ok(l) => l
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let rack = match
    @mechanisms.rack_gear(
      module_mm,
      rack_teeth,
      args.double("baseThickness"),
      args.double("thickness"),
      num_elbows~,
      helix_angle_deg~,
    ) {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let pinion = if num_elbows > 0 && helix_angle_deg > 0.0 {
    let outline = @herringbone.hb_gear_outline(
      module_mm, 20.0, pinion_teeth, 4, backlash,
    )
    let holes : Array[Array[(Double, Double)]] = if bore_diam > 0.0 {
      [@herringbone.hb_circle_outline(bore_diam / 2.0, 32, false)]
    } else {
      []
    }
    let seg_len = face_width / (num_elbows + 1).to_double()
    let max_rot = seg_len *
      @math.tan(helix_angle_deg * @math.PI / 180.0) /
      layout.center_distance_mm
    let shape = @herringbone.hb_swept_gear_shape(
      outline,
      holes,
      face_width,
      num_elbows,
      max_rot,
      1.0,
      straight_holes=true,
      straight_outline=false,
      smooth_sides=true,
    )
    let phase_deg = -90.0 - 180.0 / pinion_teeth.to_double()
    @common.Component::new(
      name="herringbone-pinion-m\{@cad.fmt_double(module_mm, None)}-z\{pinion_teeth}",
      metadata=@common.Metadata::new(
        designation="Herringbone pinion m\{@cad.fmt_double(module_mm, None)} z\{pinion_teeth}",
        family="herringbone pinion",
        size="m\{@cad.fmt_double(module_mm, None)}-z\{pinion_teeth}",
        length_mm=face_width,
        source="Parametric herringbone pinion for rack-and-pinion mesh.",
      ),
      description="Herringbone involute pinion matching a herringbone rack.",
    ).add_layer(
      shape,
      name="pinion",
      color=@cad.Rgb::orange(),
      placement=@common.Placement::compose(
        @common.Placement::rotation_z(phase_deg),
        @common.Placement::rotation_x(90.0),
      ),
    )
  } else {
    match
      @gears.SpurGearParams::new(
        module_mm~,
        teeth=pinion_teeth,
        pressure_angle_deg=20.0,
        face_width_mm=face_width,
        bore_diameter_mm=bore_diam,
        backlash_mm=backlash,
      ) {
      Ok(params) =>
        match
          @gears.spur_gear(
            params,
            detail=@common.DetailLevel::Detailed,
            smooth=true,
          ) {
          Ok(c) => c.rotate_z(180.0 / pinion_teeth.to_double())
          Err(e) => {
            @cli.eprintln("error: " + e.message())
            abort("")
          }
        }
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
  }
  let rack_pitch_y = args.double("baseThickness") + layout.pitch_line_mm
  let pinion_y = rack_pitch_y + layout.center_distance_mm
  let pitch = @math.PI * module_mm
  let pinion_x = 0.5 * pitch
  let motions = build_motions(
    2.0,
    layout.center_distance_mm,
    pinion_x,
    pinion_y,
  )
  if @output.handle_motion_output(args, "rack_pinion", motions) {
    return
  }
  let assembly = @assemblies.Assembly::new(
      name="rack-pinion",
      description="Basic rack and involute pinion at the layout pitch-plane center distance.",
    )
    .add(rack, instance_name="rack")
    .add(
      pinion,
      placement=@common.Placement::translation(pinion_x, pinion_y, 0.0),
      instance_name="pinion",
    )
    .with_motions(motions)

  // Write the output.
  if @output.write_alternate_output(args, fn() { assembly.to_design() }) {
    return
  }
  match args.string_opt("mode").unwrap_or("flat") {
    "assembly" => assembly.write_assembly_step(args.string_opt("out"))
    "flat" => assembly.write_step(args.string_opt("out"), checked=true)
    other => {
      @cli.eprintln("error: unsupported mode: " + other)
      abort("")
    }
  }
}
