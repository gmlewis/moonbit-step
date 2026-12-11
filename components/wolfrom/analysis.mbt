///|
/// Design-space analysis helpers for compound Wolfrom (3K) planetary gearboxes:
/// undercutting checks, valid planet-count enumeration, and compound planet
/// tooth-phasing uniqueness.

///|
fn gcd_i32(a : Int32, b : Int32) -> Int32 {
  let mut x = a.abs()
  let mut y = b.abs()
  while y != 0 {
    let t = x % y
    x = y
    y = t
  }
  if x == 0 {
    1
  } else {
    x
  }
}

///|
/// Checks whether an external involute gear with `teeth` at
/// `pressure_angle_deg` suffers from profile undercutting (`Z < 2 / sin^2(α)`).
///
/// Returns `(has_undercut, min_teeth)` where `min_teeth` is the theoretical
/// minimum tooth count without profile shift.
pub fn wolfrom_check_undercutting(
  teeth : Int32,
  pressure_angle_deg : Double,
) -> (Bool, Double) {
  let sin_a = @math.sin(pressure_angle_deg * @math.PI / 180.0)
  if sin_a.abs() < 1.0e-9 {
    return (true, 1.0e9)
  }
  let min_teeth = 2.0 / (sin_a * sin_a)
  (teeth.to_double() < min_teeth, min_teeth)
}

///|
/// Enumerates all valid planet counts `n >= 2` that satisfy both:
/// 1. Physical non-interference spacing around the sun
///    (`n <= floor(π / arcsin((Z_planet + 2) / (Z_sun + Z_planet)))`), and
/// 2. Equal-spacing assembly divisibility (`(Z_sun + Z_ring) % n == 0`).
///
/// Returns an empty array if the geometry cannot fit at least 2 planets.
pub fn wolfrom_possible_planets(
  sun_teeth : Int32,
  planet_teeth : Int32,
  ring_teeth : Int32,
) -> Array[Int32] {
  if sun_teeth <= 0 || planet_teeth <= 0 || ring_teeth <= 0 {
    return []
  }
  let ratio = (planet_teeth.to_double() + 2.0) /
    (sun_teeth.to_double() + planet_teeth.to_double())
  if ratio >= 1.0 {
    return []
  }
  let max_spacing = (@math.PI / @math.asin(ratio)).floor().to_int()
  if max_spacing < 2 {
    return []
  }
  let sum_teeth = sun_teeth + ring_teeth
  let counts : Array[Int32] = []
  for n in 2..<=max_spacing {
    if sum_teeth % n == 0 {
      counts.push(n)
    }
  }
  counts
}

///|
/// Computes how many distinct tooth-phased compound planet geometries are
/// required for `planet_count` equally spaced planets meshing with both
/// `ring1_teeth`/`planet1_teeth` (fixed stage) and `ring2_teeth`/`planet2_teeth`
/// (output stage).
///
/// Formula:
/// - `g_p = gcd(planet1_teeth, planet2_teeth)`
/// - `mismatch = (ring1_teeth * planet2_teeth - ring2_teeth * planet1_teeth) / g_p`
/// - `unique_count = planet_count / gcd(planet_count, mismatch)`
///
/// Returns `(unique_count, pattern_description)` (e.g. `(1, "All identical")`,
/// `(2, "2 groups of 3")`, or `(planet_count, "All unique")`).
pub fn wolfrom_planet_uniqueness(
  planet_count : Int32,
  ring1_teeth : Int32,
  planet1_teeth : Int32,
  ring2_teeth : Int32,
  planet2_teeth : Int32,
) -> (Int32, String) {
  if planet_count <= 0 || planet1_teeth <= 0 || planet2_teeth <= 0 {
    return (0, "Invalid")
  }
  let gp = gcd_i32(planet1_teeth, planet2_teeth)
  let mismatch = (ring1_teeth * planet2_teeth - ring2_teeth * planet1_teeth) /
    gp
  let g = gcd_i32(planet_count, mismatch)
  let unique = planet_count / g
  let desc = if unique == 1 {
    "All identical"
  } else if unique == planet_count {
    "All unique"
  } else {
    let group_size = planet_count / unique
    "\{unique} groups of \{group_size}"
  }
  (unique, desc)
}
