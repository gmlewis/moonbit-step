// changelog.mbt — release hygiene: CHANGELOG.md keeps a heading for every
// release tag this repository publishes.
//
// The rules are pure and whitebox-tested: exactly one `## [Unreleased]`
// heading, and a `## [vX.Y.Z]` heading for every `v0.2.*` tag newer than the
// oldest release heading. Tags come from git; the document is read here.

///|
/// A `v<major>.<minor>.<patch>` release version, parsed so headings and tags
/// can be ordered without relying on git's sort order.
struct Semver {
  major : Int32
  minor : Int32
  patch : Int32
}

///|
/// Semver::parse reads the `vX.Y.Z` form this repository tags and heads its
/// releases with, returning None for anything else.
fn Semver::parse(text : String) -> Semver? {
  if !text.has_prefix("v") {
    return None
  }
  let parts = text[1:].split(".").to_array()
  if parts.length() != 3 {
    return None
  }
  match
    (
      parse_uint(parts[0].to_owned()),
      parse_uint(parts[1].to_owned()),
      parse_uint(parts[2].to_owned()),
    ) {
    (Some(major), Some(minor), Some(patch)) =>
      Some(Semver::{ major, minor, patch, })
    _ => None
  }
}

///|
/// Semver::compare orders two versions: -1 when `self` is older, 0 when they
/// are equal, 1 when `self` is newer.
fn Semver::compare(self : Semver, other : Semver) -> Int32 {
  let keys = [
    (self.major, other.major),
    (self.minor, other.minor),
    (self.patch, other.patch),
  ]
  for key in keys {
    let (mine, theirs) = key
    if mine < theirs {
      return -1
    }
    if mine > theirs {
      return 1
    }
  }

  //
  0
}

///|
/// Semver::to_version_string renders the tag form back, for findings.
fn Semver::to_version_string(self : Semver) -> String {
  "v\{self.major}.\{self.minor}.\{self.patch}"
}

///|
/// parse_uint reads a plain decimal number, returning None for an empty or
/// non-numeric field such as the date part of a heading.
fn parse_uint(text : String) -> Int32? {
  if text == "" {
    return None
  }
  let mut value = 0
  for c in text.iter() {
    if c < '0' || c > '9' {
      return None
    }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }

  //
  Some(value)
}

///|
/// A `##` heading of CHANGELOG.md that carries a Keep-a-Changelog marker.
enum ChangelogHeading {
  Unreleased
  Release(Semver)
}

///|
/// heading_of reads one line as a changelog heading.
///
/// Only `## [Unreleased]` and `## [vX.Y.Z]` (optionally followed by
/// ` - YYYY-MM-DD`) count; `### Added` subsections and ordinary prose do not.
fn heading_of(line : String) -> ChangelogHeading? {
  let marker = "## ["
  if !line.has_prefix(marker) {
    return None
  }
  match line.find("]") {
    Some(end) =>
      if end <= marker.length() {
        None
      } else {
        let name = line[marker.length():end].to_owned()
        if name == "Unreleased" {
          Some(Unreleased)
        } else {
          Semver::parse(name).map(fn(version) { Release(version) })
        }
      }
    None => None
  }
}

///|
/// changelog_headings reads every release and unreleased heading, in file
/// order.
fn changelog_headings(text : String) -> Array[ChangelogHeading] {
  let out : Array[ChangelogHeading] = []
  for line in text.split("\n").to_array() {
    match heading_of(line.to_owned()) {
      Some(heading) => out.push(heading)
      None => ()
    }
  }

  //
  out
}

///|
/// changelog_problems reports what is wrong with CHANGELOG.md.
///
/// `changelog` is None when the file is missing, and `tags` is every `v0.2.*`
/// tag git knows about. An empty result means the file is releasable: one
/// `## [Unreleased]` heading, and a `## [vX.Y.Z]` heading for every tag newer
/// than the oldest release heading (older tags predate the file).
fn changelog_problems(
  changelog : String?,
  tags : Array[String],
) -> Array[String] {
  let problems : Array[String] = []
  let text = match changelog {
    Some(text) => text
    None => {
      problems.push(
        "CHANGELOG.md: missing; add a Keep-a-Changelog file whose first heading is `## [Unreleased]`",
      )
      return problems
    }
  }
  let headings = changelog_headings(text)
  let unreleased = headings
    .filter(fn(heading) {
      match heading {
        Unreleased => true
        Release(_) => false
      }
    })
    .length()
  if unreleased == 0 {
    problems.push(
      "CHANGELOG.md: no `## [Unreleased]` heading; unreleased changes go there first",
    )
  } else if unreleased > 1 {
    problems.push(
      "CHANGELOG.md: \{unreleased} `## [Unreleased]` headings; keep exactly one",
    )
  }
  let released : Array[Semver] = []
  for heading in headings {
    match heading {
      Release(version) => released.push(version)
      Unreleased => ()
    }
  }
  let mut oldest : Semver? = None
  for version in released {
    oldest = match oldest {
      None => Some(version)
      Some(current) =>
        Some(if version.compare(current) < 0 { version } else { current })
    }
  }
  match oldest {
    None =>
      if tags.length() > 0 {
        problems.push(
          "CHANGELOG.md: no `## [vX.Y.Z]` heading; add one section per tagged release (oldest tag: \{tags[0]})",
        )
      }
    Some(base) =>
      for tag in tags {
        match Semver::parse(tag) {
          None => ()
          Some(version) =>
            if version.compare(base) > 0 &&
              !released.any(fn(heading) { heading.compare(version) == 0 }) {
              problems.push(
                "CHANGELOG.md: tag \{tag} has no `## [\{tag}]` heading; it is newer than the oldest heading \{base.to_version_string()}",
              )
            }
        }
      }
  }

  //
  problems
}

///|
/// tracked_tags is every `v0.2.*` tag git reports. Empty when git is
/// unavailable, which leaves only the `## [Unreleased]` rules in force.
async fn tracked_tags() -> Array[String] {
  let (code, data) = @process.collect_stdout("git", ["tag", "--list", "v0.2.*"]) catch {
    _ => return []
  }
  if code != 0 {
    return []
  }
  let stdout = data.text() catch { _ => return [] }

  //
  stdout
  .split("\n")
  .map(fn(line) { line.to_owned() })
  .filter(fn(line) { line != "" })
  .collect()
}

///|
/// read_changelog is the document text, or None when the file is missing (the
/// check then reports the missing file).
async fn read_changelog() -> String? {
  let exists = is_regular_file("CHANGELOG.md") catch { _ => false }
  if !exists {
    return None
  }

  //
  let text = @fs.read_file("CHANGELOG.md").text() catch { _ => return None }

  //
  Some(text)
}
