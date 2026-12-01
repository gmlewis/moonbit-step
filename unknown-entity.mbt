///|
// Placeholder type used when the referenced entity type is not modeled yet.
// (Previously used as `Ref[T]`'s type parameter; kept for compatibility and clarity.)

///|
/// Placeholder type for a STEP entity whose type is not modeled yet.
///
/// Carries no data; it only marks "some entity exists here" where a typed
/// representation is unavailable. Unlike `RawEntity` it does not
/// round-trip the entity's content.
pub struct UnknownEntity {}

///|
// Ensure the struct is constructed at least once (keeps `moon info` warning-free).
pub let unknown_entity_witness : UnknownEntity = UnknownEntity::{ }
