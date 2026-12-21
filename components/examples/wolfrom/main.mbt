///|
/// components/examples/wolfrom
///
/// Parametric Wolfrom (3K) differential planetary gearbox with two-piece
/// support-free print-in-place snap-fit cartridges (`--part lower|upper|assembled|exploded`).
///
/// ```bash
/// ./run-example.sh wolfrom --3mf
/// ./run-example.sh wolfrom --sunTeeth 12 --planetTeeth 18 --ringDiff 3 --planets 3 --elbows 4 --3mf
/// ```

///|
fn make_snap_params(
  base_r : Double,
  gear_len_mm : Double,
) -> @fasteners.AxialSnapPinParams {
  let neck_r = (base_r * 0.80).max(0.70)
  let undercut = (base_r * 0.14).min(0.28).max(0.16)
  let tip_r = (neck_r * 0.65).max(0.45)
  let max_depth = (gear_len_mm - 2.2).max(2.6)
  let head_h = undercut + (neck_r + undercut - tip_r) + 0.30
  let neck_h = (max_depth - head_h).min(3.2).max(1.4)
  let slot_w = (neck_r * 0.50).min(0.8).max(0.45)
  @fasteners.AxialSnapPinParams::new(
    base_radius_mm=base_r,
    neck_radius_mm=neck_r,
    neck_height_mm=neck_h,
    undercut_mm=undercut,
    tip_radius_mm=tip_r,
    clearance_mm=0.12,
    top_clearance_mm=0.30,
    mouth_chamfer_mm=0.30,
    num_slots=2,
    slot_width_mm=slot_w,
    embed_mm=0.5,
  ).unwrap()
}

///|
fn snap_male_pin(
  name : String,
  snap_p : @fasteners.AxialSnapPinParams,
  x : Double,
  y : Double,
  z_mating : Double,
  point_up : Bool,
) -> @cad.SceneNode {
  let raw = @fasteners.axial_snap_pin_male_node(
    snap_p,
    name~,
    color=@cad.Rgb::new(0.62, 0.36, 0.86),
  )
  if point_up {
    raw.translate(x~, y~, z=z_mating)
  } else {
    raw.rotate_x(180.0).translate(x~, y~, z=z_mating)
  }
}

///|
fn snap_female_void(
  name : String,
  snap_p : @fasteners.AxialSnapPinParams,
  x : Double,
  y : Double,
  z_mating : Double,
) -> @cad.SceneNode {
  @fasteners.axial_snap_pin_female_void_node(snap_p, name~)
  .rotate_x(180.0)
  .translate(x~, y~, z=z_mating)
}

///|
fn node_center_xy(node : @cad.SceneNode) -> (Double, Double) {
  let (x0, x1, y0, y1, _, _) = node.bounding_box()
  ((x0 + x1) / 2.0, (y0 + y1) / 2.0)
}

///|
fn layer_node(comp : @common.Component, layer_name : String) -> @cad.SceneNode {
  let nodes = comp.nodes()
  for n in nodes {
    if n.name == layer_name || n.name.has_suffix("/" + layer_name) {
      return n
    }
  }
  let names = nodes.map(fn(n) { n.name }).join(", ")
  abort("layer not found: \{layer_name} (have: \{names})")
}

