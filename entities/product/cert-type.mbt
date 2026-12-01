///|
// Represents a CERTIFICATION_TYPE entity.
// Example:
//   CERTIFICATION_TYPE('standard certification')

///|
/// STEP `CERTIFICATION_TYPE` entity: describes the kind of certification a certification is.
pub struct CertificationType {
  description : String
}

///|
/// Create a `CertificationType` from its description string.
pub fn CertificationType::new(description : String) -> CertificationType {
  CertificationType::{ description, }
}

///|
pub impl @step.Entity for CertificationType with fn to_step(self) {
  "CERTIFICATION_TYPE(\{@step.step_str(self.description)})"
}
