///|
// Represents a KINEMATIC_LINK entity.
// Example:
//   KINEMATIC_LINK('link name')

///|
/// KINEMATIC_LINK (ISO 10303-105): a rigid link in a kinematic mechanism.
pub struct KinematicLink {
  name : String
}

///|
/// Builds the KINEMATIC_LINK intent with the given link name.
pub fn KinematicLink::new(name : String) -> KinematicLink {
  KinematicLink::{ name, }
}

///|
pub impl @step.Entity for KinematicLink with fn to_step(self) {
  "KINEMATIC_LINK(\{@step.step_str(self.name)})"
}
