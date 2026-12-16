///|
// Herringbone (`num_elbows > 0`) builder for the Wolfrom (3K) stage.
//
// Built in the same +Y-axis frame as the planetary herringbone generator and
// rotated into the caller's frame at the end, so the placement conventions
// (and their meshing phases) match the proven planetary code path. Direction
// conventions: the sun sweeps in the `+1` direction, planets and both internal
// rings sweep in the `-1` direction; every gear starts untwisted at its local
// bottom face, so tooth phasing at `z = 0` matches the straight generator.

///|
/// Sampling resolution used for tooth tip/root arcs in the swept outlines.
const WOLF_HB_RESOLUTION : Int32 = 5

///|
fn clamp_deg(value : Double, lo : Double, hi : Double) -> Double {
  if value < lo {
    lo
  } else if value > hi {
    hi
  } else {
    value
  }
}

///|
/// Per-gear half-sweep angles for the herringbone sweep, in radians. The
/// sun's helix is nudged so its pitch helix matches the planets' (same
/// convention as the planetary generator); rings sweep proportionally to the
/// matching planet's sweep so the pitch helices align.
priv struct WolfromHelix {
  sun : Double
  planet1 : Double
  planet2 : Double
  ring1 : Double
  ring2 : Double
}

///|
fn wolfrom_helix(
  params : WolfromParams,
  layout : WolfromLayout,
) -> WolfromHelix {
  let h = clamp_deg(params.helix_angle_deg, 0.0, 45.0) * @math.PI / 180.0
  let tan_h = @math.tan(h)
  let zs = params.sun_teeth.to_double()
  let zp = params.planet_teeth.to_double()
  let zr1 = layout.fixed_ring_teeth.to_double()
  let zr2 = layout.output_ring_teeth.to_double()
  let m1 = params.module_mm
  let m2 = layout.output_ring_module_mm
  let lf = params.fixed_ring_length_mm
  let lo = params.output_ring_length_mm
  let sun_outer = m1 * (zs / 2.0 + 1.0)
  let p1_outer = m1 * (zp / 2.0 + 1.0)
  let p2_outer = m2 * (zp / 2.0 + 1.0)
  let tan_bp = tan_h * zp / (zp + 2.0)
  let h_sun = @math.atan(tan_bp * (zs + 2.0) / zs)
  let h_sun = clamp_deg(h_sun * 180.0 / @math.PI, 0.0, 45.0) * @math.PI / 180.0

  //
  {
    sun: @math.tan(h_sun) * (lf / 2.0) / sun_outer,
    planet1: tan_h * (lf / 2.0) / p1_outer,
    planet2: tan_h * (lo / 2.0) / p2_outer,
    ring1: zp / zr1 * tan_h * (lf / 2.0) / p1_outer,
    ring2: zp / zr2 * tan_h * (lo / 2.0) / p2_outer,
  }
}

