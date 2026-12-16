///|
// Represents a SPHERICAL_SURFACE entity.
//
// Example:
//   SPHERICAL_SURFACE('',#98,2.75)

///|
/// STEP `SPHERICAL_SURFACE` entity: a sphere centered at `position`; the radius is stored as a raw STEP literal string.
pub struct SphericalSurface {
  name : String
  position : @step.Ref
  radius_literal : String
}

///|
/// Create a `SphericalSurface` from a placement ref and a radius literal string.
pub fn SphericalSurface::new(
  name : String,
  position : @step.Ref,
  radius_literal : String,
) -> SphericalSurface {
  SphericalSurface::{ name, position, radius_literal, }
}

///|
pub impl @step.Entity for SphericalSurface with fn to_step(self) {
  let pos_str = "#\{self.position.id.value}"

  //
  "SPHERICAL_SURFACE(\{step_str_or_dollar(self.name)},\{pos_str},\{self.radius_literal})"
}
