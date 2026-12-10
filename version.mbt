///|
/// `version` is on a line by itself so tools can automatically bump it.
let version = "0.2.34"

///|
/// Return the library version string, kept in sync with `moon.mod` by release tooling.
pub fn get_version() -> String {
  version
}
