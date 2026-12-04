///|
// Represents a CIRCLE entity.
// Example from MachineContactMedium.step:
//   CIRCLE('',#600,0.435)

///|
/// STEP `CIRCLE` entity: a circle lying in the plane defined by `position`. The radius is stored as a raw STEP literal string to preserve formatting.
pub struct Circle {
  name : String
  position : @step.Ref
  radius_literal : String
}

///|
/// Create a `Circle` from a placement ref and a raw radius literal string.
pub fn Circle::new(
  name : String,
  position : @step.Ref,
  radius_literal : String,
) -> Circle {
  Circle::{ name, position, radius_literal, }
}

///|
pub impl @step.Entity for Circle with fn to_step(self) {
  let pos_str = "#\{self.position.id.value}"

  //
  "CIRCLE(\{step_str_or_dollar(self.name)},\{pos_str},\{self.radius_literal})"
}
