///|
// Represents a FACE_OUTER_BOUND entity.
// Example from simple-box.step:
//   FACE_OUTER_BOUND('',#52,.T.)

///|
/// FACE_OUTER_BOUND (ISO 10303-42): the outer bound of a face referencing an EDGE_LOOP; `orientation` is `.T.` when the loop sense agrees with the bound direction.
pub struct FaceOuterBound {
  name : String
  bound : @step.Ref
  orientation : Bool
}

///|
/// Builds the FACE_OUTER_BOUND intent; `bound` must reference the EDGE_LOOP forming the face's outer boundary.
pub fn FaceOuterBound::new(
  name : String,
  bound : @step.Ref,
  orientation : Bool,
) -> FaceOuterBound {
  FaceOuterBound::{ name, bound, orientation, }
}

///|
pub impl @step.Entity for FaceOuterBound with fn to_step(self) {
  let bound_str = "#\{self.bound.id.value}"
  let ori_str = bool_to_step(self.orientation)

  //
  "FACE_OUTER_BOUND(\{step_str_or_dollar(self.name)},\{bound_str},\{ori_str})"
}
