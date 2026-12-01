///|
// Represents a SOLID_ANGLE_UNIT entity.

///|
/// SOLID_ANGLE_UNIT (ISO 10303-41): a solid-angle unit marker used inside complex unit instances (alongside SI_UNIT such as .STERADIAN.); carries no state.
pub struct SolidAngleUnit {}

///|
/// Builds the SOLID_ANGLE_UNIT marker; the actual unit lives in the sibling SI_UNIT part of the complex instance.
pub fn SolidAngleUnit::new() -> SolidAngleUnit {
  SolidAngleUnit::{ }
}

///|
pub impl @step.Entity for SolidAngleUnit with fn to_step(_) {
  "SOLID_ANGLE_UNIT()"
}
