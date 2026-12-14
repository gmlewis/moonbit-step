///|
// Herringbone (`num_elbows > 0`) builder for the stepped (compound) planetary
// stage.
//
// Built in the same +Y-axis frame as the planetary herringbone generator and
// rotated into the caller's frame at the end. Tooth phasing at `z = 0` matches
// the straight generator (everything starts untwisted at its local bottom
// face); the helix angles follow the same pitch-helix-matching rule used by
// the wolfrom and planetary herringbone builds.

///|
/// Sampling resolution used for tooth tip/root arcs in the swept outlines.
const STEP_HB_RESOLUTION : Int32 = 5

///|
fn stepped_clamp_deg(value : Double, lo : Double, hi : Double) -> Double {
  if value < lo {
    lo
  } else if value > hi {
    hi
  } else {
    value
  }
}

///|
/// Half-sweep angles (radians) of every gear in the stage. The sun's helix is
/// nudged so its pitch helix matches the planets'; the ring sweeps in
/// proportion to its mating planet tier so the pitch helices align.
priv struct SteppedHelix {
  sun : Double
  planet1 : Double
  planet2 : Double
  ring : Double
}

///|
fn stepped_helix(
  params : SteppedPlanetaryParams,
  layout : SteppedPlanetaryLayout,
) -> SteppedHelix {
  let h = stepped_clamp_deg(params.helix_angle_deg, 0.0, 45.0) *
    @math.PI /
    180.0
  let tan_h = @math.tan(h)
  let zs = params.sun_teeth.to_double()
  let zp1 = params.planet_sun_teeth.to_double()
  let zs_d = zs
  let lf = params.tier1_length_mm
  let l2 = params.tier2_length_mm
  let m = params.module_mm
  let sun_outer = m * (zs / 2.0 + 1.0)
  let p1_outer = m * (zp1 / 2.0 + 1.0)
  let zp2 = params.planet_ring_teeth.to_double()
  let p2_outer = m * (zp2 / 2.0 + 1.0)
  let zr = layout.ring_teeth.to_double()
  let tan_bp = tan_h * zp1 / (zp1 + 2.0)
  let h_sun = @math.atan(tan_bp * (zs_d + 2.0) / zs_d)
  let h_sun = stepped_clamp_deg(h_sun * 180.0 / @math.PI, 0.0, 45.0) *
    @math.PI /
    180.0
  {
    sun: @math.tan(h_sun) * (lf / 2.0) / sun_outer,
    planet1: tan_h * (lf / 2.0) / p1_outer,
    planet2: tan_h * (l2 / 2.0) / p2_outer,
    ring: zp2 / zr * tan_h * (l2 / 2.0) / p2_outer,
  }
}

