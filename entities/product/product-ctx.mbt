///|
// Represents a PRODUCT_CONTEXT entity.
// Example from simple-box.step:
//   PRODUCT_CONTEXT(' ',#21,'mechanical')

///|
/// STEP `PRODUCT_CONTEXT` entity: the context in which products are defined, tied to an application context and a discipline type.
pub struct ProductContext {
  name : String
  frame_of_reference : @step.Ref
  discipline_type : String
}

///|
/// Create a `ProductContext` from a name, the frame-of-reference application-context ref, and the discipline type string.
pub fn ProductContext::new(
  name : String,
  frame_of_reference : @step.Ref,
  discipline_type : String,
) -> ProductContext {
  ProductContext::{ name, frame_of_reference, discipline_type, }
}

///|
pub impl @step.Entity for ProductContext with fn to_step(self) {
  let frame_str = "#\{self.frame_of_reference.id.value}"

  //
  "PRODUCT_CONTEXT(\{step_str_or_dollar(self.name)},\{frame_str},\{step_str_or_dollar(self.discipline_type)})"
}
