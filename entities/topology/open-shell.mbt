///|
// Represents an OPEN_SHELL entity.
// Example:
//   OPEN_SHELL('name', (#10, #20))

///|
/// OPEN_SHELL (ISO 10303-42): a connected set of faces that does not enclose a volume; used for surface (non-solid) models.
pub struct OpenShell {
  name : String
  faces : Array[@step.Ref]
}

///|
/// Builds the OPEN_SHELL intent; `faces` are emitted as a STEP set of face refs.
pub fn OpenShell::new(name : String, faces : Array[@step.Ref]) -> OpenShell {
  OpenShell::{ name, faces, }
}

///|
pub impl @step.Entity for OpenShell with fn to_step(self) {
  let faces_str = self.faces.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "OPEN_SHELL(\{@step.step_str(self.name)},(\{faces_str}))"
}
