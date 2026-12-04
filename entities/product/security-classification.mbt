///|
// Represents a SECURITY_CLASSIFICATION entity.
// Example:
//   SECURITY_CLASSIFICATION('name', 'purpose', #10)
// where #10 is a SECURITY_CLASSIFICATION_LEVEL.

///|
/// STEP `SECURITY_CLASSIFICATION` entity: assigns a named security classification with a stated purpose to an entity.
pub struct SecurityClassification {
  name : String
  purpose : String
  security_level : @step.Ref
}

///|
/// Create a `SecurityClassification` from a name, purpose, and the security-level ref.
pub fn SecurityClassification::new(
  name : String,
  purpose : String,
  security_level : @step.Ref,
) -> SecurityClassification {
  SecurityClassification::{ name, purpose, security_level, }
}

///|
pub impl @step.Entity for SecurityClassification with fn to_step(self) {
  let level_str = "#\{self.security_level.id.value}"

  //
  "SECURITY_CLASSIFICATION(\{@step.step_str(self.name)},\{@step.step_str(self.purpose)},\{level_str})"
}
