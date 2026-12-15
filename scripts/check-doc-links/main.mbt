///|
/// Fail when a document quotes a helper that this repository does not ship.
///
/// Usage: `moon run scripts/check-doc-links`
///
/// Scans every tracked Markdown file and every tracked MoonBit source. A quoted
/// `scripts/<name>.py` must exist, and `moon run scripts/<pkg>` must name a
/// package (it has a `main.mbt` or a `moon.pkg`). Anything genuinely outside
/// this repository is listed in the package's allow-list with a reason, and an
/// allow-list entry that no document quotes any more fails too.
///
/// `scripts/build-gh-pages` is skipped: its fixtures fabricate sibling
/// repository files on purpose.
async fn main {
  let code = doc_links_main(@env.args()[1:].to_owned())
  @env.exit(code)
}
