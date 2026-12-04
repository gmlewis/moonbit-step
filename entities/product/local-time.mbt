///|
// Represents a LOCAL_TIME entity.
// Example:
//   LOCAL_TIME(12, 30, 0.0, #10)
// where #10 is a COORDINATED_UNIVERSAL_TIME_OFFSET.

///|
/// STEP `LOCAL_TIME` entity: a wall-clock time of day (hour and minute as integers, seconds as a real) tied to a time-zone offset.
pub struct LocalTime {
  hour_component : Int32
  minute_component : Int32
  second_component : Double
  zone : @step.Ref
}

///|
/// Create a `LocalTime` from hour and minute components, the second component in seconds (fractional allowed), and the time-zone ref.
pub fn LocalTime::new(
  hour_component : Int32,
  minute_component : Int32,
  second_component : Double,
  zone : @step.Ref,
) -> LocalTime {
  LocalTime::{ hour_component, minute_component, second_component, zone, }
}

///|
pub impl @step.Entity for LocalTime with fn to_step(self) {
  let zone_str = "#\{self.zone.id.value}"

  //
  "LOCAL_TIME(\{self.hour_component},\{self.minute_component},\{@step.fmt_num(self.second_component)},\{zone_str})"
}
