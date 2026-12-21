///|
/// components/examples/herringbone
///
/// Parameterized true-helix herringbone (double-helical) gear pair with
/// internal strengthening micro-fissures and optional single-gear export
/// (`--part assembled|driver|driven`).
///
/// ```bash
/// ./run-example.sh herringbone --3mf
/// ./run-example.sh herringbone --module 2.0 --teeth1 16 --teeth2 32 --elbows 2 --3mf
/// ```

///|
async fn main {
  let spec = {
    "module": @cli.opt_double(
      2.0,
      short='m',
      help="Gear module in mm (default 2.0)",
      min=0.5,
    ),
    "teeth1": @cli.opt_int(
      16,
      short='n',
      help="Driver gear tooth count (default 16)",
      min=8,
    ),
    "teeth2": @cli.opt_int(
      32,
      short='N',
      help="Driven gear tooth count (default 32)",
      min=8,
    ),
    "faceWidth": @cli.opt_double(
      14.0,
      short='w',
      help="Axial face width in mm (default 14.0)",
      min=4.0,
    ),
    "elbows": @cli.opt_int(
      2,
      short='e',
      help="Herringbone elbow count (1 = classic V, 2+ = multi-chevron, default 2)",
      min=1,
    ),
    "helixAngle": @cli.opt_double(
      25.0,
      help="Pitch-circle helix angle in degrees (default 25.0)",
      min=5.0,
      max=45.0,
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      short='A',
      help="Pressure angle in degrees (default 20.0)",
    ),
    "bore1": @cli.opt_double(
      3.0,
      short='b',
      help="Driver bore radius in mm (default 3.0)",
      min=0.0,
    ),
    "bore2": @cli.opt_double(
      5.0,
      short='B',
      help="Driven bore radius in mm (default 5.0)",
      min=0.0,
    ),
    "tolerance": @cli.opt_double(
      0.15,
      help="Flank clearance tolerance in mm (default 0.15)",
      min=0.0,
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), driver, or driven",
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
      prog="components/examples/herringbone",
      description="Parameterized true-helix herringbone gear pair with internal micro-fissures.",
    )
    is Some(args) else {
    return
  }
  let m = args.double("module")
  let z1 = args.int("teeth1")
  let z2 = args.int("teeth2")
  let fw = args.double("faceWidth")
  let elbows = args.int("elbows")
  let helix_deg = args.double("helixAngle")
  let pa = args.double("pressureAngle")
  let bore1 = args.double("bore1")
  let bore2 = args.double("bore2")
  let tol = args.double("tolerance")
  let part = args.string_opt("part").unwrap_or("assembled")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")

  let r1 = m * z1.to_double() / 2.0
  let r2 = m * z2.to_double() / 2.0
  let root1 = r1 - 1.25 * m
  let root2 = r2 - 1.25 * m
  let center_dist = r1 + r2
  let motions = build_motions(z1, z2, center_dist)
  if @output.handle_motion_output(args, "herringbone", motions) {
    return
  }
  let seg_len = fw / (elbows + 1).to_double()
  let tan_h = @math.tan(helix_deg * @math.PI / 180.0)
  let twist1 = seg_len * tan_h / r1
  let twist2 = seg_len * tan_h / r2

  let outline1 = @comp_hb.hb_gear_outline(m, pa, z1, 4, tol)
  let outline2 = @comp_hb.hb_gear_outline(m, pa, z2, 4, tol)
  let holes1 : Array[Array[(Double, Double)]] = if bore1 > 0.0 {
    [@comp_hb.hb_circle_outline(bore1, 32, false)]
  } else {
    []
  }
  let holes2 : Array[Array[(Double, Double)]] = if bore2 > 0.0 {
    [@comp_hb.hb_circle_outline(bore2, 32, false)]
  } else {
    []
  }

  let shape1 = @comp_hb.hb_swept_gear_shape(
    outline1,
    holes1,
    fw,
    elbows,
    twist1,
    1.0,
    straight_holes=true,
    straight_outline=false,
    smooth_sides=true,
  )
  let shape2 = @comp_hb.hb_swept_gear_shape(
    outline2,
    holes2,
    fw,
    elbows,
    twist2,
    -1.0,
    straight_holes=true,
    straight_outline=false,
    smooth_sides=true,
  )

  let mut driver_node = shape1
    .with_name("herringbone-driver-z\{z1}")
    .with_color(@cad.Rgb::orange())
    .rotate_x(90.0)
  if use_fissures {
    driver_node = driver_node.with_extra_holes(
      @cad.micro_fissure_loops(bore1, root1),
    )
  }

  // Phase driven gear by half a tooth pitch when teeth2 is even so teeth mesh cleanly.
  let phase2_deg = if z2 % 2 == 0 { 180.0 / z2.to_double() } else { 0.0 }
  let mut driven_node = shape2
    .with_name("herringbone-driven-z\{z2}")
    .with_color(@cad.Rgb::blue())
    .rotate_z(-phase2_deg)
    .rotate_x(90.0)
  if use_fissures {
    driven_node = driven_node.with_extra_holes(
      @cad.micro_fissure_loops(bore2, root2),
    )
  }
  if part == "assembled" {
    driven_node = driven_node.translate(x=center_dist)
  }

  let mut design = @cad.Design::new(
    name="herringbone-\{part}",
    description="Herringbone gear pair z\{z1}:z\{z2} (\{part})",
    documentation=args.documentation(),
  )
  match part {
    "assembled" => design = design.add(driver_node).add(driven_node)
    "driver" => design = design.add(driver_node)
    "driven" => design = design.add(driven_node)
    other => {
      @cli.eprintln("error: unsupported --part: " + other)
      abort("")
    }
  }
  let connectors : Array[@common.MateConnector] = []
  if (part == "assembled" || part == "driver") && bore1 > 0.0 {
    let diameter = 2.0 * bore1
    connectors.push(
      @common.MateConnector::new(
        "driver-bore-a",
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=diameter,
        depth_mm=fw,
        description="driver bore opening at the free face",
      ),
    )
    connectors.push(
      @common.MateConnector::new(
        "driver-bore-b",
        placement=@common.Placement::translation(0.0, -fw, 0.0),
        axis=(0.0, -1.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=diameter,
        depth_mm=fw,
        description="driver bore opening at the meshing face",
      ),
    )
  }
  if (part == "assembled" || part == "driven") && bore2 > 0.0 {
    let x = if part == "assembled" { center_dist } else { 0.0 }
    let diameter = 2.0 * bore2
    connectors.push(
      @common.MateConnector::new(
        "driven-bore-a",
        placement=@common.Placement::translation(x, 0.0, 0.0),
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=diameter,
        depth_mm=fw,
        description="driven bore opening at the free face",
      ),
    )
    connectors.push(
      @common.MateConnector::new(
        "driven-bore-b",
        placement=@common.Placement::translation(x, -fw, 0.0),
        axis=(0.0, -1.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=diameter,
        depth_mm=fw,
        description="driven bore opening at the meshing face",
      ),
    )
  }
  let out_path = args.string_opt("out")
  if @output.write_alternate_output(args, fn() { design }) {
    return
  }
  @cad.write_text_file(design.to_step_file(), out_path)
  if !connectors.is_empty() {
    @output.write_connectors_sidecar(
      "herringbone-\{part}",
      connectors,
      out_path,
    )
  }
}
