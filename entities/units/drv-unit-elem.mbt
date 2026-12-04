///|
// Represents a DERIVED_UNIT_ELEMENT entity.
// Example from MachineContactMedium.step:
//   DERIVED_UNIT_ELEMENT(#588,1.)

///|
/// DERIVED_UNIT_ELEMENT (ISO 10303-41): one factor of a DERIVED_UNIT; `unit` references the factor UNIT and `exponent` is its power (e.g. 1 for m, -2 for s^-2).
pub struct DerivedUnitElement {
  unit : @step.Ref
  exponent : Double
}

///|
/// Builds the DERIVED_UNIT_ELEMENT intent; `exponent` is formatted per STEP real rules (integral values print as "N.0").
pub fn DerivedUnitElement::new(
  unit : @step.Ref,
  exponent : Double,
) -> DerivedUnitElement {
  DerivedUnitElement::{ unit, exponent, }
}

///|
pub impl @step.Entity for DerivedUnitElement with fn to_step(self) {
  let unit_str = "#\{self.unit.id.value}"

  //
  "DERIVED_UNIT_ELEMENT(\{unit_str},\{@step.fmt_num(self.exponent)})"
}
