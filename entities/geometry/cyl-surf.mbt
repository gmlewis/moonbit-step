///|
// Represents a CYLINDRICAL_SURFACE entity.
// Example from MachineContactMedium.step:
//   CYLINDRICAL_SURFACE('',#602,0.435)

///|
/// STEP `CYLINDRICAL_SURFACE` entity: a cylinder about the z axis of `position`; the radius is stored as a raw STEP literal string.
pub struct CylindricalSurface {
  name : String
  position : @step.Ref
  radius_literal : String
}

///|
/// Create a `CylindricalSurface` from a placement ref and a radius literal string.
pub fn CylindricalSurface::new(
  name : String,
  position : @step.Ref,
  radius_literal : String,
) -> CylindricalSurface {
  CylindricalSurface::{ name, position, radius_literal, }
}

///|
pub impl @step.Entity for CylindricalSurface with fn to_step(self) {
  let pos_str = "#\{self.position.id.value}"

  //
  "CYLINDRICAL_SURFACE(\{step_str_or_dollar(self.name)},\{pos_str},\{self.radius_literal})"
}
