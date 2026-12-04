///|
// Represents a CLOSED_SHELL entity.
// Example from simple-box.step:
//   CLOSED_SHELL('',(#34,#35,#36,#37,#38,#39))

///|
/// CLOSED_SHELL (ISO 10303-42): a closed, connected set of faces bounding a volume; every edge is shared by exactly two faces.
pub struct ClosedShell {
  name : String
  faces : Array[@step.Ref]
}

///|
/// Builds the CLOSED_SHELL intent; `faces` are emitted as a STEP set of face refs and must form a closed surface.
pub fn ClosedShell::new(name : String, faces : Array[@step.Ref]) -> ClosedShell {
  ClosedShell::{ name, faces, }
}

///|
pub impl @step.Entity for ClosedShell with fn to_step(self) {
  let faces_str = self.faces.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "CLOSED_SHELL(\{step_str_or_dollar(self.name)},(\{faces_str}))"
}
