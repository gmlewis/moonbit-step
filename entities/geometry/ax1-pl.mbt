///|
// Represents an AXIS1_PLACEMENT entity.
// Example:
//   AXIS1_PLACEMENT('name', #10, #20)
// where #10 is a CARTESIAN_POINT and #20 is an optional DIRECTION.

///|
/// STEP `AXIS1_PLACEMENT` entity: a single axis defined by a location and an optional direction.
pub struct Axis1Placement {
  name : String
  location : @step.Ref
  axis : @step.Ref?
}

///|
/// Create an `Axis1Placement` from a location ref and an optional axis direction ref; `axis` serializes as `$` when `None`.
pub fn Axis1Placement::new(
  name : String,
  location : @step.Ref,
  axis~ : @step.Ref? = None,
) -> Axis1Placement {
  Axis1Placement::{ name, location, axis, }
}

///|
pub impl @step.Entity for Axis1Placement with fn to_step(self) {
  let loc_str = "#\{self.location.id.value}"
  let axis_str = match self.axis {
    Some(r) => "#\{r.id.value}"
    None => "$"
  }

  //
  "AXIS1_PLACEMENT(\{@step.step_str(self.name)},\{loc_str},\{axis_str})"
}
