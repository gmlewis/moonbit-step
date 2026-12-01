///|
// Represents a SI_UNIT entity (often used inside complex instances).
// Examples:
//   SI_UNIT($,.RADIAN.)
//   SI_UNIT(.MILLI.,.METRE.)

///|
/// SI_UNIT (ISO 10303-41): an SI unit with optional prefix; `prefix` is the raw STEP prefix enum (e.g. .MILLI., or `$` for none) and `name` the raw STEP unit name enum (e.g. .METRE., .RADIAN., .GRAM.).
pub struct SiUnit {
  prefix : String
  name : String
}

///|
/// Builds the SI_UNIT intent; `prefix` and `name` are emitted verbatim as STEP enum literals.
pub fn SiUnit::new(prefix : String, name : String) -> SiUnit {
  SiUnit::{ prefix, name, }
}

///|
pub impl @step.Entity for SiUnit with fn to_step(self) {
  "SI_UNIT(\{self.prefix},\{self.name})"
}
