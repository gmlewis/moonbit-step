///|
// Parametric herringbone planetary gearbox.
//
// Ported from `examples/38-planetary-gearbox` (the Blackjack `HerringboneGear`
// algorithm): a sun gear, N equally spaced planet gears, and an inward-facing
// ring gear, all herringbone. `num_elbows = 0` builds straight gears with exact
// line/arc extrusions (the smooth planetary style); `num_elbows >= 1` builds the
// herringbone zig-zag with the same swept geometry and dimensions as the
// original generator, so printed parts line up.
//
// Every gear gets named mate connectors. The model exports in the print-flat
// Z-up frame by default; `y_up = true` keeps the native Y-up frame (gear axes
// along +Y).

///|
let hb_deg : Double = @math.PI / 180.0

///|
let hb_two_pi : Double = 2.0 * @math.PI

///|
/// Points along each involute flank in the swept outline.
const HB_INVOLUTE_POINTS : Int32 = 20

///|
/// Maximum profile rotation between adjacent swept cross-sections for the
/// planar-facet representation. A single 24 deg span leaves a cos(12 deg) =
/// 0.979 radial waist at mid-band, so the smooth representation samples finer.
const HB_MAX_SWEEP_STEP_DEG : Double = 24.0

///|
/// Maximum profile rotation between adjacent cross-sections for the smooth
/// representation. The twist within an elbow is a true helix: sampling each
/// elbow finely (about 15-24 deg of twist gives 3-4 spans here) and
/// interpolating with the B-spline tangents removes the mid-band radial waist
/// of the coarse chordal sweep, while the elbow boundaries stay sharp creases.
/// Converged to the true twist solid within about 0.03% at 6 deg; 6 deg keeps
/// the STEP size close to the old planar-facet file.
const HB_MAX_SMOOTH_SWEEP_STEP_DEG : Double = 6.0

///|
/// HerringbonePlanetaryParams is a validated gearbox request. Every option from
/// the original generator is kept as a parameter.
pub(all) struct HerringbonePlanetaryParams {
  /// Gear module (mm); all tooth dimensions scale from this value.
  module_mm : Double
  /// Axial face width of each gear (mm).
  gear_length_mm : Double
  /// Helix angle of the herringbone teeth (degrees); 0 builds straight gears.
  helix_angle_deg : Double
  /// Pressure angle of the involute flanks (degrees).
  pressure_angle_deg : Double
  /// Number of herringbone elbows (zig-zag reversals) per gear; 0 builds straight gears.
  num_elbows : Int32
  /// Polyline sampling resolution per involute flank and per root/tip arc.
  resolution : Int32
  /// Bore shape applied to every gear unless overridden: "None", "Circular", "Squared", "Hexagonal", or "Octagonal".
  hole_type : String
  /// Sun bore shape; defaults to `hole_type` when omitted. Setting this to
  /// `"Hexagonal"` gives a positive-drive hex sun bore while keeping circular
  /// bearing bores in the planets.
  sun_hole_type : String
  /// Bore radius of every gear when the per-gear overrides are not set (mm).
  hole_radius_mm : Double
  /// Sun bore radius; defaults to `hole_radius_mm` when omitted.
  sun_hole_radius_mm : Double
  /// Planet bore radius; defaults to `hole_radius_mm` when omitted. A larger
  /// planet bore is how a bearing (for example a 688 on an 8 mm pin) fits
  /// without enlarging the sun bore.
  planet_hole_radius_mm : Double
  /// Printing clearance applied to tooth flanks and tips (mm).
  tolerance_mm : Double
  /// Radial wall thickness of the ring gear beyond its root circle (mm).
  outer_thickness_mm : Double
  /// Sun gear tooth count; must be at least 6.
  sun_teeth : Int32
  /// Number of equally spaced planet gears (at least 1).
  planet_count : Int32
  /// Planet tooth count; 0 resolves to the sun tooth count.
  planet_teeth : Int32
  /// Ring (internal) tooth count; 0 resolves to sun_teeth + 2 * planet_teeth.
  ring_teeth : Int32
}

