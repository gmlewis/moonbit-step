///|
// Represents an APPLICATION_PROTOCOL_DEFINITION entity.
// Example from simple-box.step:
//   APPLICATION_PROTOCOL_DEFINITION('international standard','automotive_design',2010,#21)

///|
/// STEP `APPLICATION_PROTOCOL_DEFINITION` entity: declares the application protocol (e.g. automotive_design) and its year governing the file.
pub struct ApplicationProtocolDefinition {
  status : String
  application_interpreted_model_schema_name : String
  application_protocol_year : Int32
  application : @step.Ref
}

///|
/// Create an `ApplicationProtocolDefinition` from the status, schema name, protocol year, and the owning application-context ref.
pub fn ApplicationProtocolDefinition::new(
  status : String,
  application_interpreted_model_schema_name : String,
  application_protocol_year : Int32,
  application : @step.Ref,
) -> ApplicationProtocolDefinition {
  ApplicationProtocolDefinition::{
    status,
    application_interpreted_model_schema_name,
    application_protocol_year,
    application,
  }
}

///|
pub impl @step.Entity for ApplicationProtocolDefinition with fn to_step(self) {
  let year_str = Int32::to_string(self.application_protocol_year)
  let app_str = "#\{self.application.id.value}"

  //
  "APPLICATION_PROTOCOL_DEFINITION(\{step_str_or_dollar(self.status)},\{step_str_or_dollar(self.application_interpreted_model_schema_name)},\{year_str},\{app_str})"
}
