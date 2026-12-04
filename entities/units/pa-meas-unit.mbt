///|
// Represents a PLANE_ANGLE_MEASURE_WITH_UNIT entity.
//
// For the simple-box fixture, the measure component is always `PLANE_ANGLE_MEASURE(<literal>)`.

///|
/// PLANE_ANGLE_MEASURE_WITH_UNIT (ISO 10303-41): a plane angle measure with its unit; `plane_angle_measure_literal` is the raw numeric literal inside PLANE_ANGLE_MEASURE(...) and `unit` references the angle unit (e.g. RADIAN or DEGREE).
pub struct PlaneAngleMeasureWithUnit {
  plane_angle_measure_literal : String
  unit : @step.Ref
}

///|
/// Builds the PLANE_ANGLE_MEASURE_WITH_UNIT intent; `plane_angle_measure_literal` is emitted verbatim inside PLANE_ANGLE_MEASURE(...).
pub fn PlaneAngleMeasureWithUnit::new(
  plane_angle_measure_literal : String,
  unit : @step.Ref,
) -> PlaneAngleMeasureWithUnit {
  PlaneAngleMeasureWithUnit::{ plane_angle_measure_literal, unit, }
}

///|
pub impl @step.Entity for PlaneAngleMeasureWithUnit with fn to_step(self) {
  let unit_str = "#\{self.unit.id.value}"

  //
  "PLANE_ANGLE_MEASURE_WITH_UNIT(PLANE_ANGLE_MEASURE(\{self.plane_angle_measure_literal}),\{unit_str})"
}
