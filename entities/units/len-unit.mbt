///|
// Represents a LENGTH_UNIT entity.

///|
/// LENGTH_UNIT (ISO 10303-41): a length unit marker used inside complex unit instances (alongside NAMED_UNIT and SI_UNIT such as .METRE./.MILLI.); carries no state of its own.
pub struct LengthUnit {}

///|
/// Builds the LENGTH_UNIT marker; the actual prefix and name live in the sibling SI_UNIT/NAMED_UNIT parts of the complex instance.
pub fn LengthUnit::new() -> LengthUnit {
  LengthUnit::{ }
}

///|
pub impl @step.Entity for LengthUnit with fn to_step(_) {
  "LENGTH_UNIT()"
}
