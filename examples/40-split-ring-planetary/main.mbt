///|
/// 40-split-ring-planetary
///
/// Print-in-place, two-cartridge, 4-elbow herringbone split-ring compound
/// planetary (Wolfrom) gearbox with integrated 45-degree revolved axial
/// snap-fit planet couplers.
///
/// Modes (`--mode`):
///   - `assembled` (default): Both cartridges snapped coaxially flush together.
///   - `exploded`: Cartridge 1 at z = 0 (male snap pins pointing up) and
///     Cartridge 2 coaxially floating above by `--gap` mm with dashed axial
///     snap alignment trace lines.
///   - `lower`: Print-ready Cartridge 1 (Sun + lower planets w/ male snap pins
///     + fixed lower ring).
///   - `upper`: Print-ready Cartridge 2 (upper planets w/ female snap sockets
///     + rotating output ring, no sun).

///|
async fn main {
  let spec = @output.with_output_args(
    {
      "preset": @cli.opt_string(
        help="Preset: 'default' (4-planet -18.2:1) or 'manafish51' (3-planet -51:1)",
      ),
      "mode": @cli.opt_string(
        help="Output mode: assembled, exploded, lower, or upper (default assembled)",
      ),
      "module": @cli.opt_double(
        1.25,
        help="Gear module in mm (default 1.25)",
        min=0.5,
      ),
      "elbows": @cli.opt_int(
        4,
        help="Herringbone elbow count (0 = straight, 4 = print-in-place herringbone, default 4)",
        min=0,
      ),
      "gap": @cli.opt_double(
        25.0,
        help="Axial explode separation between Cartridge 1 and Cartridge 2 in mm (default 25.0)",
        min=0.0,
      ),
      "scScript": @cli.opt_string(
        help="Write a native SolidCraft JSON command script (sub-second, for live GUI streaming or solidcraft-cli run)",
      ),
    },
    out_help="Output evaluated STEP path (default /tmp/40-split-ring-planetary.step)",
    motions=true,
  )

  // Parse the command line.
  guard @cli.parse(
      spec,
      prog="40-split-ring-planetary",
      description="Two-cartridge print-in-place herringbone split-ring compound planetary gearbox.",
    )
    is Some(args) else {
    return
  }

  // Read the flag values.
  let preset = args.string_opt("preset").unwrap_or("default")
  let mode = args.string_opt("mode").unwrap_or("assembled")
  let module_mm = args.double("module")
  let num_elbows = args.int("elbows")
  let gap_mm = args.double("gap")
  let out_path = args
    .string_opt("out")
    .unwrap_or("/tmp/40-split-ring-planetary.step")

  // Build the parameter set and layout report.
  let base = if preset == "manafish51" {
    @planetary.SplitRingPlanetaryParams::manafish_51(module_mm~)
  } else {
    @planetary.SplitRingPlanetaryParams::new(module_mm~).unwrap()
  }
  let params : @planetary.SplitRingPlanetaryParams = { ..base, num_elbows, }
  let layout = @planetary.split_ring_planetary_layout(params)
  let motions = build_motions(params, layout)
  if @output.handle_motion_output(args, "40-split-ring-planetary", motions) {
    return
  }
  if @output.verbose_enabled() {
    println(
      "Split-ring compound planetary: ratio=\{@cad.fmt_double(layout.ratio, Some(0.1))}:1, OD=Ø\{@cad.fmt_double(layout.outer_radius_mm * 2.0, Some(0.1))} mm, total height=\{@cad.fmt_double(layout.total_length_mm, Some(0.1))} mm",
    )
  }

  // Build the requested cartridge design.
  let design_res = if mode == "lower" {
    @planetary.split_ring_lower_cartridge_design(params)
  } else if mode == "upper" {
    @planetary.split_ring_upper_cartridge_design(params)
  } else if mode == "exploded" {
    @planetary.split_ring_exploded_design(params, gap_mm~, trace_lines=true)
  } else {
    @planetary.split_ring_exploded_design(params, gap_mm=0.0)
  }
  let design = match design_res {
    Ok(d) => d.with_documentation(args.documentation())
    Err(e) => {
      @cli.eprintln("error: invalid split-ring params: " + e.to_string())
      abort("")
    }
  }

  // Publish the gearbox's contact-plane mate frames beside the STEP file.
  // The exploded view lifts the upper cartridge by `gap_mm`, so its output
  // frames move with it; the lower cartridge's frames stay in place.
  let gearbox = match @planetary.split_ring_planetary_gearbox(params) {
    Ok(c) => c
    Err(e) => {
      @cli.eprintln("error: " + e.message())
      abort("")
    }
  }
  let snap_z = params.stage1_length_mm + params.ring_axial_gap_mm
  let lower_names = [
    "input-face", "sun-bore", "snap-mating-plane", "fixed-ring-outer-seat",
  ]
  let upper_names = ["output-face", "output-ring-outer-seat"]
  let shift = fn(c : @common.MateConnector, dz : Double) {
    c.transformed(@common.Placement::translation(0.0, 0.0, dz))
  }
  let connectors = match mode {
    "lower" =>
      gearbox.connectors().filter(fn(c) { lower_names.contains(c.name) })
    "upper" =>
      gearbox
      .connectors()
      .filter(fn(c) {
        upper_names.contains(c.name) || c.name == "snap-mating-plane"
      })
      .map(fn(c) { shift(c, -snap_z) })
    "assembled" => gearbox.connectors()
    _ =>
      gearbox
      .connectors()
      .map(fn(c) {
        if upper_names.contains(c.name) {
          shift(c, gap_mm)
        } else {
          c
        }
      })
  }
  match args.string_opt("scScript") {
    Some(sc_path) => {
      @output.write_connectors_sidecar(
        "40-split-ring-planetary",
        connectors,
        Some(sc_path),
      )
      design.write_solidcraft_script(sc_path)
      if @output.verbose_enabled() {
        println("Wrote SolidCraft script: " + sc_path)
      }
      return
    }
    None => ()
  }
  // Serialize to STEP and publish the frames beside the exact output path.
  @output.write_output_evaluated_for(
    args,
    design,
    default_step=Some(out_path),
    connectors~,
  )
}
