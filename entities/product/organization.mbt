///|
// Represents an ORGANIZATION entity.
// Example:
//   ORGANIZATION('id', 'name', 'description')

///|
/// STEP `ORGANIZATION` entity: an organization identified by an id, name, and description.
pub struct Organization {
  id : String
  name : String
  description : String
}

///|
/// Create an `Organization` from its id, name, and description strings.
pub fn Organization::new(
  id : String,
  name : String,
  description : String,
) -> Organization {
  Organization::{ id, name, description, }
}

///|
pub impl @step.Entity for Organization with fn to_step(self) {
  "ORGANIZATION(\{@step.step_str(self.id)},\{@step.step_str(self.name)},\{@step.step_str(self.description)})"
}
