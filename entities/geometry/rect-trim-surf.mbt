///|
// Represents a RECTANGULAR_TRIMMED_SURFACE entity.
// Common form:
//   RECTANGULAR_TRIMMED_SURFACE('',#<basis>,<u1>,<u2>,<v1>,<v2>,.T.,.T.)

///|
/// STEP `RECTANGULAR_TRIMMED_SURFACE` entity: a basis surface restricted to the parameter rectangle [u1,u2] x [v1,v2]. Bounds are raw STEP literals; `usense`/`vsense` are the parameter-sense flags for the u and v directions.
pub struct RectangularTrimmedSurface {
  name : String
  basis_surface : @step.Ref
  u1 : String
  u2 : String
  v1 : String
  v2 : String
  usense : Bool
  vsense : Bool
}

///|
/// Create a `RectangularTrimmedSurface` from a basis surface ref, u/v bound literals and the u/v sense flags.
pub fn RectangularTrimmedSurface::new(
  name : String,
  basis_surface : @step.Ref,
  u1 : String,
  u2 : String,
  v1 : String,
  v2 : String,
  usense : Bool,
  vsense : Bool,
) -> RectangularTrimmedSurface {
  RectangularTrimmedSurface::{
    name,
    basis_surface,
    u1,
    u2,
    v1,
    v2,
    usense,
    vsense,
  }
}

///|
pub impl @step.Entity for RectangularTrimmedSurface with fn to_step(self) {
  let basis_str = "#\{self.basis_surface.id.value}"
  let usense_str = bool_to_step(self.usense)
  let vsense_str = bool_to_step(self.vsense)

  //
  "RECTANGULAR_TRIMMED_SURFACE(\{step_str_or_dollar(self.name)},\{basis_str},\{self.u1},\{self.u2},\{self.v1},\{self.v2},\{usense_str},\{vsense_str})"
}