///|
/// HerringbonePlanetaryParams::new validates a gearbox request and resolves the
/// planet tooth count (0 = same as the sun) and ring tooth count (0 = sun +
/// 2*planet).
pub fn HerringbonePlanetaryParams::new(
  module_mm~ : Double,
  gear_length_mm~ : Double,
  helix_angle_deg~ : Double = 30.0,
  pressure_angle_deg~ : Double = 20.0,
  num_elbows~ : Int32 = 4,
  resolution~ : Int32 = 9,
  hole_type~ : String = "None",
  sun_hole_type? : String,
  hole_radius_mm~ : Double = 10.0,
  sun_hole_radius_mm? : Double,
  planet_hole_radius_mm? : Double,
  tolerance_mm~ : Double = @common.DEFAULT_GEAR_TOLERANCE_MM,
  outer_thickness_mm~ : Double = 10.0,
  sun_teeth~ : Int32 = 12,
  planet_count~ : Int32 = 3,
  planet_teeth~ : Int32 = 0,
  ring_teeth~ : Int32 = 0,
) -> Result[HerringbonePlanetaryParams, @common.SpecError] {
  if module_mm <= 0.0 {
    return Err(@common.InvalidParameter("--module must be > 0"))
  }
  if gear_length_mm <= 0.0 {
    return Err(@common.InvalidParameter("--gearLength must be > 0"))
  }
  if sun_teeth < 6 {
    return Err(
      @common.InvalidParameter(
        "--numTeeth must be >= 6 (HerringboneGear minimum)",
      ),
    )
  }
  if num_elbows < 0 {
    return Err(@common.InvalidParameter("--numElbows must be >= 0"))
  }
  if resolution < 1 {
    return Err(@common.InvalidParameter("--resolution must be >= 1"))
  }
  if planet_count < 1 {
    return Err(@common.InvalidParameter("--numPlanets must be >= 1"))
  }
  if pressure_angle_deg < 1.0 {
    return Err(@common.InvalidParameter("--pressureAngle must be >= 1"))
  }
  if tolerance_mm < 0.0 {
    return Err(@common.InvalidParameter("--tolerance must be >= 0"))
  }
  if outer_thickness_mm <= 0.0 {
    return Err(@common.InvalidParameter("--outerThickness must be > 0"))
  }
  if hole_type == "Hollow" {
    return Err(
      @common.InvalidParameter(
        "--holeType=Hollow is an open shell and cannot be written as a solid STEP body; use None, Squared, Hexagonal, Octagonal or Circular",
      ),
    )
  }

  // Resolve the derived tooth counts.
  let resolved_planet = if planet_teeth == 0 { sun_teeth } else { planet_teeth }
  if resolved_planet < 6 {
    return Err(
      @common.InvalidParameter(
        "--planetTeeth must be >= 6 (or 0 to use --numTeeth)",
      ),
    )
  }
  let resolved_ring = if ring_teeth == 0 {
    sun_teeth + 2 * resolved_planet
  } else {
    ring_teeth
  }
  if resolved_ring != sun_teeth + 2 * resolved_planet {
    return Err(
      @common.InvalidParameter(
        "--ringTeeth must equal --numTeeth + 2*--planetTeeth for a standard internal mesh",
      ),
    )
  }
  if (sun_teeth + resolved_ring) % planet_count != 0 {
    return Err(
      @common.InvalidParameter(
        "tooth counts cannot be equally spaced in --numPlanets positions: (sun+ring) must be divisible by --numPlanets",
      ),
    )
  }

  // Resolve the gear dimensions.
  let sun = hb_gear_dims(module_mm, pressure_angle_deg * hb_deg, sun_teeth)
  let planet = hb_gear_dims(
    module_mm,
    pressure_angle_deg * hb_deg,
    resolved_planet,
  )
  let resolved_sun_hole = sun_hole_radius_mm.unwrap_or(hole_radius_mm)
  let resolved_planet_hole = planet_hole_radius_mm.unwrap_or(hole_radius_mm)
  if hole_type != "None" {
    if resolved_sun_hole >= sun.root_radius_mm ||
      resolved_planet_hole >= planet.root_radius_mm {
      return Err(
        @common.InvalidDimension(
          "--holeRadius (or the per-gear sun/planet hole radius) must be less than the gear root radius",
        ),
      )
    }
  }

  //
  Ok({
    module_mm,
    gear_length_mm,
    helix_angle_deg,
    pressure_angle_deg,
    num_elbows,
    resolution,
    hole_type,
    sun_hole_type: sun_hole_type.unwrap_or(hole_type),
    hole_radius_mm,
    sun_hole_radius_mm: resolved_sun_hole,
    planet_hole_radius_mm: resolved_planet_hole,
    tolerance_mm,
    outer_thickness_mm,
    sun_teeth,
    planet_count,
    planet_teeth: resolved_planet,
    ring_teeth: resolved_ring,
  })
}

