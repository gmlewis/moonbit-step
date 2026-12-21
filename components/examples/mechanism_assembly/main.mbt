///|
/// components/examples/mechanism_assembly
///
/// Assemble an actuated clevis-joint subassembly from the mechanism, fastener,
/// stock, and motion kits:
///
/// ```bash
/// moon run components/examples/mechanism_assembly -- -o clevis-rod-end.step
/// moon run components/examples/mechanism_assembly -- \
///   --gap 12 --eyeWidth 11.6 --pinDiameter 6 -o assembly.step
/// ./run-example.sh mechanism_assembly --view      # owner
/// ./run-example.sh --headless mechanism_assembly   # agents
/// ```
///
/// The clevis is mounted onto a drilled base plate with ISO 4762 cap screws and
/// DIN 125 washers. The rod end is placed by a named `MatePair` between the
/// clevis `eye-seat` and the rod-end `eye-bore`, with an offset that centers
/// the eye in the fork gap. The pin passes coaxially through both prongs and
/// the eye with retaining hardware on top, and the rod-end shank carries a jam
/// nut, washer, compression spring, and retaining collar. `--mode assembly`
/// writes the product/occurrence structure instead of the flat STEP export.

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
    "clevisWidth": @cli.opt_double(
      30.0,
      help="Clevis base width in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "clevisDepth": @cli.opt_double(
      20.0,
      help="Clevis base depth in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "baseThickness": @cli.opt_double(
      6.0,
      help="Clevis base thickness in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "prongThickness": @cli.opt_double(
      5.0,
      help="Clevis prong thickness in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "gap": @cli.opt_double(
      12.0,
      help="Clevis fork gap in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "pinDiameter": @cli.opt_double(
      6.0,
      help="Pin and bore diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "pinExtension": @cli.opt_double(
      2.0,
      help="Pin extension beyond the prongs in mm",
      min=0.0,
    ),
    "eyeOuter": @cli.opt_double(
      20.0,
      help="Rod-end eye outer diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "eyeWidth": @cli.opt_double(
      11.6,
      help="Rod-end eye width in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "shankDiameter": @cli.opt_double(
      8.0,
      help="Rod-end shank diameter in mm",
      min=0.0,
      min_exclusive=true,
    ),
    "shankLength": @cli.opt_double(
      40.0,
      help="Rod-end shank length in mm",
      min=0.0,
      min_exclusive=true,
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
      prog="components/examples/mechanism_assembly",
      description="Assemble an actuated clevis, rod end, pin, base plate, and hardware with a named mate pair.",
    )
    is Some(args) else {
    return
  }

  // Extract validated dimensions.
  let width = args.double("clevisWidth")
  let depth = args.double("clevisDepth")
  let base_thickness = args.double("baseThickness")
  let prong_thickness = args.double("prongThickness")
  let gap = args.double("gap")
  let pin_diameter = args.double("pinDiameter")
  let eye_outer = args.double("eyeOuter")
  let eye_width = args.double("eyeWidth")
  let shank_diameter = args.double("shankDiameter")
  let shank_length = args.double("shankLength")
  let extension = args.double("pinExtension")
  if eye_width >= gap {
    @cli.eprintln("error: eye width must be smaller than the fork gap")
    abort("")
  }
  let motions = build_motions()
  if @output.handle_motion_output(args, "mechanism_assembly", motions) {
    return
  }

  // Contrasting metallic palette.
  let slate_base = @cad.Rgb::new(0.22, 0.25, 0.30)
  let steel_blue = @cad.Rgb::new(0.24, 0.40, 0.58)
  let warm_bronze = @cad.Rgb::new(0.76, 0.56, 0.28)
  let pin_gold = @cad.Rgb::new(0.86, 0.48, 0.14)
  let dark_oxide = @cad.Rgb::new(0.16, 0.17, 0.20)
  let stainless = @cad.Rgb::new(0.78, 0.80, 0.84)
  let brass_accent = @cad.Rgb::new(0.84, 0.68, 0.26)
  let gunmetal = @cad.Rgb::new(0.32, 0.36, 0.42)
  let spring_teal = @cad.Rgb::new(0.18, 0.56, 0.64)

  // Build the clevis and rod end.
  let clevis = unwrap_spec(
    @mechanisms.clevis(
      width,
      depth,
      base_thickness,
      prong_thickness,
      gap,
      pin_diameter,
      color=steel_blue,
    ),
  )
  let rod = unwrap_spec(
    @mechanisms.rod_end(
      eye_outer,
      pin_diameter,
      eye_width,
      shank_diameter,
      shank_length,
      color=warm_bronze,
    ),
  )

  // Retaining stack above the upper prong so the pin shank never penetrates the
  // solid clevis base below z = base_thickness.
  let pin_metric = @standards.MetricSize::from_diameter(pin_diameter).unwrap_or(
    @standards.MetricSize::M6,
  )
  let pin_washer_dims = match @standards.din125_size(pin_metric) {
    Ok(d) => d
    Err(_) =>
      match @standards.din125_size(@standards.MetricSize::M6) {
        Ok(d) => d
        Err(e) => {
          @cli.eprintln("error: " + e.message())
          abort("")
        }
      }
  }
  let use_pin_washer = pin_washer_dims.inner_diameter_mm > pin_diameter
  let pin_washer_h = if use_pin_washer {
    pin_washer_dims.thickness_mm
  } else {
    0.0
  }
  let pin_collar_h = if extension >= 3.0 { extension } else { 4.0 }
  let pin_head_h = pin_diameter * 0.3
  let upper_top_z = base_thickness + 2.0 * prong_thickness + gap
  let pin_stack_above = pin_washer_h + pin_collar_h + pin_head_h
  let pin_length = 2.0 * prong_thickness + gap + pin_stack_above
  let pin = unwrap_spec(
    @mechanisms.clevis_pin(
      pin_diameter,
      pin_length,
      pin_diameter * 1.6,
      pin_head_h,
      color=pin_gold,
    ),
  )

  // Mate clevis + rod-end using the named MatePair.
  let eye_offset = (gap - eye_width) / 2.0
  let pair = @common.MatePair::new(
    parent="eye-seat",
    child="eye-bore",
    offset_mm=eye_offset,
    description="rod-end eye centered in the clevis gap",
  )
  let assembly = @assemblies.Assembly::new(
    name="clevis-rod-end",
    description="Actuated clevis-joint subassembly mounted on a drilled base plate with retaining hardware and rod-end spring stack.",
  ).add(clevis, instance_name="clevis")
  let (assembly, _alignment) = match
    assembly.add_mate_pair("clevis", rod, pair, instance_name="rod-end") {
    Ok(result) => result
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }

  // Place the clevis pin entering from the top (head resting above the
  // retaining collar) so the shank terminates cleanly at z = base_thickness.
  let mut assembly = assembly.add(
    pin,
    placement=@common.Placement::at(
      0.0,
      0.0,
      upper_top_z + pin_stack_above,
      rx=180.0,
    ),
    instance_name="pin",
  )

  // Retaining hardware on the protruding upper pin stack.
  if use_pin_washer {
    let pin_washer = unwrap_spec(
      @fasteners.din125_washer(pin_metric, color=stainless),
    )
    assembly = assembly.add(
      pin_washer,
      placement=@common.Placement::translation(0.0, 0.0, upper_top_z),
      instance_name="pin-washer",
    )
  }
  let pin_collar = unwrap_spec(
    @motion.shaft_collar(
      pin_diameter + 0.15,
      pin_diameter * 2.0,
      pin_collar_h,
      chamfer_mm=0.4,
      color=gunmetal,
    ),
  )
  assembly = assembly.add(
    pin_collar,
    placement=@common.Placement::translation(
      0.0,
      0.0,
      upper_top_z + pin_washer_h,
    ),
    instance_name="pin-retainer-collar",
  )

  // Drilled mounting base plate with 4 corner M5 cap screws + DIN 125 washers.
  let plate_t = 8.0
  let plate_w = width + 36.0
  let plate_d = depth + 24.0
  let hx = width / 2.0 + 9.0
  let hy = depth / 2.0 + 4.0
  let m5_hole_d = @fasteners.metric_clearance_hole_diam_mm(
    @standards.MetricSize::M5,
  )
  let base_plate = unwrap_spec(
    @stock.plate(
      plate_w,
      plate_d,
      plate_t,
      holes=[
        { x_mm: -hx, y_mm: -hy, diameter_mm: m5_hole_d, },
        { x_mm: hx, y_mm: -hy, diameter_mm: m5_hole_d, },
        { x_mm: hx, y_mm: hy, diameter_mm: m5_hole_d, },
        { x_mm: -hx, y_mm: hy, diameter_mm: m5_hole_d, },
      ],
      color=slate_base,
    ),
  )
  assembly = assembly.add(
    base_plate,
    placement=@common.Placement::translation(0.0, 0.0, -plate_t / 2.0),
    instance_name="mounting-base-plate",
  )

  let m5_washer_dims = match @standards.din125_size(@standards.MetricSize::M5) {
    Ok(d) => d
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let m5_washer = unwrap_spec(
    @fasteners.din125_washer(@standards.MetricSize::M5, color=stainless),
  )
  let m5_screw = recolor(
    unwrap_spec(@fasteners.iso4762_screw(@standards.MetricSize::M5, 12.0)),
    dark_oxide,
  )
  let bolt_xy : Array[(String, Double, Double)] = [
    ("fl", -hx, -hy),
    ("fr", hx, -hy),
    ("rr", hx, hy),
    ("rl", -hx, hy),
  ]
  for entry in bolt_xy {
    let (tag, bx, by) = entry
    assembly = assembly
      .add(
        m5_washer,
        placement=@common.Placement::translation(bx, by, 0.0),
        instance_name="base-washer-\{tag}",
      )
      .add(
        m5_screw,
        placement=@common.Placement::translation(
          bx,
          by,
          m5_washer_dims.thickness_mm,
        ),
        instance_name="base-screw-\{tag}",
      )
  }

  // Rod-end shank hardware along +Y at z = rod_center_z:
  // ISO 4035 jam nut -> DIN 125 washer -> compression spring -> shaft collar.
  let rod_center_z = base_thickness + prong_thickness + gap / 2.0
  let shank_start_y = eye_outer / 2.0 + 1.5
  let available_shank = shank_length - shank_start_y
  let shank_metric = @standards.MetricSize::from_diameter(shank_diameter).unwrap_or(
    @standards.MetricSize::M8,
  )
  let mut cursor_y = shank_start_y
  match @standards.iso4035_size(shank_metric) {
    Ok(nut_dims) =>
      if shank_metric.nominal_diameter_mm() >= shank_diameter - 0.01 &&
        available_shank >= nut_dims.height_mm + 2.0 {
        let jam_nut = unwrap_spec(
          @fasteners.iso4035_nut(
            shank_metric,
            clearance_mm=0.15,
            color=brass_accent,
          ),
        )
        assembly = assembly.add(
          jam_nut,
          placement=@common.Placement::at(0.0, cursor_y, rod_center_z, rx=-90.0),
          instance_name="shank-jam-nut",
        )
        cursor_y = cursor_y + nut_dims.height_mm
      }
    Err(_) => ()
  }
  match @standards.din125_size(shank_metric) {
    Ok(w_dims) =>
      if w_dims.inner_diameter_mm > shank_diameter &&
        shank_length - cursor_y >= w_dims.thickness_mm + 2.0 {
        let shank_washer = unwrap_spec(
          @fasteners.din125_washer(shank_metric, color=stainless),
        )
        assembly = assembly.add(
          shank_washer,
          placement=@common.Placement::at(0.0, cursor_y, rod_center_z, rx=-90.0),
          instance_name="shank-washer",
        )
        cursor_y = cursor_y + w_dims.thickness_mm
      }
    Err(_) => ()
  }
  let collar_w = 5.5
  let remaining_for_spring = shank_length - cursor_y - collar_w - 2.0
  if remaining_for_spring >= 10.0 {
    let spring_len = if remaining_for_spring > 16.0 {
      16.0
    } else {
      remaining_for_spring
    }
    let wire_d = 1.6
    let spring_mean_d = shank_diameter + 5.0
    let spring = unwrap_spec(
      @motion.compression_spring(
        spring_mean_d,
        wire_d,
        spring_len,
        5,
        segments_per_turn=16,
        wire_segments=16,
        color=spring_teal,
      ),
    )
    assembly = assembly.add(
      spring,
      placement=@common.Placement::at(0.0, cursor_y, rod_center_z, rx=-90.0),
      instance_name="shank-return-spring",
    )
    cursor_y = cursor_y + spring_len
  }
  if shank_length - cursor_y >= collar_w + 0.5 {
    let shank_collar = unwrap_spec(
      @motion.shaft_collar(
        shank_diameter + 0.15,
        shank_diameter + 8.0,
        collar_w,
        chamfer_mm=0.5,
        color=gunmetal,
      ),
    )
    assembly = assembly.add(
      shank_collar,
      placement=@common.Placement::at(0.0, cursor_y, rod_center_z, rx=-90.0),
      instance_name="shank-retainer-collar",
    )
  }

  assembly = assembly.with_motions(motions)
  if !assembly.is_connected() {
    let disc = assembly.disconnected_instances().join(", ")
    @cli.eprintln("error: assembled parts are not connected: " + disc)
    abort("")
  }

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
