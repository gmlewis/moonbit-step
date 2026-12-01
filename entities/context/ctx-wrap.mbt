///|
// Represents a STEP Part 21 complex entity instance wrapper.
//
// Example (from simple-box.step):
//   #187=(
//     GEOMETRIC_REPRESENTATION_CONTEXT(3)
//     GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT((#188))
//     GLOBAL_UNIT_ASSIGNED_CONTEXT((#194,#190,#189))
//     REPRESENTATION_CONTEXT('cube','TOP_LEVEL_ASSEMBLY_PART')
//   );
//
// We preserve the raw parenthesized body so it round-trips.

///|
/// STEP Part 21 complex entity instance wrapper storing the raw parenthesized body verbatim so it round-trips byte-for-byte, even for combinations this library cannot parse into parts.
pub struct CtxWrap {
  raw : String
}

///|
/// Creates the wrapper from the raw parenthesized body text; `raw` is emitted verbatim by to_step, so it must already be valid Part 21 syntax (the parenthesized body, without the leading `#id=`).
pub fn CtxWrap::new(raw : String) -> CtxWrap {
  CtxWrap::{ raw, }
}

///|
pub impl @step.Entity for CtxWrap with fn to_step(self) {
  self.raw
}