///|
/// HerringboneGearDims is the radii of one gear.
pub(all) struct HerringboneGearDims {
  /// Number of teeth on the gear.
  num_teeth : Int32
  /// Pitch radius, module * teeth / 2 (mm).
  pitch_radius_mm : Double
  /// Base radius the involute flank is generated from, pitch radius * cos(pressure angle) (mm).
  base_radius_mm : Double
  /// Root (dedendum) radius (mm).
  root_radius_mm : Double
  /// Outer (tip) radius used for the outline (mm).
  outer_radius_mm : Double
}

///|
/// HerringbonePlanetPlacement is one planet's native-frame position and
/// rotation.
pub(all) struct HerringbonePlanetPlacement {
  /// X coordinate of the planet center in the gearbox frame (mm).
  x : Double
  /// Z coordinate of the planet center in the gearbox frame (mm).
  z : Double
  /// Tooth-phase rotation of the planet about its own axis (degrees).
  phi_deg : Double
}

///|
/// HerringbonePlanetaryLayout is the derived, printable layout.
pub(all) struct HerringbonePlanetaryLayout {
  /// Gear module (mm).
  module_mm : Double
  /// Axial face width of each gear (mm).
  gear_length_mm : Double
  /// Helix angle of the planet and ring teeth, clamped to [0, 45] degrees.
  helix_angle_deg : Double
  /// Helix angle used for the sun gear, adjusted so its teeth stay in phase with the planets (degrees).
  helix_angle_sun_deg : Double
  /// Pressure angle of the involute flanks (degrees).
  pressure_angle_deg : Double
  /// Number of herringbone elbows per gear; 0 for straight gears.
  num_elbows : Int32
  /// Polyline sampling resolution per involute flank and per root/tip arc.
  resolution : Int32
  /// Resolved bore shape applied to every gear without a per-gear override.
  hole_type : String
  /// Sun bore shape; defaults to `hole_type` when omitted. Setting this to
  /// `"Hexagonal"` gives a positive-drive hex sun bore while keeping circular
  /// bearing bores in the planets.
  sun_hole_type : String
  /// Resolved bore radius for gears without a per-gear override (mm).
  hole_radius_mm : Double
  /// Resolved sun bore radius (mm).
  sun_hole_radius_mm : Double
  /// Resolved planet bore radius (mm).
  planet_hole_radius_mm : Double
  /// Printing clearance applied to tooth flanks and tips (mm).
  tolerance_mm : Double
  /// Radial wall thickness of the ring gear beyond its root circle (mm).
  outer_thickness_mm : Double
  /// Dimensions of the sun gear.
  sun : HerringboneGearDims
  /// Dimensions of one planet gear.
  planet : HerringboneGearDims
  /// Dimensions of the ring gear (internal teeth).
  ring : HerringboneGearDims
  /// Ring (internal) tooth count.
  ring_teeth : Int32
  /// Sun-to-planet center distance (mm); equals the sum of the sun and planet pitch radii.
  center_distance_mm : Double
  /// Extra center-distance offset beyond the pitch-radius sum (mm); always 0 here because tolerance is applied to the tooth flanks instead.
  center_delta_mm : Double
  /// Outer radius of the ring gear including its outer wall (mm).
  ring_outer_radius_mm : Double
  /// Handedness sign of the sun's helical sweep (+1).
  sun_direction : Double
  /// Handedness sign of the planet/ring helical sweep (-1), opposite the sun so the meshes track.
  planet_direction : Double
  /// Placement of every planet, one entry per planet.
  planets : Array[HerringbonePlanetPlacement]
}

