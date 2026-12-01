///|
// Represents a GEOMETRIC_REPRESENTATION_CONTEXT entity.

///|
/// GEOMETRIC_REPRESENTATION_CONTEXT (ISO 10303-41/42): declares the dimensionality of the geometric context models are defined in; `dimension` is 2 or 3 (3 for solid models).
pub struct GeometricRepresentationContext {
  dimension : Int32
}

///|
/// Builds the GEOMETRIC_REPRESENTATION_CONTEXT intent; `dimension` is the coordinate-space dimension (3 for solid models).
pub fn GeometricRepresentationContext::new(
  dimension : Int32,
) -> GeometricRepresentationContext {
  GeometricRepresentationContext::{ dimension, }
}

///|
pub impl @step.Entity for GeometricRepresentationContext with fn to_step(self) {
  "GEOMETRIC_REPRESENTATION_CONTEXT(\{self.dimension})"
}
