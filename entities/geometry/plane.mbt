///|
// Represents a PLANE entity.

///|
/// STEP `PLANE` entity: an unbounded plane through the origin of `position`, with normal along its z axis.
pub struct Plane {
  name : String
  position : @step.Ref
}

///|
/// Create a `Plane` from a placement ref.
pub fn Plane::new(name : String, position : @step.Ref) -> Plane {
  Plane::{ name, position, }
}

///|
pub impl @step.Entity for Plane with fn to_step(self) {
  let pos = "#\{self.position.id.value}"

  //
  "PLANE(\{@step.step_str(self.name)},\{pos})"
}