///|
/// herringbone_planetary_layout derives the layout for validated params.
pub fn herringbone_planetary_layout(
  params : HerringbonePlanetaryParams,
) -> HerringbonePlanetaryLayout {
  let p = params
  let module_mm = p.module_mm
  let pa = p.pressure_angle_deg * hb_deg
  let ha = hb_clamp(p.helix_angle_deg, 0.0, 45.0) * hb_deg
  let sun = hb_gear_dims(module_mm, pa, p.sun_teeth)
  let planet = hb_gear_dims(module_mm, pa, p.planet_teeth)
  let ring_nominal = hb_gear_dims(module_mm, pa, p.ring_teeth)
  let ring : HerringboneGearDims = {
    ..ring_nominal,
    root_radius_mm: ring_nominal.pitch_radius_mm + 1.25 * module_mm,
    outer_radius_mm: ring_nominal.pitch_radius_mm - module_mm,
  }
  // Keep mesh center distance and ring outer radius invariant across
  // tolerance_mm; printing clearance is applied directly to the tooth flanks
  // and tips so switching PETG (0.042 mm) vs PLA (0.25 mm) never alters the
  // gearbox carrier orbit or housing bounding box.
  let center_delta = 0.0
  let center_distance = sun.pitch_radius_mm + planet.pitch_radius_mm
  let tan_beta_pitch = @math.tan(ha) *
    p.planet_teeth.to_double() /
    (p.planet_teeth + 2).to_double()
  let helix_angle_sun = hb_clamp(
    @math.atan(
      tan_beta_pitch * (p.sun_teeth + 2).to_double() / p.sun_teeth.to_double(),
    ) /
    hb_deg,
    0.0,
    45.0,
  )

  // Lay out the planet placements.
  let planets : Array[HerringbonePlanetPlacement] = []
  for j in 0..<p.planet_count {
    let theta = hb_two_pi * j.to_double() / p.planet_count.to_double()
    let s = hb_frac(p.sun_teeth.to_double() * theta / hb_two_pi)
    let phi = theta +
      @math.PI -
      hb_two_pi / p.planet_teeth.to_double() * (0.5 - s)
    planets.push({
      x: center_distance * @math.cos(theta),
      z: center_distance * @math.sin(theta),
      phi_deg: hb_norm_angle(phi) / hb_deg,
    })
  }

  //
  {
    module_mm,
    gear_length_mm: p.gear_length_mm,
    helix_angle_deg: ha / hb_deg,
    helix_angle_sun_deg: helix_angle_sun,
    pressure_angle_deg: p.pressure_angle_deg,
    num_elbows: p.num_elbows,
    resolution: p.resolution,
    hole_type: p.hole_type,
    sun_hole_type: p.sun_hole_type,
    hole_radius_mm: p.hole_radius_mm,
    sun_hole_radius_mm: p.sun_hole_radius_mm,
    planet_hole_radius_mm: p.planet_hole_radius_mm,
    tolerance_mm: p.tolerance_mm,
    outer_thickness_mm: p.outer_thickness_mm,
    sun,
    planet,
    ring,
    ring_teeth: p.ring_teeth,
    center_distance_mm: center_distance,
    center_delta_mm: center_delta,
    ring_outer_radius_mm: ring.pitch_radius_mm +
    1.25 * module_mm +
    p.outer_thickness_mm,
    sun_direction: 1.0,
    planet_direction: -1.0,
    planets,
  }
}

///|
fn hb_gear_dims(
  module_mm : Double,
  pressure_angle : Double,
  num_teeth : Int32,
) -> HerringboneGearDims {
  let pitch = module_mm * num_teeth.to_double() / 2.0

  //
  {
    num_teeth,
    pitch_radius_mm: pitch,
    base_radius_mm: pitch * @math.cos(pressure_angle),
    root_radius_mm: pitch - 1.25 * module_mm,
    outer_radius_mm: pitch + module_mm,
  }
}

///|
fn hb_deg2rad(d : Double) -> Double {
  d * hb_deg
}

///|
fn hb_clamp(value : Double, lo : Double, hi : Double) -> Double {
  if value < lo {
    lo
  } else if value > hi {
    hi
  } else {
    value
  }
}

///|
fn hb_frac(x : Double) -> Double {
  x - x.floor()
}

///|
fn hb_dmod(a : Double, b : Double) -> Double {
  a - b * (a / b).floor()
}

///|
fn hb_norm_angle(a : Double) -> Double {
  let mut angle = hb_dmod(a, hb_two_pi)
  if angle < 0.0 {
    angle = angle + hb_two_pi
  }

  //
  angle
}

///|
fn hb_radius_of(pt : (Double, Double)) -> Double {
  Double::sqrt(pt.0 * pt.0 + pt.1 * pt.1)
}

///|
// Shared 2D geometry lives in components/gears/involute.mbt; the local names
// keep the XZ-plane naming used throughout this generator.
fn hb_rotate_xz(pt : (Double, Double), theta : Double) -> (Double, Double) {
  @gears.rotate_xy(pt, theta)
}

