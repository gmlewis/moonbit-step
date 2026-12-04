///|
// Represents an ADVANCED_BREP_SHAPE_REPRESENTATION entity.
// Example from simple-box.step:
//   ADVANCED_BREP_SHAPE_REPRESENTATION('cube-None',(#32),#187)

///|
/// STEP `ADVANCED_BREP_SHAPE_REPRESENTATION` entity: a shape representation whose items are advanced boundary representations, scoped to a representation context.
pub struct AdvancedBrepShapeRepresentation {
  name : String
  items : Array[@step.Ref]
  context_of_items : @step.Ref
}

///|
/// Create an `AdvancedBrepShapeRepresentation` from a name, the item refs, and the context-of-items ref.
pub fn AdvancedBrepShapeRepresentation::new(
  name : String,
  items : Array[@step.Ref],
  context_of_items : @step.Ref,
) -> AdvancedBrepShapeRepresentation {
  AdvancedBrepShapeRepresentation::{ name, items, context_of_items, }
}

///|
pub impl @step.Entity for AdvancedBrepShapeRepresentation with fn to_step(self) {
  let items_str = self.items.map(fn(r) { "#\{r.id.value}" }).join(",")
  let ctx_str = "#\{self.context_of_items.id.value}"

  //
  "ADVANCED_BREP_SHAPE_REPRESENTATION(\{@step.step_str(self.name)},(\{items_str}),\{ctx_str})"
}

///|
/// AdvancedBrepShapeRepresentation::items_view returns the representation's item references.
pub fn AdvancedBrepShapeRepresentation::items_view(
  self : AdvancedBrepShapeRepresentation,
) -> Array[@step.Ref] {
  self.items
}

///|
/// AdvancedBrepShapeRepresentation::with_items returns a copy with replaced item refs.
pub fn AdvancedBrepShapeRepresentation::with_items(
  self : AdvancedBrepShapeRepresentation,
  items : Array[@step.Ref],
) -> AdvancedBrepShapeRepresentation {
  { ..self, items, }
}
