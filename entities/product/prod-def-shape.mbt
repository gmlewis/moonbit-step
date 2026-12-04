///|
// Represents a PRODUCT_DEFINITION_SHAPE entity.
// Example from simple-box.step:
//   PRODUCT_DEFINITION_SHAPE('','',#14)

///|
/// STEP `PRODUCT_DEFINITION_SHAPE` entity: the shape aspect of a product definition, used to attach shape representations.
pub struct ProductDefinitionShape {
  name : String
  description : String
  definition : @step.Ref
}

///|
/// Create a `ProductDefinitionShape` from a name, description, and the defining product-definition ref.
pub fn ProductDefinitionShape::new(
  name : String,
  description : String,
  definition : @step.Ref,
) -> ProductDefinitionShape {
  ProductDefinitionShape::{ name, description, definition, }
}

///|
pub impl @step.Entity for ProductDefinitionShape with fn to_step(self) {
  let def_str = "#\{self.definition.id.value}"

  //
  "PRODUCT_DEFINITION_SHAPE(\{step_str_or_dollar(self.name)},\{step_str_or_dollar(self.description)},\{def_str})"
}
