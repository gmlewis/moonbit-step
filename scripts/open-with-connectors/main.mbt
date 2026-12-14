///|
/// Open a STEP file in SolidCraft and restore its mate-connector joint origins.
///
/// `Component::write_step` writes a sibling `<step>.connectors.tsv` sidecar when
/// `STEP_CONNECTOR_SIDECAR` is set. This helper opens the STEP through the
/// running app's control port (the in-repo `scripts/solidcraft-app-lib`) and
/// adds one named `joint.origin` per sidecar row, so every named mate connector
/// is visible by default. When the GUI control port is unavailable it falls
/// back to `open -a SolidCraft` and leaves the sidecar for a later inspection.
///
/// Usage:
///   moon run scripts/open-with-connectors -- <file.step> [--app SolidCraft]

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
/// Add one named `joint.origin` per sidecar row through the open session.
async fn add_connector_origins(
  session : @sc_app.ScSession,
  step_path : String,
  component : String,
) -> (Int32, Int32) {
  if component == "" {
    return (0, 0)
  }
  let sidecar = step_path + ".connectors.tsv"
  if !@fs.exists(sidecar) {
    return (0, 0)
  }
  let text = (@fs.read_file(sidecar) catch { _ => return (0, 0) }).text() catch {
    _ => return (0, 0)
  }
  let mut added : Int32 = 0
  let mut failed : Int32 = 0
  for line_view in text.split("\n") {
    match build_connector_payload(line_view.to_owned(), component) {
      None => continue
      Some(payload) => {
        let params = @json.parse(payload) catch {
          _ => {
            failed = failed + 1
            continue
          }
        }
        match session.execute("joint.origin", params) {
          Ok(_) => added = added + 1
          Err(why) =>
            if why.contains("already a joint origin") {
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
/// Open the STEP through the running GUI and restore its connector origins.
async fn open_with_app(
  step_path : String,
) -> Result[(String, Int32, Int32), String] {
  let abs_step = resolve_abs_path(step_path)
  let allow = dirname_path(abs_step)
  let callback = async fn(
    session : @sc_app.ScSession,
  ) -> Result[(String, Int32, Int32), String] {
    let info = match session.open(step_path, up="z") {
      Ok(info) => info
      Err(why) => return Err(why)
    }
    let (added, failed) = add_connector_origins(
      session,
      step_path,
      info.component,
    )
    Ok((info.component, added, failed))
  }
  @sc_app.with_session(callback, allow_paths=[allow], timeout_ms=600000)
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

  match open_with_app(step_path) {
    Ok((_component, added, failed)) => {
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
    Err(why) =>
      @builtin.eprintln(
        "note: the SolidCraft GUI control port did not open the STEP: \{why}; falling back to 'open -a'.",
      )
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
