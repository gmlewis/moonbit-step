///|
/// Length is a dimension in millimetres, used to make unit mixing a
/// compile-time error instead of a silent modelling mistake.
///
/// Construct with `Length::mm`, `Length::cm`, `Length::m`, or
/// `Length::inches`; there is deliberately no conversion from a bare `Double`,
/// so `Length::mm(3.0) + 0.25` does not type-check. Read back with `to_mm`.
pub struct Length {
  priv mm : Double
}

///|
/// Build a `Length` from millimetres.
pub fn Length::mm(v : Double) -> Length {
  Length::{ mm: v, }
}

///|
/// Build a `Length` from centimetres.
pub fn Length::cm(v : Double) -> Length {
  Length::{ mm: v * 10.0, }
}

///|
/// Build a `Length` from metres.
pub fn Length::m(v : Double) -> Length {
  Length::{ mm: v * 1000.0, }
}

///|
/// Build a `Length` from inches (converted at 25.4 mm per inch).
pub fn Length::inches(v : Double) -> Length {
  Length::{ mm: v * 25.4, }
}

///|
/// Read the length back as millimetres.
pub fn Length::to_mm(self : Length) -> Double {
  self.mm
}

///|
/// Scale the length by a dimensionless factor, keeping the millimetre unit.
pub fn Length::scale(self : Length, factor : Double) -> Length {
  Length::{ mm: self.mm * factor, }
}

///|
pub impl Add for Length with fn add(self, other) {
  Length::{ mm: self.mm + other.mm, }
}

///|
pub impl Sub for Length with fn sub(self, other) {
  Length::{ mm: self.mm - other.mm, }
}

///|
pub impl Neg for Length with fn neg(self) {
  Length::{ mm: -self.mm, }
}

///|
/// Angle is an angle in radians, used to make degree/radian mixing explicit.
pub struct Angle {
  priv rad : Double
}

///|
/// Build an `Angle` from radians.
pub fn Angle::rad(v : Double) -> Angle {
  Angle::{ rad: v, }
}

///|
/// Build an `Angle` from degrees (stored internally as radians).
pub fn Angle::deg(v : Double) -> Angle {
  Angle::{ rad: v * @math.PI / 180.0, }
}

///|
/// Read the angle back in radians.
pub fn Angle::to_rad(self : Angle) -> Double {
  self.rad
}

///|
/// Read the angle back in degrees.
pub fn Angle::to_deg(self : Angle) -> Double {
  self.rad * 180.0 / @math.PI
}
