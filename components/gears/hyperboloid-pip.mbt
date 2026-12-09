///|
/// HyperboloidPipParams is a validated request for a captive, print-in-place
/// (PIP) skew-axis hyperboloidal gear fidget.
///
/// Two rolling hyperboloidal gears (driver on vertical +Z, driven tilted by
/// `shaft_angle_deg` around +X) are permanently captured on twin skew axle
/// posts rising from a flat palm-sized stadium base cradle (`z = 0`), each
/// retained between a bottom thrust collar and a 45-degree conical top
/// retention cap.
pub(all) struct HyperboloidPipParams {
  /// Normal module at the throat (mm).
  module_mm : Double
  /// Number of teeth on the driver gear (at least 6).
  teeth : Int32
  /// Number of teeth on the driven gear (at least 6).
  mate_teeth : Int32
  /// Skew angle between the two shaft axes (degrees, -45..45).
  shaft_angle_deg : Double
  /// Normal pressure angle (degrees).
  pressure_angle_deg : Double
  /// Active face length along the contact generatrix (mm).
  contact_length_mm : Double
  /// Target minimum 3D-printer clearance between meshing tooth flanks (mm); defaults to `@common.DEFAULT_GEAR_TOLERANCE_MM` (2 microns).
  tolerance_mm : Double
  /// Radial running clearance between each gear bore and its captive axle post (mm); axial collar/cap clearance scales as `1.25 * axle_clearance_mm`. Defaults to `0.3` mm so gears spin freely without fusing to their axles even when `tolerance_mm` is 2 microns.
  axle_clearance_mm : Double
  /// Driver straight through-bore diameter (mm).
  driver_bore_diameter_mm : Double
  /// Driven straight through-bore diameter (mm).
  driven_bore_diameter_mm : Double
  /// Sample points per involute flank.
  involute_points : Int32
  /// Sample points per tip and root arc.
  arc_points : Int32
}

///|
/// HyperboloidPipLayout holds the resolved parameters, derived pair geometry,
/// and cradle dimensions for a captive print-in-place hyperboloidal fidget.
pub(all) struct HyperboloidPipLayout {
  /// Resolved driver gear parameters (including tolerance backlash and tip relief).
  driver : HyperboloidGearParams
  /// Resolved driven gear parameters (including tolerance backlash and tip relief).
  driven : HyperboloidGearParams
  /// Derived skew-axis pair geometry.
  pair : HyperboloidGearPairGeometry
  /// Thickness of the flat build-plate base cradle on `z in [0, base_thickness_mm]` (mm).
  base_thickness_mm : Double
  /// World Z coordinate of the hyperboloid throat centre (mm).
  throat_z_mm : Double
  /// Radial clearance between each gear bore and its axle post (mm).
  radial_clearance_mm : Double
  /// Axial clearance between each gear face and its bottom collar / top retention cap (mm).
  axial_clearance_mm : Double
  /// Target minimum 3D-printer clearance parameter (mm).
  tolerance_mm : Double
}

