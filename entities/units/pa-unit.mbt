///|
// Represents a PLANE_ANGLE_UNIT entity.

///|
/// PLANE_ANGLE_UNIT (ISO 10303-41): a plane-angle unit marker used inside complex unit instances (alongside SI_UNIT such as .RADIAN. or CONVERSION_BASED_UNIT such as DEGREE); carries no state.
pub struct PlaneAngleUnit {}

///|
/// Builds the PLANE_ANGLE_UNIT marker; the actual angle unit lives in the sibling SI_UNIT/CONVERSION_BASED_UNIT parts of the complex instance.
pub fn PlaneAngleUnit::new() -> PlaneAngleUnit {
  PlaneAngleUnit::{ }
}

///|
pub impl @step.Entity for PlaneAngleUnit with fn to_step(_) {
  "PLANE_ANGLE_UNIT()"
}
