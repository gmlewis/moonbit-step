// doc-links.mbt — fail on documentation that quotes a helper this repository
// does not ship.
//
// Helpers moved from `scripts/*.py` to `scripts/<kebab-name>/` MoonBit
// packages, and the prose that quoted them drifted. `quoted_commands` is pure
// and unit-tested; `doc_links_main` scans the tracked Markdown and MoonBit
// sources and reports every quoted helper that does not resolve.

///|
/// How a document quotes a helper: either a `moon run` target or a file path.
enum HelperKind {
  MoonRun
  PythonFile
}

///|
/// One helper command quoted by a document.
struct QuotedCommand {
  /// 1-based line number in the document that quotes it.
  line : Int32
  /// Which rule matched.
  kind : HelperKind
  /// The quoted token, for example `scripts/validate-step`.
  token : String
}

///|
/// One document to scan.
struct DocSource {
  /// Repository-relative path, used in findings.
  path : String
  /// The whole document text.
  text : String
}

///|
/// A quoted helper this repository does not ship, with the reason the document
/// still quotes it. Keep this list tiny and justified: an entry that no
/// document quotes any more fails the check, so the list cannot rot.
struct AllowedCommand {
  /// Repository-relative path of the document that quotes it.
  doc : String
  /// The quoted token, exactly as scanned.
  token : String
  /// Why the reference is legitimate even though the helper is not here.
  reason : String
}

///|
/// Quoted helpers that live outside this repository, with the reason.
let allow_list : Array[AllowedCommand] = [
  {
    doc: "cad/load-font.mbt",
    token: "scripts/compress-all-fonts.py",
    reason: "the font generator lives in the sibling gmlewis/fonts repository",
  },
]

///|
/// MoonBit sources whose quoted paths name the sibling repositories on purpose.
let skipped_source_prefixes : Array[String] = [
  "scripts/build-gh-pages/", "scripts/check-doc-links/",
]

///|
/// True when a MoonBit source is deliberately excluded from the scan.
///
/// Test files are excluded because a fixture that names a missing helper is
/// the point of the test; this checker's own package is excluded because it
/// carries the allow-list and the example tokens that feed those tests. The
/// `build-gh-pages` fixtures fabricate sibling-repository files on purpose.
fn is_skipped_source(path : String) -> Bool {
  path.has_suffix("_test.mbt") ||
  path.has_suffix("_wbtest.mbt") ||
  skipped_source_prefixes.any(fn(prefix) { path.has_prefix(prefix) })
}

///|
let moon_run_prefix : String = "moon run "

///|
let scripts_prefix : String = "scripts/"

///|
/// Characters that may appear in a quoted repository-relative path.
fn token_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '.' ||
  c == '/' ||
  c == '-'
}

///|
fn is_alnum(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
/// True when `pattern` occurs in `line` starting at `start`.
fn matches_at(line : Array[Char], start : Int32, pattern : String) -> Bool {
  let pat = pattern.iter().collect()
  if start + pat.length() > line.length() {
    return false
  }
  for i in 0..<pat.length() {
    if line[start + i] != pat[i] {
      return false
    }
  }

  //
  true
}

///|
/// Index just past the run of path characters that starts at `start`.
fn scan_token(line : Array[Char], start : Int32) -> Int32 {
  let mut end = start
  while end < line.length() && token_char(line[end]) {
    end = end + 1
  }
  end
}

///|
/// Every helper invocation quoted by one line of a document.
fn quoted_commands_in_line(
  number : Int32,
  text : String,
) -> Array[QuotedCommand] {
  let line : Array[Char] = text.iter().collect()
  let out : Array[QuotedCommand] = []
  let mut i = 0
  while i < line.length() {
    if matches_at(line, i, moon_run_prefix) {
      let prefix_end = i + moon_run_prefix.length()
      if matches_at(line, prefix_end, scripts_prefix) {
        let name_start = prefix_end + scripts_prefix.length()
        let name_end = scan_token(line, name_start)
        if name_end > name_start && is_alnum(line[name_start]) {
          out.push(QuotedCommand::{
            line: number,
            kind: MoonRun,
            token: String::from_array(line[prefix_end:name_end]),
          })
          i = name_end
          continue
        }
      }
    } else if matches_at(line, i, scripts_prefix) {
      let name_start = i + scripts_prefix.length()
      let name_end = scan_token(line, name_start)
      let token = String::from_array(line[i:name_end])
      if token.has_suffix(".py") {
        out.push(QuotedCommand::{ line: number, kind: PythonFile, token, })
        i = name_end
        continue
      }
    }
    i = i + 1
  }

  //
  out
}

///|
/// Every helper invocation quoted anywhere in a document.
fn quoted_commands(text : String) -> Array[QuotedCommand] {
  let out : Array[QuotedCommand] = []
  for i, line in text.split("\n").to_array() {
    for command in quoted_commands_in_line(i + 1, line.to_owned()) {
      out.push(command)
    }
  }

  //
  out
}

///|
async fn is_regular_file(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => return false }
  kind == @fs.FileKind::Regular
}

///|
/// A quoted `moon run` target resolves when it names a package.
async fn package_exists(dir : String) -> Bool {
  is_regular_file(dir + "/main.mbt") || is_regular_file(dir + "/moon.pkg")
}

