///|
// Represents a NAMED_UNIT entity (often used inside complex instances).
// In our fixtures this appears as: NAMED_UNIT(*)

///|
/// NAMED_UNIT (ISO 10303-41): a named unit, almost always a part of a complex unit instance; `dimensions` is emitted verbatim (`*` when unspecified, as in `NAMED_UNIT(*)`, or a DIMENSIONAL_EXPONENTS ref).
pub struct NamedUnit {
  dimensions : String
}

///|
/// Builds the NAMED_UNIT marker; `dimensions` is emitted verbatim inside the parentheses.
pub fn NamedUnit::new(dimensions : String) -> NamedUnit {
  NamedUnit::{ dimensions, }
}

///|
pub impl @step.Entity for NamedUnit with fn to_step(self) {
  "NAMED_UNIT(\{self.dimensions})"
}
