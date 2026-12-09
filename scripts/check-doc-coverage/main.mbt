///|
/// Fail on public MoonBit declarations that lack `///` doc comments.
///
/// Usage: moon run scripts/check-doc-coverage [--all | file-or-dir ...]
async fn main {
  let code = coverage_main(@env.args()[1:].to_owned())
  @env.exit(code)
}
