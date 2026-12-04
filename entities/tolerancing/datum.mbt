///|
// Represents a DATUM entity.
// Example:
//   #10=DATUM('name', 'description', #20, .T., 'A');
// where #20 is a PRODUCT_DEFINITION_SHAPE.

///|
/// DATUM (ISO 10303-47): a datum reference frame member (e.g. datum A) attached to a product shape; `of_shape` references the PRODUCT_DEFINITION_SHAPE, `identification` is the datum label such as 'A', and `product_definitional` is a raw STEP boolean literal (.T., .F. or .U.).
pub struct Datum {
  name : String
  description : String
  of_shape : @step.Ref
  product_definitional : String // .T., .F., .U.
  identification : String
}

///|
/// Builds the DATUM intent; `of_shape` must reference a PRODUCT_DEFINITION_SHAPE and `product_definitional` must be a raw STEP boolean literal such as `.T.`.
pub fn Datum::new(
  name : String,
  description : String,
  of_shape : @step.Ref,
  product_definitional : String,
  identification : String,
) -> Datum {
  Datum::{ name, description, of_shape, product_definitional, identification, }
}

///|
pub impl @step.Entity for Datum with fn to_step(self) {
  let shape_str = "#\{self.of_shape.id.value}"

  //
  "DATUM(\{@step.step_str(self.name)},\{@step.step_str(self.description)},\{shape_str},\{self.product_definitional},\{@step.step_str(self.identification)})"
}
