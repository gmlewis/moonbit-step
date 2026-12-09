///|
/// HyperboloidGearParams is a validated request for a skew-axis hyperboloidal
/// gear, with optional multi-elbow herringbone teeth (`num_elbows > 0`).
///
/// A pair of meshing hyperboloidal gears rolls on two tangent one-sheeted
/// hyperboloids of revolution whose axes are skew by `shaft_angle_deg` at a
/// shortest centre distance `a = r1 + r2`. At `shaft_angle_deg = 0`, the
/// hyperboloids degenerate smoothly into parallel cylinders (spur or
/// cylindrical herringbone gears). As `|shaft_angle_deg|` increases, the
/// cylinders flare into hourglasses whose straight generatrices remain in
/// line contact across the full face width.
///
/// When `num_elbows > 0`, a triangle-wave herringbone phase is superposed on
/// top of the hyperboloidal generatrix twist with opposite signs on the two
/// mating gears (`herringbone_hand = +1` vs `-1`), preserving exact tooth
/// phase alignment at every point along the contact line including across
/// every sharp elbow crease.
pub(all) struct HyperboloidGearParams {
  /// Normal module at the throat (mm); sets the tooth size and normal pitch `pi * module_mm`.
  module_mm : Double
  /// Number of teeth on this gear (at least 6).
  teeth : Int32
  /// Number of teeth on the mating gear (at least 6); used to derive the throat helix angle when `throat_helix_angle_deg` is None.
  mate_teeth : Int32
  /// Skew angle between the driver and driven shaft axes (degrees); 0 gives parallel cylindrical gears.
  shaft_angle_deg : Double
  /// Optional explicit throat helix angle (degrees); None derives it from `shaft_angle_deg`, `teeth`, and `mate_teeth`.
  throat_helix_angle_deg : Double?
  /// Normal pressure angle of the involute flanks at the throat (degrees).
  pressure_angle_deg : Double
  /// Active face length measured along the contact generatrix (mm).
  contact_length_mm : Double
  /// Shift of the active face window along the contact generatrix relative to the throat (mm); 0 centres the hourglass symmetrically at its waist.
  axial_offset_mm : Double
  /// Number of herringbone elbows along the face (0 = straight generatrix teeth, 4 = 4-elbow herringbone).
  num_elbows : Int32
  /// Additional herringbone chevron angle relative to the generatrix (degrees).
  herringbone_angle_deg : Double
  /// Sign (+1 or -1) of the herringbone chevron phase; mating gears use opposite signs.
  herringbone_hand : Int32
  /// Straight unscaled circular through-bore diameter (mm); 0 means no bore.
  bore_diameter_mm : Double
  /// Per-gear normal tooth-thickness reduction at the throat pitch circle (mm).
  backlash_mm : Double
  /// Normal addendum factor multiplied by `module_mm` (standard = 1.0).
  addendum_factor : Double
  /// Normal dedendum factor multiplied by `module_mm` (standard = 1.25).
  dedendum_factor : Double
  /// Number of sample points along each involute flank.
  involute_points : Int32
  /// Number of sample points along each tip and root arc.
  arc_points : Int32
  /// Number of polygon segments for the straight circular through-bore.
  bore_segments : Int32
  /// Initial clocking rotation of the tooth profile around the gear's own +Z axis (degrees).
  phase_deg : Double
}

///|
/// HyperboloidGearGeometry holds the derived analytical dimensions of a
/// hyperboloidal gear at its throat and flared ends.
pub(all) struct HyperboloidGearGeometry {
  /// Normal module at the throat (mm).
  module_mm : Double
  /// Transverse module at the throat, `module_mm / cos(beta)` (mm).
  transverse_module_mm : Double
  /// Number of teeth on the gear.
  teeth : Int32
  /// Normal pressure angle (degrees).
  pressure_angle_deg : Double
  /// Transverse pressure angle at the throat, `atan(tan(alpha_n) / cos(beta))` (degrees).
  transverse_pressure_angle_deg : Double
  /// Skew shaft angle of the mating pair (degrees).
  shaft_angle_deg : Double
  /// Throat helix angle `beta` between the contact generatrix and this gear's axis (degrees).
  throat_helix_angle_deg : Double
  /// Pitch radius at the throat waist, `module_mm * teeth / (2 * cos(beta))` (mm).
  throat_pitch_radius_mm : Double
  /// Involute base radius at the throat (mm).
  throat_base_radius_mm : Double
  /// Root radius at the throat, `throat_pitch_radius_mm - dedendum_factor * module_mm` (mm).
  throat_root_radius_mm : Double
  /// Tip (outer) radius at the throat, `throat_pitch_radius_mm + addendum_factor * module_mm` (mm).
  throat_outer_radius_mm : Double
  /// Maximum pitch radius across the active axial face window (mm).
  end_pitch_radius_mm : Double
  /// Maximum outer tip radius across the active axial face window (mm).
  end_outer_radius_mm : Double
  /// Axial length of the gear along its own Z axis, `contact_length_mm * cos(beta)` (mm).
  axial_length_mm : Double
  /// Minimum Z coordinate of the gear body in its local frame (mm).
  z_min_mm : Double
  /// Maximum Z coordinate of the gear body in its local frame (mm).
  z_max_mm : Double
  /// Hourglass flare ratio `end_pitch_radius_mm / throat_pitch_radius_mm` (>= 1.0).
  waist_ratio : Double
}

