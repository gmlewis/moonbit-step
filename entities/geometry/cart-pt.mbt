///|
// Represents a CARTESIAN_POINT entity.
// Note the direct mapping of properties from the TS class.

///|
/// STEP `CARTESIAN_POINT` entity: a location in 2D or 3D cartesian space; coordinates are in model units.
pub struct CartesianPoint {
  name : String
  coordinates : Array[Double]
}

///|
/// Create a `CartesianPoint` from an array of coordinates (2 for a 2D point, 3 for a 3D point), in model units.
pub fn CartesianPoint::new(
  name : String,
  coordinates : Array[Double],
) -> CartesianPoint {
  CartesianPoint::{ name, coordinates, }
}

///|
// Implement the core trait.
pub impl @step.Entity for CartesianPoint with fn to_step(self) {
  let coords_str = self.coordinates.map(@step.fmt_num).join(",")
  "CARTESIAN_POINT(\{@step.step_str(self.name)},(\{coords_str}))"
}

///|
/// CartesianPoint::coordinates_view returns the point's coordinates.
pub fn CartesianPoint::coordinates_view(self : CartesianPoint) -> Array[Double] {
  self.coordinates
}
