///|
// Represents a GLOBAL_UNIT_ASSIGNED_CONTEXT entity.
// In fixtures this appears inside a complex instance as:
//   GLOBAL_UNIT_ASSIGNED_CONTEXT((#194,#190,#189))

///|
/// GLOBAL_UNIT_ASSIGNED_CONTEXT (ISO 10303-41): assigns the units a representation uses; `units` references the unit entities (e.g. length, plane angle, solid angle).
pub struct GlobalUnitAssignedContext {
  units : Array[@step.EntityId]
}

///|
/// Builds the GLOBAL_UNIT_ASSIGNED_CONTEXT intent; each entry in `units` must be the entity id of a unit (typically a *_UNIT or CONVERSION_BASED_UNIT).
pub fn GlobalUnitAssignedContext::new(
  units : Array[@step.EntityId],
) -> GlobalUnitAssignedContext {
  GlobalUnitAssignedContext::{ units, }
}

///|
pub impl @step.Entity for GlobalUnitAssignedContext with fn to_step(self) {
  let refs = self.units.map(fn(id) { "#\{id.value}" }).join(",")

  //
  "GLOBAL_UNIT_ASSIGNED_CONTEXT((\{refs}))"
}
