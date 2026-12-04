///|
// Represents a LINE entity.

///|
/// STEP `LINE` entity: an unbounded line through the point `pnt` along the direction vector `dir`.
pub struct Line {
  name : String
  pnt : @step.Ref
  dir : @step.Ref
}

///|
/// Create a `Line` from a point ref and a direction (vector) ref.
pub fn Line::new(name : String, pnt : @step.Ref, dir : @step.Ref) -> Line {
  Line::{ name, pnt, dir, }
}

///|
pub impl @step.Entity for Line with fn to_step(self) {
  let pnt = "#\{self.pnt.id.value}"
  let dir = "#\{self.dir.id.value}"

  //
  "LINE(\{@step.step_str(self.name)},\{pnt},\{dir})"
}
