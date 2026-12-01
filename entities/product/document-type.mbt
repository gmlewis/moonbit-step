///|
// Represents a DOCUMENT_TYPE entity.
// Example:
//   DOCUMENT_TYPE('configuration controlled document')

///|
/// STEP `DOCUMENT_TYPE` entity: classifies a document by the kind of product data it holds.
pub struct DocumentType {
  product_data_type : String
}

///|
/// Create a `DocumentType` from its product-data-type string.
pub fn DocumentType::new(product_data_type : String) -> DocumentType {
  DocumentType::{ product_data_type, }
}

///|
pub impl @step.Entity for DocumentType with fn to_step(self) {
  "DOCUMENT_TYPE(\{@step.step_str(self.product_data_type)})"
}