///|
/// HyperboloidGearPairGeometry holds the derived analytical dimensions of a
/// meshing pair of hyperboloidal gears.
pub(all) struct HyperboloidGearPairGeometry {
  /// Derived geometry of the driver gear.
  driver : HyperboloidGearGeometry
  /// Derived geometry of the driven gear.
  driven : HyperboloidGearGeometry
  /// Shortest centre distance between the two skew axes (mm).
  center_distance_mm : Double
  /// Skew angle between the two shaft axes (degrees).
  shaft_angle_deg : Double
  /// Speed reduction ratio `driven.teeth / driver.teeth`.
  gear_ratio : Double
  /// Active face length along the shared contact generatrix (mm).
  contact_length_mm : Double
  /// Axial offset of the active face window along the contact generatrix (mm).
  axial_offset_mm : Double
}

///|
/// hyperboloid_throat_helix_angle_deg computes the exact rolling-hyperboloid
/// throat helix angle `beta_1` (degrees) for a gear of `teeth` meshing with a
/// mate of `mate_teeth` at skew shaft angle `shaft_angle_deg`:
///
/// ```text
/// tan(beta_1) = (z_1 * sin(Sigma)) / (z_2 + z_1 * cos(Sigma))
/// ```
///
/// The mate gear's angle satisfies `beta_1 + beta_2 = shaft_angle_deg`, and
/// the normal pitch `2 * pi * r_k * cos(beta_k) / z_k` is identical on both
/// gears at every point along the contact generatrix.
pub fn hyperboloid_throat_helix_angle_deg(
  teeth : Int32,
  mate_teeth : Int32,
  shaft_angle_deg : Double,
) -> Double {
  let sigma = shaft_angle_deg * @math.PI / 180.0
  let z1 = teeth.to_double()
  let z2 = mate_teeth.to_double()
  let num = z1 * @math.sin(sigma)
  let den = z2 + z1 * @math.cos(sigma)

  //
  @math.atan2(num, den) * 180.0 / @math.PI
}

