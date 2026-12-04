///|
// Represents a DIMENSIONAL_SIZE entity.
// Example:
//   #10=DIMENSIONAL_SIZE(#20, 'name');
// where #20 is a SHAPE_ASPECT.

///|
/// DIMENSIONAL_SIZE (ISO 10303-47): a size dimension applied to a feature of size; `applies_to` references the SHAPE_ASPECT the size constrains.
pub struct DimensionalSize {
  applies_to : @step.Ref
  name : String
}

///|
/// Builds the DIMENSIONAL_SIZE intent; `applies_to` must reference a SHAPE_ASPECT.
pub fn DimensionalSize::new(
  applies_to : @step.Ref,
  name : String,
) -> DimensionalSize {
  DimensionalSize::{ applies_to, name, }
}

///|
pub impl @step.Entity for DimensionalSize with fn to_step(self) {
  let applies_to_str = "#\{self.applies_to.id.value}"

  //
  "DIMENSIONAL_SIZE(\{applies_to_str},\{@step.step_str(self.name)})"
}
