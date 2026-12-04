///|
// Represents a CONNECTED_FACE_SET entity.
// Example:
//   CONNECTED_FACE_SET('name', (#10, #20))

///|
/// CONNECTED_FACE_SET (ISO 10303-42): a set of faces connected along shared edges, without the manifoldness requirements of a shell.
pub struct ConnectedFaceSet {
  name : String
  cfs_faces : Array[@step.Ref]
}

///|
/// Builds the CONNECTED_FACE_SET intent; `cfs_faces` are emitted as a STEP set of face refs.
pub fn ConnectedFaceSet::new(
  name : String,
  cfs_faces : Array[@step.Ref],
) -> ConnectedFaceSet {
  ConnectedFaceSet::{ name, cfs_faces, }
}

///|
pub impl @step.Entity for ConnectedFaceSet with fn to_step(self) {
  let faces_str = self.cfs_faces.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "CONNECTED_FACE_SET(\{@step.step_str(self.name)},(\{faces_str}))"
}
