///|
/// components/examples/mechanism_design
///
/// Build a precision crank-and-linkage stage from the typed parameter API
/// (`@mechanisms.linkage_family`) combined with a drilled base plate, hex
/// standoffs, ISO 4762 corner fasteners, stepped pivot shafts, bronze bushings,
/// retaining collars, and a meshing involute spur-gear drive + pinion:
///
/// ```bash
/// moon run components/examples/mechanism_design -- \
///   --length 140 --width 24 --pivot 8 -o linkage.step
/// moon run components/examples/mechanism_design -- \
///   --variant compact -o linkage-compact.step
/// ./run-example.sh mechanism_design --view      # owner: open in SolidCraft
/// ./run-example.sh --headless mechanism_design   # agents: generate only
/// ```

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
async fn unwrap_spec(
  res : Result[@common.Component, @common.SpecError],
) -> @common.Component {
  match res {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
}

///|
async fn main {
  let spec = {
    "length": @cli.opt_double(
      120.0,
      short='l',
      help="Linkage length in mm",
      min=60.0,
      max=400.0,
    ),
    "width": @cli.opt_double(
      24.0,
      short='w',
      help="Linkage width in mm",
      min=12.0,
      max=80.0,
    ),
    "thickness": @cli.opt_double(
      6.0,
      short='t',
      help="Linkage thickness in mm",
      min=3.0,
      max=20.0,
    ),
    "pivot": @cli.opt_double(
      8.0,
      short='p',
      help="Pivot hole diameter in mm",
      min=4.0,
      max=20.0,
    ),
    "slotLength": @cli.opt_double(
      36.0,
      help="Adjustment slot length in mm",
      min=0.0,
      max=200.0,
    ),
    "slotWidth": @cli.opt_double(
      8.0,
      help="Adjustment slot width in mm",
      min=0.0,
      max=40.0,
    ),
    "baseThickness": @cli.opt_double(
      6.0,
      help="Base plate thickness in mm",
      min=2.0,
      max=30.0,
    ),
    "variant": @cli.opt_string(help="Named variant: compact or long"),
    "noBase": @cli.flag(help="Omit the base plate and pivot hardware"),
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
      prog="components/examples/mechanism_design",
      description="Design a precision crank-and-linkage stage with the typed parameter API.",
    )
    is Some(args) else {
    return
  }

  // Select the linkage family and build it.
  let family = match @mechanisms.linkage_family() {
    Ok(f) => f
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let parameters = match args.string_opt("variant") {
    Some(variant) =>
      match family.variant(variant) {
        Ok(p) => p
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
    None =>
      match
        family.from_values([
          ("length", args.double("length")),
          ("width", args.double("width")),
          ("thickness", args.double("thickness")),
          ("pivot", args.double("pivot")),
          ("slotLength", args.double("slotLength")),
          ("slotWidth", args.double("slotWidth")),
        ]) {
        Ok(p) => p
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
  }

  // Kinematic motion clips for the meshing spur-gear pair (omitted with noBase).
  let motions : Array[@common.MotionClip] = if args.flag("noBase") {
    []
  } else {
    let motion_length = parameters.get("length").unwrap_or(120.0)
    let motion_width = parameters.get("width").unwrap_or(24.0)
    let motion_pivot = parameters.get("pivot").unwrap_or(8.0)
    let drive_teeth : Int32 = if motion_pivot > 14.0 { 24 } else { 20 }
    let pinion_teeth : Int32 = 12
    let gear_module = 2.0
    let gear_cd = gear_module * (drive_teeth + pinion_teeth).to_double() / 2.0 +
      0.1
    let drive_x = -(motion_length - motion_width) / 2.0

    //
    build_motions(drive_teeth, pinion_teeth, drive_x, 0.0, drive_x, gear_cd)
  }
  if @output.handle_motion_output(args, "mechanism_design", motions) {
    return
  }

  // Contrasting metallic palette.
  let cobalt_blue = @cad.Rgb::new(0.20, 0.44, 0.72)
  let charcoal_plate = @cad.Rgb::new(0.23, 0.25, 0.30)
  let satin_brass = @cad.Rgb::new(0.80, 0.64, 0.28)
  let dark_oxide = @cad.Rgb::new(0.15, 0.16, 0.19)
  let copper_gear = @cad.Rgb::new(0.78, 0.44, 0.20)
  let pinion_orange = @cad.Rgb::new(0.86, 0.34, 0.14)
  let bright_steel = @cad.Rgb::new(0.76, 0.79, 0.84)
  let bearing_bronze = @cad.Rgb::new(0.72, 0.54, 0.24)
  let gunmetal = @cad.Rgb::new(0.32, 0.36, 0.42)

  let linkage = recolor(unwrap_spec(family.build(parameters)), cobalt_blue)
  let component = if args.flag("noBase") {
    linkage
  } else {
    let length = parameters.get("length").unwrap_or(120.0)
    let width = parameters.get("width").unwrap_or(24.0)
    let thickness = parameters.get("thickness").unwrap_or(6.0)
    let pivot = parameters.get("pivot").unwrap_or(8.0)
    let base_thickness = args.double("baseThickness")
    let spacing = length - width
    let pivot_a_x = -spacing / 2.0
    let pivot_b_x = spacing / 2.0

    // Gear train parameters (meshing spur gear on pivot-a + pinion along +Y).
    let gear_module = 2.0
    let drive_teeth : Int32 = if pivot > 14.0 { 24 } else { 20 }
    let pinion_teeth : Int32 = 12
    let gear_face_w = 8.0
    let lower_spacer_h = 2.0
    let upper_bushing_h = 2.0
    let stack_below = lower_spacer_h + gear_face_w + upper_bushing_h // 12.0 mm
    let z_plate_top = -stack_below
    let z_plate_bot = z_plate_top - base_thickness

    let pivot_pin_d = pivot - 0.15
    let pivot_bore_clear = pivot + 0.15
    let pinion_pin_d = 5.85
    let pinion_bore_clear = 6.15

    let drive_params = match
      @gears.SpurGearParams::new(
        module_mm=gear_module,
        teeth=drive_teeth,
        face_width_mm=gear_face_w,
        bore_diameter_mm=pivot_bore_clear,
        backlash_mm=0.05,
      ) {
      Ok(p) => p
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let pinion_params = match
      @gears.SpurGearParams::new(
        module_mm=gear_module,
        teeth=pinion_teeth,
        face_width_mm=gear_face_w,
        bore_diameter_mm=pinion_bore_clear,
        backlash_mm=0.05,
      ) {
      Ok(p) => p
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let gear_cd = @gears.gear_pair_center_distance(
      drive_params,
      pinion_params,
      offset_mm=0.1,
    )
    let drive_gear = unwrap_spec(
      @gears.spur_gear(drive_params, color=copper_gear),
    )
    let pinion_gear = unwrap_spec(
      @gears.spur_gear(pinion_params, color=pinion_orange),
    )

    // Drilled base plate sized to support both pivots, the meshing gear pair,
    // and 4 corner standoff feet + M5 cap screws.
    let drive_outer_r = drive_params.geometry().outer_radius_mm
    let pinion_outer_r = pinion_params.geometry().outer_radius_mm
    let plate_w = spacing + 2.0 * (drive_outer_r + 18.0)
    let plate_y_min = -(drive_outer_r + 10.0)
    let plate_y_max = gear_cd + pinion_outer_r + 12.0
    let plate_d = plate_y_max - plate_y_min
    let plate_cy = (plate_y_min + plate_y_max) / 2.0
    let corner_x = plate_w / 2.0 - 9.0
    let corner_y = plate_d / 2.0 - 9.0
    let m5_hole_d = @fasteners.metric_clearance_hole_diam_mm(
      @standards.MetricSize::M5,
    )

    let base_plate = unwrap_spec(
      @stock.plate(
        plate_w,
        plate_d,
        base_thickness,
        holes=[
          { x_mm: -corner_x, y_mm: -corner_y, diameter_mm: m5_hole_d, },
          { x_mm: corner_x, y_mm: -corner_y, diameter_mm: m5_hole_d, },
          { x_mm: corner_x, y_mm: corner_y, diameter_mm: m5_hole_d, },
          { x_mm: -corner_x, y_mm: corner_y, diameter_mm: m5_hole_d, },
          { x_mm: pivot_a_x, y_mm: -plate_cy, diameter_mm: pivot + 0.25, },
          { x_mm: pivot_b_x, y_mm: -plate_cy, diameter_mm: pivot + 0.25, },
          { x_mm: pivot_a_x, y_mm: gear_cd - plate_cy, diameter_mm: 6.25, },
        ],
        color=charcoal_plate,
      ),
    )

    let mut stage = add_component(
      linkage,
      base_plate,
      @common.Placement::translation(
        0.0,
        plate_cy,
        z_plate_bot + base_thickness / 2.0,
      ),
      "base-plate",
    )

    // 4 corner hex standoffs + top washers + M5 cap screws.
    let standoff_h = 12.0
    let standoff = recolor(
      unwrap_spec(@motion.standoff(10.0, standoff_h, 5.4)),
      satin_brass,
    )
    let m5_washer_dims = match
      @standards.din125_size(@standards.MetricSize::M5) {
      Ok(d) => d
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let m5_washer = unwrap_spec(
      @fasteners.din125_washer(@standards.MetricSize::M5, color=bright_steel),
    )
    let screw_len = base_thickness + 8.0
    let m5_screw = recolor(
      unwrap_spec(
        @fasteners.iso4762_screw(@standards.MetricSize::M5, screw_len),
      ),
      dark_oxide,
    )
    let corners : Array[(String, Double, Double)] = [
      ("fl", -corner_x, plate_cy - corner_y),
      ("fr", corner_x, plate_cy - corner_y),
      ("rr", corner_x, plate_cy + corner_y),
      ("rl", -corner_x, plate_cy + corner_y),
    ]
    for entry in corners {
      let (tag, cx, cy) = entry
      stage = add_component(
        stage,
        standoff,
        @common.Placement::translation(cx, cy, z_plate_bot - standoff_h),
        "standoff-\{tag}",
      )
      stage = add_component(
        stage,
        m5_washer,
        @common.Placement::translation(cx, cy, z_plate_top),
        "corner-washer-\{tag}",
      )
      stage = add_component(
        stage,
        m5_screw,
        @common.Placement::translation(
          cx,
          cy,
          z_plate_top + m5_washer_dims.thickness_mm,
        ),
        "corner-screw-\{tag}",
      )
    }

    // Pivot A & Pivot B stepped shafts, bushings/spacers, top washers, and collars.
    let flange_h = 3.0
    let pivot_collar_h = 4.5
    let pivot_washer_h = 1.6
    let pivot_shaft_h = base_thickness +
      stack_below +
      thickness +
      pivot_washer_h +
      pivot_collar_h +
      1.5
    let seg_flange = match @motion.ShaftSegment::new(pivot + 4.0, flange_h) {
      Ok(s) => s
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let seg_pin = match @motion.ShaftSegment::new(pivot_pin_d, pivot_shaft_h) {
      Ok(s) => s
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let pivot_shaft = unwrap_spec(
      @motion.stepped_shaft([seg_flange, seg_pin], color=bright_steel),
    )

    let pivot_washer = match @standards.MetricSize::from_diameter(pivot) {
      Some(m) =>
        match @standards.din125_size(m) {
          Ok(wd) if wd.inner_diameter_mm > pivot_pin_d =>
            unwrap_spec(@fasteners.din125_washer(m, color=bright_steel))
          _ =>
            unwrap_spec(
              @motion.spacer(
                pivot + 6.0,
                pivot_bore_clear,
                pivot_washer_h,
                color=bright_steel,
              ),
            )
        }
      None =>
        unwrap_spec(
          @motion.spacer(
            pivot + 6.0,
            pivot_bore_clear,
            pivot_washer_h,
            color=bright_steel,
          ),
        )
    }
    let actual_washer_h = match @standards.MetricSize::from_diameter(pivot) {
      Some(m) =>
        match @standards.din125_size(m) {
          Ok(wd) if wd.inner_diameter_mm > pivot_pin_d => wd.thickness_mm
          _ => pivot_washer_h
        }
      None => pivot_washer_h
    }
    let pivot_collar = unwrap_spec(
      @motion.shaft_collar(
        pivot_bore_clear,
        pivot + 6.0,
        pivot_collar_h,
        chamfer_mm=0.4,
        color=gunmetal,
      ),
    )

    // Pivot A hardware + drive spur gear.
    let spacer_a_low = unwrap_spec(
      @motion.spacer(
        pivot + 6.0,
        pivot_bore_clear,
        lower_spacer_h,
        color=bearing_bronze,
      ),
    )
    let bushing_a_top = unwrap_spec(
      @motion.spacer(
        pivot + 5.0,
        pivot_bore_clear,
        upper_bushing_h,
        color=bearing_bronze,
      ),
    )
    stage = add_component(
      stage,
      pivot_shaft,
      @common.Placement::translation(pivot_a_x, 0.0, z_plate_bot - flange_h),
      "pivot-shaft-a",
    )
    stage = add_component(
      stage,
      spacer_a_low,
      @common.Placement::translation(pivot_a_x, 0.0, z_plate_top),
      "pivot-spacer-a-low",
    )
    stage = add_component(
      stage,
      drive_gear,
      @common.Placement::at(
        pivot_a_x,
        0.0,
        z_plate_top + lower_spacer_h,
        rz=90.0,
      ),
      "drive-gear",
    )
    stage = add_component(
      stage,
      bushing_a_top,
      @common.Placement::translation(
        pivot_a_x,
        0.0,
        z_plate_top + lower_spacer_h + gear_face_w,
      ),
      "pivot-bushing-a",
    )
    stage = add_component(
      stage,
      pivot_washer,
      @common.Placement::translation(pivot_a_x, 0.0, thickness),
      "pivot-washer-a",
    )
    stage = add_component(
      stage,
      pivot_collar,
      @common.Placement::translation(
        pivot_a_x,
        0.0,
        thickness + actual_washer_h,
      ),
      "pivot-collar-a",
    )

    // Pivot B hardware + full-height bronze support bushing.
    let bushing_b = unwrap_spec(
      @motion.spacer(
        pivot + 6.0,
        pivot_bore_clear,
        stack_below,
        color=bearing_bronze,
      ),
    )
    stage = add_component(
      stage,
      pivot_shaft,
      @common.Placement::translation(pivot_b_x, 0.0, z_plate_bot - flange_h),
      "pivot-shaft-b",
    )
    stage = add_component(
      stage,
      bushing_b,
      @common.Placement::translation(pivot_b_x, 0.0, z_plate_top),
      "pivot-bushing-b",
    )
    stage = add_component(
      stage,
      pivot_washer,
      @common.Placement::translation(pivot_b_x, 0.0, thickness),
      "pivot-washer-b",
    )
    stage = add_component(
      stage,
      pivot_collar,
      @common.Placement::translation(
        pivot_b_x,
        0.0,
        thickness + actual_washer_h,
      ),
      "pivot-collar-b",
    )

    // Pinion shaft + meshing pinion gear + retaining collar.
    let pinion_flange = match @motion.ShaftSegment::new(10.0, flange_h) {
      Ok(s) => s
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let pinion_stem = match
      @motion.ShaftSegment::new(
        pinion_pin_d,
        base_thickness + lower_spacer_h + gear_face_w + 8.0,
      ) {
      Ok(s) => s
      Err(e) => {
        @cli.eprintln("error: " + e.message())
        abort("")
      }
    }
    let pinion_shaft = unwrap_spec(
      @motion.stepped_shaft([pinion_flange, pinion_stem], color=bright_steel),
    )
    let pinion_spacer = unwrap_spec(
      @motion.spacer(
        12.0,
        pinion_bore_clear,
        lower_spacer_h,
        color=bearing_bronze,
      ),
    )
    let pinion_collar = unwrap_spec(
      @motion.shaft_collar(
        pinion_bore_clear,
        12.0,
        4.0,
        chamfer_mm=0.35,
        color=gunmetal,
      ),
    )
    let pinion_rz = 270.0 + 180.0 / pinion_teeth.to_double()
    stage = add_component(
      stage,
      pinion_shaft,
      @common.Placement::translation(pivot_a_x, gear_cd, z_plate_bot - flange_h),
      "pinion-shaft",
    )
    stage = add_component(
      stage,
      pinion_spacer,
      @common.Placement::translation(pivot_a_x, gear_cd, z_plate_top),
      "pinion-spacer",
    )
    stage = add_component(
      stage,
      pinion_gear,
      @common.Placement::at(
        pivot_a_x,
        gear_cd,
        z_plate_top + lower_spacer_h,
        rz=pinion_rz,
      ),
      "pinion-gear",
    )
    stage = add_component(
      stage,
      pinion_collar,
      @common.Placement::translation(
        pivot_a_x,
        gear_cd,
        z_plate_top + lower_spacer_h + gear_face_w,
      ),
      "pinion-collar",
    )
    stage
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
