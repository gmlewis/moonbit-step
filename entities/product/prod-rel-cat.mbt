///|
// Represents a PRODUCT_RELATED_PRODUCT_CATEGORY entity.
// Example from simple-box.step:
//   PRODUCT_RELATED_PRODUCT_CATEGORY('part','',(#18))

///|
/// STEP `PRODUCT_RELATED_PRODUCT_CATEGORY` entity: groups related products under a named category.
pub struct ProductRelatedProductCategory {
  name : String
  description : String
  products : Array[@step.Ref]
}

///|
/// Create a `ProductRelatedProductCategory` from a name, description, and the member product refs.
pub fn ProductRelatedProductCategory::new(
  name : String,
  description : String,
  products : Array[@step.Ref],
) -> ProductRelatedProductCategory {
  ProductRelatedProductCategory::{ name, description, products, }
}

///|
pub impl @step.Entity for ProductRelatedProductCategory with fn to_step(self) {
  let products_str = self.products.map(fn(p) { "#\{p.id.value}" }).join(",")

  //
  "PRODUCT_RELATED_PRODUCT_CATEGORY(\{step_str_or_dollar(self.name)},\{step_str_or_dollar(self.description)},(\{products_str}))"
}
