///|
// Represents a DERIVED_UNIT entity.
// Example from MachineContactMedium.step:
//   DERIVED_UNIT((#586,#587))

///|
/// DERIVED_UNIT (ISO 10303-41): a unit derived from powers of other units (e.g. newton = kg*m/s^2); `elements` references the DERIVED_UNIT_ELEMENT factors.
pub struct DerivedUnit {
  elements : Array[@step.Ref]
}

///|
/// Builds the DERIVED_UNIT intent; `elements` must reference DERIVED_UNIT_ELEMENT entities.
pub fn DerivedUnit::new(elements : Array[@step.Ref]) -> DerivedUnit {
  DerivedUnit::{ elements, }
}

///|
pub impl @step.Entity for DerivedUnit with fn to_step(self) {
  let elems_str = self.elements.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "DERIVED_UNIT((\{elems_str}))"
}
