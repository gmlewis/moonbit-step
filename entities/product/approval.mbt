///|
// Represents an APPROVAL entity.
// Example:
//   APPROVAL(#10, 'level')
// where #10 is an APPROVAL_STATUS.

///|
/// STEP `APPROVAL` entity: an approval of some kind, carrying its status and a level classifier.
pub struct Approval {
  status : @step.Ref
  level : String
}

///|
/// Create an `Approval` from the approval-status ref and the level string.
pub fn Approval::new(status : @step.Ref, level : String) -> Approval {
  Approval::{ status, level, }
}

///|
pub impl @step.Entity for Approval with fn to_step(self) {
  let status_str = "#\{self.status.id.value}"

  //
  "APPROVAL(\{status_str},\{@step.step_str(self.level)})"
}
