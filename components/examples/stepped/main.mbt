///|
/// components/examples/stepped
///
/// Parametric stepped (compound) planetary gearbox with two-piece support-free
/// print-in-place snap-fit cartridges (`--part lower|upper|assembled|exploded`).
///
/// ```bash
/// ./run-example.sh stepped --3mf
/// ./run-example.sh stepped --sunTeeth 12 --planet1Teeth 24 --planet2Teeth 10 --planets 3 --elbows 4 --3mf
/// ```

///|
fn make_snap_params(
  base_r : Double,
  gear_len_mm : Double,
) -> @fasteners.AxialSnapPinParams {
  let neck_r = (base_r * 0.80).min(base_r - 0.05).max(0.40)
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
  spacer_mm : Double,
  point_up : Bool,
  max_spacer_r~ : Double = 1.0e9,
) -> @cad.SceneNode {
  let pin_color = @cad.Rgb::new(0.62, 0.36, 0.86)
  let raw = @fasteners.axial_snap_pin_male_node(snap_p, name~, color=pin_color)
  let pin = if point_up {
    raw.translate(x~, y~, z=z_mating + spacer_mm)
  } else {
    raw.rotate_x(180.0).translate(x~, y~, z=z_mating - spacer_mm)
  }
  if spacer_mm > 0.05 {
    let sp_r = (snap_p.base_radius_mm + 0.25).min(max_spacer_r)
    let sp_z = if point_up {
      z_mating - 0.1
    } else {
      z_mating - spacer_mm - 0.1
    }
    let spacer = @cad.Cylinder::new(2.0 * sp_r, spacer_mm + 0.2)
      .with_name(name + "_spacer")
      .with_color(pin_color)
      .translate(x~, y~, z=sp_z)
    @cad.union_all([spacer, pin], name~).with_color(
      @cad.Rgb::new(0.18, 0.78, 0.72),
    )
  } else {
    pin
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
    "planet1Teeth": @cli.opt_int(
      24,
      short='p',
      help="Tier-1 (large) planet tooth count (default 24)",
      min=6,
    ),
    "planet2Teeth": @cli.opt_int(
      10,
      short='q',
      help="Tier-2 (small) planet tooth count (default 10)",
      min=6,
    ),
    "planets": @cli.opt_int(
      3,
      short='n',
      help="Number of planets (default 3)",
      min=2,
    ),
    "tier1Len": @cli.opt_double(
      8.0,
      help="Tier-1 face width in mm (default 8.0)",
      min=2.0,
    ),
    "tier2Len": @cli.opt_double(
      8.0,
      help="Tier-2 face width in mm (default 8.0)",
      min=2.0,
    ),
    "tierGap": @cli.opt_double(
      1.0,
      help="Axial gap between tiers in mm (default 1.0)",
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
      1.5,
      help="Planet bore radius in mm (default 1.5)",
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
      prog="components/examples/stepped",
      description="Parametric stepped (compound) planetary gearbox with two-piece print-in-place snap-fit cartridges.",
    )
    is Some(args) else {
    return
  }
  let params = match
    @comp_stepped.SteppedPlanetaryParams::new(
      module_mm=args.double("module"),
      sun_teeth=args.int("sunTeeth"),
      planet_sun_teeth=args.int("planet1Teeth"),
      planet_ring_teeth=args.int("planet2Teeth"),
      planet_count=args.int("planets"),
      tier1_length_mm=args.double("tier1Len"),
      tier2_length_mm=args.double("tier2Len"),
      tier_gap_mm=args.double("tierGap"),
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
  let layout = @comp_stepped.stepped_planetary_layout(params)
  let motions = build_motions(params, layout)
  if @output.handle_motion_output(args, "stepped", motions) {
    return
  }
  let comp = match @comp_stepped.stepped_planetary_gearbox(params) {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let gap = args.double("gap")
  let use_fissures = args.flag("microFissures") && !args.flag("noMicroFissures")
  let z_split = params.tier1_length_mm + params.tier_gap_mm
  let total_len = layout.total_length_mm
  let h_top = total_len - z_split
  let sun_root_r = params.module_mm *
    (params.sun_teeth.to_double() / 2.0 - 1.25)
  let p1_root_r = params.module_mm *
    (params.planet_sun_teeth.to_double() / 2.0 - 1.25)
  let p2_root_r = params.module_mm *
    (params.planet_ring_teeth.to_double() / 2.0 - 1.25)
  let housing_r = layout.casing_inner_envelope_mm + params.outer_wall_mm / 2.0
  let ring_base_r = ((params.outer_wall_mm - 1.6) / 2.0).min(1.9).max(1.1)
  let ring_snap = make_snap_params(ring_base_r, z_split)
  let ring_keepout_r = ring_base_r + 0.42 + 1.0
  let p_min_root = if p1_root_r < p2_root_r { p1_root_r } else { p2_root_r }
  let p_avail = p_min_root - params.planet_bore_radius_mm
  let p_bcd_r = (params.planet_bore_radius_mm + p_min_root) / 2.0
  let p_max_mouth_r = (p_avail / 2.0 - 0.35).max(0.65)
  let p_base_r = (p_max_mouth_r - 0.42).min(1.15).max(0.55)
  let p_max_spacer_r = (p_avail / 2.0 - 0.25).max(p_base_r)
  let p_snap = make_snap_params(p_base_r, params.tier1_length_mm)
  let p_keepout_r = p_base_r + 0.42 + 1.0
  let ring_angles_deg : Array[Double] = [0.0, 55.0, 120.0, 180.0, 240.0, 300.0]
  let planet_angles_deg : Array[Double] = [0.0, 110.0, 230.0]

  let mut design = @cad.Design::new(
    name="stepped-\{part}",
    description="Stepped planetary gearbox (\{part})",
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
    let ring_sleeve_raw = layer_node(comp, "ring-sleeve")
    let ring_voids : Array[@cad.SceneNode] = []
    let ring_avoid : Array[(Double, Double, Double)] = []
    for hi, deg in ring_angles_deg {
      let rad = deg * @math.PI / 180.0
      let hx = housing_r * @math.cos(rad)
      let hy = housing_r * @math.sin(rad)
      ring_voids.push(
        snap_female_void("snap_female_ring_\{hi}", ring_snap, hx, hy, z_split),
      )
      ring_avoid.push((hx, hy, ring_keepout_r))
    }
    let ring_sleeve_fiss = if use_fissures {
      ring_sleeve_raw.with_world_xy_holes(
        @cad.micro_fissure_loops(
          layout.casing_inner_envelope_mm,
          layout.ring_outer_radius_mm,
          avoid_circles=ring_avoid,
        ),
      )
    } else {
      ring_sleeve_raw
    }
    let ring_sleeve = @cad.difference(
      ring_sleeve_fiss,
      ring_voids,
      name=ring_sleeve_raw.name,
    ).with_color(lower_green)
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
    design = design.add(ring_sleeve).add(sun)
    for i in 0..<layout.planets.length() {
      let p1_raw = layer_node(comp, "planet-\{i + 1}-tier1")
      let (px, py) = node_center_xy(p1_raw)
      let p_voids : Array[@cad.SceneNode] = []
      let p_avoid : Array[(Double, Double, Double)] = []
      for sj, deg in planet_angles_deg {
        let rad = deg * @math.PI / 180.0
        let sx = px + p_bcd_r * @math.cos(rad)
        let sy = py + p_bcd_r * @math.sin(rad)
        p_voids.push(
          snap_female_void(
            "snap_female_p_\{i}_\{sj}",
            p_snap,
            sx,
            sy,
            params.tier1_length_mm,
          ),
        )
        p_avoid.push((sx - px, sy - py, p_keepout_r))
      }
      let p1_fiss = if use_fissures {
        let fiss = @cad.micro_fissure_loops(
          params.planet_bore_radius_mm,
          p1_root_r,
          avoid_circles=p_avoid,
        )
        p1_raw.with_world_xy_holes(
          fiss.map(fn(lp) { lp.map(fn(pt) { (pt.0 + px, pt.1 + py) }) }),
        )
      } else {
        p1_raw
      }
      let p1 = @cad.difference(p1_fiss, p_voids, name=p1_raw.name).with_color(
        lower_green,
      )
      design = design.add(p1)
    }
  }
  if include_upper {
    let ring_raw = layer_node(comp, "ring").with_color(upper_purple)
    let ring_avoid : Array[(Double, Double, Double)] = []
    for deg in ring_angles_deg {
      let rad = deg * @math.PI / 180.0
      ring_avoid.push(
        (
          housing_r * @math.cos(rad),
          housing_r * @math.sin(rad),
          ring_base_r + 1.0,
        ),
      )
    }
    let ring = if use_fissures {
      ring_raw.with_world_xy_holes(
        @cad.micro_fissure_loops(
          layout.ring_root_radius_mm,
          layout.ring_outer_radius_mm,
          avoid_circles=ring_avoid,
        ),
      )
    } else {
      ring_raw
    }
    design = design.add(
      if part == "upper" {
        flip_to_bed(ring, total_len)
      } else {
        ring.translate(z=upper_dz)
      },
    )
    for hi, deg in ring_angles_deg {
      let rad = deg * @math.PI / 180.0
      let hx = housing_r * @math.cos(rad)
      let hy = housing_r * @math.sin(rad)
      if part == "upper" {
        design = design.add(
          snap_male_pin(
            "snap_male_ring_\{hi}",
            ring_snap,
            hx,
            -hy,
            h_top,
            0.0,
            true,
          ),
        )
      } else {
        design = design.add(
          snap_male_pin(
            "snap_male_ring_\{hi}",
            ring_snap,
            hx,
            hy,
            z_split + upper_dz,
            0.0,
            false,
          ),
        )
      }
    }
    for i in 0..<layout.planets.length() {
      let p2_raw = layer_node(comp, "planet-\{i + 1}-tier2").with_color(
        upper_purple,
      )
      let (px, py) = node_center_xy(p2_raw)
      let p_avoid : Array[(Double, Double, Double)] = []
      for deg in planet_angles_deg {
        let rad = deg * @math.PI / 180.0
        p_avoid.push(
          (p_bcd_r * @math.cos(rad), p_bcd_r * @math.sin(rad), p_base_r + 1.0),
        )
      }
      let p2 = if use_fissures {
        let fiss = @cad.micro_fissure_loops(
          params.planet_bore_radius_mm,
          p2_root_r,
          avoid_circles=p_avoid,
        )
        p2_raw.with_world_xy_holes(
          fiss.map(fn(lp) { lp.map(fn(pt) { (pt.0 + px, pt.1 + py) }) }),
        )
      } else {
        p2_raw
      }
      design = design.add(
        if part == "upper" {
          flip_to_bed(p2, total_len)
        } else {
          p2.translate(z=upper_dz)
        },
      )
      for sj, deg in planet_angles_deg {
        let rad = deg * @math.PI / 180.0
        let sx = px + p_bcd_r * @math.cos(rad)
        let sy = py + p_bcd_r * @math.sin(rad)
        if part == "upper" {
          design = design.add(
            snap_male_pin(
              "snap_male_p_\{i}_\{sj}",
              p_snap,
              sx,
              -sy,
              h_top,
              params.tier_gap_mm,
              true,
              max_spacer_r=p_max_spacer_r,
            ),
          )
        } else {
          design = design.add(
            snap_male_pin(
              "snap_male_p_\{i}_\{sj}",
              p_snap,
              sx,
              sy,
              z_split + upper_dz,
              params.tier_gap_mm,
              false,
              max_spacer_r=p_max_spacer_r,
            ),
          )
        }
      }
    }
  }
  let connector_name = "stepped-\{part}"
  let connectors = match part {
    "assembled" => comp.connectors()
    "lower" =>
      comp
      .connectors()
      .filter(fn(c) { c.name == "input-bore" || c.name == "ring-outer-seat" })
    "upper" =>
      comp
      .connectors()
      .filter(fn(c) { c.name == "output-face" })
      .map(fn(c) {
        c.transformed(@common.Placement::at(0.0, 0.0, total_len, rx=180.0))
      })
    _ =>
      comp
      .connectors()
      .map(fn(c) {
        if c.name == "output-face" {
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
