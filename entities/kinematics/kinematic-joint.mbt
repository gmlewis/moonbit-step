///|
// Represents a KINEMATIC_JOINT entity.
// Example:
//   KINEMATIC_JOINT('name', #10, #20)
// where #10 and #20 are KINEMATIC_LINKs.

///|
/// KINEMATIC_JOINT (ISO 10303-105): a joint connecting two links of a kinematic mechanism; `first_link` and `second_link` reference KINEMATIC_LINK entities.
pub struct KinematicJoint {
  name : String
  first_link : @step.Ref
  second_link : @step.Ref
}

///|
/// Builds the KINEMATIC_JOINT intent; both refs must reference KINEMATIC_LINK entities.
pub fn KinematicJoint::new(
  name : String,
  first_link : @step.Ref,
  second_link : @step.Ref,
) -> KinematicJoint {
  KinematicJoint::{ name, first_link, second_link, }
}

///|
pub impl @step.Entity for KinematicJoint with fn to_step(self) {
  let l1 = "#\{self.first_link.id.value}"
  let l2 = "#\{self.second_link.id.value}"

  //
  "KINEMATIC_JOINT(\{@step.step_str(self.name)},\{l1},\{l2})"
}