///|
/// HyperboloidGearParams::new validates a hyperboloidal gear request.
///
/// When `herringbone_angle_deg` is omitted, it defaults to `0.0` for straight
/// generatrix teeth (`num_elbows == 0`) and `25.0` degrees for multi-elbow
/// herringbone gears (`num_elbows > 0`).
///
/// ```mbt check
/// test {
///   let params = match
///     @gears.HyperboloidGearParams::new(
///       module_mm=2.5,
///       teeth=16,
///       mate_teeth=24,
///       shaft_angle_deg=35.0,
///       contact_length_mm=36.0,
///       num_elbows=4,
///     ) {
///     Ok(p) => p
///     Err(_) => abort("valid hyperboloid gear params")
///   }
///   let g = params.geometry()
///   assert_true(g.waist_ratio > 1.0)
///   assert_true(g.throat_pitch_radius_mm > 20.0)
/// }
/// ```
pub fn HyperboloidGearParams::new(
  module_mm~ : Double,
  teeth~ : Int32,
  mate_teeth~ : Int32 = 0,
  shaft_angle_deg~ : Double = 30.0,
  throat_helix_angle_deg~ : Double? = None,
  pressure_angle_deg~ : Double = 20.0,
  contact_length_mm~ : Double = 30.0,
  axial_offset_mm~ : Double = 0.0,
  num_elbows~ : Int32 = 0,
  herringbone_angle_deg~ : Double? = None,
  herringbone_hand~ : Int32 = 1,
  bore_diameter_mm~ : Double = 0.0,
  backlash_mm~ : Double = 0.05,
  addendum_factor~ : Double = 1.0,
  dedendum_factor~ : Double = 1.25,
  involute_points~ : Int32 = 6,
  arc_points~ : Int32 = 3,
  bore_segments~ : Int32 = 32,
  phase_deg~ : Double = 0.0,
) -> Result[HyperboloidGearParams, @common.SpecError] {
  match @common.require_positive("gear module", module_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if teeth < 6 {
    return Err(@common.InvalidParameter("gear teeth must be >= 6"))
  }
  let resolved_mate = if mate_teeth == 0 { teeth } else { mate_teeth }
  if resolved_mate < 6 {
    return Err(@common.InvalidParameter("mate teeth must be >= 6"))
  }
  if shaft_angle_deg <= -120.0 || shaft_angle_deg >= 120.0 {
    return Err(
      @common.InvalidParameter(
        "shaft angle must be strictly between -120 and 120 degrees",
      ),
    )
  }
  match throat_helix_angle_deg {
    Some(beta) =>
      if beta <= -70.0 || beta >= 70.0 {
        return Err(
          @common.InvalidParameter(
            "throat helix angle must be strictly between -70 and 70 degrees",
          ),
        )
      }
    None => ()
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
  if num_elbows < 0 {
    return Err(@common.InvalidParameter("num_elbows must be >= 0"))
  }
  let resolved_hb_angle = match herringbone_angle_deg {
    Some(a) => a
    None => if num_elbows > 0 { 25.0 } else { 0.0 }
  }
  match
    @common.require_in_range("herringbone angle", resolved_hb_angle, 0.0, 45.0) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if herringbone_hand != 1 && herringbone_hand != -1 {
    return Err(@common.InvalidParameter("herringbone_hand must be +1 or -1"))
  }
  match @common.require_non_negative("bore diameter", bore_diameter_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @common.require_non_negative("gear backlash", backlash_mm) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if backlash_mm >= @math.PI * module_mm / 2.0 {
    return Err(
      @common.InvalidParameter(
        "gear backlash must be below half the normal circular pitch (pi * module / 2)",
      ),
    )
  }
  match @common.require_positive("addendum factor", addendum_factor) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @common.require_positive("dedendum factor", dedendum_factor) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if involute_points < 2 {
    return Err(@common.InvalidParameter("involute_points must be >= 2"))
  }
  if arc_points < 2 {
    return Err(@common.InvalidParameter("arc_points must be >= 2"))
  }
  if bore_segments < 8 {
    return Err(@common.InvalidParameter("bore_segments must be >= 8"))
  }
  let params : HyperboloidGearParams = {
    module_mm,
    teeth,
    mate_teeth: resolved_mate,
    shaft_angle_deg,
    throat_helix_angle_deg,
    pressure_angle_deg,
    contact_length_mm,
    axial_offset_mm,
    num_elbows,
    herringbone_angle_deg: resolved_hb_angle,
    herringbone_hand,
    bore_diameter_mm,
    backlash_mm,
    addendum_factor,
    dedendum_factor,
    involute_points,
    arc_points,
    bore_segments,
    phase_deg,
  }
  let g = params.geometry()
  if g.throat_root_radius_mm <= 0.0 {
    return Err(
      @common.InvalidDimension(
        "hyperboloid gear throat root radius must be > 0",
      ),
    )
  }
  if bore_diameter_mm > 0.0 &&
    bore_diameter_mm / 2.0 >= g.throat_root_radius_mm - 0.5 * module_mm {
    return Err(
      @common.InvalidDimension(
        "bore diameter leaves insufficient material beneath the throat tooth roots",
      ),
    )
  }

  //
  Ok(params)
}

///|
/// HyperboloidGearParams::resolved_throat_helix_angle_deg returns the throat
/// helix angle in degrees (explicit override or derived from `shaft_angle_deg`
/// and tooth counts).
pub fn HyperboloidGearParams::resolved_throat_helix_angle_deg(
  self : HyperboloidGearParams,
) -> Double {
  match self.throat_helix_angle_deg {
    Some(beta) => beta
    None =>
      hyperboloid_throat_helix_angle_deg(
        self.teeth,
        self.mate_teeth,
        self.shaft_angle_deg,
      )
  }
}

///|
/// hyperboloid_section_scale returns the radial hourglass scale factor
/// `R(u) / r_throat = sqrt(1 + (u * sin(beta) / r_throat)^2)` at contact-line
/// parameter `u` (mm from the throat).
pub fn hyperboloid_section_scale(
  geom : HyperboloidGearGeometry,
  u_mm : Double,
) -> Double {
  let beta = geom.throat_helix_angle_deg * @math.PI / 180.0
  let s = u_mm * @math.sin(beta) / geom.throat_pitch_radius_mm

  //
  Double::sqrt(1.0 + s * s)
}

///|
/// hyperboloid_generatrix_twist_rad returns the azimuthal twist angle (radians)
/// of the straight contact generatrix on the pitch hyperboloid at contact-line
/// parameter `u_mm` (mm from the throat): `-atan2(u * sin(beta), r_throat)`.
pub fn hyperboloid_generatrix_twist_rad(
  geom : HyperboloidGearGeometry,
  u_mm : Double,
) -> Double {
  let beta = geom.throat_helix_angle_deg * @math.PI / 180.0

  //
  -@math.atan2(u_mm * @math.sin(beta), geom.throat_pitch_radius_mm)
}

///|
/// hyperboloid_herringbone_phase_rad returns the additional herringbone tooth
/// phase (radians of tooth pitch, where `2*pi` equals one full tooth) at
/// contact-line parameter `u_mm`.
///
/// The driver adds `phase / z1` and the driven gear adds `-phase / z2` (via
/// `herringbone_hand = +1` vs `-1`), so `Phi_1(u) + Phi_2(u) = 0` at every `u`
/// along the contact generatrix, including across every elbow crease.
pub fn hyperboloid_herringbone_phase_rad(
  params : HyperboloidGearParams,
  u_mm : Double,
) -> Double {
  if params.herringbone_angle_deg == 0.0 {
    return 0.0
  }
  let u_min = params.axial_offset_mm - params.contact_length_mm / 2.0
  let chunks = params.num_elbows + 1
  let chunk_len = params.contact_length_mm / chunks.to_double()
  let hb_rad = params.herringbone_angle_deg * @math.PI / 180.0
  let max_phase = 2.0 * chunk_len * @math.tan(hb_rad) / params.module_mm
  let t_raw = (u_mm - u_min) / params.contact_length_mm
  let t = if t_raw < 0.0 { 0.0 } else if t_raw > 1.0 { 1.0 } else { t_raw }
  let scaled = t * chunks.to_double()
  let chunk_raw = @math.floor(scaled).to_int()
  let chunk = if chunk_raw >= chunks {
    chunks - 1
  } else if chunk_raw < 0 {
    0
  } else {
    chunk_raw
  }
  let within = if chunk_raw >= chunks {
    1.0
  } else {
    scaled - chunk.to_double()
  }
  let tri = if chunk % 2 == 0 { within } else { 1.0 - within }

  // Centre around the midpoint so symmetric even-elbow gears have zero phase
  // offset at the throat (u = 0).
  params.herringbone_hand.to_double() * (tri - 0.5) * max_phase
}

///|
/// HyperboloidGearParams::geometry computes the derived analytical dimensions
/// of the hyperboloidal gear.
pub fn HyperboloidGearParams::geometry(
  self : HyperboloidGearParams,
) -> HyperboloidGearGeometry {
  let beta_deg = self.resolved_throat_helix_angle_deg()
  let beta = beta_deg * @math.PI / 180.0
  let cos_b = @math.cos(beta)
  let mt = self.module_mm / cos_b
  let rp = mt * self.teeth.to_double() / 2.0
  let alpha_n = self.pressure_angle_deg * @math.PI / 180.0
  let alpha_t = @math.atan(@math.tan(alpha_n) / cos_b)
  let rb = rp * @math.cos(alpha_t)
  let rr = rp - self.dedendum_factor * self.module_mm
  let ra = rp + self.addendum_factor * self.module_mm
  let u_min = self.axial_offset_mm - self.contact_length_mm / 2.0
  let u_max = self.axial_offset_mm + self.contact_length_mm / 2.0
  let s_min = Double::sqrt(
    1.0 + u_min * @math.sin(beta) / rp * (u_min * @math.sin(beta) / rp),
  )
  let s_max = Double::sqrt(
    1.0 + u_max * @math.sin(beta) / rp * (u_max * @math.sin(beta) / rp),
  )
  let max_scale = if s_max > s_min { s_max } else { s_min }
  let z_min_mm = u_min * cos_b
  let z_max_mm = u_max * cos_b

  //
  {
    module_mm: self.module_mm,
    transverse_module_mm: mt,
    teeth: self.teeth,
    pressure_angle_deg: self.pressure_angle_deg,
    transverse_pressure_angle_deg: alpha_t * 180.0 / @math.PI,
    shaft_angle_deg: self.shaft_angle_deg,
    throat_helix_angle_deg: beta_deg,
    throat_pitch_radius_mm: rp,
    throat_base_radius_mm: rb,
    throat_root_radius_mm: rr,
    throat_outer_radius_mm: ra,
    end_pitch_radius_mm: rp * max_scale,
    end_outer_radius_mm: ra * max_scale,
    axial_length_mm: z_max_mm - z_min_mm,
    z_min_mm,
    z_max_mm,
    waist_ratio: max_scale,
  }
}

///|
/// HyperboloidGearParams::designation returns a compact designation string.
pub fn HyperboloidGearParams::designation(
  self : HyperboloidGearParams,
) -> String {
  let base = "m\{@cad.fmt_double(self.module_mm, None)}-z\{self.teeth}-a\{@cad.fmt_double(self.shaft_angle_deg, None)}"
  if self.num_elbows > 0 {
    "\{base}-e\{self.num_elbows}"
  } else {
    base
  }
}

///|
/// hyperboloid_pair_center_distance returns the exact skew-axis throat centre
/// distance `r1 + r2 + offset_mm`.
pub fn hyperboloid_pair_center_distance(
  driver : HyperboloidGearParams,
  driven : HyperboloidGearParams,
  offset_mm~ : Double = 0.0,
) -> Double {
  driver.geometry().throat_pitch_radius_mm +
  driven.geometry().throat_pitch_radius_mm +
  offset_mm
}

///|
/// hyperboloid_pair_geometry validates compatibility between `driver` and
/// `driven` and returns the pair's derived dimensions.
pub fn hyperboloid_pair_geometry(
  driver : HyperboloidGearParams,
  driven : HyperboloidGearParams,
  offset_mm~ : Double = 0.0,
) -> Result[HyperboloidGearPairGeometry, @common.SpecError] {
  if !@common.near(driver.module_mm, driven.module_mm, tol=@step.TOL_1E9) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same normal module",
      ),
    )
  }
  if !@common.near(
      driver.pressure_angle_deg,
      driven.pressure_angle_deg,
      tol=@step.TOL_1E9,
    ) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same pressure angle",
      ),
    )
  }
  if !@common.near(
      driver.shaft_angle_deg,
      driven.shaft_angle_deg,
      tol=@step.TOL_1E9,
    ) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same shaft angle",
      ),
    )
  }
  if !@common.near(
      driver.contact_length_mm,
      driven.contact_length_mm,
      tol=@step.TOL_1E9,
    ) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same contact length",
      ),
    )
  }
  if !@common.near(
      driver.axial_offset_mm,
      driven.axial_offset_mm,
      tol=@step.TOL_1E9,
    ) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same axial offset",
      ),
    )
  }
  if driver.num_elbows != driven.num_elbows {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same num_elbows",
      ),
    )
  }
  if !@common.near(
      driver.herringbone_angle_deg,
      driven.herringbone_angle_deg,
      tol=@step.TOL_1E9,
    ) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires the same herringbone angle",
      ),
    )
  }
  let dg = driver.geometry()
  let mg = driven.geometry()
  let beta_sum = dg.throat_helix_angle_deg + mg.throat_helix_angle_deg
  if !@common.near(beta_sum, driver.shaft_angle_deg, tol=1.0e-6) {
    return Err(
      @common.InvalidParameter(
        "hyperboloid gear pair requires driver and driven throat helix angles to sum to shaft_angle_deg",
      ),
    )
  }

  //
  Ok({
    driver: dg,
    driven: mg,
    center_distance_mm: dg.throat_pitch_radius_mm +
    mg.throat_pitch_radius_mm +
    offset_mm,
    shaft_angle_deg: driver.shaft_angle_deg,
    gear_ratio: driven.teeth.to_double() / driver.teeth.to_double(),
    contact_length_mm: driver.contact_length_mm,
    axial_offset_mm: driver.axial_offset_mm,
  })
}

