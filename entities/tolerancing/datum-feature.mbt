///|
// Represents a DATUM_FEATURE entity.
// Example:
//   #10=DATUM_FEATURE('name', 'description', #20, .T.)
// where #20 is a PRODUCT_DEFINITION_SHAPE.

///|
/// DATUM_FEATURE (ISO 10303-47): a feature of a product used as a datum; `of_shape` references the PRODUCT_DEFINITION_SHAPE and `product_definitional` is a raw STEP boolean literal (.T., .F. or .U.).
pub struct DatumFeature {
  name : String
  description : String
  of_shape : @step.Ref
  product_definitional : String // .T., .F., .U.
}

///|
/// Builds the DATUM_FEATURE intent; `of_shape` must reference a PRODUCT_DEFINITION_SHAPE and `product_definitional` must be a raw STEP boolean literal such as `.T.`.
pub fn DatumFeature::new(
  name : String,
  description : String,
  of_shape : @step.Ref,
  product_definitional : String,
) -> DatumFeature {
  DatumFeature::{ name, description, of_shape, product_definitional, }
}

///|
pub impl @step.Entity for DatumFeature with fn to_step(self) {
  let shape_str = "#\{self.of_shape.id.value}"

  //
  "DATUM_FEATURE(\{@step.step_str(self.name)},\{@step.step_str(self.description)},\{shape_str},\{self.product_definitional})"
}
