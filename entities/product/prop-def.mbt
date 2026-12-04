///|
// Represents a PROPERTY_DEFINITION entity.
// Example from MachineContactMedium.step:
//   PROPERTY_DEFINITION('material property','material name',#1652)

///|
/// STEP `PROPERTY_DEFINITION` entity: defines a measurable property of a product or shape aspect, to be given a value by a representation.
pub struct PropertyDefinition {
  name : String
  description : String
  definition : @step.Ref
}

///|
/// Create a `PropertyDefinition` from a name, description, and the definition ref it applies to.
pub fn PropertyDefinition::new(
  name : String,
  description : String,
  definition : @step.Ref,
) -> PropertyDefinition {
  PropertyDefinition::{ name, description, definition, }
}

///|
pub impl @step.Entity for PropertyDefinition with fn to_step(self) {
  let def_str = "#\{self.definition.id.value}"

  //
  "PROPERTY_DEFINITION(\{step_str_or_dollar(self.name)},\{step_str_or_dollar(self.description)},\{def_str})"
}
