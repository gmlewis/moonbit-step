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
fn snap_pin_node(
  name : String,
  x : Double,
  y : Double,
  z_mating : Double,
  base_r : Double,
  spacer_mm : Double,
  point_up : Bool,
) -> @cad.SceneNode {
  let neck_r = (base_r * 0.78).max(0.70)
  let undercut = (base_r * 0.14).min(0.26).max(0.16)
  let head_r = neck_r + undercut
  let tip_r = (neck_r * 0.65).max(0.45)
  let flare_h = (base_r - neck_r).max(0.18)
  let neck_h = 2.2
  let lead_h = (head_r - tip_r).max(0.25)
  let s = if point_up { 1.0 } else { -1.0 }
  let z0 = 0.0
  let z_sp = s * spacer_mm
  let z_fl = z_sp + s * flare_h
  let z_nk = z_fl + s * neck_h
  let z_hd = z_nk + s * undercut
  let z_tip = z_hd + s * lead_h
  let pts : Array[(Double, Double)] = if point_up {
    let a : Array[(Double, Double)] = [(0.0, z0)]
    if spacer_mm > 0.0 {
      let sp_r = base_r + 0.30
      a.push((sp_r, z0))
      a.push((sp_r, z_sp))
      a.push((base_r, z_sp))
    } else {
      a.push((base_r, z0))
    }
    a.push((neck_r, z_fl))
    a.push((neck_r, z_nk))
    a.push((head_r, z_hd))
    a.push((tip_r, z_tip))
    a.push((0.0, z_tip))
    a
  } else {
    let a : Array[(Double, Double)] = [
      (0.0, z_tip),
      (tip_r, z_tip),
      (head_r, z_hd),
      (neck_r, z_nk),
      (neck_r, z_fl),
      (base_r, z_sp),
    ]
    if spacer_mm > 0.0 {
      let sp_r = base_r + 0.30
      a.push((sp_r, z_sp))
      a.push((sp_r, z0))
    }
    a.push((0.0, z0))
    a
  }
  @cad.RevolvedProfile::polyline(pts)
  .as_shape()
  .with_name(name)
  .with_color(@cad.Rgb::new(0.18, 0.78, 0.72))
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
      3.5,
      help="Planet bore radius in mm (default 3.5)",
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
    "noMicroFissures": @cli.flag(
      help="Disable internal strengthening micro-fissures",
    ),
    "out": @cli.opt_string(short='o', help="Write STEP to this path"),
  }
  @output.add_output_args(spec)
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
  let comp = match @comp_stepped.stepped_planetary_gearbox(params) {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let part = args.string_opt("part").unwrap_or("assembled")
  let gap = args.double("gap")
  let use_fissures = !args.flag("noMicroFissures")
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
  let ring_socket_r = (ring_base_r * 0.78).max(0.70) + 0.14
  let p_min_root = if p1_root_r < p2_root_r { p1_root_r } else { p2_root_r }
  let p_avail = p_min_root - params.planet_bore_radius_mm
  let p_bcd_r = (params.planet_bore_radius_mm + p_min_root) / 2.0
  let p_max_hole_r = (p_avail / 2.0 - 0.45).max(0.55)
  let p_base_r = ((p_max_hole_r - 0.14) / 0.78).min(1.5).max(0.75)
  let p_socket_r = ((p_base_r * 0.78).max(0.55) + 0.14).min(p_max_hole_r)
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

  if include_lower {
    let ring_sleeve_raw = layer_node(comp, "ring-sleeve")
    let ring_socket_holes : Array[Array[@cad.Vec2]] = []
    let ring_avoid : Array[(Double, Double, Double)] = []
    for deg in ring_angles_deg {
      let rad = deg * @math.PI / 180.0
      let hx = housing_r * @math.cos(rad)
      let hy = housing_r * @math.sin(rad)
      ring_socket_holes.push(@cad.circle_hole_loop(hx, hy, ring_socket_r))
      ring_avoid.push((hx, hy, ring_socket_r + 1.0))
    }
    let ring_sleeve_with_sockets = ring_sleeve_raw.with_world_xy_holes(
      ring_socket_holes,
    )
    let ring_sleeve = if use_fissures {
      ring_sleeve_with_sockets.with_world_xy_holes(
        @cad.micro_fissure_loops(
          layout.casing_inner_envelope_mm,
          layout.ring_outer_radius_mm,
          avoid_circles=ring_avoid,
        ),
      )
    } else {
      ring_sleeve_with_sockets
    }
    let sun = {
      let n = layer_node(comp, "sun")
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
      let p_socket_holes : Array[Array[@cad.Vec2]] = []
      let p_avoid : Array[(Double, Double, Double)] = []
      for deg in planet_angles_deg {
        let rad = deg * @math.PI / 180.0
        let sx = px + p_bcd_r * @math.cos(rad)
        let sy = py + p_bcd_r * @math.sin(rad)
        p_socket_holes.push(@cad.circle_hole_loop(sx, sy, p_socket_r))
        p_avoid.push((sx - px, sy - py, p_socket_r + 1.0))
      }
      let p1_with_sockets = p1_raw.with_world_xy_holes(p_socket_holes)
      let p1 = if use_fissures {
        let fiss = @cad.micro_fissure_loops(
          params.planet_bore_radius_mm,
          p1_root_r,
          avoid_circles=p_avoid,
        )
        p1_with_sockets.with_world_xy_holes(
          fiss.map(fn(lp) { lp.map(fn(pt) { (pt.0 + px, pt.1 + py) }) }),
        )
      } else {
        p1_with_sockets
      }
      design = design.add(p1)
    }
  }
  if include_upper {
    let ring_raw = layer_node(comp, "ring")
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
          snap_pin_node(
            "snap_male_ring_\{hi}",
            hx,
            -hy,
            h_top,
            ring_base_r,
            0.0,
            true,
          ),
        )
      } else {
        design = design.add(
          snap_pin_node(
            "snap_male_ring_\{hi}",
            hx,
            hy,
            z_split + upper_dz,
            ring_base_r,
            0.0,
            false,
          ),
        )
      }
    }
    for i in 0..<layout.planets.length() {
      let p2_raw = layer_node(comp, "planet-\{i + 1}-tier2")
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
            snap_pin_node(
              "snap_male_p_\{i}_\{sj}",
              sx,
              -sy,
              h_top,
              p_base_r,
              params.tier_gap_mm,
              true,
            ),
          )
        } else {
          design = design.add(
            snap_pin_node(
              "snap_male_p_\{i}_\{sj}",
              sx,
              sy,
              z_split + upper_dz,
              p_base_r,
              params.tier_gap_mm,
              false,
            ),
          )
        }
      }
    }
  }
  let out_path = args.string_opt("out")
  if @output.write_alternate_output(args, fn() { design }) {
    return
  }
  @cad.write_text_file(design.to_step_file(), out_path)
}
