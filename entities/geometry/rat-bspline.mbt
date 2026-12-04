///|
// Represents a RATIONAL_B_SPLINE_CURVE entity.
// Common form (as part of a complex curve instance):
//   RATIONAL_B_SPLINE_CURVE((1.,1.,1.,1.))
//
// Notes:
// - We store weights as raw strings to preserve STEP formatting.

///|
/// STEP `RATIONAL_B_SPLINE_CURVE` entity: homogeneous weight per control point. Weights are stored as raw strings to preserve STEP formatting.
pub struct RationalBSplineCurve {
  weights : Array[String]
}

///|
/// Create a `RationalBSplineCurve` from weight strings, one per control point.
pub fn RationalBSplineCurve::new(
  weights : Array[String],
) -> RationalBSplineCurve {
  RationalBSplineCurve::{ weights, }
}

///|
pub impl @step.Entity for RationalBSplineCurve with fn to_step(self) {
  let weights_str = self.weights.join(",")

  //
  "RATIONAL_B_SPLINE_CURVE((\{weights_str}))"
}
