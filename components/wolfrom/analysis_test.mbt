///|
test "wolfrom_check_undercutting matches theoretical 20 deg limit (~17.1 teeth)" {
  let (u12, min20) = @wolfrom.wolfrom_check_undercutting(12, 20.0)
  assert_true(u12)
  assert_true(min20 > 17.0 && min20 < 17.2)
  let (u18, _) = @wolfrom.wolfrom_check_undercutting(18, 20.0)
  assert_true(!u18)
}

///|
test "wolfrom_possible_planets enforces spacing and assembly divisibility" {
  // Z_sun = 12, Z_planet = 12, Z_ring = 36 -> sum = 48; spacing allows up to 4
  let counts = @wolfrom.wolfrom_possible_planets(12, 12, 36)
  assert_eq(counts, [2, 3, 4])
  // Default Wolfrom-generator values: sun=40, planet=30, ring=100 -> sum = 140
  let big = @wolfrom.wolfrom_possible_planets(40, 30, 100)
  assert_true(big.contains(5))
  assert_true(!big.contains(3))
}

///|
test "wolfrom_planet_uniqueness identifies identical vs phased compound planets" {
  // Same planet teeth (12, 12) with ring diff 3 and 3 planets: mismatch = 3, gcd(3,3) = 3 -> All identical
  let (u1, d1) = @wolfrom.wolfrom_planet_uniqueness(3, 36, 12, 39, 12)
  assert_eq(u1, 1)
  assert_eq(d1, "All identical")
  // Ring diff 1 with 4 planets -> All unique
  let (u2, d2) = @wolfrom.wolfrom_planet_uniqueness(4, 36, 12, 37, 12)
  assert_eq(u2, 4)
  assert_eq(d2, "All unique")
  // Ring diff 2 with 4 planets -> 2 groups of 2
  let (u3, d3) = @wolfrom.wolfrom_planet_uniqueness(4, 36, 12, 38, 12)
  assert_eq(u3, 2)
  assert_eq(d3, "2 groups of 2")
}
