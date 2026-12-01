///|
// Represents a PRODUCT_DEFINITION_FORMATION_WITH_SPECIFIED_SOURCE entity.
// Example from simple-box.step:
//   PRODUCT_DEFINITION_FORMATION_WITH_SPECIFIED_SOURCE(' ',' ',#18,.NOT_KNOWN.)

///|
/// STEP `PRODUCT_DEFINITION_FORMATION_WITH_SPECIFIED_SOURCE` entity: a product definition formation that additionally records a make-or-buy sourcing decision.
pub struct ProductDefinitionFormationWithSpecifiedSource {
  id : String
  description : String
  of_product : @step.Ref
  make_or_buy : String
}

///|
/// Create a `ProductDefinitionFormationWithSpecifiedSource` from an id, description, of-product ref, and the make-or-buy enumeration literal (e.g. `.NOT_KNOWN.`).
pub fn ProductDefinitionFormationWithSpecifiedSource::new(
  id : String,
  description : String,
  of_product : @step.Ref,
  make_or_buy : String,
) -> ProductDefinitionFormationWithSpecifiedSource {
  ProductDefinitionFormationWithSpecifiedSource::{
    id,
    description,
    of_product,
    make_or_buy,
  }
}

///|
pub impl @step.Entity for ProductDefinitionFormationWithSpecifiedSource with fn to_step(
  self,
) {
  let product_str = "#\{self.of_product.id.value}"
  // make_or_buy is an enumeration like .NOT_KNOWN.
  "PRODUCT_DEFINITION_FORMATION_WITH_SPECIFIED_SOURCE(\{step_str_or_dollar(self.id)},\{step_str_or_dollar(self.description)},\{product_str},\{self.make_or_buy})"
}
