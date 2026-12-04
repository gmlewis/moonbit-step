///|
// Represents a VECTOR entity.

///|
/// STEP `VECTOR` entity: a direction (via `orientation`) scaled by `magnitude`; e.g. the extrusion axis of a linear extrusion.
pub struct Vector {
  name : String
  orientation : @step.Ref
  magnitude : Double
}

///|
/// Create a `Vector` from an orientation (direction) ref and a magnitude in model units.
pub fn Vector::new(
  name : String,
  orientation : @step.Ref,
  magnitude : Double,
) -> Vector {
  Vector::{ name, orientation, magnitude, }
}

///|
pub impl @step.Entity for Vector with fn to_step(self) {
  let dir = "#\{self.orientation.id.value}"

  //
  "VECTOR(\{@step.step_str(self.name)},\{dir},\{@step.fmt_num(self.magnitude)})"
}
