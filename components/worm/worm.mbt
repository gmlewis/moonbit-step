///|
/// Parametric 90° right-angle worm gear drive (`gmlewis/step/components/worm`).
///
/// Models a high-ratio, optionally self-locking right-angle worm drive:
/// - **Worm wheel (`wheel`)**: exact involute gear on the `+Z` axis at `(0, 0, 0)`.
/// - **Worm shaft (`worm-core`, `worm-thread-*`)**: orthogonal input shaft
///   along `+X` at `y = -center_distance_mm, z = wheel_width_mm / 2`, with a
///   bored cylindrical core and one true-helix swept thread per start.
///
/// Computes exact reduction ratio (`wheel_teeth / worm_starts`), lead angle
/// `gamma = atan(m * z1 / (2 * r1))`, self-locking predicate
/// (`tan(gamma) < friction_coeff`), and sliding-mesh efficiency.

///|
/// Input parameters for a 90° right-angle worm gear drive.
pub(all) struct WormGearParams {
  /// Axial module `m` in mm.
  module_mm : Double
  /// Number of worm thread starts (`z1 >= 1`; `1` is typically self-locking).
  worm_starts : Int32
  /// Number of teeth on the worm wheel (`z2 >= 12`).
  wheel_teeth : Int32
  /// Worm pitch radius `r1` in mm.
  worm_pitch_radius_mm : Double
  /// Axial length of the threaded worm shaft in mm.
  worm_length_mm : Double
  /// Axial face width of the worm wheel in mm.
  wheel_width_mm : Double
  /// Pressure angle in degrees (default `20.0`).
  pressure_angle_deg : Double
  /// Sliding friction coefficient `mu` (default `0.15` for steel-on-nylon/bronze).
  friction_coeff : Double
  /// Input bore radius of the worm shaft in mm.
  worm_bore_radius_mm : Double
  /// Output bore radius of the worm wheel in mm.
  wheel_bore_radius_mm : Double
  /// Radial backlash / clearance in mm.
  tolerance_mm : Double
}

///|
/// Builds and validates `WormGearParams`.
pub fn WormGearParams::new(
  module_mm~ : Double = 2.0,
  worm_starts~ : Int32 = 1,
  wheel_teeth~ : Int32 = 30,
  worm_pitch_radius_mm~ : Double = 10.0,
  worm_length_mm~ : Double = 36.0,
  wheel_width_mm~ : Double = 14.0,
  pressure_angle_deg~ : Double = 20.0,
  friction_coeff~ : Double = 0.15,
  worm_bore_radius_mm~ : Double = 4.0,
  wheel_bore_radius_mm~ : Double = 6.35,
  tolerance_mm~ : Double = @common.DEFAULT_GEAR_TOLERANCE_MM,
) -> Result[WormGearParams, @common.SpecError] {
  if module_mm <= 0.0 {
    return Err(@common.InvalidParameter("module_mm must be positive"))
  }
  if worm_starts < 1 || worm_starts > 6 {
    return Err(@common.InvalidParameter("worm_starts must be in [1, 6]"))
  }
  if wheel_teeth < 12 {
    return Err(@common.InvalidParameter("wheel_teeth must be >= 12"))
  }
  if worm_pitch_radius_mm <= 1.25 * module_mm + 1.0 {
    return Err(
      @common.InvalidParameter("worm_pitch_radius_mm too small for module"),
    )
  }
  if worm_length_mm <= 0.0 || wheel_width_mm <= 0.0 {
    return Err(
      @common.InvalidParameter("worm_length_mm and wheel_width_mm must be > 0"),
    )
  }
  if friction_coeff < 0.0 {
    return Err(@common.InvalidParameter("friction_coeff must be >= 0"))
  }
  let worm_root = worm_pitch_radius_mm - 1.25 * module_mm
  if worm_bore_radius_mm <= 0.0 || worm_bore_radius_mm >= worm_root - 1.0 {
    return Err(
      @common.InvalidParameter("worm_bore_radius_mm does not fit worm root"),
    )
  }
  let wheel_root = module_mm * (wheel_teeth.to_double() / 2.0 - 1.25)
  if wheel_bore_radius_mm <= 0.0 || wheel_bore_radius_mm >= wheel_root - 1.5 {
    return Err(
      @common.InvalidParameter("wheel_bore_radius_mm does not fit wheel root"),
    )
  }

  //
  Ok({
    module_mm,
    worm_starts,
    wheel_teeth,
    worm_pitch_radius_mm,
    worm_length_mm,
    wheel_width_mm,
    pressure_angle_deg,
    friction_coeff,
    worm_bore_radius_mm,
    wheel_bore_radius_mm,
    tolerance_mm,
  })
}

