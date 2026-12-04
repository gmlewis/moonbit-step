///|
// Represents a MANIFOLD_SOLID_BREP entity.
// Example from simple-box.step:
//   MANIFOLD_SOLID_BREP('',#33)

///|
/// MANIFOLD_SOLID_BREP (ISO 10303-42): a manifold solid bounded by a single closed shell; `outer` references that CLOSED_SHELL.
pub struct ManifoldSolidBrep {
  name : String
  outer : @step.Ref
}

///|
/// Builds the MANIFOLD_SOLID_BREP intent; `outer` must reference the CLOSED_SHELL bounding the solid.
pub fn ManifoldSolidBrep::new(
  name : String,
  outer : @step.Ref,
) -> ManifoldSolidBrep {
  ManifoldSolidBrep::{ name, outer, }
}

///|
pub impl @step.Entity for ManifoldSolidBrep with fn to_step(self) {
  let outer_str = "#\{self.outer.id.value}"

  //
  "MANIFOLD_SOLID_BREP(\{step_str_or_dollar(self.name)},\{outer_str})"
}
