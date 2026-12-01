///|
// Represents a MASS_UNIT entity.
// Usually appears as a part of a complex unit instance alongside NAMED_UNIT and SI_UNIT.

///|
/// MASS_UNIT (ISO 10303-41): a mass unit marker used inside complex unit instances (alongside NAMED_UNIT and SI_UNIT such as .GRAM./.KILO.); carries no state of its own.
pub struct MassUnit {}

///|
/// Builds the MASS_UNIT marker; the actual prefix and name live in the sibling SI_UNIT/NAMED_UNIT parts of the complex instance.
pub fn MassUnit::new() -> MassUnit {
  MassUnit::{ }
}

///|
pub impl @step.Entity for MassUnit with fn to_step(_) {
  "MASS_UNIT()"
}
