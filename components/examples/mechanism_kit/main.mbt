///|
/// components/examples/mechanisms
///
/// Generate one generic mechanism or structural primitive:
///
/// ```bash
/// moon run components/examples/mechanisms -- --part hinge -o hinge.step
/// moon run components/examples/mechanisms -- --part linkage --length 120 -o link.step
/// moon run components/examples/mechanisms -- --part belt -o belt.step
/// moon run components/examples/mechanisms -- --part oldham -o oldham.step
/// moon run components/examples/mechanisms -- --part rack -o rack.step
/// ```
///
/// All dimensions are millimeters and Z is up unless a part documents another
/// axis. Every part is an engineering envelope; no load, torque, or safety
/// rating is implied.
async fn main {
  let spec = {
    "part": @cli.opt_string(
      short='P',
      help="Part: showcase (default), hinge, clevis, pin, rod-end, linkage, rail, carriage, lead-screw, lead-nut, belt, belt-unequal, cam, roller, oldham, extension-spring, torsion-spring, snap, o-ring, grooved-shaft, bracket, u-bracket, z-bracket, boss, rack, sprocket, chain-segment",
    ),
    "length": @cli.opt_double(
      100.0,
      short='l',
      help="Primary length in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "width": @cli.opt_double(
      20.0,
      short='w',
      help="Primary width in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "height": @cli.opt_double(
      15.0,
      help="Primary height in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "thickness": @cli.opt_double(
      6.0,
      short='t',
      help="Primary thickness in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "diameter": @cli.opt_double(
      8.0,
      short='d',
      help="Primary diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "pinDiameter": @cli.opt_double(
      4.0,
      help="Hinge pin diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "camRadius": @cli.opt_double(
      20.0,
      help="Cam base radius in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "legA": @cli.opt_double(
      100.0,
      help="Bracket base leg in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "legB": @cli.opt_double(
      50.0,
      help="Bracket upright leg in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "baseThickness": @cli.opt_double(
      6.0,
      help="Rack base thickness in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "railBase": @cli.opt_double(
      0.0,
      help="Rail base slab thickness in mm (0 = derived)",
      min=0.0,
    ),
    "bore": @cli.opt_double(5.0, help="Primary bore in mm", min=0.0),
    "grooveWidth": @cli.opt_double(4.0, help="Groove width in mm", min=0.0),
    "grooveDepth": @cli.opt_double(2.0, help="Groove depth in mm", min=0.0),
    "grooveCenter": @cli.opt_double(25.0, help="Groove center in mm", min=0.0),
    "knuckles": @cli.opt_int(3, help="Hinge knuckle count"),
    "leafAngle": @cli.opt_double(
      0.0,
      help="Hinge leaf B opening angle in degrees",
    ),
    "gap": @cli.opt_double(8.0, help="Clevis gap in mm", min=0.0),
    "clearance": @cli.opt_double(0.03, help="Sliding clearance in mm", min=0.0),
    "slotLength": @cli.opt_double(
      0.0,
      help="Adjustment slot length in mm",
      min=0.0,
    ),
    "slotWidth": @cli.opt_double(
      0.0,
      help="Adjustment slot width in mm",
      min=0.0,
    ),
    "eccentricity": @cli.opt_double(5.0, help="Cam eccentricity in mm", min=0.0),
    "wire": @cli.opt_double(
      2.0,
      help="Spring wire diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "coils": @cli.opt_int(8, help="Spring active coils"),
    "segments": @cli.opt_int(16, help="Spring segments per coil"),
    "legLength": @cli.opt_double(10.0, help="Spring leg length in mm", min=0.0),
    "hookLoop": @cli.opt_double(
      0.0,
      help="Extension-spring end-loop radius in mm (0 = straight legs)",
      min=0.0,
    ),
    "hookDepth": @cli.opt_double(
      3.0,
      help="Snap hook engagement depth in mm",
      min=0.0,
    ),
    "rampLength": @cli.opt_double(5.0, help="Snap ramp length in mm", min=0.0),
    "gusset": @cli.opt_double(
      0.0,
      help="Bracket corner gusset size in mm",
      min=0.0,
    ),
    "eyeOuter": @cli.opt_double(
      20.0,
      help="Rod-end eye outer diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "eyeWidth": @cli.opt_double(
      8.0,
      help="Rod-end eye width in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "pulleyB": @cli.opt_double(
      40.0,
      help="Second pulley pitch diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "module": @cli.opt_double(
      2.0,
      help="Rack module in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "teeth": @cli.opt_int(10, help="Rack tooth count"),
    "sprocketTeeth": @cli.opt_int(16, help="ANSI #40 sprocket tooth count"),
    "chainPitches": @cli.opt_int(10, help="ANSI #40 chain-segment pitch count"),
    "threadDiameter": @cli.opt_double(
      6.0,
      help="Tapped thread nominal diameter in mm",
      min=0.0,
    ),
    "threadPitch": @cli.opt_double(
      1.0,
      help="Tapped thread pitch in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "threadDepth": @cli.opt_double(
      10.0,
      help="Tapped thread depth in mm",
      min=0.0,
    ),
    "counterbore": @cli.opt_double(
      0.0,
      help="Boss counterbore diameter in mm",
      min=0.0,
    ),
    "counterboreDepth": @cli.opt_double(
      0.0,
      help="Boss counterbore depth in mm",
      min=0.0,
    ),
    "evaluated": @cli.flag(
      help="Fuse layers and export an SolidCore-evaluated STEP (uses the local SolidCore kernel)",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
  }

  // Parse the command line.
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/mechanisms",
      description="Generate one generic mechanism or structural primitive.",
    )
    is Some(args) else {
    return
  }

  // Build kinematic motion clips for the showcase bench stations.
  let part = args.string_opt("part").unwrap_or("showcase")
  let motions : Array[@common.MotionClip] = if part == "showcase" {
    build_motions()
  } else {
    []
  }
  if @output.handle_motion_output(args, "mechanism_kit", motions) {
    return
  }

  // Build the requested component.
  let length = args.double("length")
  let width = args.double("width")
  let height = args.double("height")
  let thickness = args.double("thickness")
  let diameter = args.double("diameter")
  let bore = args.double("bore")
  let result : Result[@common.Component, @common.SpecError] = match part {
    "showcase" => build_showcase()
    "hinge" =>
      @mechanisms.hinge(
        length,
        width,
        thickness,
        args.double("pinDiameter"),
        knuckles=args.int("knuckles"),
        leaf_angle_deg=args.double("leafAngle"),
      )
    "clevis" =>
      @mechanisms.clevis(
        width,
        height,
        thickness,
        thickness,
        args.double("gap"),
        diameter,
      )
    "pin" =>
      @mechanisms.clevis_pin(diameter, length, diameter * 1.6, length * 0.1)
    "rod-end" =>
      @mechanisms.rod_end(
        args.double("eyeOuter"),
        bore,
        args.double("eyeWidth"),
        diameter,
        length,
      )
    "linkage" =>
      @mechanisms.linkage_bar(
        length,
        width,
        thickness,
        diameter,
        slot_length_mm=args.double("slotLength"),
        slot_width_mm=args.double("slotWidth"),
      )
    "rail" =>
      match
        @mechanisms.linear_rail_profile(
          width_mm=width,
          height_mm=height,
          groove_width_mm=args.double("grooveWidth"),
          groove_depth_mm=args.double("grooveDepth"),
        ) {
        Ok(profile) => {
          let base = args.double("railBase")
          if base > 0.0 {
            @mechanisms.linear_rail(profile, length, base_thickness_mm=base)
          } else {
            @mechanisms.linear_rail(profile, length)
          }
        }
        Err(e) => Err(e)
      }
    "carriage" =>
      match
        @mechanisms.linear_rail_profile(
          width_mm=width,
          height_mm=height,
          groove_width_mm=args.double("grooveWidth"),
          groove_depth_mm=args.double("grooveDepth"),
        ) {
        Ok(profile) =>
          @mechanisms.linear_carriage(
            profile,
            length,
            width * 2.0,
            height * 2.0,
            clearance_mm=args.double("clearance"),
            bolt_hole_diameter_mm=args.double("bore"),
          )
        Err(e) => Err(e)
      }
    "lead-screw" =>
      @mechanisms.lead_screw(
        diameter,
        length,
        lead_mm=args.double("threadPitch"),
      )
    "lead-nut" =>
      @mechanisms.lead_screw_nut(
        width,
        length,
        width * 1.5,
        thickness,
        diameter,
        args.double("threadPitch"),
      )
    "belt" => @mechanisms.belt_loop(diameter, length, thickness, width)
    "belt-unequal" =>
      @mechanisms.belt_loop_unequal(
        diameter,
        args.double("pulleyB"),
        length,
        thickness,
        width,
      )
    "cam" =>
      @mechanisms.eccentric_cam(
        args.double("camRadius"),
        args.double("eccentricity"),
        thickness,
        bore,
      )
    "roller" =>
      @mechanisms.roller_follower(
        diameter,
        width,
        bore,
        bore * 0.8,
        width * 1.25,
      )
    "oldham" => {
      let requested = args.double("slotWidth")
      let tongue = if requested > 0.0 {
        requested
      } else {
        let candidate = width * 0.3
        if candidate < bore * 0.7 {
          candidate
        } else {
          bore * 0.7
        }
      }
      @mechanisms.oldham_coupling(
        bore,
        width,
        thickness,
        width * 0.9,
        thickness * 0.5,
        tongue,
      )
    }
    "extension-spring" =>
      @mechanisms.extension_spring(
        width,
        args.double("wire"),
        length,
        args.int("coils"),
        leg_length_mm=args.double("legLength"),
        hook_loop_radius_mm=args.double("hookLoop"),
        segments_per_turn=args.int("segments"),
      )
    "torsion-spring" =>
      @mechanisms.torsion_spring(
        width,
        args.double("wire"),
        length,
        args.int("coils"),
        leg_length_mm=args.double("legLength"),
        segments_per_turn=args.int("segments"),
      )
    "snap" =>
      @mechanisms.snap_latch(
        length,
        thickness,
        width,
        args.double("hookDepth"),
        args.double("rampLength"),
      )
    "o-ring" => @mechanisms.o_ring(diameter, thickness)
    "grooved-shaft" =>
      @mechanisms.grooved_shaft(
        diameter,
        length,
        args.double("grooveWidth"),
        args.double("grooveDepth"),
        args.double("grooveCenter"),
      )
    "bracket" =>
      @mechanisms.l_bracket(
        args.double("legA"),
        args.double("legB"),
        width,
        thickness,
        diameter,
        gusset_mm=args.double("gusset"),
      )
    "u-bracket" =>
      @mechanisms.u_bracket(
        args.double("legA"),
        args.double("legB"),
        width,
        thickness,
        bore,
      )
    "z-bracket" =>
      @mechanisms.z_bracket(
        args.double("legA"),
        args.double("legB"),
        height,
        width,
        thickness,
        bore,
      )
    "boss" =>
      @mechanisms.tapped_boss(
        diameter,
        length,
        width,
        thickness,
        args.double("threadDiameter"),
        args.double("threadPitch"),
        args.double("threadDepth"),
        counterbore_diameter_mm=args.double("counterbore"),
        counterbore_depth_mm=args.double("counterboreDepth"),
      )
    "rack" =>
      @mechanisms.rack_gear(
        args.double("module"),
        args.int("teeth"),
        args.double("baseThickness"),
        thickness,
      )
    "sprocket" => @mechanisms.ansi40_sprocket(args.int("sprocketTeeth"))
    "chain-segment" =>
      @mechanisms.ansi40_chain_segment(args.int("chainPitches"))
    other => {
      @cli.eprintln("error: unknown --part '\{other}'")
      abort("")
    }
  }
  let component = match result {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }

  // Attach the motion clips and write the output.
  let final_component = component.with_motions(motions)
  if @output.write_alternate_output(args, fn() { final_component.to_design() }) {
    return
  }
  if args.flag("evaluated") {
    final_component.write_step_evaluated(args.string_opt("out"))
    return
  }
  final_component.write_step(args.string_opt("out"), checked=true)
}

///|
fn recolor(comp : @common.Component, color : @cad.Rgb) -> @common.Component {
  let layers = comp
    .layers()
    .map(fn(layer) {
      @common.ComponentLayer::{
        shape: layer.shape,
        name: layer.name,
        color,
        placement: layer.placement,
      }
    })
  let mut out = @common.Component::new(
    name=comp.name(),
    metadata=comp.metadata(),
    description=comp.description(),
    features=comp.features(),
  ).add_layers(layers)
  for c in comp.connectors() {
    out = out.with_connector_unchecked(c)
  }
  out
}

///|
fn add_component(
  dst : @common.Component,
  src : @common.Component,
  placement : @common.Placement,
  prefix : String,
) -> @common.Component {
  let mut out = dst
  for layer in src.layers() {
    let placed = @common.Placement::compose(placement, layer.placement)
    out = out.add_layer(
      layer.shape,
      name="\{prefix}-\{layer.name}",
      color=layer.color,
      placement=placed,
    )
  }
  out
}

///|
fn build_showcase() -> Result[@common.Component, @common.SpecError] {
  // Metallic palette.
  let slate_bench = @cad.Rgb::new(0.22, 0.25, 0.30)
  let satin_brass = @cad.Rgb::new(0.80, 0.64, 0.28)
  let dark_oxide = @cad.Rgb::new(0.16, 0.17, 0.20)
  let stainless = @cad.Rgb::new(0.78, 0.80, 0.85)
  let steel_blue = @cad.Rgb::new(0.24, 0.42, 0.64)
  let crimson_orange = @cad.Rgb::new(0.84, 0.34, 0.16)
  let teal_metal = @cad.Rgb::new(0.18, 0.56, 0.62)
  let spring_gold = @cad.Rgb::new(0.86, 0.58, 0.18)
  let bronze_spacer = @cad.Rgb::new(0.72, 0.54, 0.24)
  let gunmetal = @cad.Rgb::new(0.32, 0.36, 0.42)

  // Bench plate geometry (z = -8 .. 0).
  let plate_w = 280.0
  let plate_d = 160.0
  let plate_t = 8.0
  let corner_x = 128.0
  let corner_y = 68.0
  let m5_hole_d = @fasteners.metric_clearance_hole_diam_mm(
    @standards.MetricSize::M5,
  )

  // Station coordinates.
  let sprocket_x = -80.0
  let sprocket_y = 24.0
  let hinge_x = -76.0
  let hinge_y = -48.0
  let hinge_len = 56.0
  let hinge_w = 20.0
  let hinge_t = 4.0
  let hinge_hole_dx = hinge_len * 0.6 / 2.0
  let hinge_hole_y = hinge_y + hinge_w * 0.7
  let cam_x = 10.0
  let cam_y = 26.0
  let roller_x = cam_x + 25.0 + 7.0 + 0.2
  let roller_y = cam_y
  let oldham_x = 92.0
  let oldham_y = 26.0
  let spring_x = 32.0
  let spring_y = -42.0
  let spring_pin_x = spring_x + 9.0 + 5.0
  let spring_pin_y = spring_y

  let base_plate = match
    @stock.plate(
      plate_w,
      plate_d,
      plate_t,
      holes=[
        { x_mm: -corner_x, y_mm: -corner_y, diameter_mm: m5_hole_d, },
        { x_mm: corner_x, y_mm: -corner_y, diameter_mm: m5_hole_d, },
        { x_mm: corner_x, y_mm: corner_y, diameter_mm: m5_hole_d, },
        { x_mm: -corner_x, y_mm: corner_y, diameter_mm: m5_hole_d, },
        { x_mm: sprocket_x, y_mm: sprocket_y, diameter_mm: 10.4, },
        { x_mm: hinge_x - hinge_hole_dx, y_mm: hinge_hole_y, diameter_mm: 3.4, },
        { x_mm: hinge_x + hinge_hole_dx, y_mm: hinge_hole_y, diameter_mm: 3.4, },
        { x_mm: cam_x, y_mm: cam_y, diameter_mm: 8.3, },
        { x_mm: roller_x, y_mm: roller_y, diameter_mm: 5.4, },
        { x_mm: oldham_x, y_mm: oldham_y, diameter_mm: 8.3, },
        { x_mm: spring_pin_x, y_mm: spring_pin_y, diameter_mm: 6.4, },
      ],
      color=slate_bench,
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }

  let mut bench = @common.Component::new(
    name="mechanism-kit-showcase",
    metadata=@common.Metadata::new(
      designation="Mechanism Kit Showcase Bench",
      family="mechanism showcase",
      source="Drilled demonstration bench showcasing barrel hinge, ANSI #40 sprocket, eccentric cam with roller follower, Oldham coupling, and extension spring.",
    ),
    description="Multi-station mechanical demonstration bench built from the mechanisms, stock, fasteners, and motion kits.",
  )
  bench = add_component(
    bench,
    base_plate,
    @common.Placement::translation(0.0, 0.0, -plate_t / 2.0),
    "bench-plate",
  )

  // 4 corner hex standoffs + top washers + M5 cap screws.
  let standoff_h = 10.0
  let standoff = match @motion.standoff(12.0, standoff_h, 5.4) {
    Ok(c) => recolor(c, satin_brass)
    Err(e) => return Err(e)
  }
  let m5_washer_dims = match @standards.din125_size(@standards.MetricSize::M5) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let m5_washer = match
    @fasteners.din125_washer(@standards.MetricSize::M5, color=stainless) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let m5_screw = match
    @fasteners.iso4762_screw(@standards.MetricSize::M5, 16.0) {
    Ok(c) => recolor(c, dark_oxide)
    Err(e) => return Err(e)
  }
  let corners : Array[(String, Double, Double)] = [
    ("fl", -corner_x, -corner_y),
    ("fr", corner_x, -corner_y),
    ("rr", corner_x, corner_y),
    ("rl", -corner_x, corner_y),
  ]
  for entry in corners {
    let (tag, cx, cy) = entry
    bench = add_component(
      bench,
      standoff,
      @common.Placement::translation(cx, cy, -plate_t - standoff_h),
      "standoff-\{tag}",
    )
    bench = add_component(
      bench,
      m5_washer,
      @common.Placement::translation(cx, cy, 0.0),
      "corner-washer-\{tag}",
    )
    bench = add_component(
      bench,
      m5_screw,
      @common.Placement::translation(cx, cy, m5_washer_dims.thickness_mm),
      "corner-screw-\{tag}",
    )
  }

  // Station 1: ANSI #40 16T sprocket on vertical stub shaft with spacer & collar.
  let sprocket = match @mechanisms.ansi40_sprocket(16) {
    Ok(c) => recolor(c, steel_blue)
    Err(e) => return Err(e)
  }
  let sprocket_shaft = match @motion.shaft(9.8, 29.0, color=stainless) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let sprocket_spacer = match
    @motion.spacer(16.0, 10.2, 2.0, color=bronze_spacer) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let sprocket_collar = match
    @motion.shaft_collar(10.1, 18.0, 5.0, chamfer_mm=0.4, color=gunmetal) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  bench = add_component(
    bench,
    sprocket_shaft,
    @common.Placement::translation(sprocket_x, sprocket_y, -plate_t),
    "sprocket-shaft",
  )
  bench = add_component(
    bench,
    sprocket_spacer,
    @common.Placement::translation(sprocket_x, sprocket_y, 0.0),
    "sprocket-spacer",
  )
  bench = add_component(
    bench,
    sprocket,
    @common.Placement::translation(sprocket_x, sprocket_y, 2.0),
    "sprocket",
  )
  bench = add_component(
    bench,
    sprocket_collar,
    @common.Placement::translation(sprocket_x, sprocket_y, 14.6),
    "sprocket-collar",
  )

  // Station 2: Opened barrel hinge (leaf_angle_deg = 45.0, flipped so leaf B
  // opens upward above the bench) fastened with two M3 socket head cap screws.
  let barrel_hinge = match
    @mechanisms.hinge(
      hinge_len,
      hinge_w,
      hinge_t,
      2.5,
      knuckles=5,
      hole_diameter_mm=3.4,
      leaf_angle_deg=45.0,
      color=satin_brass,
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let m3_screw = match
    @fasteners.iso4762_screw(@standards.MetricSize::M3, 10.0) {
    Ok(c) => recolor(c, dark_oxide)
    Err(e) => return Err(e)
  }
  bench = add_component(
    bench,
    barrel_hinge,
    @common.Placement::at(hinge_x, hinge_y, hinge_t, ry=180.0),
    "barrel-hinge",
  )
  bench = add_component(
    bench,
    m3_screw,
    @common.Placement::translation(
      hinge_x - hinge_hole_dx,
      hinge_hole_y,
      hinge_t,
    ),
    "hinge-screw-left",
  )
  bench = add_component(
    bench,
    m3_screw,
    @common.Placement::translation(
      hinge_x + hinge_hole_dx,
      hinge_hole_y,
      hinge_t,
    ),
    "hinge-screw-right",
  )

  // Station 3: Eccentric cam + tangent roller follower.
  let cam = match
    @mechanisms.eccentric_cam(20.0, 5.0, 8.0, 8.0, color=crimson_orange) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let cam_shaft = match @motion.shaft(7.8, 25.0, color=stainless) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let cam_spacer = match @motion.spacer(14.0, 8.2, 2.0, color=bronze_spacer) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let cam_collar = match
    @motion.shaft_collar(8.1, 14.0, 5.0, chamfer_mm=0.4, color=gunmetal) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let roller = match
    @mechanisms.roller_follower(14.0, 8.0, 6.0, 5.0, 16.0, color=stainless) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  bench = add_component(
    bench,
    cam_shaft,
    @common.Placement::translation(cam_x, cam_y, -plate_t),
    "cam-shaft",
  )
  bench = add_component(
    bench,
    cam_spacer,
    @common.Placement::translation(cam_x, cam_y, 0.0),
    "cam-spacer",
  )
  bench = add_component(
    bench,
    cam,
    @common.Placement::translation(cam_x, cam_y, 2.0),
    "eccentric-cam",
  )
  bench = add_component(
    bench,
    cam_collar,
    @common.Placement::translation(cam_x, cam_y, 10.0),
    "cam-collar",
  )
  bench = add_component(
    bench,
    roller,
    @common.Placement::translation(roller_x, roller_y, 2.0),
    "roller-follower",
  )

  // Station 4: Oldham coupling mounted vertically on a lower drive stub shaft
  // that engages Hub A's bore below the center disc and tongues.
  let oldham = match
    @mechanisms.oldham_coupling(
      8.0,
      26.0,
      12.0,
      24.0,
      6.0,
      4.5,
      color=teal_metal,
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let oldham_shaft = match @motion.shaft(7.8, plate_t + 5.8, color=stainless) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  bench = add_component(
    bench,
    oldham_shaft,
    @common.Placement::translation(oldham_x, oldham_y, -plate_t),
    "oldham-shaft",
  )
  bench = add_component(
    bench,
    oldham,
    @common.Placement::translation(oldham_x, oldham_y, 0.0),
    "oldham-coupling",
  )

  // Station 5: Extension spring with closed end loops on a vertical anchor pin.
  let spring = match
    @mechanisms.extension_spring(
      18.0,
      2.0,
      44.0,
      8,
      hook_loop_radius_mm=5.0,
      segments_per_turn=16,
      color=spring_gold,
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let spring_pin = match @motion.shaft(6.0, 56.0, color=stainless) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let spring_collar = match
    @motion.shaft_collar(6.2, 12.0, 4.0, chamfer_mm=0.35, color=gunmetal) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  bench = add_component(
    bench,
    spring,
    @common.Placement::translation(spring_x, spring_y, 0.0),
    "extension-spring",
  )
  bench = add_component(
    bench,
    spring_pin,
    @common.Placement::translation(spring_pin_x, spring_pin_y, -plate_t),
    "spring-anchor-pin",
  )
  bench = add_component(
    bench,
    spring_collar,
    @common.Placement::translation(spring_pin_x, spring_pin_y, 44.2),
    "spring-pin-collar",
  )

  Ok(bench)
}