///|
fn hb_involute_xz(radius : Double, theta : Double) -> (Double, Double) {
  @gears.involute_xy(radius, theta)
}

///|
fn hb_involute_theta(radius : Double, distance : Double) -> Double {
  @gears.involute_theta(radius, distance)
}

///|
fn hb_clean_polygon(
  pts : Array[(Double, Double)],
  eps2 : Double,
) -> Array[(Double, Double)] {
  @gears.clean_polygon(pts, eps2)
}

///|
/// hb_gear_outline returns the complete external-gear boundary in the XZ plane,
/// clockwise, exactly as the original generator builds its tooth faces.
fn hb_gear_outline(
  module_mm : Double,
  pressure_angle_deg : Double,
  num_teeth : Int32,
  resolution : Int32,
  tolerance_mm : Double,
) -> Array[(Double, Double)] {
  let pa = hb_deg2rad(pressure_angle_deg)
  let n = num_teeth.to_double()
  let pitch_radius = module_mm * n / 2.0
  let base_radius = pitch_radius * @math.cos(pa)
  let tip_relief = hb_clamp(0.75 * tolerance_mm, 0.0, 0.45 * module_mm)
  let root_radius = pitch_radius - 1.25 * module_mm
  let outer_radius = pitch_radius + module_mm - tip_relief
  let pitch_point = hb_involute_xz(
    base_radius,
    hb_involute_theta(base_radius, pitch_radius),
  )
  let face_angle = @math.atan2(pitch_point.1, pitch_point.0)
  let stop_angle = hb_involute_theta(base_radius, outer_radius)
  let tip_point = hb_involute_xz(base_radius, stop_angle)
  let tip_face_angle = @math.atan2(tip_point.1, tip_point.0)
  let max_backlash = @math.PI / (2.0 * n) +
    face_angle -
    tip_face_angle -
    @step.TOL_1E3
  let raw_backlash = if tolerance_mm > 0.0 {
    (0.5 * tolerance_mm + 0.015 * module_mm) / base_radius
  } else {
    0.0
  }
  let backlash_angle = if max_backlash > 0.0 {
    hb_clamp(raw_backlash, 0.0, max_backlash)
  } else {
    0.0
  }
  let center_angle = @math.PI / (2.0 * n) + face_angle - backlash_angle
  let start_angle = hb_involute_theta(
    base_radius,
    if root_radius > base_radius {
      root_radius
    } else {
      base_radius
    },
  )
  let d_theta = (stop_angle - start_angle) / HB_INVOLUTE_POINTS.to_double()

  // Sample one tooth flank, mirrored about the tooth centerline.
  let inv : Array[(Double, Double)] = []
  if root_radius < base_radius {
    inv.push(hb_rotate_xz((root_radius, 0.0), -center_angle))
  }
  let mut angle = start_angle
  for _i in 0..<(HB_INVOLUTE_POINTS + 1) {
    inv.push(hb_rotate_xz(hb_involute_xz(base_radius, angle), -center_angle))
    angle = angle + d_theta
  }
  let num_facets = inv.length()
  let arc_tip = inv[num_facets - 1]
  let arc_tip_angle = Double::abs(@math.atan2(arc_tip.1, arc_tip.0))
  for i in 1..<resolution {
    let phi = -arc_tip_angle +
      2.0 * arc_tip_angle * i.to_double() / resolution.to_double()
    inv.push(hb_rotate_xz((outer_radius, 0.0), phi))
  }
  for i in 1..<=num_facets {
    let pt = inv[num_facets - i]
    inv.push((pt.0, -pt.1))
  }
  let first_angle = @math.atan2(inv[0].1, inv[0].0)
  let last_angle = @math.atan2(inv[inv.length() - 1].1, inv[inv.length() - 1].0)
  let involute_arc_angle = Double::abs(last_angle - first_angle)
  let gap_arc_angle = hb_two_pi / n - involute_arc_angle
  let gap_delta = gap_arc_angle / resolution.to_double()

  // Tile the tooth outline around the gear.
  let outline : Array[(Double, Double)] = []
  let num_inv = inv.length()
  for i in 0..<num_teeth {
    let theta = -i.to_double() * hb_two_pi / n
    for k in 0..<num_inv {
      outline.push(hb_rotate_xz(inv[num_inv - 1 - k], theta))
    }
    let lower_root = hb_rotate_xz(inv[0], theta)
    for j in 1..<resolution {
      outline.push(hb_rotate_xz(lower_root, -j.to_double() * gap_delta))
    }
  }

  //
  hb_clean_polygon(outline, @step.TOL_1E4)
}

