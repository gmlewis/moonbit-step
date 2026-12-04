///|
// Represents a SHELL_BASED_SURFACE_MODEL entity.
// Example:
//   SHELL_BASED_SURFACE_MODEL('name', (#10, #20))
// where #10 and #20 are OPEN_SHELL or CLOSED_SHELL entities.

///|
/// SHELL_BASED_SURFACE_MODEL (ISO 10303-42): a surface model composed of open and/or closed shells; `sbsm_boundary` references the OPEN_SHELL/CLOSED_SHELL entities.
pub struct ShellBasedSurfaceModel {
  name : String
  sbsm_boundary : Array[@step.Ref]
}

///|
/// Builds the SHELL_BASED_SURFACE_MODEL intent; `sbsm_boundary` must reference at least one shell.
pub fn ShellBasedSurfaceModel::new(
  name : String,
  sbsm_boundary : Array[@step.Ref],
) -> ShellBasedSurfaceModel {
  ShellBasedSurfaceModel::{ name, sbsm_boundary, }
}

///|
pub impl @step.Entity for ShellBasedSurfaceModel with fn to_step(self) {
  let bounds_str = self.sbsm_boundary.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "SHELL_BASED_SURFACE_MODEL(\{@step.step_str(self.name)},(\{bounds_str}))"
}
