///|
// Represents a transition_code enumeration in STEP.

///|
/// STEP `transition_code` enumeration: continuity across a `COMPOSITE_CURVE_SEGMENT` joint, from `.DISCONTINUOUS.` to `.CONTSAMEGRADIENTSAMECURVATURE.`.
pub(all) enum TransitionCode {
  Discontinuous
  Continuous
  ContSameGradient
  ContSameGradientSameCurvature
}

///|
pub impl @step.Entity for TransitionCode with fn to_step(self) {
  match self {
    Discontinuous => ".DISCONTINUOUS."
    Continuous => ".CONTINUOUS."
    ContSameGradient => ".CONTSAMEGRADIENT."
    ContSameGradientSameCurvature => ".CONTSAMEGRADIENTSAMECURVATURE."
  }
}

///|
/// Parse a STEP transition code literal (e.g. `".CONTINUOUS."`); returns `None` for any other string.
pub fn TransitionCode::from_string(s : String) -> TransitionCode? {
  match s {
    ".DISCONTINUOUS." => Some(Discontinuous)
    ".CONTINUOUS." => Some(Continuous)
    ".CONTSAMEGRADIENT." => Some(ContSameGradient)
    ".CONTSAMEGRADIENTSAMECURVATURE." => Some(ContSameGradientSameCurvature)
    _ => None
  }
}

///|
// Represents a COMPOSITE_CURVE_SEGMENT entity.
// Example:
//   COMPOSITE_CURVE_SEGMENT(.CONTINUOUS., .T., #10)
// where #10 is a curve.

///|
/// STEP `COMPOSITE_CURVE_SEGMENT` entity: one segment of a composite curve, pairing a parent curve with a transition code and a same-sense flag.
pub struct CompositeCurveSegment {
  transition : TransitionCode
  same_sense : Bool
  parent_curve : @step.Ref
}

///|
/// Create a `CompositeCurveSegment` from a transition code, a same-sense flag and a parent curve ref.
pub fn CompositeCurveSegment::new(
  transition : TransitionCode,
  same_sense : Bool,
  parent_curve : @step.Ref,
) -> CompositeCurveSegment {
  CompositeCurveSegment::{ transition, same_sense, parent_curve, }
}

///|
pub impl @step.Entity for CompositeCurveSegment with fn to_step(self) {
  let trans_str = @step.Entity::to_step(self.transition)
  let sense_str = bool_to_step(self.same_sense)
  let curve_str = "#\{self.parent_curve.id.value}"

  //
  "COMPOSITE_CURVE_SEGMENT(\{trans_str},\{sense_str},\{curve_str})"
}

///|
// Represents a COMPOSITE_CURVE entity.
// Example:
//   COMPOSITE_CURVE('name', (#10, #20), .F.)
// where #10, #20 are COMPOSITE_CURVE_SEGMENTs.

///|
/// STEP `COMPOSITE_CURVE` entity: an ordered list of `COMPOSITE_CURVE_SEGMENT`s joined into a single curve; `self_intersect` flags self-intersection.
pub struct CompositeCurve {
  name : String
  segments : Array[@step.Ref]
  self_intersect : Bool
}

///|
/// Create a `CompositeCurve` from segment refs and the self-intersection flag.
pub fn CompositeCurve::new(
  name : String,
  segments : Array[@step.Ref],
  self_intersect : Bool,
) -> CompositeCurve {
  CompositeCurve::{ name, segments, self_intersect, }
}

///|
pub impl @step.Entity for CompositeCurve with fn to_step(self) {
  let segments_str = self.segments.map(fn(r) { "#\{r.id.value}" }).join(",")
  let si_str = bool_to_step(self.self_intersect)

  //
  "COMPOSITE_CURVE(\{@step.step_str(self.name)},(\{segments_str}),\{si_str})"
}
