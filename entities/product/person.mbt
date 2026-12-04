///|
// Represents a PERSON entity.
// Example:
//   PERSON('id', 'last', 'first', ('middle'), ('prefix'), ('suffix'))

///|
/// STEP `PERSON` entity: a person identified by id, last and first name, with lists of middle names and title prefixes/suffixes.
pub struct Person {
  id : String
  last_name : String
  first_name : String
  middle_names : Array[String]
  prefix_titles : Array[String]
  suffix_titles : Array[String]
}

///|
/// Create a `Person` from an id, last and first names, and lists of middle names and prefix/suffix titles; the lists serialize as parenthesized SEQP lists.
pub fn Person::new(
  id : String,
  last_name : String,
  first_name : String,
  middle_names : Array[String],
  prefix_titles : Array[String],
  suffix_titles : Array[String],
) -> Person {
  Person::{
    id,
    last_name,
    first_name,
    middle_names,
    prefix_titles,
    suffix_titles,
  }
}

///|
pub impl @step.Entity for Person with fn to_step(self) {
  let middles = "(" + self.middle_names.map(@step.step_str).join(",") + ")"
  let prefixes = "(" + self.prefix_titles.map(@step.step_str).join(",") + ")"
  let suffixes = "(" + self.suffix_titles.map(@step.step_str).join(",") + ")"

  //
  "PERSON(\{@step.step_str(self.id)},\{@step.step_str(self.last_name)},\{@step.step_str(self.first_name)},\{middles},\{prefixes},\{suffixes})"
}
