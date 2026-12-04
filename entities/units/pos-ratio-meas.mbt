///|
// Represents a POSITIVE_RATIO_MEASURE value.
// This is not a standalone STEP entity row; it appears inline, e.g.
//   POSITIVE_RATIO_MEASURE(7850.)
//
// Notes:
// - We store the inner numeric literal as a raw string to preserve formatting.

///|
/// POSITIVE_RATIO_MEASURE (ISO 10303-41): a positive real used as a ratio; not a standalone entity row but emitted inline as `POSITIVE_RATIO_MEASURE(<value>)`. `value` is the raw numeric literal, kept as a string to preserve formatting.
pub struct PositiveRatioMeasure {
  value : String
}

///|
/// Builds the POSITIVE_RATIO_MEASURE wrapper; `value` is trimmed of surrounding whitespace and emitted verbatim.
pub fn PositiveRatioMeasure::new(value : String) -> PositiveRatioMeasure {
  let trimmed = value.trim().to_owned()

  //
  PositiveRatioMeasure::{ value: trimmed, }
}

///|
pub impl @step.Entity for PositiveRatioMeasure with fn to_step(self) {
  "POSITIVE_RATIO_MEASURE(\{self.value})"
}
