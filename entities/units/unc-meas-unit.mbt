///|
// Represents an UNCERTAINTY_MEASURE_WITH_UNIT entity.
//
// For the simple-box fixture, the measure component is always `LENGTH_MEASURE(<literal>)`.

///|
/// UNCERTAINTY_MEASURE_WITH_UNIT (ISO 10303-41): an uncertainty measure with unit, name and description, referenced by GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT; `length_measure_literal` is the raw LENGTH_MEASURE literal and `unit` references the length unit for the uncertainty.
pub struct UncertaintyMeasureWithUnit {
  length_measure_literal : String
  unit : @step.Ref
  name : String
  description : String
}

///|
/// Builds the UNCERTAINTY_MEASURE_WITH_UNIT intent; `length_measure_literal` is emitted verbatim inside LENGTH_MEASURE(...).
pub fn UncertaintyMeasureWithUnit::new(
  length_measure_literal : String,
  unit : @step.Ref,
  name : String,
  description : String,
) -> UncertaintyMeasureWithUnit {
  UncertaintyMeasureWithUnit::{
    length_measure_literal,
    unit,
    name,
    description,
  }
}

///|
pub impl @step.Entity for UncertaintyMeasureWithUnit with fn to_step(self) {
  let unit_str = "#\{self.unit.id.value}"

  //
  "UNCERTAINTY_MEASURE_WITH_UNIT(LENGTH_MEASURE(\{self.length_measure_literal}),\{unit_str},\{@step.step_str(self.name)},\{@step.step_str(self.description)})"
}
