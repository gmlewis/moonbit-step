///|
// Represents a REPRESENTATION entity.
// Example from MachineContactMedium.step:
//   REPRESENTATION('material name',(#595),#1642)

///|
/// STEP `REPRESENTATION` entity: a named collection of representation items scoped to a context of items.
pub struct Representation {
  name : String
  items : Array[@step.Ref]
  context_of_items : @step.Ref
}

///|
/// Create a `Representation` from a name, the item refs, and the context-of-items ref.
pub fn Representation::new(
  name : String,
  items : Array[@step.Ref],
  context_of_items : @step.Ref,
) -> Representation {
  Representation::{ name, items, context_of_items, }
}

///|
pub impl @step.Entity for Representation with fn to_step(self) {
  let items_str = self.items.map(fn(r) { "#\{r.id.value}" }).join(",")
  let ctx_str = "#\{self.context_of_items.id.value}"

  //
  "REPRESENTATION(\{step_str_or_dollar(self.name)},(\{items_str}),\{ctx_str})"
}