///|
/// hb_external_boundary returns the clockwise outer boundary used for the ring
/// envelope, without the tip arc.
fn hb_external_boundary(
  module_mm : Double,
  pressure_angle_deg : Double,
  num_teeth : Int32,
  root_radius : Double,
  outer_radius : Double,
  resolution : Int32,
  tolerance_mm : Double,
) -> Array[(Double, Double)] {
  let pa = hb_deg2rad(pressure_angle_deg)
  let n = num_teeth.to_double()
  let pitch_radius = module_mm * n / 2.0
  let base_radius = pitch_radius * @math.cos(pa)
  let face_angle = @math.tan(pa) - pa
  // Widens the internal ring cutout tooth space by 0.5 * tolerance_mm normal
  // to each flank so internal ring teeth thin symmetrically with the planet.
  let nominal_center = @math.PI / (2.0 * n) + face_angle
  let max_backlash = @math.PI / n - nominal_center - @step.TOL_1E3
  let raw_backlash = if tolerance_mm > 0.0 {
    (0.5 * tolerance_mm + 0.015 * module_mm) / base_radius
  } else {
    0.0
  }
  let backlash_angle = if max_backlash > 0.0 {
    hb_clamp(raw_backlash, 0.0, max_backlash)
  } else {
    0.0
  }
  let center_angle = nominal_center + backlash_angle
  let start_angle = hb_involute_theta(
    base_radius,
    if root_radius > base_radius {
      root_radius
    } else {
      base_radius
    },
  )
  let stop_angle = hb_involute_theta(base_radius, outer_radius)
  let d_theta = (stop_angle - start_angle) / HB_INVOLUTE_POINTS.to_double()

  // Sample one tooth flank, mirrored about the tooth centerline.
  let inv : Array[(Double, Double)] = []
  if root_radius < base_radius {
    inv.push(hb_rotate_xz((root_radius, 0.0), -center_angle))
  }
  let mut angle = start_angle
  for _i in 0..<(HB_INVOLUTE_POINTS + 1) {
    inv.push(hb_rotate_xz(hb_involute_xz(base_radius, angle), -center_angle))
    angle = angle + d_theta
  }
  let num_facets = inv.length()
  let arc_tip = inv[num_facets - 1]
  let arc_tip_angle = Double::abs(@math.atan2(arc_tip.1, arc_tip.0))
  for i in 1..<resolution {
    let phi = -arc_tip_angle +
      2.0 * arc_tip_angle * i.to_double() / resolution.to_double()
    inv.push(hb_rotate_xz((outer_radius, 0.0), phi))
  }
  for i in 1..<=num_facets {
    let pt = inv[num_facets - i]
    inv.push((pt.0, -pt.1))
  }
  let first_angle = @math.atan2(inv[0].1, inv[0].0)
  let last_angle = @math.atan2(inv[inv.length() - 1].1, inv[inv.length() - 1].0)
  let involute_arc_angle = Double::abs(last_angle - first_angle)
  let gap_arc_angle = hb_two_pi / n - involute_arc_angle
  let gap_delta = gap_arc_angle / resolution.to_double()

  // Tile the ring boundary around the ring gear.
  let profile : Array[(Double, Double)] = []
  let num_inv = inv.length()
  for tooth in 0..<num_teeth {
    let tooth_angle = -hb_two_pi * tooth.to_double() / n
    for k in 1..<=num_inv {
      profile.push(hb_rotate_xz(inv[num_inv - k], tooth_angle))
    }
    let lower_root = hb_rotate_xz(inv[0], tooth_angle)
    for j in 1..<resolution {
      profile.push(hb_rotate_xz(lower_root, -j.to_double() * gap_delta))
    }
  }

  //
  profile
}

///|
priv struct HBRingGeometry {
  inner : Array[(Double, Double)]
  outer_radius : Double
  phase : Double
  ring_scale : Double
  max_helix_mate : Double
}

