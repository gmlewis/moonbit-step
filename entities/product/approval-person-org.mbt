///|
// Represents an APPROVAL_PERSON_ORGANIZATION entity.
// Example:
//   APPROVAL_PERSON_ORGANIZATION(#10, #20, #30)
// where #10 is PERSON/ORGANIZATION/PERSON_AND_ORGANIZATION,
// #20 is APPROVAL, and #30 is APPROVAL_ROLE.

///|
/// STEP `APPROVAL_PERSON_ORGANIZATION` entity: links the person or organization behind an approval to the role they filled.
pub struct ApprovalPersonOrganization {
  person_organization : @step.Ref
  approval : @step.Ref
  role : @step.Ref
}

///|
/// Create an `ApprovalPersonOrganization` from the person/organization ref, the approval ref, and the role ref.
pub fn ApprovalPersonOrganization::new(
  person_organization : @step.Ref,
  approval : @step.Ref,
  role : @step.Ref,
) -> ApprovalPersonOrganization {
  ApprovalPersonOrganization::{ person_organization, approval, role, }
}

///|
pub impl @step.Entity for ApprovalPersonOrganization with fn to_step(self) {
  let po_str = "#\{self.person_organization.id.value}"
  let approval_str = "#\{self.approval.id.value}"
  let role_str = "#\{self.role.id.value}"

  //
  "APPROVAL_PERSON_ORGANIZATION(\{po_str},\{approval_str},\{role_str})"
}