///|
async fn resolves(kind : HelperKind, token : String) -> Bool {
  match kind {
    MoonRun => package_exists(token)
    PythonFile => is_regular_file(token)
  }
}

///|
fn allow_key(doc : String, token : String) -> String {
  doc + "\u{0}" + token
}

///|
/// Findings for a set of documents and an allow-list. Empty output means clean.
async fn problems_in(
  docs : Array[DocSource],
  allowed : Array[AllowedCommand],
) -> Array[String] {
  let problems : Array[String] = []
  let used : Array[String] = []
  for doc in docs {
    for command in quoted_commands(doc.text) {
      if allowed.any(fn(entry) {
          entry.doc == doc.path && entry.token == command.token
        }) {
        used.push(allow_key(doc.path, command.token))
        continue
      }
      if !resolves(command.kind, command.token) {
        problems.push(
          "\{doc.path}:\{command.line}: '\{command.token}' does not exist",
        )
      }
    }
  }
  for entry in allowed {
    if entry.reason.trim() == "" {
      problems.push(
        "\{entry.doc}: allow-list entry '\{entry.token}' needs a reason; it keeps the list justified",
      )
    }
    if !used.contains(allow_key(entry.doc, entry.token)) {
      problems.push(
        "\{entry.doc}: allow-list entry '\{entry.token}' is stale; no document quotes it",
      )
    }
  }

  //
  problems
}

///|
/// Paths git reports for `pattern`: tracked files plus untracked files that are
/// not ignored, so a run before you commit still checks the documentation you
/// just edited. Empty when git is unavailable.
async fn scan_files(pattern : String) -> Array[String] {
  let (code, data) = @process.collect_stdout("git", [
    "ls-files", "--cached", "--others", "--exclude-standard", pattern,
  ]) catch {
    _ => return []
  }
  if code != 0 {
    return []
  }
  let stdout = data.text() catch { _ => return [] }

  //
  unique_paths(
    stdout
    .split("\n")
    .map(fn(line) { line.to_owned() })
    .filter(fn(line) { line != "" })
    .collect(),
  )
}

///|
/// `paths` without duplicates, keeping the first occurrence. A path can be
/// reported twice when it is staged with intent-to-add.
fn unique_paths(paths : Array[String]) -> Array[String] {
  let seen : Map[String, Unit] = Map([])
  let out : Array[String] = []
  for path in paths {
    if seen.contains(path) {
      continue
    }
    seen.set(path, ())
    out.push(path)
  }

  //
  out
}

///|
/// Every tracked document the check reads: all Markdown, plus every MoonBit
/// source whose help text and comments quote helpers the same way.
async fn doc_sources() -> Array[DocSource] {
  let out : Array[DocSource] = []
  // Identical documents are checked once: `README.mbt.md` is a symlink to
  // `README.md`, so a finding in it would otherwise be reported twice.
  let seen : Map[String, Unit] = Map([])
  for path in scan_files("*.md") {
    let text = @fs.read_file(path).text() catch { _ => continue }
    if seen.contains(text) {
      continue
    }
    seen.set(text, ())
    out.push(DocSource::{ path, text, })
  }
  for path in scan_files("*.mbt") {
    if is_skipped_source(path) {
      continue
    }
    let text = @fs.read_file(path).text() catch { _ => continue }
    out.push(DocSource::{ path, text, })
  }

  //
  out
}

///|
/// The help text printed by `moon run scripts/check-doc-links -- --help`.
fn usage_text() -> String {
  "Usage: moon run scripts/check-doc-links\n\n" +
  "Fails when a document quotes a `scripts/<name>.py` file or a\n" +
  "`moon run scripts/<pkg>` target that this repository does not ship.\n" +
  "Scans every Markdown file and every MoonBit source: tracked files and\n" +
  "untracked files that are not ignored, so a run before you commit checks\n" +
  "your edits.\n" +
  "Test files (`*_test.mbt`, `*_wbtest.mbt`), this checker's own package,\n" +
  "and `scripts/build-gh-pages` are skipped: their fixtures name paths\n" +
  "that do not exist on purpose.\n\n" +
  "Also checks CHANGELOG.md: the file must exist, carry exactly one\n" +
  "`## [Unreleased]` heading, and give every `v0.2.*` tag newer than its\n" +
  "oldest release heading a `## [vX.Y.Z]` section."
}

///|
/// Run the checker. Returns the process exit code: 0 = clean, 1 = findings,
/// 2 = usage error (unknown option, or no tracked documents found).
async fn doc_links_main(args : Array[String]) -> Int32 {
  for arg in args {
    if arg == "--help" || arg == "-h" {
      println(usage_text())
      return 0
    }
    println("error: unknown option: \{arg}")
    println(usage_text())
    return 2
  }
  let docs = doc_sources()
  if docs.is_empty() {
    println(
      "error: no tracked Markdown or MoonBit files found; run me from the repository root",
    )
    return 2
  }
  let problems = problems_in(docs, allow_list)
  // Release hygiene rides along: the changelog must exist, keep one
  // `## [Unreleased]` heading, and head every newer tag.
  for problem in changelog_problems(read_changelog(), tracked_tags()) {
    problems.push(problem)
  }
  if problems.length() > 0 {
    for problem in problems {
      println("error: \{problem}")
    }
    println("doc links: \{problems.length()} problem(s)")
    return 1
  }
  println("doc links: OK (\{docs.length()} file(s))")
  0
}
