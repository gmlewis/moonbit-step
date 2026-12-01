///|
// Represents an APPROVAL_ROLE entity.
// Example:
//   APPROVAL_ROLE('role')

///|
/// STEP `APPROVAL_ROLE` entity: names the role held in an approval (e.g. designer, checker).
pub struct ApprovalRole {
  role : String
}

///|
/// Create an `ApprovalRole` from its role name string.
pub fn ApprovalRole::new(role : String) -> ApprovalRole {
  ApprovalRole::{ role, }
}

///|
pub impl @step.Entity for ApprovalRole with fn to_step(self) {
  "APPROVAL_ROLE(\{@step.step_str(self.role)})"
}