///|
/// Builds the herringbone variant of `stepped_planetary_gearbox`. The returned
/// component is oriented `+Z` up (or `+Y` up when `y_up=true`), matching the
/// straight builder.
fn stepped_planetary_gearbox_herringbone(
  params : SteppedPlanetaryParams,
  y_up~ : Bool,
) -> Result[@common.Component, @common.SpecError] {
  let layout = stepped_planetary_layout(params)
  let m = params.module_mm
  let pa = params.pressure_angle_deg
  let lf = params.tier1_length_mm
  let l2 = params.tier2_length_mm
  let zt = lf + params.tier_gap_mm
  let n_elbows = params.num_elbows
  let zs = params.sun_teeth
  let zp1 = params.planet_sun_teeth
  let zp2 = params.planet_ring_teeth
  let zr = layout.ring_teeth
  let helix = stepped_helix(params, layout)
  let name = "stepped-planetary-m\{@cad.fmt_double(m, None)}-z\{zs}-\{zp1}-\{zp2}"
  let id_placement = @common.Placement::identity()

  // Outlines (unswept cross-sections; swept from here by hb_swept_gear_shape).
  let sun_backlash = stepped_sun_mesh_backlash_mm(params)
  let sun_outline = @herringbone.hb_gear_outline(
    m,
    pa,
    zs,
    STEP_HB_RESOLUTION,
    sun_backlash,
  )
  let p1_outline = @herringbone.hb_gear_outline(
    m,
    pa,
    zp1,
    STEP_HB_RESOLUTION,
    sun_backlash,
  )
  let ring_backlash = stepped_ring_mesh_backlash_mm(params)
  let p2_outline = @herringbone.hb_gear_outline(
    m,
    pa,
    zp2,
    STEP_HB_RESOLUTION,
    ring_backlash,
  )
  let sun_holes = [
    @herringbone.hb_circle_outline(
      params.sun_bore_radius_mm,
      zs * STEP_HB_RESOLUTION,
      false,
    ),
  ]
  let planet_holes = [
    @herringbone.hb_circle_outline(
      params.planet_bore_radius_mm,
      zp1 * STEP_HB_RESOLUTION,
      false,
    ),
  ]

  // Sun gear (z = 0 .. tier1_length).
  let sun_shape = @herringbone.hb_swept_gear_shape(
    sun_outline,
    sun_holes,
    lf,
    n_elbows,
    helix.sun,
    1.0,
    straight_holes=true,
    straight_outline=false,
    smooth_sides=true,
  )
  // Planet tier 1 (sun side).
  let p1_shape = @herringbone.hb_swept_gear_shape(
    p1_outline,
    planet_holes,
    lf,
    n_elbows,
    helix.planet1,
    -1.0,
    straight_holes=true,
    straight_outline=false,
    smooth_sides=true,
  )
  // Planet tier 2 (ring side).
  let p2_shape = @herringbone.hb_swept_gear_shape(
    p2_outline,
    planet_holes,
    l2,
    n_elbows,
    helix.planet2,
    -1.0,
    straight_holes=true,
    straight_outline=false,
    smooth_sides=true,
  )
  // Fixed tier-2 internal ring gear.
  let ring_shape = @herringbone.hb_swept_gear_shape(
    @herringbone.hb_circle_outline(layout.ring_outer_radius_mm, 64, true),
    [@herringbone.hb_ring_bore(m, pa, zr, STEP_HB_RESOLUTION, ring_backlash)],
    l2,
    n_elbows,
    helix.ring,
    -1.0,
    smooth_sides=true,
  )
  // Tier-1 smooth housing sleeve (kept straight, as in the straight builder).
  let sleeve_shape = @cad.ExtrudedArcProfile::new(
    @gears.arc_circle_segments(2.0 * layout.ring_outer_radius_mm),
    zt,
    holes=[@gears.arc_circle_segments(2.0 * layout.casing_inner_envelope_mm)],
  ).as_shape()

  let features = @common.FeatureRecord::new(
    modeled=[
      "sun-gear", "stepped-two-tier-planets", "fixed-tier2-ring-gear", "herringbone-true-helix",
    ],
    approximated=[
      @common.Approximation::new(
        feature="tooth-outline",
        kind=@common.ApproximationKind::PolylineArc,
        deviation_mm=0.0,
        control="involute sampled at 20 points per flank with resolution=5 tip/root arcs",
      ),
      @common.Approximation::new(
        feature="helical-flank-sampling",
        kind=@common.ApproximationKind::SweptSpline,
        deviation_mm=@common.chord_deviation(
          layout.ring_outer_radius_mm,
          (360.0 / @herringbone.HB_MAX_SMOOTH_SWEEP_STEP_DEG).to_int(),
        ),
        control="cross-sections every \{@cad.fmt_double(@herringbone.HB_MAX_SMOOTH_SWEEP_STEP_DEG, None)} deg of profile rotation, sharp elbow creases",
      ),
    ],
    omitted=[],
  )
  let mut comp = @common.Component::new(
    name~,
    metadata=@common.Metadata::new(
      designation="Stepped planetary \{@cad.fmt_double(layout.signed_reduction, None)}:1 (m=\{@cad.fmt_double(m, None)}, Zs=\{zs}, Zp1=\{zp1}, Zp2=\{zp2}, Zr=\{zr}) herringbone x\{n_elbows}",
      family="stepped planetary gearbox",
      size="m\{@cad.fmt_double(m, None)}-\{zs}t-\{params.planet_count}p",
      length_mm=layout.total_length_mm,
      source="Parametric compound stepped planetary gearbox with herringbone gears.",
    ),
    description="Backdrivable high-ratio stepped (compound) planetary stage with herringbone gears: sun meshes with the large planet tier, the small planet tier meshes with a fixed outer ring.",
    features~,
  )
  comp = comp.add_layer(
    sun_shape,
    name="sun",
    color=@cad.Rgb::orange(),
    placement=id_placement,
  )
  let mesh_deg = fn(i : Int32) -> Double {
    stepped_planet_phase(
      params.sun_teeth,
      params.planet_sun_teeth,
      i,
      params.planet_count,
    ) *
    180.0 /
    @math.PI
  }
  for i in 0..<layout.planets.length() {
    let (px, py) = layout.planets[i]
    let ry = mesh_deg(i)
    comp = comp.add_layer(
      p1_shape,
      name="planet-\{i + 1}-tier1",
      color=@cad.Rgb::blue(),
      placement=@common.Placement::at(px, 0.0, py, ry=-ry),
    )
    comp = comp.add_layer(
      p2_shape,
      name="planet-\{i + 1}-tier2",
      color=@cad.Rgb::new(0.25, 0.55, 0.95),
      placement=@common.Placement::at(px, zt, py, ry=-ry),
    )
  }
  let ring_phase_deg = stepped_ring_phase_herringbone(
      params.planet_sun_teeth,
      params.planet_ring_teeth,
      zr,
    ) *
    180.0 /
    @math.PI
  comp = comp.add_layer(
    ring_shape,
    name="ring",
    color=@cad.Rgb::grey(),
    placement=@common.Placement::at(0.0, zt, 0.0, ry=-ring_phase_deg),
  )
  comp = comp.add_layer(
    sleeve_shape,
    name="ring-sleeve",
    color=@cad.Rgb::grey(),
    placement=@common.Placement::rotation_x(-90.0),
  )
  comp = comp
    .with_connector_unchecked(
      @common.MateConnector::new(
        "ring-outer-seat",
        placement=@common.Placement::identity(),
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::CylindricalShaft,
        gender=@common.MateGender::Male,
        diameter_mm=2.0 * layout.ring_outer_radius_mm,
        depth_mm=layout.total_length_mm,
        description="outer ring cylindrical seat",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "input-bore",
        placement=@common.Placement::identity(),
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=2.0 * params.sun_bore_radius_mm,
        depth_mm=params.tier1_length_mm,
        description="sun input shaft bore",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "output-face",
        placement=@common.Placement::translation(
          0.0,
          layout.total_length_mm,
          0.0,
        ),
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::PlaneFace,
        diameter_mm=2.0 * layout.center_distance_mm,
        description="carrier output plane",
      ),
    )
  for i in 0..<layout.planets.length() {
    let (px, pz) = layout.planets[i]
    comp = comp.with_connector_unchecked(
      @common.MateConnector::new(
        "planet-\{i + 1}-bore",
        placement=@common.Placement::translation(px, layout.total_length_mm, pz),
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=2.0 * params.planet_bore_radius_mm,
        depth_mm=params.tier2_length_mm,
        description="upper planet carrier bore; enter from the output face",
      ),
    )
  }
  if y_up {
    Ok(comp)
  } else {
    Ok(comp.rotate_x(90.0))
  }
}
