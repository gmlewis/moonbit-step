///|
// Represents an APPROVAL_STATUS entity.
// Example:
//   APPROVAL_STATUS('approved')

///|
/// STEP `APPROVAL_STATUS` entity: names the outcome state of an approval (e.g. 'approved').
pub struct ApprovalStatus {
  name : String
}

///|
/// Create an `ApprovalStatus` from its name string.
pub fn ApprovalStatus::new(name : String) -> ApprovalStatus {
  ApprovalStatus::{ name, }
}

///|
pub impl @step.Entity for ApprovalStatus with fn to_step(self) {
  "APPROVAL_STATUS(\{@step.step_str(self.name)})"
}
