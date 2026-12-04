///|
// Represents a TRIMMED_CURVE entity.
//
// Common form:
//   TRIMMED_CURVE('',#<basis>,(PARAMETER_VALUE(0.)),(PARAMETER_VALUE(1.)),.T.,.PARAMETER.)

///|
/// STEP `TRIMMED_CURVE` entity: a basis curve restricted by the trim points `trim_1` and `trim_2` (raw STEP parameter or point literals); `sense_agreement` aligns the trim direction with the basis curve, and `master_representation` names the preferred representation.
pub struct TrimmedCurve {
  name : String
  basis_curve : @step.Ref
  trim_1 : String
  trim_2 : String
  sense_agreement : Bool
  master_representation : String
}

///|
/// Create a `TrimmedCurve` from a basis curve ref, trim literals, the sense-agreement flag and the master representation literal.
pub fn TrimmedCurve::new(
  name : String,
  basis_curve : @step.Ref,
  trim_1 : String,
  trim_2 : String,
  sense_agreement : Bool,
  master_representation : String,
) -> TrimmedCurve {
  TrimmedCurve::{
    name,
    basis_curve,
    trim_1,
    trim_2,
    sense_agreement,
    master_representation,
  }
}

///|
pub impl @step.Entity for TrimmedCurve with fn to_step(self) {
  let basis_str = "#\{self.basis_curve.id.value}"
  let sense_str = bool_to_step(self.sense_agreement)

  //
  "TRIMMED_CURVE(\{step_str_or_dollar(self.name)},\{basis_str},\{self.trim_1},\{self.trim_2},\{sense_str},\{self.master_representation})"
}
