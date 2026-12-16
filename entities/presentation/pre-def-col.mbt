///|
// Represents a DRAUGHTING_PRE_DEFINED_COLOUR entity.
// Example:
//   DRAUGHTING_PRE_DEFINED_COLOUR('red')

///|
/// STEP `DRAUGHTING_PRE_DEFINED_COLOUR` entity: references a predefined drafting color by name.
pub struct DraftingPreDefinedColor {
  name : String
}

///|
/// Create a `DraftingPreDefinedColor` from the color name string.
pub fn DraftingPreDefinedColor::new(name : String) -> DraftingPreDefinedColor {
  DraftingPreDefinedColor::{ name, }
}

///|
pub impl @step.Entity for DraftingPreDefinedColor with fn to_step(self) {
  "DRAUGHTING_PRE_DEFINED_COLOUR(\{@step.step_str(self.name)})"
}
