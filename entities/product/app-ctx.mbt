///|
// Represents an APPLICATION_CONTEXT entity.
// Example from simple-box.step:
//   APPLICATION_CONTEXT('core data for automotive mechanical design processes')

///|
/// STEP `APPLICATION_CONTEXT` entity: names the application context (e.g. the standard a model was authored under).
pub struct ApplicationContext {
  application : String
}

///|
/// Create an `ApplicationContext` from the application identifier string.
pub fn ApplicationContext::new(application : String) -> ApplicationContext {
  ApplicationContext::{ application, }
}

///|
pub impl @step.Entity for ApplicationContext with fn to_step(self) {
  "APPLICATION_CONTEXT(\{step_str_or_dollar(self.application)})"
}
