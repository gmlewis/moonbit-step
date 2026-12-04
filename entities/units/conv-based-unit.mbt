///|
// Represents a CONVERSION_BASED_UNIT entity.
// Example from simple-box.step:
//   CONVERSION_BASED_UNIT('DEGREE',#192)

///|
/// CONVERSION_BASED_UNIT (ISO 10303-41): a unit defined by conversion from a base unit, e.g. DEGREE as a fraction of RADIAN; `conversion_factor` references the MEASURE_WITH_UNIT giving the factor.
pub struct ConversionBasedUnit {
  name : String
  conversion_factor : @step.Ref
}

///|
/// Builds the CONVERSION_BASED_UNIT intent; `conversion_factor` must reference a MEASURE_WITH_UNIT expressing this unit in terms of the base unit.
pub fn ConversionBasedUnit::new(
  name : String,
  conversion_factor : @step.Ref,
) -> ConversionBasedUnit {
  ConversionBasedUnit::{ name, conversion_factor, }
}

///|
pub impl @step.Entity for ConversionBasedUnit with fn to_step(self) {
  let factor_str = "#\{self.conversion_factor.id.value}"

  //
  "CONVERSION_BASED_UNIT(\{@step.step_str(self.name)},\{factor_str})"
}
