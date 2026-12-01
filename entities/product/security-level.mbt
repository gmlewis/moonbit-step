///|
// Represents a SECURITY_CLASSIFICATION_LEVEL entity.
// Example:
//   SECURITY_CLASSIFICATION_LEVEL('unclassified')

///|
/// STEP `SECURITY_CLASSIFICATION_LEVEL` entity: a named security classification level.
pub struct SecurityClassificationLevel {
  name : String
}

///|
/// Create a `SecurityClassificationLevel` from its name string (e.g. 'unclassified').
pub fn SecurityClassificationLevel::new(
  name : String,
) -> SecurityClassificationLevel {
  SecurityClassificationLevel::{ name, }
}

///|
pub impl @step.Entity for SecurityClassificationLevel with fn to_step(self) {
  "SECURITY_CLASSIFICATION_LEVEL(\{@step.step_str(self.name)})"
}
