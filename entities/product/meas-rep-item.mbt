///|
// Represents a MEASURE_REPRESENTATION_ITEM entity.
// Example from MachineContactMedium.step:
//   MEASURE_REPRESENTATION_ITEM('density measure',POSITIVE_RATIO_MEASURE(7850.),#589)

///|
/// Value payload of a `MeasureRepresentationItem`: either a typed positive-ratio measure or a raw measure expression serialized verbatim.
pub(all) enum MeasureValueComponent {
  PositiveRatioMeasure(@units.PositiveRatioMeasure)
  Raw(String)
}

///|
/// STEP `MEASURE_REPRESENTATION_ITEM` entity: a representation item carrying one named measured value with its unit ref.
pub struct MeasureRepresentationItem {
  name : String
  value_component : MeasureValueComponent
  unit_component : @step.Ref
}

///|
/// Create a `MeasureRepresentationItem` from a name, the value component, and the unit ref.
pub fn MeasureRepresentationItem::new(
  name : String,
  value_component : MeasureValueComponent,
  unit_component : @step.Ref,
) -> MeasureRepresentationItem {
  MeasureRepresentationItem::{ name, value_component, unit_component, }
}

///|
pub impl @step.Entity for MeasureRepresentationItem with fn to_step(self) {
  let unit_str = "#\{self.unit_component.id.value}"
  let value_str = match self.value_component {
    PositiveRatioMeasure(m) => @step.Entity::to_step(m)
    Raw(s) => s
  }

  //
  "MEASURE_REPRESENTATION_ITEM(\{@step.step_str(self.name)},\{value_str},\{unit_str})"
}
