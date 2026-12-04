///|
// Represents a GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT entity.
// In fixtures this appears inside a complex instance as:
//   GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT((#188))

///|
/// GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT (ISO 10303-41): assigns uncertainty measures to a representation context; `uncertainties` references UNCERTAINTY_MEASURE_WITH_UNIT entities.
pub struct GlobalUncertaintyAssignedContext {
  uncertainties : Array[@step.EntityId]
}

///|
/// Builds the GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT intent; each entry in `uncertainties` must be the entity id of an uncertainty measure.
pub fn GlobalUncertaintyAssignedContext::new(
  uncertainties : Array[@step.EntityId],
) -> GlobalUncertaintyAssignedContext {
  GlobalUncertaintyAssignedContext::{ uncertainties, }
}

///|
pub impl @step.Entity for GlobalUncertaintyAssignedContext with fn to_step(self) {
  let refs = self.uncertainties.map(fn(id) { "#\{id.value}" }).join(",")

  //
  "GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT((\{refs}))"
}
