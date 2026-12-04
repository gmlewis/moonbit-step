///|
// Represents an ANNOTATION_OCCURRENCE entity.
// Example:
//   ANNOTATION_OCCURRENCE('name', (#10), #20)
// where #10 is a style assignment and #20 is the item.

///|
/// STEP `ANNOTATION_OCCURRENCE` entity: places styled annotation geometry for presentation, bundling the styles applied to the annotated item.
pub struct AnnotationOccurrence {
  name : String
  styles : Array[@step.Ref]
  item : @step.Ref
}

///|
/// Create an `AnnotationOccurrence` from a name, the style refs, and the annotated item ref.
pub fn AnnotationOccurrence::new(
  name : String,
  styles : Array[@step.Ref],
  item : @step.Ref,
) -> AnnotationOccurrence {
  AnnotationOccurrence::{ name, styles, item, }
}

///|
pub impl @step.Entity for AnnotationOccurrence with fn to_step(self) {
  let styles_str = self.styles.map(fn(r) { "#\{r.id.value}" }).join(",")
  let item_str = "#\{self.item.id.value}"

  //
  "ANNOTATION_OCCURRENCE(\{@step.step_str(self.name)},(\{styles_str}),\{item_str})"
}
