///|
/// Open a STEP file in SolidCraft and restore its mate-connector joint origins.
///
/// `Component::write_step` writes a sibling `<step>.connectors.tsv` sidecar when
/// `STEP_CONNECTOR_SIDECAR` is set. This helper opens the STEP through the
/// SolidCraft GUI helper (when the helper's control port answers) and adds one
/// named `joint.origin` per sidecar row, so every named mate connector is visible
/// by default. When the helper is unavailable it falls back to `open -a SolidCraft`
/// and the sidecar is left for a later inspection.
///
/// Usage:
///   moon run scripts/open_with_connectors -- <file.step> [--app SolidCraft]
///
/// Environment:
///   SOLIDCRAFT_HELPER  override the SolidCraft GUI helper path.

///|
fn expand_tilde(path : String, home : String) -> String {
  if path == "~" {
    home
  } else if path.has_prefix("~/") {
    home + path.unsafe_substring(start=1, end=path.length())
  } else {
    path
  }
}

///|
fn dirname_path(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    path.unsafe_substring(start=0, end=last_slash)
  }
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn build_connector_payload(line : String, component : String) -> String? {
  let trimmed = line.trim_end().to_owned()
  if trimmed == "" || trimmed.has_prefix("#") {
    return None
  }
  let cols : Array[String] = Array()
  for c in trimmed.split("\t") {
    cols.push(c.to_owned())
  }
  if cols.length() < 10 {
    return None
  }
  let nums : Array[Double] = Array()
  for idx in 1..<10 {
    let v = @string.parse_double(cols[idx].trim().to_owned()) catch {
      _ => return None
    }
    nums.push(v)
  }
  let name = json_escape("connector/" + cols[0])
  let occ = json_escape(component)
  Some(
    "{\"name\": \"\{name}\", \"occurrence\": \"\{occ}\", \"point\": [\{nums[0]}, \{nums[1]}, \{nums[2]}], \"z\": [\{nums[3]}, \{nums[4]}, \{nums[5]}], \"x\": [\{nums[6]}, \{nums[7]}, \{nums[8]}]}",
  )
}

///|
fn parse_component_from_output(stdout : String) -> (String?, String) {
  let lines : Array[String] = Array()
  for l in stdout.trim().to_owned().split("\n") {
    let t = l.trim().to_owned()
    if t != "" {
      lines.push(t)
    }
  }
  if lines.is_empty() {
    return (None, "the helper returned no component")
  }
  let last = lines[lines.length() - 1]
  try {
    let j = @json.parse(last)
    match j {
      Object(m) =>
        match m.get("component") {
          Some(String(comp)) => return (Some(comp), "")
          _ => return (None, "")
        }
      _ => ()
    }
  } catch {
    _ => ()
  }
  let start = if lines.length() > 3 { lines.length() - 3 } else { 0 }
  let tail : Array[String] = Array()
  for i in start..<lines.length() {
    tail.push(lines[i])
  }
  (None, tail.join("\n"))
}

///|
async fn which_tool(name : String) -> String? {
  let (code, stdout) = @process.collect_stdout("which", [name]) catch {
    _ => return None
  }
  if code == 0 {
    let trimmed = (stdout.text() catch { _ => "" }).trim().to_owned()
    if trimmed != "" {
      return Some(trimmed)
    }
  }
  None
}

///|
async fn resolve_abs_path(p : String) -> String {
  if p.has_prefix("/") {
    return p
  }
  let (code, stdout) = @process.collect_stdout("pwd", []) catch {
    _ => return p
  }
  if code == 0 {
    let cwd = (stdout.text() catch { _ => "" }).trim().to_owned()
    if cwd != "" {
      return cwd + "/" + p
    }
  }
  p
}

///|
async fn helper_path() -> String {
  let env_vars = @env.get_env_vars()
  let home = env_vars.get("HOME").unwrap_or("")
  let explicit = match env_vars.get("SOLIDCRAFT_HELPER") {
    Some(v) if v != "" => Some(v)
    _ =>
      match env_vars.get("SOLIDCRAFT_MCP_HELPER") {
        Some(v) if v != "" => Some(v)
        _ => None
      }
  }
  match explicit {
    Some(p) => return expand_tilde(p, home)
    None => ()
  }
  let default_home_helper = home +
    "/.claude/skills/solidcraft-app/scripts/sc_mcp.py"
  let candidates = ["tools/sc_mcp.py", "scripts/sc_mcp.py", default_home_helper]
  for cand in candidates {
    if @fs.exists(cand) {
      return cand
    }
  }
  match which_tool("sc_mcp.py") {
    Some(p) => p
    None => default_home_helper
  }
}

///|
async fn helper_available(helper : String) -> Bool {
  if !@fs.exists(helper) {
    return false
  }
  match
    (@async.with_timeout_opt(15_000, async fn() {
      let (code, _out, _err) = @process.collect_output("python3", [
        "-I", helper, "port",
      ])
      code == 0
    }) catch {
      _ => None
    }) {
    Some(ok) => ok
    None => false
  }
}