///|
/// Derived geometry, kinematics, and self-locking analysis for a worm drive.
pub(all) struct WormGearLayout {
  /// Input parameters the layout was derived from.
  params : WormGearParams
  /// Reduction ratio `wheel_teeth / worm_starts`.
  reduction_ratio : Double
  /// Worm wheel pitch radius `r2 = m * z2 / 2`.
  wheel_pitch_radius_mm : Double
  /// Exact crossed-axis center distance `a = r1 + r2`.
  center_distance_mm : Double
  /// Axial pitch `p_x = pi * m`.
  axial_pitch_mm : Double
  /// Lead `L = pi * m * z1`.
  lead_mm : Double
  /// Lead angle `gamma` in degrees.
  lead_angle_deg : Double
  /// `true` when `tan(gamma) < friction_coeff` (cannot be backdriven).
  is_self_locking : Bool
  /// Estimated forward driving efficiency `tan(gamma) / tan(gamma + atan(mu))`.
  efficiency : Double
}

///|
/// Computes the derived layout and self-locking physics of a worm gear drive.
pub fn worm_gear_layout(params : WormGearParams) -> WormGearLayout {
  let reduction_ratio = params.wheel_teeth.to_double() /
    params.worm_starts.to_double()
  let wheel_pitch_radius_mm = params.module_mm *
    params.wheel_teeth.to_double() /
    2.0
  let center_distance_mm = params.worm_pitch_radius_mm + wheel_pitch_radius_mm
  let axial_pitch_mm = @math.PI * params.module_mm
  let lead_mm = axial_pitch_mm * params.worm_starts.to_double()
  let tan_gamma = lead_mm / (2.0 * @math.PI * params.worm_pitch_radius_mm)
  let gamma = @math.atan(tan_gamma)
  let lead_angle_deg = gamma * 180.0 / @math.PI
  let is_self_locking = tan_gamma < params.friction_coeff
  let rho = @math.atan(params.friction_coeff)
  let efficiency = tan_gamma / @math.tan(gamma + rho)

  //
  {
    params,
    reduction_ratio,
    wheel_pitch_radius_mm,
    center_distance_mm,
    axial_pitch_mm,
    lead_mm,
    lead_angle_deg,
    is_self_locking,
    efficiency,
  }
}

