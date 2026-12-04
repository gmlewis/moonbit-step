///|
// Represents a SHAPE_ASPECT entity.
// Example:
//   SHAPE_ASPECT('name', 'description', #10, .T.)
// where #10 is a PRODUCT_DEFINITION_SHAPE.

///|
/// STEP `SHAPE_ASPECT` entity: identifies a feature of a product definition's shape (e.g. a face or edge); `product_definitional` carries an enumeration literal such as .T., .F. or .U..
pub struct ShapeAspect {
  name : String
  description : String
  of_shape : @step.Ref
  product_definitional : String // .T., .F., .U.
}

///|
/// Create a `ShapeAspect` from a name, description, the of-shape product-definition-shape ref, and the product_definitional enumeration literal (`.T.`, `.F.`, or `.U.`).
pub fn ShapeAspect::new(
  name : String,
  description : String,
  of_shape : @step.Ref,
  product_definitional : String,
) -> ShapeAspect {
  ShapeAspect::{ name, description, of_shape, product_definitional, }
}

///|
pub impl @step.Entity for ShapeAspect with fn to_step(self) {
  let shape_str = "#\{self.of_shape.id.value}"

  //
  "SHAPE_ASPECT(\{@step.step_str(self.name)},\{@step.step_str(self.description)},\{shape_str},\{self.product_definitional})"
}
