///|
// Represents a SURFACE_SIDE_STYLE entity.

///|
/// STEP `SURFACE_SIDE_STYLE` entity: the style for one side of a surface, composed of surface-side-style elements.
pub struct SurfaceSideStyle {
  name : String
  styles : Array[@step.Ref]
}

///|
/// Create a `SurfaceSideStyle` from a name and the style refs.
pub fn SurfaceSideStyle::new(
  name : String,
  styles : Array[@step.Ref],
) -> SurfaceSideStyle {
  SurfaceSideStyle::{ name, styles, }
}

///|
pub impl @step.Entity for SurfaceSideStyle with fn to_step(self) {
  let styles_str = self.styles.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "SURFACE_SIDE_STYLE(\{@step.step_str(self.name)},(\{styles_str}))"
}