///|
fn hb_ring_geometry(layout : HerringbonePlanetaryLayout) -> HBRingGeometry {
  let module_mm = layout.module_mm
  let n = layout.ring_teeth.to_double()
  let ring_pitch = module_mm * n / 2.0
  let mate_pitch = module_mm * layout.planet.num_teeth.to_double() / 2.0
  let mate_outer = mate_pitch + module_mm
  let tip_relief = hb_clamp(0.75 * layout.tolerance_mm, 0.0, 0.45 * module_mm)
  let phantom_root = ring_pitch - module_mm + tip_relief
  let phantom_tip = ring_pitch + 1.25 * module_mm
  let profile = hb_external_boundary(
    module_mm,
    layout.pressure_angle_deg,
    layout.ring_teeth,
    phantom_root,
    phantom_tip,
    layout.resolution,
    layout.tolerance_mm,
  )
  let inner = hb_clean_polygon(profile, @step.TOL_1E4)
  let mut max_r = 0.0
  for pt in inner {
    let r = hb_radius_of(pt)
    if r > max_r {
      max_r = r
    }
  }
  let outer_radius = max_r + layout.outer_thickness_mm

  // Compute the mesh phase against the first planet.
  let mate_pitch_angle = hb_two_pi / layout.planet.num_teeth.to_double()
  let ring_pitch_angle = hb_two_pi / n
  let mate_rotation = hb_deg2rad(layout.planets[0].phi_deg)
  let mut phase = ring_pitch_angle *
    hb_dmod(mate_rotation / mate_pitch_angle, 1.0)
  if phase < 0.0 {
    phase = phase + ring_pitch_angle
  }
  let max_helix_mate = @math.tan(hb_deg2rad(layout.helix_angle_deg)) *
    (layout.gear_length_mm / 2.0) /
    mate_outer

  //
  {
    inner,
    outer_radius,
    phase,
    ring_scale: mate_pitch / ring_pitch,
    max_helix_mate,
  }
}

///|
fn hb_gear_holes(
  layout : HerringbonePlanetaryLayout,
  g : HerringboneGearDims,
  hole_radius_mm : Double,
  hole_type_override? : String,
) -> Array[Array[(Double, Double)]] {
  let hole_type = hole_type_override.unwrap_or(layout.hole_type)

  //
  if hole_type == "None" {
    []
  } else if hole_type == "Circular" {
    [hb_circle_outline(hole_radius_mm, g.num_teeth * layout.resolution, false)]
  } else if hole_type == "Squared" {
    [hb_polygon_hole(4, hole_radius_mm)]
  } else if hole_type == "Hexagonal" {
    [hb_polygon_hole(6, hole_radius_mm)]
  } else if hole_type == "Octagonal" {
    [hb_polygon_hole(8, hole_radius_mm)]
  } else {
    []
  }
}

///|
fn hb_polygon_hole(sides : Int32, inradius : Double) -> Array[(Double, Double)] {
  let circumradius = inradius / @math.cos(@math.PI / sides.to_double())
  let pts : Array[(Double, Double)] = []
  for i in 0..<sides {
    let a = hb_two_pi * i.to_double() / sides.to_double()
    pts.push((circumradius * @math.cos(a), circumradius * @math.sin(a)))
  }

  //
  pts
}

///|
fn hb_circle_outline(
  radius : Double,
  segments : Int32,
  clockwise : Bool,
) -> Array[(Double, Double)] {
  let n = if segments < 3 { 3 } else { segments }
  let pts : Array[(Double, Double)] = []
  for i in 0..<n {
    let a = hb_two_pi * i.to_double() / n.to_double()
    let angle = if clockwise { -a } else { a }
    pts.push((radius * @math.cos(angle), radius * @math.sin(angle)))
  }

  //
  pts
}

// ---------------------------------------------------------------------------
// Shapes
// ---------------------------------------------------------------------------

