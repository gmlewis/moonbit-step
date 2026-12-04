///|
// Represents a VERTEX_POINT entity.
// Example from simple-box.step:
//   VERTEX_POINT('',#161)

///|
/// VERTEX_POINT (ISO 10303-42): a topological vertex coincident with a Cartesian point; `vertex_geometry` references the CARTESIAN_POINT.
pub struct VertexPoint {
  name : String
  vertex_geometry : @step.Ref
}

///|
/// Builds the VERTEX_POINT intent; `vertex_geometry` must reference a CARTESIAN_POINT.
pub fn VertexPoint::new(
  name : String,
  vertex_geometry : @step.Ref,
) -> VertexPoint {
  VertexPoint::{ name, vertex_geometry, }
}

///|
pub impl @step.Entity for VertexPoint with fn to_step(self) {
  let geom_str = "#\{self.vertex_geometry.id.value}"

  //
  "VERTEX_POINT(\{step_str_or_dollar(self.name)},\{geom_str})"
}

///|
/// VertexPoint::vertex_geometry_ref returns the reference to the point entity.
pub fn VertexPoint::vertex_geometry_ref(self : VertexPoint) -> @step.Ref {
  self.vertex_geometry
}
