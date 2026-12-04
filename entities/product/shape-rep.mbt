///|
// Represents a SHAPE_REPRESENTATION entity.
// Example from simple-box.step:
//   SHAPE_REPRESENTATION('cube-None',(#126),#187)

///|
/// STEP `SHAPE_REPRESENTATION` entity: a representation carrying the geometric shape items of a product.
pub struct ShapeRepresentation {
  name : String
  items : Array[@step.Ref]
  context_of_items : @step.Ref
}

///|
/// Create a `ShapeRepresentation` from a name, the item refs, and the context-of-items ref.
pub fn ShapeRepresentation::new(
  name : String,
  items : Array[@step.Ref],
  context_of_items : @step.Ref,
) -> ShapeRepresentation {
  ShapeRepresentation::{ name, items, context_of_items, }
}

///|
pub impl @step.Entity for ShapeRepresentation with fn to_step(self) {
  let items_str = self.items.map(fn(r) { "#\{r.id.value}" }).join(",")
  let ctx_str = "#\{self.context_of_items.id.value}"

  //
  "SHAPE_REPRESENTATION(\{step_str_or_dollar(self.name)},(\{items_str}),\{ctx_str})"
}

///|
/// ShapeRepresentation::items_view returns the representation's item references.
pub fn ShapeRepresentation::items_view(
  self : ShapeRepresentation,
) -> Array[@step.Ref] {
  self.items
}

///|
/// ShapeRepresentation::with_items returns a copy with replaced item refs.
pub fn ShapeRepresentation::with_items(
  self : ShapeRepresentation,
  items : Array[@step.Ref],
) -> ShapeRepresentation {
  { ..self, items, }
}
