///|
// Represents a REPRESENTATION_CONTEXT entity.

///|
/// REPRESENTATION_CONTEXT (ISO 10303-41): names the context a representation is defined in; `context_identifier` and `context_type` are STEP strings such as 'cube' and 'TOP_LEVEL_ASSEMBLY_PART'.
pub struct RepresentationContext {
  context_identifier : String
  context_type : String
}

///|
/// Builds the REPRESENTATION_CONTEXT intent from its identifier and type strings.
pub fn RepresentationContext::new(
  context_identifier : String,
  context_type : String,
) -> RepresentationContext {
  RepresentationContext::{ context_identifier, context_type, }
}

///|
pub impl @step.Entity for RepresentationContext with fn to_step(self) {
  "REPRESENTATION_CONTEXT(\{@step.step_str(self.context_identifier)},\{@step.step_str(self.context_type)})"
}
