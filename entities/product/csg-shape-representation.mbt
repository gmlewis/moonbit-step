///|
// Represents a CSG_SHAPE_REPRESENTATION entity.
// Example:
//   CSG_SHAPE_REPRESENTATION('name', (#10), #20)
// where #10 is a CSG_SOLID.

///|
/// STEP `CSG_SHAPE_REPRESENTATION` entity: a shape representation whose items are CSG solids.
pub struct CsgShapeRepresentation {
  name : String
  items : Array[@step.Ref]
  context_of_items : @step.Ref
}

///|
/// Create a `CsgShapeRepresentation` from a name, the CSG item refs, and the context-of-items ref.
pub fn CsgShapeRepresentation::new(
  name : String,
  items : Array[@step.Ref],
  context_of_items : @step.Ref,
) -> CsgShapeRepresentation {
  CsgShapeRepresentation::{ name, items, context_of_items, }
}

///|
pub impl @step.Entity for CsgShapeRepresentation with fn to_step(self) {
  let items_str = self.items.map(fn(r) { "#\{r.id.value}" }).join(",")
  let ctx_str = "#\{self.context_of_items.id.value}"

  //
  "CSG_SHAPE_REPRESENTATION(\{step_str_or_dollar(self.name)},(\{items_str}),\{ctx_str})"
}

///|
/// CsgShapeRepresentation::items_view returns the representation's item references.
pub fn CsgShapeRepresentation::items_view(
  self : CsgShapeRepresentation,
) -> Array[@step.Ref] {
  self.items
}

///|
/// CsgShapeRepresentation::with_items returns a copy with replaced item refs.
pub fn CsgShapeRepresentation::with_items(
  self : CsgShapeRepresentation,
  items : Array[@step.Ref],
) -> CsgShapeRepresentation {
  { ..self, items, }
}