///|
/// HyperboloidPipParams::new validates a captive print-in-place hyperboloidal
/// gear fidget request.
pub fn HyperboloidPipParams::new(
  module_mm~ : Double = 2.0,
  teeth~ : Int32 = 16,
  mate_teeth~ : Int32 = 24,
  shaft_angle_deg~ : Double = 35.0,
  pressure_angle_deg~ : Double = 20.0,
  contact_length_mm~ : Double = 38.0,
  tolerance_mm~ : Double = @common.DEFAULT_GEAR_TOLERANCE_MM,
  axle_clearance_mm~ : Double = 0.3,
  driver_bore_diameter_mm~ : Double = 10.0,
  driven_bore_diameter_mm~ : Double = 12.0,
  involute_points~ : Int32 = 6,
  arc_points~ : Int32 = 3,
) -> Result[HyperboloidPipParams, @common.SpecError] {
  match @common.require_positive("gear module", module_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if teeth < 6 || mate_teeth < 6 {
    return Err(
      @common.InvalidParameter("gear teeth and mate_teeth must be >= 6"),
    )
  }
  if shaft_angle_deg < -45.0 || shaft_angle_deg > 45.0 {
    return Err(
      @common.InvalidParameter(
        "print-in-place shaft angle must be in [-45, 45] degrees",
      ),
    )
  }
  match
    @common.require_in_range("pressure angle", pressure_angle_deg, 10.0, 35.0) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @common.require_positive("contact length", contact_length_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @common.require_non_negative("tolerance", tolerance_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @common.require_positive("axle clearance", axle_clearance_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if driver_bore_diameter_mm < 4.0 || driven_bore_diameter_mm < 4.0 {
    return Err(
      @common.InvalidParameter(
        "captive fidget bore diameters must be >= 4.0 mm for sturdy axle posts",
      ),
    )
  }
  if axle_clearance_mm >= driver_bore_diameter_mm * 0.25 ||
    axle_clearance_mm >= driven_bore_diameter_mm * 0.25 {
    return Err(
      @common.InvalidParameter(
        "axle clearance must be less than a quarter of each bore diameter",
      ),
    )
  }
  let p : HyperboloidPipParams = {
    module_mm,
    teeth,
    mate_teeth,
    shaft_angle_deg,
    pressure_angle_deg,
    contact_length_mm,
    tolerance_mm,
    axle_clearance_mm,
    driver_bore_diameter_mm,
    driven_bore_diameter_mm,
    involute_points,
    arc_points,
  }
  match hyperboloid_pip_layout(p) {
    Err(e) => Err(e)
    Ok(_) => Ok(p)
  }
}

///|
/// hyperboloid_pip_layout derives the gear parameters, throat height, and
/// captive base/axle dimensions.
pub fn hyperboloid_pip_layout(
  params : HyperboloidPipParams,
) -> Result[HyperboloidPipLayout, @common.SpecError] {
  let tip_relief = if 0.75 * params.tolerance_mm < 0.45 * params.module_mm {
    0.75 * params.tolerance_mm
  } else {
    0.45 * params.module_mm
  }
  let addendum_factor = 1.0 - tip_relief / params.module_mm
  let backlash_mm = 0.5 * params.tolerance_mm
  let driver = match
    HyperboloidGearParams::new(
      module_mm=params.module_mm,
      teeth=params.teeth,
      mate_teeth=params.mate_teeth,
      shaft_angle_deg=params.shaft_angle_deg,
      pressure_angle_deg=params.pressure_angle_deg,
      contact_length_mm=params.contact_length_mm,
      bore_diameter_mm=params.driver_bore_diameter_mm,
      backlash_mm~,
      addendum_factor~,
      involute_points=params.involute_points,
      arc_points=params.arc_points,
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let driven = match
    HyperboloidGearParams::new(
      module_mm=params.module_mm,
      teeth=params.mate_teeth,
      mate_teeth=params.teeth,
      shaft_angle_deg=params.shaft_angle_deg,
      pressure_angle_deg=params.pressure_angle_deg,
      contact_length_mm=params.contact_length_mm,
      bore_diameter_mm=params.driven_bore_diameter_mm,
      backlash_mm~,
      addendum_factor~,
      involute_points=params.involute_points,
      arc_points=params.arc_points,
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let pair = match hyperboloid_pair_geometry(driver, driven) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let radial_clearance_mm = params.axle_clearance_mm
  let axial_clearance_mm = params.axle_clearance_mm * 1.25
  let sigma_rad = params.shaft_angle_deg * @math.PI / 180.0
  let sin_s = Double::abs(@math.sin(sigma_rad))
  let cos_s = @math.cos(sigma_rad)
  let collar_r2 = params.driven_bore_diameter_mm * 0.5 + 2.0
  // Make the base thick enough that 100% of the tilted axle's bottom face
  // sits strictly inside z in [1.0, base_thickness_mm - 1.0], with zero gap
  // above the base and zero protrusion below z = 0.
  let min_base = 2.0 * collar_r2 * sin_s + 2.0
  let base_thickness_mm = if min_base > 8.0 { min_base } else { 8.0 }

  // Ensure neither gear ever touches the base plate at any rotation angle.
  let h1_half = pair.driver.axial_length_mm * 0.5
  let h2_drop = pair.driven.end_outer_radius_mm * sin_s +
    pair.driven.axial_length_mm * 0.5 * cos_s
  let max_drop = if h1_half > h2_drop { h1_half } else { h2_drop }
  let throat_z_mm = base_thickness_mm + axial_clearance_mm + 2.5 + max_drop

  //
  Ok({
    driver,
    driven,
    pair,
    base_thickness_mm,
    throat_z_mm,
    radial_clearance_mm,
    axial_clearance_mm,
    tolerance_mm: params.tolerance_mm,
  })
}

///|
/// pip_capsule_base_shape builds an exact analytic stadium/capsule base plate
/// on `z in [0, thickness]` connecting `(0, 0)` and `(x2, y2)` with end radius
/// `radius`.
fn pip_capsule_base_shape(
  x2 : Double,
  y2 : Double,
  radius : Double,
  thickness : Double,
) -> @cad.Shape {
  let len = Double::sqrt(x2 * x2 + y2 * y2)
  let ux = x2 / len
  let uy = y2 / len
  let nx = -uy
  let ny = ux
  let a : @cad.Vec2 = (-radius * nx, -radius * ny)
  let b : @cad.Vec2 = (x2 - radius * nx, y2 - radius * ny)
  let m2 : @cad.Vec2 = (x2 + radius * ux, y2 + radius * uy)
  let c : @cad.Vec2 = (x2 + radius * nx, y2 + radius * ny)
  let d : @cad.Vec2 = (radius * nx, radius * ny)
  let m1 : @cad.Vec2 = (-radius * ux, -radius * uy)
  let p1 : @cad.Vec2 = (0.0, 0.0)
  let p2 : @cad.Vec2 = (x2, y2)
  @cad.ExtrudedArcProfile::new(
    [
      @cad.SegmentLine(a, b),
      @cad.SegmentArc(b, m2, p2),
      @cad.SegmentArc(m2, c, p2),
      @cad.SegmentLine(c, d),
      @cad.SegmentArc(d, m1, p1),
      @cad.SegmentArc(m1, a, p1),
    ],
    thickness,
  ).as_shape()
}

///|
/// pip_captive_axle_shape builds one analytic revolved axle post with a bottom
/// thrust collar, straight bearing journal, and 45-degree conical top
/// retention cap.
fn pip_captive_axle_shape(
  z_lo : Double,
  z_gear_bot : Double,
  z_gear_top : Double,
  bore_radius : Double,
  radial_clearance : Double,
  axial_clearance : Double,
) -> @cad.Shape {
  let r_collar = bore_radius + 2.0
  let r_shaft = bore_radius - radial_clearance
  let r_cap = bore_radius + 2.2
  let z_bot = z_gear_bot - axial_clearance
  let z_top = z_gear_top + axial_clearance
  let cone_h = r_cap - r_shaft
  let z_cone_top = z_top + cone_h
  let z_cap_top = z_cone_top + 2.5
  @cad.RevolvedProfile::polyline([
    (0.0, z_lo),
    (r_collar, z_lo),
    (r_collar, z_bot),
    (r_shaft, z_bot),
    (r_shaft, z_top),
    (r_cap, z_cone_top),
    (r_cap, z_cap_top),
    (0.0, z_cap_top),
  ]).as_shape()
}

///|
/// hyperboloid_pip_fidget builds a captive, print-in-place skew-axis
/// hyperboloidal gear fidget assembly.
///
/// Both rolling hyperboloidal gears are permanently captured on twin skew axle
/// posts rising from a flat build-plate base cradle (`z = 0`). The driver
/// spins on the vertical `+Z` post; the driven gear spins on the tilted post
/// at `(center_distance, 0, throat_z)` with axis angle `shaft_angle_deg`.
pub fn hyperboloid_pip_fidget(
  params : HyperboloidPipParams,
  smooth~ : Bool = true,
  driver_color~ : @cad.Rgb = @cad.Rgb::orange(),
  driven_color~ : @cad.Rgb = @cad.Rgb::blue(),
  frame_color~ : @cad.Rgb = @cad.Rgb::grey(),
) -> Result[@assemblies.Assembly, @common.SpecError] {
  let layout = match hyperboloid_pip_layout(params) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let driver_comp = match
    hyperboloid_gear(layout.driver, color=driver_color, smooth~) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let driven_clocked : HyperboloidGearParams = {
    ..layout.driven,
    phase_deg: 180.0 + 180.0 / layout.driven.teeth.to_double(),
  }
  let driven_comp = match
    hyperboloid_gear(driven_clocked, color=driven_color, smooth~) {
    Ok(c) => c
    Err(e) => return Err(e)
  }

  // Build the captive cradle: flat stadium base plate + vertical post 1 +
  // tilted post 2, each with a bottom thrust collar and 45-deg top cap.
  let a = layout.pair.center_distance_mm
  let sigma_rad = params.shaft_angle_deg * @math.PI / 180.0
  let cos_s = @math.cos(sigma_rad)
  let base_h = layout.base_thickness_mm
  let zc = layout.throat_z_mm
  let sin_s = Double::abs(@math.sin(sigma_rad))
  let r_bore_1 = params.driver_bore_diameter_mm * 0.5
  let r_bore_2 = params.driven_bore_diameter_mm * 0.5
  let r_collar_2 = r_bore_2 + 2.0
  let y_base_2 = (zc - base_h * 0.5) * @math.tan(sigma_rad)
  let r_pad = (if r_bore_1 > r_bore_2 { r_bore_1 } else { r_bore_2 }) + 7.5
  let base_shape = pip_capsule_base_shape(a, y_base_2, r_pad, base_h)
  let post1_shape = pip_captive_axle_shape(
    1.0,
    zc - layout.pair.driver.axial_length_mm * 0.5,
    zc + layout.pair.driver.axial_length_mm * 0.5,
    r_bore_1,
    layout.radial_clearance_mm,
    layout.axial_clearance_mm,
  )
  // Place Post 2's bottom face so its highest edge sits 1.0 mm inside the base
  // plate and its lowest edge sits >= 1.0 mm above z = 0.
  let post2_z_lo = -(zc - base_h + r_collar_2 * sin_s + 1.0) / cos_s
  let post2_shape = pip_captive_axle_shape(
    post2_z_lo,
    -layout.pair.driven.axial_length_mm * 0.5,
    layout.pair.driven.axial_length_mm * 0.5,
    r_bore_2,
    layout.radial_clearance_mm,
    layout.axial_clearance_mm,
  )
  let frame_meta = @common.Metadata::new(
    designation="PIP hyperboloid cradle \{params.teeth}x\{params.mate_teeth}",
    standard="print-in-place captive skew-axle cradle",
    family="fidget gear cradle",
    size="a\{@cad.fmt_double(a, None)}-s\{@cad.fmt_double(params.shaft_angle_deg, None)}",
    source="Flat stadium base on z = 0 with twin captive skew axle posts, thrust collars, and 45-degree retention caps.",
  )
  let frame_features = @common.FeatureRecord::new(
    modeled=[
      "stadium-base-plate", "driver-axle-post", "driven-skew-axle-post", "thrust-collars",
      "conical-retention-caps",
    ],
    approximated=[],
    omitted=[],
  )
  let frame_comp = @common.Component::new(
      name="pip-hyperboloid-cradle",
      metadata=frame_meta,
      description="Captive print-in-place twin-skew-axle fidget cradle holding both hyperboloidal gears permanently in mesh.",
      features=frame_features,
    )
    .add_layer(base_shape, name="base-plate", color=frame_color)
    .add_layer(post1_shape, name="driver-axle", color=frame_color)
    .add_layer(
      post2_shape,
      name="driven-axle",
      color=frame_color,
      placement=@common.Placement::at(a, 0.0, zc, rx=params.shaft_angle_deg),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "bed-face",
        placement=@common.Placement::translation(0.0, 0.0, 0.0),
        axis=(0.0, 0.0, -1.0),
        kind=@common.MateKind::PlaneFace,
        diameter_mm=2.0 * r_pad,
        description="flat build-plate contact face of the cradle on z = 0",
      ),
    )

  let name = "pip-hyperboloid-fidget-\{params.teeth}x\{params.mate_teeth}-a\{@cad.fmt_double(params.shaft_angle_deg, None)}"

  //
  Ok(
    @assemblies.Assembly::new(
      name~,
      description="Captive print-in-place skew-axis hyperboloidal gear fidget (\{params.teeth}T:\{params.mate_teeth}T, shaft angle \{@cad.fmt_double(params.shaft_angle_deg, None)} deg, tolerance \{@cad.fmt_double(params.tolerance_mm, None)} mm).",
    )
    .add(frame_comp, instance_name="cradle")
    .add(
      driver_comp,
      placement=@common.Placement::translation(0.0, 0.0, zc),
      instance_name="driver",
    )
    .add(
      driven_comp,
      placement=@common.Placement::at(a, 0.0, zc, rx=params.shaft_angle_deg),
      instance_name="driven",
    ),
  )
}
