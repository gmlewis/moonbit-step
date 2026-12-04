///|
// Represents a FACE_BOUND entity.
// Example from MachineContactMedium.step:
//   FACE_BOUND('',#158,.T.)

///|
/// FACE_BOUND (ISO 10303-42): a bound of a face referencing an EDGE_LOOP; `orientation` is `.T.` when the loop sense agrees with the bound direction. FACE_OUTER_BOUND is the subtype used for the outer bound.
pub struct FaceBound {
  name : String
  bound : @step.Ref
  orientation : Bool
}

///|
/// Builds the FACE_BOUND intent; `bound` must reference an EDGE_LOOP (typically an inner bound of the face).
pub fn FaceBound::new(
  name : String,
  bound : @step.Ref,
  orientation : Bool,
) -> FaceBound {
  FaceBound::{ name, bound, orientation, }
}

///|
pub impl @step.Entity for FaceBound with fn to_step(self) {
  let bound_str = "#\{self.bound.id.value}"
  let ori_str = bool_to_step(self.orientation)

  //
  "FACE_BOUND(\{step_str_or_dollar(self.name)},\{bound_str},\{ori_str})"
}
