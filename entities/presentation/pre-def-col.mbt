///|
// Represents a DRAUGHTING_PRE_DEFINED_COLOUR entity.
// Example:
//   DRAUGHTING_PRE_DEFINED_COLOUR('red')

///|
/// STEP `DRAUGHTING_PRE_DEFINED_COLOUR` entity: references a predefined draughting colour by name.
pub struct DraughtingPreDefinedColour {
  name : String
}

///|
/// Create a `DraughtingPreDefinedColour` from the colour name string.
pub fn DraughtingPreDefinedColour::new(
  name : String,
) -> DraughtingPreDefinedColour {
  DraughtingPreDefinedColour::{ name, }
}

///|
pub impl @step.Entity for DraughtingPreDefinedColour with fn to_step(self) {
  "DRAUGHTING_PRE_DEFINED_COLOUR(\{@step.step_str(self.name)})"
}
