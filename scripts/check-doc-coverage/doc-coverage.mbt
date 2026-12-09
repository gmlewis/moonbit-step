// doc_coverage.mbt — fail on public MoonBit declarations that lack `///` docs.
//
// `moon doc` / `moon ide doc` render `///` comments into hover and
// autocomplete, so an undocumented public declaration is a developer-experience
// defect. `problems_in_text` is pure and unit-tested; `run` scans the repo.

///|
async fn kind_of(path : String) -> @fs.FileKind {
  @fs.kind(path) catch {
    _ => @fs.FileKind::Unknown
  }
}

///|
let skip_parts : Array[String] = [
  "_build", "target", ".mooncakes", ".git", "node_modules",
]

///|
fn is_word_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c.to_int() >= 0x80
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_char(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9')
}

///|
fn starts_with_keyword(rest : ArrayView[Char], kw : Array[Char]) -> Bool {
  if rest.length() < kw.length() {
    return false
  }
  for i in 0..<kw.length() {
    if rest[i] != kw[i] {
      return false
    }
  }
  if kw.length() < rest.length() && is_word_char(rest[kw.length()]) {
    return false
  }

  //
  true
}

///|
/// If `line` declares a public member, return its keyword.
fn declared_keyword(line : Array[Char]) -> String? {
  let is_pub_all = line.length() >= 9 &&
    line[0] == 'p' &&
    line[1] == 'u' &&
    line[2] == 'b' &&
    line[3] == '(' &&
    line[4] == 'a' &&
    line[5] == 'l' &&
    line[6] == 'l' &&
    line[7] == ')' &&
    line[8] == ' '
  let is_pub = !is_pub_all &&
    line.length() >= 4 &&
    line[0] == 'p' &&
    line[1] == 'u' &&
    line[2] == 'b' &&
    line[3] == ' '
  if !is_pub_all && !is_pub {
    return None
  }
  let start = if is_pub_all { 9 } else { 4 }
  let rest = line[start:]
  let keywords = ["fn", "struct", "enum", "suberror", "type", "trait"]
  for kw in keywords {
    if starts_with_keyword(rest, kw.iter().collect()) {
      return Some(kw)
    }
  }

  //
  None
}

///|
/// True when `line` is `pub(all) struct <Ident>`.
fn is_pub_all_struct(line : Array[Char]) -> Bool {
  if line.length() < 9 {
    return false
  }
  if !(line[0] == 'p' &&
    line[1] == 'u' &&
    line[2] == 'b' &&
    line[3] == '(' &&
    line[4] == 'a' &&
    line[5] == 'l' &&
    line[6] == 'l' &&
    line[7] == ')' &&
    line[8] == ' ') {
    return false
  }
  let rest = line[9:]
  let needle = "struct ".iter().collect()
  if rest.length() < needle.length() {
    return false
  }
  for i in 0..<needle.length() {
    if rest[i] != needle[i] {
      return false
    }
  }

  //
  rest.length() > needle.length() && is_ident_start(rest[needle.length()])
}

///|
/// True when `line` looks like a struct field declaration (`name : T`).
fn is_field(line : Array[Char]) -> Bool {
  let mut i = 0
  while i < line.length() && (line[i] == ' ' || line[i] == '\t') {
    i += 1
  }
  if i >= line.length() || !is_ident_start(line[i]) {
    return false
  }
  let mut j = i + 1
  while j < line.length() && is_ident_char(line[j]) {
    j += 1
  }
  while j < line.length() && (line[j] == ' ' || line[j] == '\t') {
    j += 1
  }

  //
  j < line.length() && line[j] == ':'
}

///|
fn is_doc_line(text : Array[Char]) -> Bool {
  if text.length() < 3 {
    return false
  }

  //
  text[0] == '/' && text[1] == '/' && text[2] == '/'
}

///|
fn trim_chars(chars : Array[Char]) -> Array[Char] {
  let mut start = 0
  let mut end = chars.length()
  while start < end && (chars[start] == ' ' || chars[start] == '\t') {
    start += 1
  }
  while end > start &&
        (
          chars[end - 1] == ' ' ||
          chars[end - 1] == '\t' ||
          chars[end - 1] == '\r'
        ) {
    end -= 1
  }

  //
  chars[start:end].to_owned()
}

///|
fn array_eq(a : Array[Char], b : Array[Char]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }

  //
  true
}