///|
/// hyperboloid_throat_outline builds the closed CCW involute tooth outline at
/// the throat (z = 0) using normal-module addendum/dedendum and transverse
/// pressure angle `alpha_t`. One tooth is centred on `+X` when `phase_deg = 0`.
fn hyperboloid_throat_outline(
  params : HyperboloidGearParams,
  geom : HyperboloidGearGeometry,
) -> Array[@cad.Vec2] {
  let n = params.teeth.to_double()
  let rb = geom.throat_base_radius_mm
  let rp = geom.throat_pitch_radius_mm
  let rr = geom.throat_root_radius_mm
  let ra = geom.throat_outer_radius_mm
  let beta = geom.throat_helix_angle_deg * @math.PI / 180.0
  let backlash_t = params.backlash_mm / @math.cos(beta)
  let backlash_angle = backlash_t / (2.0 * rp)
  let pitch_point = involute_xy(rb, involute_theta(rb, rp))
  let face_angle = @math.atan2(pitch_point.1, pitch_point.0)
  let center_angle = @math.PI / (2.0 * n) + face_angle - backlash_angle
  let start_angle = involute_theta(rb, if rr > rb { rr } else { rb })
  let stop_angle = involute_theta(rb, ra)
  let inv_pts = params.involute_points
  let arcs = params.arc_points
  let d_theta = (stop_angle - start_angle) / inv_pts.to_double()

  // Build one tooth profile symmetric about +X.
  let inv : Array[@cad.Vec2] = []
  if rr < rb {
    inv.push(rotate_xy((rr, 0.0), -center_angle))
  }
  let mut angle = start_angle
  for _i in 0..<(inv_pts + 1) {
    inv.push(rotate_xy(involute_xy(rb, angle), -center_angle))
    angle = angle + d_theta
  }
  let num_facets = inv.length()
  let arc_tip = inv[num_facets - 1]
  let arc_tip_angle = Double::abs(@math.atan2(arc_tip.1, arc_tip.0))
  for i in 1..<arcs {
    let a = -arc_tip_angle +
      2.0 * arc_tip_angle * i.to_double() / arcs.to_double()
    inv.push((ra * @math.cos(a), ra * @math.sin(a)))
  }
  for i in 0..<num_facets {
    let pt = inv[num_facets - 1 - i]
    inv.push((pt.0, -pt.1))
  }
  let root_start = @math.atan2(inv[inv.length() - 1].1, inv[inv.length() - 1].0)
  let two_pi = 2.0 * @math.PI
  let next_root = two_pi / n - root_start
  for i in 1..<arcs {
    let a = root_start +
      (next_root - root_start) * i.to_double() / arcs.to_double()
    inv.push((rr * @math.cos(a), rr * @math.sin(a)))
  }

  // Replicate around the circle with optional clocking `phase_deg`.
  let phase_rad = params.phase_deg * @math.PI / 180.0
  let outline : Array[@cad.Vec2] = []
  for t in 0..<params.teeth {
    let rot = phase_rad + two_pi * t.to_double() / n
    for pt in inv {
      outline.push(rotate_xy(pt, rot))
    }
  }
  let cleaned = clean_polygon(outline, @step.TOL_1E12)
  if @cad.polygon_area_2d(cleaned) < 0.0 {
    cleaned.rev()
  } else {
    cleaned
  }
}