///|
/// Builds a parametric 90° right-angle worm gear drive as a `@common.Component`.
pub fn worm_gear_drive(
  params : WormGearParams,
  y_up~ : Bool = false,
) -> Result[@common.Component, @common.SpecError] {
  let layout = worm_gear_layout(params)
  let name = "worm-m\{@cad.fmt_double(params.module_mm, None)}-z\{params.worm_starts}-\{params.wheel_teeth}"

  // Record the feature set.
  let features = @common.FeatureRecord::new(
    modeled=["worm-wheel-involute", "worm-shaft-core", "worm-helical-thread"],
    approximated=[
      @common.Approximation::new(
        feature="worm-thread-helix",
        kind=@common.ApproximationKind::SweptSpline,
        deviation_mm=1.0e-3,
        control="cubic B-spline ruled sweep, 36 spans per turn",
      ),
    ],
    omitted=[],
  )
  let mut comp = @common.Component::new(
    name~,
    metadata=@common.Metadata::new(
      designation="Worm drive \{@cad.fmt_double(layout.reduction_ratio, None)}:1 (m=\{@cad.fmt_double(params.module_mm, None)}, z1=\{params.worm_starts}, z2=\{params.wheel_teeth})",
      family="worm gear drive",
      size="m\{@cad.fmt_double(params.module_mm, None)}-z\{params.worm_starts}-\{params.wheel_teeth}",
      length_mm=params.wheel_width_mm,
      source="Parametric 90-deg right-angle worm gear drive.",
    ),
    description="90-degree right-angle worm gear drive with an orthogonal helical input worm shaft and output worm wheel.",
    features~,
  )
  // 1. Worm wheel along +Z centered at (0, 0, 0), rotated so a tooth valley
  //    sits centered at -Y (270 deg, x = 0) to mesh symmetrically with the
  //    central worm thread.
  let wheel_outline = @gears.external_involute_outline(
    params.module_mm,
    params.wheel_teeth,
    params.pressure_angle_deg,
    backlash_mm=params.tolerance_mm,
  )
  let wheel_shape = @cad.ExtrudedArcProfile::new(
    @gears.arc_outline_runs(wheel_outline),
    params.wheel_width_mm,
    holes=[@gears.arc_circle_segments(2.0 * params.wheel_bore_radius_mm)],
  ).as_shape()
  let z2_d = params.wheel_teeth.to_double()
  let valley_k = (0.75 * z2_d - 0.5).round()
  let wheel_rz_deg = 270.0 - (valley_k + 0.5) * 360.0 / z2_d
  comp = comp.add_layer(
    wheel_shape,
    name="wheel",
    color=@cad.Rgb::blue(),
    placement=@common.Placement::at(0.0, 0.0, 0.0, rz=wheel_rz_deg),
  )
  // 2. Worm shaft along +X at y = -center_distance_mm, z = wheel_width/2:
  //    a bored cylindrical core plus one true-helix swept thread per start.
  let clearance = params.tolerance_mm.max(0.1 * params.module_mm)
  let worm_root_r = params.worm_pitch_radius_mm -
    1.25 * params.module_mm -
    clearance
  let worm_tip_r = params.worm_pitch_radius_mm + params.module_mm - clearance
  let alpha_rad = params.pressure_angle_deg * @math.PI / 180.0
  let tan_a = @math.tan(alpha_rad)
  let s_pitch = 0.5 * layout.axial_pitch_mm - 2.0 * clearance
  let half_tip = (s_pitch / 2.0 - params.module_mm * tan_a).max(
    0.15 * params.module_mm,
  )
  let half_root = (s_pitch / 2.0 +
  (params.worm_pitch_radius_mm - worm_root_r) * tan_a).min(
    0.49 * layout.axial_pitch_mm,
  )
  let worm_x0 = -params.worm_length_mm / 2.0
  let worm_y = -layout.center_distance_mm
  let worm_z = params.wheel_width_mm / 2.0
  let worm_placement = @common.Placement::at(worm_x0, worm_y, worm_z, ry=90.0)
  let worm_core_shape = @cad.RevolvedProfile::polyline(
    [
      (params.worm_bore_radius_mm, 0.0),
      (worm_root_r, 0.0),
      (worm_root_r, params.worm_length_mm),
      (params.worm_bore_radius_mm, params.worm_length_mm),
    ],
    closed=true,
  ).as_shape()
  comp = comp.add_layer(
    worm_core_shape,
    name="worm-core",
    color=@cad.Rgb::orange(),
    placement=worm_placement,
  )
  let thread_overlap = 0.25 * params.module_mm
  let thread_inner_r = (worm_root_r - thread_overlap)
    .max(params.worm_bore_radius_mm + 0.25)
    .min(worm_root_r)
  let path_r = params.worm_pitch_radius_mm
  let thread_profile = @cad.SweepProfile::new([
    (thread_inner_r - path_r, 0.0, half_root),
    (thread_inner_r - path_r, 0.0, -half_root),
    (worm_tip_r - path_r, 0.0, -half_tip),
    (worm_tip_r - path_r, 0.0, half_tip),
  ])
  let thread_margin = half_root + 0.25 * params.module_mm
  let thread_span = params.worm_length_mm - 2.0 * thread_margin
  let thread_turns = if layout.lead_mm > 0.0 && thread_span > 0.0 {
    thread_span / layout.lead_mm
  } else {
    0.0
  }
  if thread_turns > 0.05 {
    for start in 0..<params.worm_starts {
      let start_angle_deg = 360.0 *
        start.to_double() /
        params.worm_starts.to_double()
      let path = @cad.helix_path(
        pos=(0.0, 0.0, thread_margin),
        size_per_turn=(path_r, path_r, layout.lead_mm),
        num_turns=thread_turns,
        num_segs_per_turn=36,
        start_angle=start_angle_deg,
        clockwise=true,
      )
      let thread_shape = @cad.SweptProfile::new(
        path~,
        profile=thread_profile,
        straight_outline=false,
        smooth_sides=true,
      )
      comp = comp.add_layer(
        thread_shape,
        name="worm-thread-\{start}",
        color=@cad.Rgb::orange(),
        placement=worm_placement,
      )
    }
  }
  comp = comp
    .with_connector_unchecked(
      @common.MateConnector::new(
        "worm-input",
        placement=@common.Placement::translation(worm_x0, worm_y, worm_z),
        axis=(1.0, 0.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=2.0 * params.worm_bore_radius_mm,
        depth_mm=params.worm_length_mm,
        description="orthogonal worm input shaft bore (+X axis)",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "wheel-output",
        placement=@common.Placement::identity(),
        axis=(0.0, 0.0, 1.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=2.0 * params.wheel_bore_radius_mm,
        depth_mm=params.wheel_width_mm,
        description="worm wheel output bore (+Z axis)",
      ),
    )
  if y_up {
    comp = comp.rotate_x(-90.0)
  }

  //
  Ok(comp)
}