///|
/// Builds the herringbone variant of `wolfrom_gearbox`. The returned component
/// is oriented `+Z` up (or `+Y` up when `y_up=true`), matching the straight
/// builder.
fn wolfrom_gearbox_herringbone(
  params : WolfromParams,
  y_up~ : Bool,
) -> Result[@common.Component, @common.SpecError] {
  let layout = wolfrom_layout(params)
  let m1 = params.module_mm
  let m2 = layout.output_ring_module_mm
  let pa = params.pressure_angle_deg
  let tol = params.tolerance_mm
  let lf = params.fixed_ring_length_mm
  let lo = params.output_ring_length_mm
  let y_out = lf + params.ring_gap_mm
  let n_elbows = params.num_elbows
  let zs = params.sun_teeth
  let zp = params.planet_teeth
  let zr1 = layout.fixed_ring_teeth
  let zr2 = layout.output_ring_teeth
  let helix = wolfrom_helix(params, layout)
  let name = "wolfrom-m\{@cad.fmt_double(m1, None)}-z\{zs}-\{zr1}-\{zr2}"
  let id_placement = @common.Placement::identity()

  // Outlines (unswept cross-sections; swept from here by hb_swept_gear_shape).
  let sun_outline = @herringbone.hb_gear_outline(
    m1,
    pa,
    zs,
    WOLF_HB_RESOLUTION,
    tol,
  )
  let p1_outline = @herringbone.hb_gear_outline(
    m1,
    pa,
    zp,
    WOLF_HB_RESOLUTION,
    tol,
  )
  let p2_outline = @herringbone.hb_gear_outline(
    m2,
    pa,
    zp,
    WOLF_HB_RESOLUTION,
    tol,
  )
  let sun_holes = [
    @herringbone.hb_circle_outline(
      params.sun_bore_radius_mm,
      zs * WOLF_HB_RESOLUTION,
      false,
    ),
  ]
  let planet_holes = [
    @herringbone.hb_circle_outline(
      params.planet_bore_radius_mm,
      zp * WOLF_HB_RESOLUTION,
      false,
    ),
  ]

  // Sun gear (z = 0 .. fixed_ring_length).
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
  // Planet tier 1 (module m1, sun side).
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
  // Planet tier 2 (module m2, output side).
  let p2_shape = @herringbone.hb_swept_gear_shape(
    p2_outline,
    planet_holes,
    lo,
    n_elbows,
    helix.planet2,
    -1.0,
    straight_holes=true,
    straight_outline=false,
    smooth_sides=true,
  )
  // Ring gears: swept outer circle with the phantom involute boundary as bore.
  let ring1_shape = @herringbone.hb_swept_gear_shape(
    @herringbone.hb_circle_outline(layout.ring_outer_radius_mm, 64, true),
    [@herringbone.hb_ring_bore(m1, pa, zr1, WOLF_HB_RESOLUTION, tol)],
    lf,
    n_elbows,
    helix.ring1,
    -1.0,
    smooth_sides=true,
  )
  let ring2_shape = @herringbone.hb_swept_gear_shape(
    @herringbone.hb_circle_outline(layout.output_ring_outer_radius_mm, 64, true),
    [@herringbone.hb_ring_bore(m2, pa, zr2, WOLF_HB_RESOLUTION, tol)],
    lo,
    n_elbows,
    helix.ring2,
    -1.0,
    smooth_sides=true,
  )
  // Straight bearing-journal neck between the two planet tiers.
  let min_m = if m1 < m2 { m1 } else { m2 }
  let neck_outer_r = min_m * (zp.to_double() / 2.0 - 1.25) - 0.05
  let neck_shape = @cad.ExtrudedArcProfile::new(
    @gears.arc_circle_segments(2.0 * neck_outer_r),
    params.ring_gap_mm,
    holes=[@gears.arc_circle_segments(2.0 * params.planet_bore_radius_mm)],
  ).as_shape()

  // Ring phase derived from the phase of the first planet, matching the
  // planetary herringbone generator (`hb_ring_geometry`): the internal teeth
  // must align with the planet tooth that faces the ring.
  let zp_pitch = 2.0 * @math.PI / zp.to_double()
  let phi0 = @math.PI + @math.PI / zp.to_double()
  fn ring_phase(zr : Int32) -> Double {
    let pitch = 2.0 * @math.PI / zr.to_double()
    let frac = phi0 / zp_pitch - (phi0 / zp_pitch).floor()
    let phase = pitch * frac
    if phase < 0.0 {
      phase + pitch
    } else {
      phase
    }
  }
  let r1_phase_deg = ring_phase(zr1) * 180.0 / @math.PI
  let r2_phase_deg = ring_phase(zr2) * 180.0 / @math.PI
  let zs_d = zs.to_double()
  let zp_d = zp.to_double()

  let features = @common.FeatureRecord::new(
    modeled=[
      "sun-gear", "full-width-rigid-planets", "fixed-internal-ring", "rotating-output-ring",
      "herringbone-true-helix",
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
          layout.output_ring_outer_radius_mm,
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
      designation="Wolfrom 3K planetary \{@cad.fmt_double(layout.reduction_ratio, None)}:1 (Zs=\{zs}, Zp=\{zp}, Zr1=\{zr1}, Zr2=\{zr2}) herringbone x\{n_elbows}",
      family="wolfrom 3k planetary gearbox",
      size="m\{@cad.fmt_double(m1, None)}-\{zs}t-\{params.planet_count}p",
      length_mm=layout.total_length_mm,
      source="Parametric Wolfrom (3K) ultra-high-ratio rigid planetary gearbox.",
    ),
    description="High-ratio 100% rigid Wolfrom (3K) planetary stage with herringbone gears: sun drives full-width planets spanning a fixed ring and a tooth-differing rotating output ring.",
    features~,
  )
  comp = comp.add_layer(
    sun_shape,
    name="sun",
    color=@cad.Rgb::orange(),
    placement=id_placement,
  )
  for i in 0..<layout.planets.length() {
    let (px, py) = layout.planets[i]
    let orbit_rad = 2.0 *
      @math.PI *
      i.to_double() /
      params.planet_count.to_double()
    let mesh_rad = orbit_rad * (1.0 + zs_d / zp_d) + @math.PI + @math.PI / zp_d
    let mesh_deg = mesh_rad * 180.0 / @math.PI
    comp = comp.add_layer(
      p1_shape,
      name="planet-\{i + 1}-fixed",
      color=@cad.Rgb::blue(),
      placement=@common.Placement::at(px, 0.0, py, ry=-mesh_deg),
    )
    if params.ring_gap_mm > 0.0 {
      comp = comp.add_layer(
        neck_shape,
        name="planet-\{i + 1}-neck",
        color=@cad.Rgb::blue(),
        placement=@common.Placement::compose(
          @common.Placement::at(px, lf, py),
          @common.Placement::rotation_x(-90.0),
        ),
      )
    }
    comp = comp.add_layer(
      p2_shape,
      name="planet-\{i + 1}-output",
      color=@cad.Rgb::blue(),
      placement=@common.Placement::at(px, y_out, py, ry=-mesh_deg),
    )
  }
  comp = comp.add_layer(
    ring1_shape,
    name="ring-fixed",
    color=@cad.Rgb::gray(),
    placement=@common.Placement::rotation_y(-r1_phase_deg),
  )
  comp = comp.add_layer(
    ring2_shape,
    name="ring-output",
    color=@cad.Rgb::new(0.18, 0.72, 0.45),
    placement=@common.Placement::at(0.0, y_out, 0.0, ry=-r2_phase_deg),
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
        depth_mm=params.fixed_ring_length_mm,
        description="fixed outer ring cylindrical seat",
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
        depth_mm=params.fixed_ring_length_mm,
        description="sun input shaft bore",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "output-ring-outer-seat",
        placement=@common.Placement::translation(0.0, y_out, 0.0),
        axis=(0.0, 1.0, 0.0),
        kind=@common.MateKind::CylindricalShaft,
        gender=@common.MateGender::Male,
        diameter_mm=2.0 * layout.output_ring_outer_radius_mm,
        depth_mm=params.output_ring_length_mm,
        description="rotating output ring cylindrical seat",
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
        diameter_mm=2.0 * layout.output_ring_outer_radius_mm,
        description="rotating output ring face",
      ),
    )
  if y_up {
    Ok(comp)
  } else {
    Ok(comp.rotate_x(90.0))
  }
}