///|
/// hyperboloid_bore_loop builds a clockwise circular bore loop (opposite to
/// the CCW outer profile) for `SweptProfile`.
fn hyperboloid_bore_loop(
  radius_mm : Double,
  segments : Int32,
) -> Array[@cad.Vec2] {
  let two_pi = 2.0 * @math.PI
  let pts : Array[@cad.Vec2] = []
  for i in 0..<segments {
    let a = -two_pi * i.to_double() / segments.to_double()
    pts.push((radius_mm * @math.cos(a), radius_mm * @math.sin(a)))
  }

  //
  pts
}

///|
/// hyperboloid_sweep_profile_points maps a 2D XY loop `(x, y)` into the
/// `SweptProfile` local frame `(x, -y, 0)` so that with `tangent = (0, 0, 1)`
/// and `normal = (sin(theta), -cos(theta), 0)`, the swept vertex lands at exact
/// CCW rotation `(x cos(theta) - y sin(theta), x sin(theta) + y cos(theta))`.
fn hyperboloid_sweep_profile_points(pts : Array[@cad.Vec2]) -> Array[@cad.Vec3] {
  pts.map(fn(pt) { (pt.0, -pt.1, 0.0) })
}

///|
/// hyperboloid_sweep_data builds the `SweepPath`, per-station `scales`, and
/// `sharp_creases` indices for a hyperboloidal gear.
fn hyperboloid_sweep_data(
  params : HyperboloidGearParams,
  geom : HyperboloidGearGeometry,
) -> (@cad.SweepPath, Array[Double], Array[Int32]) {
  let u_min = params.axial_offset_mm - params.contact_length_mm / 2.0
  let beta = geom.throat_helix_angle_deg * @math.PI / 180.0
  let cos_b = @math.cos(beta)
  let chunks = params.num_elbows + 1
  let chunk_len = params.contact_length_mm / chunks.to_double()

  // Choose enough stations per chunk to follow both the hyperboloid flare and
  // the combined generatrix + herringbone twist accurately.
  let max_hb_rad = if params.herringbone_angle_deg > 0.0 {
    2.0 *
    chunk_len *
    @math.tan(params.herringbone_angle_deg * @math.PI / 180.0) /
    (params.module_mm * params.teeth.to_double())
  } else {
    0.0
  }
  let u_end_max = Double::abs(u_min).max(
    Double::abs(u_min + params.contact_length_mm),
  )
  let total_gen_rad = 2.0 *
    @math.atan2(
      u_end_max * Double::abs(@math.sin(beta)),
      geom.throat_pitch_radius_mm,
    )
  let max_chunk_twist_deg = (max_hb_rad + total_gen_rad / chunks.to_double()) *
    180.0 /
    @math.PI
  let twist_steps = @math.ceil(max_chunk_twist_deg / 6.0).to_int()
  let min_steps = if params.num_elbows == 0 {
    if Double::abs(geom.throat_helix_angle_deg) > 1.0e-6 {
      12
    } else {
      2
    }
  } else {
    4
  }
  let steps_per_chunk = if twist_steps > min_steps {
    twist_steps
  } else {
    min_steps
  }
  let total = chunks * steps_per_chunk
  let points : Array[@cad.Vec3] = []
  let normals : Array[@cad.Vec3] = []
  let tangents : Array[@cad.Vec3] = []
  let scales : Array[Double] = []
  for i in 0..<(total + 1) {
    let u = u_min + params.contact_length_mm * i.to_double() / total.to_double()
    let z = u * cos_b
    let scale = hyperboloid_section_scale(geom, u)
    let twist = hyperboloid_generatrix_twist_rad(geom, u) +
      hyperboloid_herringbone_phase_rad(params, u) / params.teeth.to_double()
    points.push((0.0, 0.0, z))
    normals.push((@math.sin(twist), -@math.cos(twist), 0.0))
    tangents.push((0.0, 0.0, 1.0))
    scales.push(scale)
  }
  let creases : Array[Int32] = []
  if params.num_elbows > 0 && params.herringbone_angle_deg > 0.0 {
    for c in 0..<=chunks {
      creases.push(c * steps_per_chunk)
    }
  }

  //
  ({ points, normals, tangents, }, scales, creases)
}

