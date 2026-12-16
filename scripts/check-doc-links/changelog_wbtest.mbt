///|
/// Tests for the CHANGELOG.md release-hygiene rules.

///|
/// A changelog that satisfies every rule: one `## [Unreleased]` heading and a
/// release heading for each tag from v0.2.14 to v0.2.48.
fn healthy_changelog() -> String {
  "# Changelog\n" +
  "\n" +
  "## [Unreleased]\n" +
  "\n" +
  "### Changed\n" +
  "\n" +
  "- Something pending.\n" +
  "\n" +
  "## [v0.2.48] - 2026-12-15\n" +
  "\n" +
  "### Fixed\n" +
  "\n" +
  "- A fix.\n" +
  "\n" +
  "## [v0.2.14] - 2026-11-23\n" +
  "\n" +
  "### Added\n" +
  "\n" +
  "- The oldest section.\n"
}

///|
test "a clean changelog with every newer tag passes" {
  assert_eq(
    changelog_problems(Some(healthy_changelog()), ["v0.2.14", "v0.2.48"]),
    [],
  )
  // No tags at all (a shallow clone) keeps only the Unreleased rules in force.
  assert_eq(changelog_problems(Some(healthy_changelog()), []), [])
}

///|
test "a missing CHANGELOG.md fails" {
  assert_eq(changelog_problems(None, []), [
    "CHANGELOG.md: missing; add a Keep-a-Changelog file whose first heading is `## [Unreleased]`",
  ])
}

///|
test "a missing ## [Unreleased] heading fails" {
  let text = "# Changelog\n" +
    "\n" +
    "## [v0.2.48] - 2026-12-15\n" +
    "\n" +
    "### Fixed\n" +
    "\n" +
    "- A fix.\n"
  assert_eq(changelog_problems(Some(text), ["v0.2.48"]), [
    "CHANGELOG.md: no `## [Unreleased]` heading; unreleased changes go there first",
  ])
}

///|
test "a duplicate ## [Unreleased] heading fails" {
  let text = "# Changelog\n" +
    "\n" +
    "## [Unreleased]\n" +
    "\n" +
    "- One.\n" +
    "\n" +
    "## [Unreleased]\n" +
    "\n" +
    "- Two.\n" +
    "\n" +
    "## [v0.2.14] - 2026-11-23\n" +
    "\n" +
    "- Old.\n"
  assert_eq(changelog_problems(Some(text), ["v0.2.14"]), [
    "CHANGELOG.md: 2 `## [Unreleased]` headings; keep exactly one",
  ])
}

///|
test "a tag newer than the oldest heading needs a section" {
  // v0.2.29 is newer than the oldest heading (v0.2.14) but has no section.
  let text = "# Changelog\n" +
    "\n" +
    "## [Unreleased]\n" +
    "\n" +
    "## [v0.2.48] - 2026-12-15\n" +
    "\n" +
    "- A fix.\n" +
    "\n" +
    "## [v0.2.14] - 2026-11-23\n" +
    "\n" +
    "- Old.\n"
  assert_eq(changelog_problems(Some(text), ["v0.2.14", "v0.2.29", "v0.2.48"]), [
    "CHANGELOG.md: tag v0.2.29 has no `## [v0.2.29]` heading; it is newer than the oldest heading v0.2.14",
  ])
}

///|
test "tags older than the oldest heading predate the file" {
  let text = "# Changelog\n" +
    "\n" +
    "## [Unreleased]\n" +
    "\n" +
    "## [v0.2.48] - 2026-12-15\n" +
    "\n" +
    "- A fix.\n"
  // v0.2.14 and v0.2.20 are older than the oldest heading, so they are exempt.
  assert_eq(changelog_problems(Some(text), ["v0.2.14", "v0.2.20", "v0.2.48"]), [])
}

///|
test "a changelog with release headings missing entirely fails" {
  let text = "# Changelog\n\n## [Unreleased]\n\n- Pending.\n"
  assert_eq(changelog_problems(Some(text), ["v0.2.48"]), [
    "CHANGELOG.md: no `## [vX.Y.Z]` heading; add one section per tagged release (oldest tag: v0.2.48)",
  ])
}

///|
test "only ## [Unreleased] and ## [vX.Y.Z] count as headings" {
  let text = "# Changelog\n" +
    "\n" +
    "## [Unreleased]\n" +
    "\n" +
    "### Added\n" +
    "\n" +
    "## [v0.2.48] - 2026-12-15\n" +
    "\n" +
    "### Fixed\n" +
    "\n" +
    "#### Deeper\n" +
    "\n" +
    "## Not a release\n" +
    "\n" +
    "## [Unreleased changes]\n"
  let headings = changelog_headings(text)
  assert_eq(headings.length(), 2)
  assert_eq(changelog_problems(Some(text), ["v0.2.48"]), [])
}

///|
test "Semver parses only vX.Y.Z and orders numerically" {
  assert_true(Semver::parse("v0.2.48") is Some(_))
  assert_false(Semver::parse("0.2.48") is Some(_))
  assert_false(Semver::parse("v0.2") is Some(_))
  assert_false(Semver::parse("v0.2.x") is Some(_))
  assert_false(Semver::parse("Unreleased") is Some(_))
  let older = Semver::parse("v0.2.9").unwrap()
  let newer = Semver::parse("v0.2.48").unwrap()
  // Numeric order, not string order: "v0.2.9" < "v0.2.48".
  assert_eq(older.compare(newer), -1)
  assert_eq(newer.compare(older), 1)
  assert_eq(older.compare(older), 0)
  assert_eq(older.to_version_string(), "v0.2.9")
}
