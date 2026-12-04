///|
// Represents a SURFACE_OF_LINEAR_EXTRUSION entity.
// Example:
//   SURFACE_OF_LINEAR_EXTRUSION('name', #10, #20)

///|
/// STEP `SURFACE_OF_LINEAR_EXTRUSION` entity: a surface swept by extruding `swept_curve` along the vector `extrusion_axis`.
pub struct SurfaceOfLinearExtrusion {
  name : String
  swept_curve : @step.Ref
  extrusion_axis : @step.Ref
}

///|
/// Create a `SurfaceOfLinearExtrusion` from a swept curve ref and an extrusion axis (vector) ref.
pub fn SurfaceOfLinearExtrusion::new(
  name : String,
  swept_curve : @step.Ref,
  extrusion_axis : @step.Ref,
) -> SurfaceOfLinearExtrusion {
  SurfaceOfLinearExtrusion::{ name, swept_curve, extrusion_axis, }
}

///|
pub impl @step.Entity for SurfaceOfLinearExtrusion with fn to_step(self) {
  let curve_str = "#\{self.swept_curve.id.value}"
  let axis_str = "#\{self.extrusion_axis.id.value}"

  //
  "SURFACE_OF_LINEAR_EXTRUSION(\{@step.step_str(self.name)},\{curve_str},\{axis_str})"
}
