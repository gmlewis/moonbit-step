///|
// Represents a RATIONAL_B_SPLINE_SURFACE entity.
// Common form (as part of a complex surface instance):
//   RATIONAL_B_SPLINE_SURFACE(((1.,0.7,1.),( ... ),( ... )))
//
// Notes:
// - We store weights as raw strings to preserve STEP formatting.

///|
/// STEP `RATIONAL_B_SPLINE_SURFACE` entity: homogeneous weight per control point, row-major to match the control point grid. Weights are stored as raw strings to preserve STEP formatting.
pub struct RationalBSplineSurface {
  weights : Array[Array[String]]
}

///|
/// Create a `RationalBSplineSurface` from row-major weight string rows matching the control point grid.
pub fn RationalBSplineSurface::new(
  weights : Array[Array[String]],
) -> RationalBSplineSurface {
  RationalBSplineSurface::{ weights, }
}

///|
pub impl @step.Entity for RationalBSplineSurface with fn to_step(self) {
  let row_strs = self.weights
    .map(fn(row) {
      let r = row.join(",")
      "(\{r})"
    })
    .join(",")

  //
  "RATIONAL_B_SPLINE_SURFACE((\{row_strs}))"
}
