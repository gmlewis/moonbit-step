///|
/// Tests for the documentation-link checker.

///|
/// A document that quotes helpers which do exist.
fn shipped_doc() -> DocSource {
  DocSource::{
    path: "docs/example.md",
    text: "Run `moon run scripts/validate-step -- part.step` first.\n" +
    "Then `python3 scripts/csg_eval.py model-csg.step -o model.step`.\n",
  }
}

///|
async test "an existing helper passes" {
  assert_eq(quoted_commands(shipped_doc().text).length(), 2)
  assert_eq(problems_in([shipped_doc()], []), [])
}

///|
async test "a scripts/gone.py reference fails" {
  let doc = DocSource::{
    path: "docs/example.md",
    text: "# Notes\n\npython3 scripts/gone.py part.step\n",
  }
  assert_eq(problems_in([doc], []), [
    "docs/example.md:3: 'scripts/gone.py' does not exist",
  ])
}

///|
async test "a moon run scripts/gone reference fails" {
  let doc = DocSource::{
    path: "README.md",
    text: "moon run scripts/gone -- --all\n",
  }
  assert_eq(problems_in([doc], []), [
    "README.md:1: 'scripts/gone' does not exist",
  ])
}

///|
async test "an allow-list entry that is quoted passes" {
  let doc = DocSource::{
    path: ".claude/skills/other/SKILL.md",
    text: "python3 scripts/sibling_only.py\n",
  }
  let allowed : Array[AllowedCommand] = [
    {
      doc: ".claude/skills/other/SKILL.md",
      token: "scripts/sibling_only.py",
      reason: "the driver lives in the sibling checkout",
    },
  ]
  assert_eq(problems_in([doc], allowed), [])
}

///|
async test "a stale allow-list entry fails" {
  let allowed : Array[AllowedCommand] = [
    {
      doc: "docs/example.md",
      token: "scripts/gone.py",
      reason: "nothing quotes this any more",
    },
  ]
  assert_eq(problems_in([shipped_doc()], allowed), [
    "docs/example.md: allow-list entry 'scripts/gone.py' is stale; no document quotes it",
  ])
}

///|
async test "a bare file name and a glob are not helper invocations" {
  let doc = DocSource::{
    path: "tools/README.md",
    text: "Use scripts/measure_step_*.py, or a.py, or 12-example.py.\n",
  }
  assert_eq(quoted_commands(doc.text).length(), 0)
  assert_eq(problems_in([doc], []), [])
}

///|
test "test fixtures and the checker's own sources are not scanned" {
  // A committed fixture that names a missing helper must not fail the real run.
  assert_true(is_skipped_source("scripts/check-doc-links/doc-links_wbtest.mbt"))
  assert_true(is_skipped_source("components/motion/foo_test.mbt"))
  assert_true(is_skipped_source("scripts/check-doc-links/doc-links.mbt"))
  assert_true(is_skipped_source("scripts/build-gh-pages/main.mbt"))
  // Documentation-bearing sources stay in scope.
  assert_false(is_skipped_source("cad/load-font.mbt"))
  assert_false(is_skipped_source("scripts/validate-step/main.mbt"))
  assert_false(is_skipped_source("README.md"))
}

///|
test "unique_paths keeps the first occurrence of each path" {
  assert_eq(unique_paths(["a.md", "b.md", "a.md"]), ["a.md", "b.md"])
  assert_eq(unique_paths([]), [])
  assert_eq(unique_paths(["README.md"]), ["README.md"])
}

///|
async test "scan_files reads tracked and untracked-not-ignored paths" {
  let paths = scan_files("*.md")
  if paths.is_empty() {
    // No git (or no checkout): the check itself reports exit 2 in that case.
    return
  }
  assert_true(paths.contains("README.md"))
  // Ignored working directories never enter the scan.
  for path in paths {
    assert_false(path.has_prefix("devnotes/"))
    assert_false(path.has_prefix("_build/"))
    assert_false(path.has_prefix(".mooncakes/"))
  }
}