///|
/// hb_swept_gear_shape builds the herringbone gear by sweeping the outline
/// through `num_elbows + 1` linearly twisted extrusions. The smooth
/// representation samples each elbow finely enough to follow the true helix;
/// the faceted representation keeps the coarse chordal path.
fn hb_swept_gear_shape(
  outline : Array[(Double, Double)],
  holes : Array[Array[(Double, Double)]],
  gear_length : Double,
  num_elbows : Int32,
  max_rotation : Double,
  direction : Double,
  straight_holes~ : Bool = false,
  straight_outline~ : Bool = true,
  smooth_sides~ : Bool = false,
) -> @cad.Shape {
  // The smooth B-rep samples the twist fine enough to follow the true helix
  // between elbows; the faceted representation keeps the coarse chordal path.
  let max_step_deg = if smooth_sides {
    HB_MAX_SMOOTH_SWEEP_STEP_DEG
  } else {
    HB_MAX_SWEEP_STEP_DEG
  }
  let path = hb_sweep_path(
    gear_length,
    num_elbows,
    max_rotation,
    direction,
    max_step_deg~,
  )
  let profile = @cad.SweepProfile::new(
    hb_profile_points(outline),
    holes=holes.map(fn(hole) { hb_profile_points(hole) }),
    normal_dir=(0.0, 0.0, 1.0),
    right_dir=(1.0, 0.0, 0.0),
  )
  // Every elbow boundary is a piecewise-linear crease: keep it sharp in the
  // smooth-side B-rep instead of letting the B-spline round it into a wave.
  let steps = hb_sweep_steps(max_rotation, max_step_deg)
  let creases : Array[Int32] = []
  for i in 0..<=(num_elbows + 1) {
    creases.push(i * steps)
  }
  @cad.SweptProfile::new(
    path~,
    profile~,
    straight_holes~,
    straight_outline~,
    smooth_sides~,
    sharp_creases=creases,
  )
}

///|
fn hb_sweep_steps(max_rotation : Double, max_step_deg : Double) -> Int32 {
  let max_step = max_step_deg * hb_deg

  //
  if max_rotation <= max_step {
    1
  } else {
    let n = @math.ceil(max_rotation / max_step).to_int()
    if n < 1 {
      1
    } else {
      n
    }
  }
}

///|
fn hb_sweep_path(
  gear_length : Double,
  num_elbows : Int32,
  max_rotation : Double,
  direction : Double,
  max_step_deg~ : Double = HB_MAX_SWEEP_STEP_DEG,
) -> @cad.SweepPath {
  let chunks = num_elbows + 1
  let steps = hb_sweep_steps(max_rotation, max_step_deg)
  let total = chunks * steps
  let points : Array[@cad.Vec3] = []
  let normals : Array[@cad.Vec3] = []
  let tangents : Array[@cad.Vec3] = []
  for i in 0..<(total + 1) {
    let y = gear_length * i.to_double() / total.to_double()
    let chunk = if i == total { chunks - 1 } else { i / steps }
    let within = if i == total {
      1.0
    } else {
      (i % steps).to_double() / steps.to_double()
    }
    let start_rotation = if chunk % 2 == 0 { 0.0 } else { max_rotation }
    let end_rotation = if chunk % 2 == 0 { max_rotation } else { 0.0 }
    let helix_rotation = start_rotation +
      (end_rotation - start_rotation) * within
    let angle = -direction * helix_rotation
    points.push((0.0, y, 0.0))
    normals.push((@math.cos(angle), 0.0, @math.sin(angle)))
    tangents.push((0.0, 1.0, 0.0))
  }

  //
  { points, normals, tangents, }
}

///|
fn hb_profile_points(pts : Array[(Double, Double)]) -> Array[@cad.Vec3] {
  pts.map(fn(pt) { (-pt.1, pt.0, 0.0) })
}

///|
fn hb_arc_segments(pts : Array[(Double, Double)]) -> Array[@cad.ProfileSegment] {
  @gears.arc_outline_runs(pts.map(fn(pt) { (pt.0, -pt.1) }))
}

///|
/// hb_arc_gear_shape builds a straight gear as an exact line/arc extrusion of
/// the top-face outline. The shape is flat (XY plane, +Z axis); the caller's
/// placement rotates it into the native +Y frame.
fn hb_arc_gear_shape(
  outline : Array[(Double, Double)],
  holes : Array[Array[(Double, Double)]],
  gear_length : Double,
) -> @cad.Shape {
  let hole_segments = holes.map(fn(hole) { hb_arc_segments(hole) })
  @cad.ExtrudedArcProfile::new(
    hb_arc_segments(outline),
    gear_length,
    holes=hole_segments,

    //
  ).as_shape()
}

///|
fn hb_arc_ring_shape(
  outer_radius : Double,
  inner : Array[(Double, Double)],
  gear_length : Double,
) -> @cad.Shape {
  @cad.ExtrudedArcProfile::new(
    @gears.arc_circle_segments(2.0 * outer_radius),
    gear_length,
    holes=[hb_arc_segments(inner)],

    //
  ).as_shape()
}