///|
async fn open_with_helper(
  helper : String,
  step_path : String,
) -> (String?, String) {
  let abs_step = resolve_abs_path(step_path)
  let allow = dirname_path(abs_step)
  let (code, stdout, stderr) = @process.collect_output("python3", [
    "-I", helper, "--allow-path", allow, "open", step_path, "--up", "z",
  ]) catch {
    err => return (None, err.to_string())
  }
  let out_str = stdout.text() catch { _ => "" }
  let err_str = stderr.text() catch { _ => "" }
  if code != 0 {
    let detail = if err_str.trim().to_owned() != "" {
      err_str.trim().to_owned()
    } else {
      out_str.trim().to_owned()
    }
    return (None, detail)
  }
  parse_component_from_output(out_str)
}

///|
async fn add_connector_origins(
  helper : String,
  step_path : String,
  component : String,
) -> (Int32, Int32) {
  let sidecar = step_path + ".connectors.tsv"
  if !@fs.exists(sidecar) {
    return (0, 0)
  }
  let text = (@fs.read_file(sidecar) catch { _ => return (0, 0) }).text() catch {
    _ => return (0, 0)
  }
  let mut added = 0
  let mut failed = 0
  for line_view in text.split("\n") {
    match build_connector_payload(line_view.to_owned(), component) {
      None => continue
      Some(payload) => {
        let (code, stdout, stderr) = @process.collect_output("python3", [
          "-I", helper, "exec", "joint.origin", payload,
        ]) catch {
          _ => {
            failed = failed + 1
            continue
          }
        }
        if code == 0 {
          added = added + 1
        } else {
          let err_s = (stderr.text() catch { _ => "" }).trim().to_owned()
          let out_s = (stdout.text() catch { _ => "" }).trim().to_owned()
          let detail = if err_s != "" { err_s } else { out_s }
          if detail.contains("already a joint origin") {
            added = added + 1
          } else {
            failed = failed + 1
          }
        }
      }
    }
  }
  (added, failed)
}

///|
async fn activate_app(app : String) -> Bool {
  if which_tool("open") is Some(_) {
    let open_ok = try {
      let (code, _out, _err) = @process.collect_output("open", ["-a", app])
      code == 0
    } catch {
      _ => false
    }
    if open_ok {
      return true
    }
  }
  if which_tool("osascript") is Some(_) {
    let script = "tell application \"\{app}\" to activate"
    let (code, _out, _err) = @process.collect_output("osascript", ["-e", script]) catch {
      _ => return false
    }
    return code == 0
  }
  false
}

///|
async fn fallback_open(step_path : String, app : String) -> Bool {
  if which_tool("open") is None {
    return false
  }
  let code = @process.run("open", ["-a", app, step_path]) catch { _ => 1 }
  code == 0
}

///|
fn usage() -> Unit {
  @builtin.eprintln(
    "Usage: open_with_connectors <file.step> [--app SolidCraft]",
  )
}

///|
async fn main {
  let args = @env.args()
  if args.length() < 2 || args[1] == "-h" || args[1] == "--help" {
    usage()
    @env.exit(2)
    return
  }
  let step_path = args[1]
  let mut app = "SolidCraft"
  let mut i = 2
  while i < args.length() {
    if args[i] == "--app" && i + 1 < args.length() {
      app = args[i + 1]
      i = i + 2
    } else {
      i = i + 1
    }
  }
  if !@fs.exists(step_path) {
    @builtin.eprintln("error: no STEP file at \{step_path}")
    @env.exit(1)
    return
  }

  let helper = helper_path()
  let have_helper = helper_available(helper)
  if !have_helper {
    @builtin.eprintln(
      "note: no SolidCraft GUI helper at \{helper}; set SOLIDCRAFT_HELPER to its path to restore connector origins.",
    )
  }
  if have_helper {
    let (comp_opt, err) = open_with_helper(helper, step_path)
    match comp_opt {
      Some(component) => {
        let (added, failed) = add_connector_origins(
          helper, step_path, component,
        )
        if added > 0 || failed > 0 {
          let suffix = if failed > 0 { " (\{failed} failed)" } else { "" }
          println(
            "Opening \{step_path} in \{app} with \{added} connector origin(s)\{suffix}",
          )
        } else {
          println("Opening \{step_path} in \{app}")
        }
        let _ = activate_app(app)
        return
      }
      None => {
        let err_part = if err != "" { ": " + err } else { "" }
        @builtin.eprintln(
          "note: the SolidCraft helper could not open the STEP\{err_part}; falling back to 'open -a'.",
        )
      }
    }
  }

  if fallback_open(step_path, app) {
    let sidecar = step_path + ".connectors.tsv"
    if @fs.exists(sidecar) {
      @builtin.eprintln(
        "Opening \{step_path} in \{app}; connector sidecar is at \{sidecar}",
      )
    } else {
      @builtin.eprintln("Opening \{step_path} in \{app}")
    }
    return
  }
  @builtin.eprintln("error: could not open \{step_path} in \{app}")
  @env.exit(1)
}