///|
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
  let spec = {
    "module": @cli.opt_double(
      1.5,
      short='m',
      help="Gear module in mm (default 1.5)",
      min=0.4,
    ),
    "sunTeeth": @cli.opt_int(
      12,
      short='s',
      help="Sun tooth count (default 12)",
      min=6,
    ),
    "planetTeeth": @cli.opt_int(
      18,
      short='p',
      help="Planet tooth count (default 18)",
      min=6,
    ),
    "ringDiff": @cli.opt_int(
      3,
      short='d',
      help="Output ring tooth difference (default 3)",
    ),
    "planets": @cli.opt_int(
      3,
      short='n',
      help="Number of planets (default 3)",
      min=2,
    ),
    "fixedLen": @cli.opt_double(
      8.0,
      help="Fixed ring face width in mm (default 8.0)",
      min=2.0,
    ),
    "outputLen": @cli.opt_double(
      8.0,
      help="Output ring face width in mm (default 8.0)",
      min=2.0,
    ),
    "ringGap": @cli.opt_double(
      1.0,
      help="Axial gap between fixed and output rings in mm (default 1.0)",
      min=0.0,
    ),
    "elbows": @cli.opt_int(
      4,
      short='e',
      help="Herringbone elbow count (0 = straight, 4 = print-in-place, default 4)",
      min=0,
    ),
    "pressureAngle": @cli.opt_double(
      20.0,
      help="Pressure angle in degrees (default 20.0)",
    ),
    "sunBore": @cli.opt_double(
      4.1,
      help="Sun bore radius in mm (default 4.1)",
      min=0.0,
    ),
    "planetBore": @cli.opt_double(
      4.0,
      help="Planet bore radius in mm (default 4.0)",
      min=0.0,
    ),
    "outerWall": @cli.opt_double(
      6.0,
      help="Outer housing wall thickness in mm (default 6.0)",
      min=1.5,
    ),
    "part": @cli.opt_string(
      help="Part to export: assembled (default), lower, upper, or exploded",
    ),
    "gap": @cli.opt_double(
      24.0,
      help="Axial explode gap in mm for --part exploded (default 24.0)",
      min=0.0,
    ),
    "microFissures": @cli.flag(
      help="Enable internal strengthening micro-fissures (recommended for 3D printing / 3MF)",
    ),
    "noMicroFissures": @cli.flag(
      help="Disable internal strengthening micro-fissures",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
    "scScript": @cli.opt_string(
      help="Write a native SolidCraft JSON command script for live GUI streaming",
    ),
  }
  @output.add_output_args(spec)
  @output.add_motion_args(spec)
  guard @cli.parse(
      spec,
      prog="components/examples/wolfrom",
      description="Parametric Wolfrom (3K) differential planetary gearbox with two-piece print-in-place snap-fit cartridges.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @comp_wolfrom.WolfromParams::new(
      module_mm=args.double("module"),
      sun_teeth=args.int("sunTeeth"),
      planet_teeth=args.int("planetTeeth"),
      ring_tooth_diff=args.int("ringDiff"),
      planet_count=args.int("planets"),
      fixed_ring_length_mm=args.double("fixedLen"),
      output_ring_length_mm=args.double("outputLen"),
      ring_gap_mm=args.double("ringGap"),
      pressure_angle_deg=args.double("pressureAngle"),
      sun_bore_radius_mm=args.double("sunBore"),
      planet_bore_radius_mm=args.double("planetBore"),
      outer_wall_mm=args.double("outerWall"),
      num_elbows=args.int("elbows"),
    ) {
    Ok(p) => p
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let layout = @comp_wolfrom.wolfrom_layout(params)
  let motions = build_motions(params, layout)
  if @output.handle_motion_output(args, "wolfrom", motions) {
    return
  }
  let comp = match @comp_wolfrom.wolfrom_gearbox(params) {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let gap = args.double("gap")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  let z_split = params.fixed_ring_length_mm + params.ring_gap_mm
  let total_len = layout.total_length_mm
  let h_top = total_len - z_split
  let sun_root_r = params.module_mm *
    (params.sun_teeth.to_double() / 2.0 - 1.25)
  let p1_root_r = params.module_mm *
    (params.planet_teeth.to_double() / 2.0 - 1.25)
  let p_out_root = layout.output_ring_module_mm *
    (params.planet_teeth.to_double() / 2.0 - 1.25)
  let p_min_root = if p1_root_r < p_out_root { p1_root_r } else { p_out_root }
  let p_avail = p_min_root - params.planet_bore_radius_mm
  let p_bcd_r = (params.planet_bore_radius_mm + p_min_root) / 2.0
  let p_max_mouth_r = (p_avail / 2.0 - 0.45).max(0.95)
  let p_base_r = (p_max_mouth_r - 0.42).min(1.7).max(0.85)
  let p_snap = make_snap_params(p_base_r, z_split)
  let p_keepout_r = p_base_r + 0.42 + 1.0
  let snap_angles_deg : Array[Double] = [0.0, 110.0, 230.0]

  let mut design = @cad.Design::new(
    name="wolfrom-\{part}",
    description="Wolfrom 3K gearbox (\{part})",
    documentation=args.documentation(),
  )
  let include_lower = part == "lower" ||
    part == "assembled" ||
    part == "exploded"
  let include_upper = part == "upper" ||
    part == "assembled" ||
    part == "exploded"
  let upper_dz = if part == "exploded" { gap } else { 0.0 }

  let lower_green = @cad.Rgb::new(0.14, 0.52, 0.32)
  let lower_sun_green = @cad.Rgb::new(0.22, 0.66, 0.40)
  let upper_purple = @cad.Rgb::new(0.46, 0.22, 0.70)

  if include_lower {
    let ring_fixed = {
      let n = layer_node(comp, "ring-fixed").with_color(lower_green)
      if use_fissures {
        n.with_extra_holes(
          @cad.micro_fissure_loops(
            layout.fixed_ring_root_radius_mm,
            layout.ring_outer_radius_mm,
          ),
        )
      } else {
        n
      }
    }
    let sun = {
      let n = layer_node(comp, "sun").with_color(lower_sun_green)
      if use_fissures {
        n.with_extra_holes(
          @cad.micro_fissure_loops(params.sun_bore_radius_mm, sun_root_r),
        )
      } else {
        n
      }
    }
    design = design.add(ring_fixed).add(sun)
    for i in 0..<layout.planets.length() {
      let p1_raw = layer_node(comp, "planet-\{i + 1}-fixed")
      let (px, py) = node_center_xy(p1_raw)
      let voids : Array[@cad.SceneNode] = []
      let avoid : Array[(Double, Double, Double)] = []
      for sj, deg in snap_angles_deg {
        let rad = deg * @math.PI / 180.0
        let sx = px + p_bcd_r * @math.cos(rad)
        let sy = py + p_bcd_r * @math.sin(rad)
        voids.push(
          snap_female_void("snap_female_\{i}_\{sj}", p_snap, sx, sy, z_split),
        )
        avoid.push((sx - px, sy - py, p_keepout_r))
      }
      let p1_fiss = if use_fissures {
        let fiss = @cad.micro_fissure_loops(
          params.planet_bore_radius_mm,
          p1_root_r,
          avoid_circles=avoid,
        )
        p1_raw.with_world_xy_holes(
          fiss.map(fn(lp) { lp.map(fn(pt) { (pt.0 + px, pt.1 + py) }) }),
        )
      } else {
        p1_raw
      }
      let p1_body = if params.ring_gap_mm > 0.0 {
        let neck_raw = layer_node(comp, "planet-\{i + 1}-neck")
        @cad.union_all([p1_fiss, neck_raw], name=p1_raw.name).with_color(
          lower_green,
        )
      } else {
        p1_fiss
      }
      let p1_socketed = @cad.difference(p1_body, voids, name=p1_raw.name).with_color(
        lower_green,
      )
      design = design.add(p1_socketed)
    }
  }
  if include_upper {
    let out_ring_raw = layer_node(comp, "ring-output").with_color(upper_purple)
    let out_ring = if use_fissures {
      out_ring_raw.with_extra_holes(
        @cad.micro_fissure_loops(
          layout.output_ring_root_radius_mm,
          layout.output_ring_outer_radius_mm,
        ),
      )
    } else {
      out_ring_raw
    }
    design = design.add(
      if part == "upper" {
        flip_to_bed(out_ring, total_len)
      } else {
        out_ring.translate(z=upper_dz)
      },
    )
    for i in 0..<layout.planets.length() {
      let p_out_raw = layer_node(comp, "planet-\{i + 1}-output").with_color(
        upper_purple,
      )
      let (px, py) = node_center_xy(p_out_raw)
      let avoid : Array[(Double, Double, Double)] = []
      for deg in snap_angles_deg {
        let rad = deg * @math.PI / 180.0
        avoid.push(
          (p_bcd_r * @math.cos(rad), p_bcd_r * @math.sin(rad), p_base_r + 1.0),
        )
      }
      let p_out = if use_fissures {
        let fiss = @cad.micro_fissure_loops(
          params.planet_bore_radius_mm,
          p_out_root,
          avoid_circles=avoid,
        )
        p_out_raw.with_world_xy_holes(
          fiss.map(fn(lp) { lp.map(fn(pt) { (pt.0 + px, pt.1 + py) }) }),
        )
      } else {
        p_out_raw
      }
      design = design.add(
        if part == "upper" {
          flip_to_bed(p_out, total_len)
        } else {
          p_out.translate(z=upper_dz)
        },
      )
      for sj, deg in snap_angles_deg {
        let rad = deg * @math.PI / 180.0
        let sx = px + p_bcd_r * @math.cos(rad)
        let sy = py + p_bcd_r * @math.sin(rad)
        if part == "upper" {
          design = design.add(
            snap_male_pin("snap_male_\{i}_\{sj}", p_snap, sx, -sy, h_top, true),
          )
        } else {
          design = design.add(
            snap_male_pin(
              "snap_male_\{i}_\{sj}",
              p_snap,
              sx,
              sy,
              z_split + upper_dz,
              false,
            ),
          )
        }
      }
    }
  }
  let upper_names = ["output-face", "output-ring-outer-seat"]
  let connector_name = "wolfrom-\{part}"
  let connectors = match part {
    "assembled" => comp.connectors()
    "lower" =>
      comp
      .connectors()
      .filter(fn(c) { c.name == "input-bore" || c.name == "ring-outer-seat" })
    "upper" =>
      comp
      .connectors()
      .filter(fn(c) { upper_names.contains(c.name) })
      .map(fn(c) {
        c.transformed(@common.Placement::at(0.0, 0.0, total_len, rx=180.0))
      })
    _ =>
      comp
      .connectors()
      .map(fn(c) {
        if upper_names.contains(c.name) {
          c.transformed(@common.Placement::translation(0.0, 0.0, gap))
        } else {
          c
        }
      })
  }
  match args.string_opt("scScript") {
    Some(sc_path) => {
      @output.write_connectors_sidecar(
        connector_name,
        connectors,
        Some(sc_path),
      )
      design.write_solidcraft_script(sc_path)
      println("Wrote SolidCraft script: " + sc_path)
      return
    }
    None => ()
  }
  let out_path = args.string_opt("out")
  if @output.write_alternate_output(args, fn() { design }) {
    return
  }
  @cad.write_text_file(design.to_csg_step(), out_path)
  @output.write_connectors_sidecar(connector_name, connectors, out_path)
}
