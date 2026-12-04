///|
// Represents a SWEPT_SURFACE entity.
// Example:
//   SWEPT_SURFACE('name', #10)
// where #10 is a curve.

///|
/// STEP `SWEPT_SURFACE` entity: base entity for a surface swept from a curve; the subtype defines the sweep (linear extrusion, revolution, ...).
pub struct SweptSurface {
  name : String
  swept_curve : @step.Ref
}

///|
/// Create a `SweptSurface` from a swept curve ref.
pub fn SweptSurface::new(
  name : String,
  swept_curve : @step.Ref,
) -> SweptSurface {
  SweptSurface::{ name, swept_curve, }
}

///|
pub impl @step.Entity for SweptSurface with fn to_step(self) {
  let curve_str = "#\{self.swept_curve.id.value}"

  //
  "SWEPT_SURFACE(\{@step.step_str(self.name)},\{curve_str})"
}