///|
/// True when the declaration at line index `index` has a `///` doc comment,
/// skipping blank lines, `///|` markers, and `#` attribute lines.
fn has_doc(lines : Array[Array[Char]], index : Int32) -> Bool {
  let mut j = index - 1
  while j >= 0 {
    let t = trim_chars(lines[j])
    if t.length() == 0 || array_eq(t, ['/', '/', '/', '|']) {
      j -= 1
      continue
    }
    if t[0] == '#' {
      j -= 1
      continue
    }
    return is_doc_line(t) && !array_eq(t, ['/', '/', '/', '|'])
  }

  //
  false
}

///|
/// Problems found in one MoonBit source file. Empty output means clean.
pub fn problems_in_text(
  text : String,
  check_fields~ : Bool = true,
) -> Array[String] {
  let problems : Array[String] = []
  let lines = text.split("\n").map(fn(l) { l.iter().collect() }).collect()
  let mut in_pub_all_struct = false
  for i, raw in lines {
    let line_no = i + 1
    if is_pub_all_struct(raw) {
      in_pub_all_struct = true
      if !has_doc(lines, i) {
        problems.push("line \{line_no}: undocumented public type")
      }
      continue
    }
    if in_pub_all_struct {
      let trimmed = trim_chars(raw)
      if trimmed.length() == 1 && trimmed[0] == '}' {
        in_pub_all_struct = false
        continue
      }
      if check_fields && is_field(raw) {
        if !is_doc_line(trim_chars(raw)) {
          if !has_doc(lines, i) {
            problems.push("line \{line_no}: undocumented pub(all) field")
          }
        }
      }
      continue
    }
    match declared_keyword(raw) {
      Some(_) =>
        if !has_doc(lines, i) {
          problems.push("line \{line_no}: undocumented public declaration")
        }
      None => ()
    }
  }

  //
  problems
}

///|
fn is_skipped_path(path : String) -> Bool {
  for part in skip_parts {
    if path.contains("/" + part + "/") || path.has_prefix(part + "/") {
      return true
    }
  }

  //
  false
}

///|
fn is_checkable_file(name : String) -> Bool {
  name.has_suffix(".mbt") &&
  !name.has_suffix("_test.mbt") &&

  //
  !name.has_suffix("_wbtest.mbt")
}

///|
async fn walk_mbt(dir : String, out : Array[String]) -> Unit {
  let entries = @fs.readdir(dir) catch { _ => return }
  for name in entries {
    if skip_parts.contains(name) {
      continue
    }
    let path = if dir == "" {
      name
    } else if dir == "." {
      name
    } else {
      "\{dir}/\{name}"
    }
    let kind = kind_of(path)
    match kind {
      @fs.FileKind::Directory => walk_mbt(path, out)
      _ => if is_checkable_file(name) { out.push(path) }
    }
  }
}

///|
/// Collect the `.mbt` files to check: either the given paths/directories, or
/// the whole repository rooted at `.` when `all` is set.
pub async fn collect_files(paths : Array[String], all~ : Bool) -> Array[String] {
  let out : Array[String] = []
  if all {
    walk_mbt(".", out)
  } else {
    for path in paths {
      let kind = kind_of(path)
      match kind {
        @fs.FileKind::Directory => walk_mbt(path, out)
        _ =>
          if is_checkable_file(path) && !is_skipped_path(path) {
            out.push(path)
          }
      }
    }
  }
  out.sort()
  out
}

///|
/// Run the checker. Returns the process exit code: 0 = clean, 1 = findings,
/// 2 = usage error (no paths and no `--all`, or nothing matched).
pub async fn coverage_main(args : Array[String]) -> Int32 {
  let mut all = false
  let paths : Array[String] = []
  for arg in args {
    if arg == "--all" {
      all = true
    } else {
      paths.push(arg)
    }
  }
  if !all && paths.is_empty() {
    println("usage: check_doc_coverage.mbtx [--all | <file-or-dir> ...]")
    println(
      "error: pass explicit .mbt paths (or --all); an unscoped gate is vacuous",
    )
    return 2
  }
  let files = collect_files(paths, all~)
  if files.is_empty() {
    println("error: no .mbt files matched the given paths")
    return 2
  }
  let findings : Array[String] = []
  for file in files {
    let text = @fs.read_file(file).text() catch { _ => continue }
    for problem in problems_in_text(text) {
      findings.push("\{file}:\{problem}")
    }
  }
  if findings.length() > 0 {
    for finding in findings {
      println("error: \{finding}")
    }
    println("doc coverage: \{findings.length()} problem(s)")
    return 1
  }
  println("doc coverage: OK (\{files.length()} file(s))")
  0
}
