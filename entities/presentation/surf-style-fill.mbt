///|
// Represents a SURFACE_STYLE_FILL_AREA entity.

///|
/// STEP `SURFACE_STYLE_FILL_AREA` entity: a surface side style that fills the surface area with a fill-area style.
pub struct SurfaceStyleFillArea {
  fill_area : @step.Ref
}

///|
/// Create a `SurfaceStyleFillArea` from the fill-area style ref.
pub fn SurfaceStyleFillArea::new(fill_area : @step.Ref) -> SurfaceStyleFillArea {
  SurfaceStyleFillArea::{ fill_area, }
}

///|
pub impl @step.Entity for SurfaceStyleFillArea with fn to_step(self) {
  let fa = "#\{self.fill_area.id.value}"

  //
  "SURFACE_STYLE_FILL_AREA(\{fa})"
}
