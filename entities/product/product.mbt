///|
// Represents a PRODUCT entity.
// Example from simple-box.step:
//   PRODUCT('cube','cube',' ',(#19))

///|
/// STEP `PRODUCT` entity: a product (part or assembly) with an id, name, description, and the contexts it is defined in.
pub struct Product {
  name : String
  id : String
  description : String
  frame_of_reference : Array[@step.Ref]
}

///|
/// Create a `Product` from a name, id, description, and the frame-of-reference context refs.
pub fn Product::new(
  name : String,
  id : String,
  description : String,
  frame_of_reference : Array[@step.Ref],
) -> Product {
  Product::{ name, id, description, frame_of_reference, }
}

///|
pub impl @step.Entity for Product with fn to_step(self) {
  let refs_str = self.frame_of_reference
    .map(fn(r) { "#\{r.id.value}" })
    .join(",")

  //
  "PRODUCT(\{step_str_or_dollar(self.name)},\{step_str_or_dollar(self.id)},\{step_str_or_dollar(self.description)},(\{refs_str}))"
}
