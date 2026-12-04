///|
// Represents a PRODUCT_DEFINITION_FORMATION entity.
// Example from MachineContactMedium.step:
//   PRODUCT_DEFINITION_FORMATION('',$,#1658)

///|
/// STEP `PRODUCT_DEFINITION_FORMATION` entity: the formation of a product definition, binding a product to the way it was formed.
pub struct ProductDefinitionFormation {
  id : String
  description : String
  of_product : @step.Ref
}

///|
/// Create a `ProductDefinitionFormation` from an id, description, and the of-product product ref.
pub fn ProductDefinitionFormation::new(
  id : String,
  description : String,
  of_product : @step.Ref,
) -> ProductDefinitionFormation {
  ProductDefinitionFormation::{ id, description, of_product, }
}

///|
pub impl @step.Entity for ProductDefinitionFormation with fn to_step(self) {
  let product_str = "#\{self.of_product.id.value}"

  //
  "PRODUCT_DEFINITION_FORMATION(\{step_str_or_dollar(self.id)},\{step_str_or_dollar(self.description)},\{product_str})"
}
