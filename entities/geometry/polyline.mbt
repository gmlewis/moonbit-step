///|
// Represents a POLYLINE entity.
// Example:
//   POLYLINE('name', (#10, #20, #30))

///|
/// STEP `POLYLINE` entity: a connected series of straight segments through the ordered Cartesian points in `points`.
pub struct Polyline {
  name : String
  points : Array[@step.Ref]
}

///|
/// Create a `Polyline` from an ordered list of point refs.
pub fn Polyline::new(name : String, points : Array[@step.Ref]) -> Polyline {
  Polyline::{ name, points, }
}

///|
pub impl @step.Entity for Polyline with fn to_step(self) {
  let pts_str = self.points.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "POLYLINE(\{@step.step_str(self.name)},(\{pts_str}))"
}
