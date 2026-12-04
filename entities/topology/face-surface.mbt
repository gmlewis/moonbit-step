///|
// Represents a FACE_SURFACE entity.
// Example:
//   FACE_SURFACE('name', (#10, #20), #30, .T.)

///|
/// FACE_SURFACE (ISO 10303-42): a face bounded by bounds on an explicit surface; base type of ADVANCED_FACE. `same_sense` is `.T.` when the face normal agrees with the surface normal.
pub struct FaceSurface {
  name : String
  bounds : Array[@step.Ref]
  face_geometry : @step.Ref
  same_sense : Bool
}

///|
/// Builds the FACE_SURFACE intent; `bounds` reference FACE_BOUND entities and `face_geometry` the underlying surface.
pub fn FaceSurface::new(
  name : String,
  bounds : Array[@step.Ref],
  face_geometry : @step.Ref,
  same_sense : Bool,
) -> FaceSurface {
  FaceSurface::{ name, bounds, face_geometry, same_sense, }
}

///|
pub impl @step.Entity for FaceSurface with fn to_step(self) {
  let bounds_str = self.bounds.map(fn(r) { "#\{r.id.value}" }).join(",")
  let geom_str = "#\{self.face_geometry.id.value}"
  let ss_str = bool_to_step(self.same_sense)

  //
  "FACE_SURFACE(\{@step.step_str(self.name)},(\{bounds_str}),\{geom_str},\{ss_str})"
}
