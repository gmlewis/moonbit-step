///|
// Represents a REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION entity.
//
// Example (from kicadoutput01.step complex instance part):
//   REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION(#435)

///|
/// STEP `REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION` entity: a representation relationship whose item-to-item mapping is given by a geometric transformation.
pub struct RepresentationRelationshipWithTransformation {
  transformation : @step.Ref
}

///|
/// Create a `RepresentationRelationshipWithTransformation` from the transformation ref.
pub fn RepresentationRelationshipWithTransformation::new(
  transformation : @step.Ref,
) -> RepresentationRelationshipWithTransformation {
  RepresentationRelationshipWithTransformation::{ transformation, }
}

///|
pub impl @step.Entity for RepresentationRelationshipWithTransformation with fn to_step(
  self,
) {
  let t_str = "#\{self.transformation.id.value}"

  //
  "REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION(\{t_str})"
}
