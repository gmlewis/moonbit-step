///|
/// Tests for the doc-coverage checker.

///|
test "documented declarations pass" {
  let good = "///|\n/// Does a thing.\npub fn f() -> Int32 { 1 }\n"
  assert_eq(problems_in_text(good), [])
}

///|
test "undocumented public fn is flagged" {
  let bad = "///|\npub fn g() -> Int32 { 2 }\n"
  assert_true(problems_in_text(bad).length() > 0)
}

///|
test "pub(all) struct with documented fields passes" {
  let good = "///|\n/// A value.\npub(all) struct S {\n  /// The x.\n  x : Int32\n}\n"
  assert_eq(problems_in_text(good), [])
}

///|
test "pub(all) struct with undocumented field is flagged" {
  let bad = "///|\n/// A value.\npub(all) struct S {\n  x : Int32\n}\n"
  let problems = problems_in_text(bad)
  assert_true(problems.iter().any(fn(p) { p.contains("pub(all) field") }))
}

///|
test "attribute lines between doc and declaration are allowed" {
  let good = "///|\n/// Doc.\n#derive(Eq)\npub(all) struct T {\n  /// The y.\n  y : Int32\n}\n"
  assert_eq(problems_in_text(good), [])
}

///|
test "test functions are not checked" {
  let text = "test \"undocumented\" {\n  assert_eq(1, 1)\n}\n"
  assert_eq(problems_in_text(text), [])
}

///|
test "non-pub functions are not checked" {
  let text = "fn helper() -> Int32 { 1 }\n"
  assert_eq(problems_in_text(text), [])
}

///|
test "enum, suberror, trait and type declarations need docs" {
  for
    decl in [
      "pub enum E {", "pub suberror F {", "pub trait G {", "pub type H = Int32",
      "pub struct I {",
    ] {
    assert_true(problems_in_text(decl + "\n").length() > 0)
  }
}