///|
/// hyperboloid_gear builds a parametric skew-axis hyperboloidal gear component.
///
/// The gear axis lies along `+Z`, with the hyperboloid throat at `z = 0` and
/// the body spanning `[geom.z_min_mm, geom.z_max_mm]`. When `smooth` is true
/// (the default), the tooth flanks and root/tip lands are emitted as smooth
/// ruled cubic B-spline surfaces with sharp creases at every herringbone elbow
/// boundary; the optional central bore stays a straight unscaled cylinder.
pub fn hyperboloid_gear(
  params : HyperboloidGearParams,
  detail~ : @common.DetailLevel = Detailed,
  color~ : @cad.Rgb = @cad.Rgb::orange(),
  smooth~ : Bool = true,
) -> Result[@common.Component, @common.SpecError] {
  let geom = params.geometry()
  let policy = @common.DetailPolicy::for_level(detail)
  let outline = hyperboloid_throat_outline(params, geom)
  let holes : Array[Array[@cad.Vec3]] = if params.bore_diameter_mm > 0.0 {
    [
      hyperboloid_sweep_profile_points(
        hyperboloid_bore_loop(
          params.bore_diameter_mm / 2.0,
          params.bore_segments,
        ),
      ),
    ]
  } else {
    []
  }
  let (path, scales, sharp_creases) = hyperboloid_sweep_data(params, geom)
  let profile = @cad.SweepProfile::new(
    hyperboloid_sweep_profile_points(outline),
    holes~,
    normal_dir=(0.0, 0.0, 1.0),
    right_dir=(1.0, 0.0, 0.0),
  )
  let body = @cad.SweptProfile::new(
    path~,
    profile~,
    straight_outline=false,
    straight_holes=true,
    smooth_sides=smooth,
    sharp_creases~,
    scales~,
  )
  let name = "hyperboloid-gear-\{params.designation()}"
  let mut features = @common.FeatureRecord::new(
    modeled=["body", "hyperboloid-pitch-envelope", "involute-tooth-envelope"],
    approximated=[
      @common.Approximation::new(
        feature="involute-flank",
        kind=@common.ApproximationKind::PolylineArc,
        deviation_mm=@common.chord_deviation(
          geom.end_outer_radius_mm,
          params.involute_points,
        ),
        control="involute_points=\{params.involute_points} (upper bound)",
      ),
      @common.Approximation::new(
        feature="tip-and-root-arc",
        kind=@common.ApproximationKind::PolylineArc,
        deviation_mm=@common.chord_deviation(
          geom.end_outer_radius_mm,
          params.arc_points,
        ),
        control="arc_points=\{params.arc_points} (upper bound)",
      ),
    ],
    omitted=[
      @common.Omission::new(feature="hub", reason="no hub or web is modelled"),
      @common.Omission::new(
        feature="keyway",
        reason="not modelled; represent it with an evaluated cut",
      ),
    ],
  )
  if params.num_elbows > 0 && params.herringbone_angle_deg > 0.0 {
    features = features.add_modeled("herringbone-elbows")
  }
  if params.bore_diameter_mm > 0.0 {
    features = features
      .add_modeled("bore")
      .add_approximated(
        @common.Approximation::new(
          feature="straight-bore",
          kind=@common.ApproximationKind::PolylineArc,
          deviation_mm=@common.chord_deviation(
            params.bore_diameter_mm / 2.0,
            params.bore_segments,
          ),
          control="bore_segments=\{params.bore_segments}",
        ),
      )
  } else {
    features = features.add_omitted(
      @common.Omission::new(
        feature="bore",
        reason="bore_diameter_mm = 0 (solid body)",
      ),
    )
  }
  let _ = policy
  let metadata = @common.Metadata::new(
    designation="Hyperboloid gear \{params.designation()}",
    standard="ISO 21771 / skew-axis rolling hyperboloids",
    family="external hyperboloidal involute gear",
    size=params.designation(),
    source="Normal module \{@cad.fmt_double(params.module_mm, None)} mm, \{params.teeth} teeth, shaft angle \{@cad.fmt_double(params.shaft_angle_deg, None)} deg, throat helix \{@cad.fmt_double(geom.throat_helix_angle_deg, None)} deg, waist ratio \{@cad.fmt_double(geom.waist_ratio, None)}, elbows \{params.num_elbows}.",
  )
  let mut comp = @common.Component::new(
    name~,
    metadata~,
    description="Parametric skew-axis hyperboloidal involute gear with optional multi-elbow herringbone teeth.",
    features~,
  ).add_layer(body, name~, color~)

  // Attach contact-plane mate connectors.
  let beta = geom.throat_helix_angle_deg * @math.PI / 180.0
  comp = comp
    .with_connector_unchecked(
      @common.MateConnector::new(
        "bottom-face",
        placement=@common.Placement::translation(0.0, 0.0, geom.z_min_mm),
        axis=(0.0, 0.0, -1.0),
        kind=@common.MateKind::PlaneFace,
        diameter_mm=2.0 * geom.end_outer_radius_mm,
        description="bottom planar end face of the gear",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "top-face",
        placement=@common.Placement::translation(0.0, 0.0, geom.z_max_mm),
        axis=(0.0, 0.0, 1.0),
        kind=@common.MateKind::PlaneFace,
        diameter_mm=2.0 * geom.end_outer_radius_mm,
        description="top planar end face of the gear",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "throat-datum",
        placement=@common.Placement::translation(0.0, 0.0, 0.0),
        axis=(0.0, 0.0, 1.0),
        kind=@common.MateKind::Datum,
        diameter_mm=2.0 * geom.throat_pitch_radius_mm,
        description="hyperboloid throat pitch circle datum at z = 0",
      ),
    )
    .with_connector_unchecked(
      @common.MateConnector::new(
        "pitch-generatrix",
        placement=@common.Placement::translation(
          geom.throat_pitch_radius_mm,
          0.0,
          0.0,
        ),
        axis=(0.0, -@math.sin(beta), @math.cos(beta)),
        kind=@common.MateKind::Datum,
        diameter_mm=params.contact_length_mm,
        description="straight contact generatrix line tangent to the pitch hyperboloid at the throat",
      ),
    )
  if params.bore_diameter_mm > 0.0 {
    comp = comp.with_connector_unchecked(
      @common.MateConnector::new(
        "bore",
        placement=@common.Placement::translation(0.0, 0.0, geom.z_min_mm),
        axis=(0.0, 0.0, 1.0),
        kind=@common.MateKind::CylindricalBore,
        gender=@common.MateGender::Female,
        diameter_mm=params.bore_diameter_mm,
        depth_mm=geom.axial_length_mm,
        description="straight unscaled central shaft bore, entered from bottom-face",
      ),
    )
  }

  //
  Ok(comp)
}

