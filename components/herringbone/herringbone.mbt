///|
/// Low-level helpers for building herringbone (helical zig-zag) gear geometry:
/// involute outline sampling, internal-ring boundary profiles, and the swept
/// solid used for true-helix herringbone gears. These are shared by the
/// planetary, stepped planetary, and Wolfrom stage generators; they are
/// exported so the component packages can compose them, and are not meant as
/// a general-purpose public API.

///|
let hb_deg : Double = @math.PI / 180.0

///|
let hb_two_pi : Double = 2.0 * @math.PI

///|
/// Points along each involute flank in the swept outline.
pub const HB_INVOLUTE_POINTS : Int32 = 20

///|
/// Maximum profile rotation between adjacent swept cross-sections for the
/// planar-facet representation. A single 24 deg span leaves a cos(12 deg) =
/// 0.979 radial waist at mid-band, so the smooth representation samples finer.
pub const HB_MAX_SWEEP_STEP_DEG : Double = 24.0

///|
/// Maximum profile rotation between adjacent cross-sections for the smooth
/// representation. The twist within an elbow is a true helix: sampling each
/// elbow finely (about 15-24 deg of twist gives 3-4 spans here) and
/// interpolating with the B-spline tangents removes the mid-band radial waist
/// of the coarse chordal sweep, while the elbow boundaries stay sharp creases.
/// Converged to the true twist solid within about 0.03% at 6 deg; 6 deg keeps
/// the STEP size close to the old planar-facet file.
pub const HB_MAX_SMOOTH_SWEEP_STEP_DEG : Double = 6.0

///|
/// Degrees to radians.
pub fn hb_deg2rad(d : Double) -> Double {
  d * hb_deg
}

///|
/// Clamps `value` to the inclusive range `[lo, hi]`.
pub fn hb_clamp(value : Double, lo : Double, hi : Double) -> Double {
  if value < lo {
    lo
  } else if value > hi {
    hi
  } else {
    value
  }
}

///|
/// Rotates a 2D point by `theta` radians counter-clockwise. Shared 2D geometry
/// lives in `components/gears/involute.mbt`; the local names keep the XZ-plane
/// naming used throughout this generator.
pub fn hb_rotate_xz(pt : (Double, Double), theta : Double) -> (Double, Double) {
  @gears.rotate_xy(pt, theta)
}

///|
/// Point on the involute of the base circle of `radius` at roll angle `theta`.
pub fn hb_involute_xz(radius : Double, theta : Double) -> (Double, Double) {
  @gears.involute_xy(radius, theta)
}

///|
/// Roll angle at which the involute of the base circle of `radius` reaches `distance` from the origin.
pub fn hb_involute_theta(radius : Double, distance : Double) -> Double {
  @gears.involute_theta(radius, distance)
}

///|
/// Removes consecutive duplicate points (within `eps2` squared distance) and a trailing duplicate of the first point.
pub fn hb_clean_polygon(
  pts : Array[(Double, Double)],
  eps2 : Double,
) -> Array[(Double, Double)] {
  @gears.clean_polygon(pts, eps2)
}

///|
/// hb_gear_outline returns the complete external-gear boundary in the XZ plane,
/// clockwise, exactly as the original generator builds its tooth faces.
pub fn hb_gear_outline(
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
pub fn hb_external_boundary(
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
/// Sampled circle outline with `segments` points, clockwise when `clockwise` is set.
pub fn hb_circle_outline(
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

///|
/// hb_swept_gear_shape builds the herringbone gear by sweeping the outline
/// through `num_elbows + 1` linearly twisted extrusions. The smooth
/// representation samples each elbow finely enough to follow the true helix;
/// the faceted representation keeps the coarse chordal path.
pub fn hb_swept_gear_shape(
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
/// Phantom external boundary used as the bore of an internal ring gear: the
/// outer boundary of the "tooth space" gear, root at the ring root and tips
/// just past the ring's minor diameter. The result is wound in reverse order
/// so it can be used directly as a sweep hole (holes must wind opposite to
/// the outer boundary).
pub fn hb_ring_bore(
  module_mm : Double,
  pressure_angle_deg : Double,
  num_teeth : Int32,
  resolution : Int32,
  tolerance_mm : Double,
) -> Array[(Double, Double)] {
  let pitch = module_mm * num_teeth.to_double() / 2.0
  let tip_relief = hb_clamp(0.75 * tolerance_mm, 0.0, 0.45 * module_mm)
  let phantom_root = pitch - module_mm + tip_relief
  let phantom_tip = pitch + 1.25 * module_mm
  hb_external_boundary(
    module_mm, pressure_angle_deg, num_teeth, phantom_root, phantom_tip, resolution,
    tolerance_mm,
  ).rev()
}
