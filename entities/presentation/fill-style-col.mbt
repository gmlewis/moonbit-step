///|
// Represents a FILL_AREA_STYLE_COLOUR entity.
// The ISO 10303-21 keyword is fixed by the standard; internal names use American spelling.

///|
/// STEP `FILL_AREA_STYLE_COLOUR` entity: a fill-area-style element that fills with a single color.
pub struct FillAreaStyleColor {
  name : String
  color : @step.Ref
}

///|
/// Create a `FillAreaStyleColor` from a name and the color ref.
pub fn FillAreaStyleColor::new(
  name : String,
  color : @step.Ref,
) -> FillAreaStyleColor {
  FillAreaStyleColor::{ name, color, }
}

///|
pub impl @step.Entity for FillAreaStyleColor with fn to_step(self) {
  let c = "#\{self.color.id.value}"

  //
  "FILL_AREA_STYLE_COLOUR(\{@step.step_str(self.name)},\{c})"
}
