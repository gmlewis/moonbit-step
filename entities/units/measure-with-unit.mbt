///|
// Represents a MEASURE_WITH_UNIT entity.
// Example:
//   MEASURE_WITH_UNIT(LENGTH_MEASURE(5.0), #10)

///|
/// MEASURE_WITH_UNIT (ISO 10303-41): a numeric measure qualified by a unit; `value_component` is the raw typed-measure literal (e.g. `LENGTH_MEASURE(5.0)`) and `unit_component` references the unit.
pub struct MeasureWithUnit {
  value_component : String // e.g. "LENGTH_MEASURE(5.0)"
  unit_component : @step.Ref
}

///|
/// Builds the MEASURE_WITH_UNIT intent; `value_component` is emitted verbatim and must be a complete STEP typed-measure literal such as `LENGTH_MEASURE(5.0)`.
pub fn MeasureWithUnit::new(
  value_component : String,
  unit_component : @step.Ref,
) -> MeasureWithUnit {
  MeasureWithUnit::{ value_component, unit_component, }
}

///|
pub impl @step.Entity for MeasureWithUnit with fn to_step(self) {
  let unit_str = "#\{self.unit_component.id.value}"

  //
  "MEASURE_WITH_UNIT(\{self.value_component},\{unit_str})"
}
