///|
/// Shared helpers for black-box tests that shell out to the repository's
/// MoonBit validation scripts.

///|
/// run_validator runs `moon run --quiet <pkg> -- <rest...>` and captures its
/// output. The test driver owns stdout, so a child writing to an inherited
/// stdout would corrupt its event protocol.
async fn run_validator(args : Array[String]) -> (Int32, String) {
  let cmd_args : Array[String] = ["run", "--quiet", args[0], "--"]
  for i in 1..<args.length() {
    cmd_args.push(args[i])
  }
  let (code, output) = @process.collect_output_merged("moon", cmd_args)
  (code, output.text())
}

///|
/// assert_validator_ok fails with the validator's captured output.
fn assert_validator_ok(code : Int32, output : String) -> Unit raise {
  if code != 0 {
    fail("scripts/validate-step exited with status \{code}:\n\{output}")
  }
}

///|
/// command_in_path reports whether `name` is present in any `$PATH` directory.
async fn command_in_path(name : String) -> Bool {
  let path = @env.get_env_var("PATH").unwrap_or("")
  for dir in path.split(":").collect() {
    let dir = dir.to_owned()
    if !dir.is_empty() && @fs.exists(dir + "/" + name) {
      return true
    }
  }
  false
}
