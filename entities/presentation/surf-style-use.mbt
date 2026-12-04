///|
// Represents a SURFACE_STYLE_USAGE entity.

///|
/// STEP `SURFACE_STYLE_USAGE` entity: binds a surface-side style to the side of the surface it applies to; `side` is an enumeration literal such as `.BOTH.`.
pub struct SurfaceStyleUsage {
  // STEP enumeration literal, e.g. ".BOTH.".
  side : String
  style : @step.Ref
}

///|
/// Create a `SurfaceStyleUsage` from the side enumeration literal (e.g. `.BOTH.`) and the surface-side style ref.
pub fn SurfaceStyleUsage::new(
  side : String,
  style : @step.Ref,
) -> SurfaceStyleUsage {
  SurfaceStyleUsage::{ side, style, }
}

///|
pub impl @step.Entity for SurfaceStyleUsage with fn to_step(self) {
  let style = "#\{self.style.id.value}"

  //
  "SURFACE_STYLE_USAGE(\{self.side},\{style})"
}