///|
/// hyperboloid_gear_pair builds a meshing pair of skew-axis hyperboloidal
/// gears as an assembly.
///
/// The driver gear sits at the origin with its axis along `+Z` and one tooth
/// centred on `+X` at the throat. The driven gear is placed at
/// `(center_distance, 0, 0)` with its axis tilted by `shaft_angle_deg` around
/// `+X`, clocked by `180 + 180 / driven.teeth` degrees around its own axis so
/// a tooth space faces the driver's throat tooth, and assigned the opposite
/// `herringbone_hand` so multi-elbow chevrons interlock cleanly along the
/// entire contact generatrix.
pub fn hyperboloid_gear_pair(
  driver : HyperboloidGearParams,
  driven : HyperboloidGearParams,
  offset_mm~ : Double = 0.0,
  detail~ : @common.DetailLevel = Detailed,
  smooth~ : Bool = true,
  driver_color~ : @cad.Rgb = @cad.Rgb::orange(),
  driven_color~ : @cad.Rgb = @cad.Rgb::blue(),
) -> Result[@assemblies.Assembly, @common.SpecError] {
  let pair_geom = match hyperboloid_pair_geometry(driver, driven, offset_mm~) {
    Err(e) => return Err(e)
    Ok(g) => g
  }
  let driver_comp = match
    hyperboloid_gear(driver, detail~, color=driver_color, smooth~) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  // Bake the driven gear's local Z clocking into its profile so its assembly
  // placement is a pure X-axis tilt plus X translation (avoiding Euler Rz*Rx
  // axis distortion).
  let driven_clocked : HyperboloidGearParams = {
    ..driven,
    herringbone_hand: -driver.herringbone_hand,
    phase_deg: driven.phase_deg + 180.0 + 180.0 / driven.teeth.to_double(),
  }
  let driven_comp = match
    hyperboloid_gear(driven_clocked, detail~, color=driven_color, smooth~) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  let name = "hyperboloid-pair-\{driver.designation()}-\{driven.designation()}"

  //
  Ok(
    @assemblies.Assembly::new(
      name~,
      description="Skew-axis hyperboloidal gear pair at centre distance \{@cad.fmt_double(pair_geom.center_distance_mm, None)} mm and shaft angle \{@cad.fmt_double(pair_geom.shaft_angle_deg, None)} deg.",
    )
    .add(driver_comp, instance_name="driver")
    .add(
      driven_comp,
      placement=@common.Placement::at(
        pair_geom.center_distance_mm,
        0.0,
        0.0,
        rx=pair_geom.shaft_angle_deg,
      ),
      instance_name="driven",
    ),
  )
}
