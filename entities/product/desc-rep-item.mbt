///|
// Represents a DESCRIPTIVE_REPRESENTATION_ITEM entity.
// Example from MachineContactMedium.step:
//   DESCRIPTIVE_REPRESENTATION_ITEM('Steel','Steel')

///|
/// STEP `DESCRIPTIVE_REPRESENTATION_ITEM` entity: a free-text descriptive string carried inside a representation.
pub struct DescriptiveRepresentationItem {
  name : String
  description : String
}

///|
/// Create a `DescriptiveRepresentationItem` from its name and description strings.
pub fn DescriptiveRepresentationItem::new(
  name : String,
  description : String,
) -> DescriptiveRepresentationItem {
  DescriptiveRepresentationItem::{ name, description, }
}

///|
pub impl @step.Entity for DescriptiveRepresentationItem with fn to_step(self) {
  "DESCRIPTIVE_REPRESENTATION_ITEM(\{@step.step_str(self.name)},\{@step.step_str(self.description)})"
}
