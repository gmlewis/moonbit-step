///|
// Represents a FILL_AREA_STYLE entity.

///|
/// STEP `FILL_AREA_STYLE` entity: a named fill style composed of fill-area-style elements (e.g. colour or hatching).
pub struct FillAreaStyle {
  name : String
  styles : Array[@step.Ref]
}

///|
/// Create a `FillAreaStyle` from a name and the fill-area-style element refs.
pub fn FillAreaStyle::new(
  name : String,
  styles : Array[@step.Ref],
) -> FillAreaStyle {
  FillAreaStyle::{ name, styles, }
}

///|
pub impl @step.Entity for FillAreaStyle with fn to_step(self) {
  let styles_str = self.styles.map(fn(r) { "#\{r.id.value}" }).join(",")

  //
  "FILL_AREA_STYLE(\{@step.step_str(self.name)},(\{styles_str}))"
}
