///|
/// Discovery of the running SolidCraft GUI and its control port.
///
/// This is the repository-owned helper: it finds the
/// `/Applications/SolidCraft.app` process, the loopback port it listens on,
/// and verifies that port against the app's `<control>/<port>.token` file.

///|
const GUI_MARKER : String = "/Applications/SolidCraft.app/Contents/MacOS/SolidCraft"

///|
/// The app's first-choice control port; never pin this (another program can
/// own a fixed port). The app picks a free port at launch.
const DEFAULT_APP_PORT : Int32 = 27878

///|
fn home_dir() -> String {
  @env.get_env_var("HOME").unwrap_or("")
}

///|
fn app_support_dir() -> String {
  home_dir() + "/Library/Application Support/SolidCraft"
}

///|
fn control_dir() -> String {
  app_support_dir() + "/control"
}

///|
fn token_path(port : Int32) -> String {
  control_dir() + "/" + port.to_string() + ".token"
}

///|
async fn run_text(cmd : String, args : Array[String]) -> String {
  let (code, out) = @process.collect_stdout(cmd, args) catch { _ => return "" }
  if code != 0 {
    return ""
  }
  (out.text() catch { _ => "" }).trim().to_owned()
}

///|
/// Path to `solidcraft-cli`: `$SOLIDCRAFT_CLI` (optional override), `PATH`,
/// then `~/tools/bin/solidcraft-cli`.
pub async fn solidcraft_cli_path() -> String? {
  match @env.get_env_var("SOLIDCRAFT_CLI") {
    Some(v) if v != "" => return Some(v)
    _ => ()
  }
  let on_path = run_text("which", ["solidcraft-cli"])
  if on_path != "" {
    return Some(on_path)
  }
  let home_bin = home_dir() + "/tools/bin/solidcraft-cli"
  if @fs.exists(home_bin) {
    return Some(home_bin)
  }

  //
  None
}

///|
/// PIDs of running SolidCraft GUI processes (the exact app binary).
pub async fn solidcraft_pids() -> Array[String] {
  let ps = run_text("ps", ["-axo", "pid=,command="])
  let out : Array[String] = []
  for line in ps.split("\n") {
    if line.contains(GUI_MARKER) && !line.contains("grep") {
      match line.trim().to_owned().split(" ").next() {
        Some(pid) if pid != "" => out.push(pid.to_owned())
        _ => ()
      }
    }
  }

  //
  out
}

///|
/// Loopback TCP ports `pid` is listening on.
///
/// `lsof -a` is essential: without it lsof ORs its selection filters and lists
/// every listening socket on the machine, which can point the proxy at another
/// application's port.
pub async fn listening_ports(pid : String) -> Array[Int32] {
  let lsof = run_text("lsof", [
    "-a", "-p", pid, "-iTCP", "-sTCP:LISTEN", "-P", "-n",
  ])
  let out : Array[Int32] = []
  for raw_line in lsof.split("\n") {
    let line = raw_line.to_owned()
    match line.find("TCP ") {
      Some(idx) => {
        let rest = line.unsafe_substring(start=idx + 4, end=line.length())
        match rest.find(":") {
          Some(colon) => {
            let after = rest.unsafe_substring(
              start=colon + 1,
              end=rest.length(),
            )
            let mut port : Int32 = 0
            let mut i = 0
            let mut any = false
            while i < after.length() {
              match after.get_char(i) {
                Some(ch) if ch >= '0' && ch <= '9' => {
                  port = port * 10 + (ch.to_int() - '0'.to_int())
                  any = true
                  i = i + 1
                }
                _ => break
              }
            }
            if any && !out.contains(port) {
              out.push(port)
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }

  //
  out
}

///|
/// PIDs holding a LISTEN socket on loopback `port`.
async fn port_listeners(port : Int32) -> Array[String] {
  let lsof = run_text("lsof", [
    "-nP",
    "-iTCP:" + port.to_string(),
    "-sTCP:LISTEN",
    "-Fp",
  ])
  let out : Array[String] = []
  for raw_line in lsof.split("\n") {
    let line = raw_line.to_owned()
    if line.has_prefix("p") {
      out.push(line.unsafe_substring(start=1, end=line.length()))
    }
  }

  //
  out
}

///|
async fn process_name(pid : String) -> String {
  let name = run_text("ps", ["-p", pid, "-o", "comm="])
  if name == "" {
    "another process"
  } else {
    name
  }
}

///|
/// Return the SolidCraft PID when `port` is this app's verified control port.
///
/// A port counts only when a SolidCraft process holds the listener *and* the
/// app wrote `<control>/<port>.token` for it. A foreign program on the port
/// accepts the TCP connection and drops it, which looks like a crash.
pub async fn port_is_solidcraft(port : Int32) -> Result[String, String] {
  let pids = solidcraft_pids()
  if pids.is_empty() {
    return Err("no running SolidCraft GUI process")
  }
  let listeners = port_listeners(port)
  if listeners.is_empty() {
    return Err("nothing is listening on 127.0.0.1:" + port.to_string())
  }
  let mine = listeners.filter(fn(pid) { pids.contains(pid) })
  if mine.is_empty() {
    let owner = listeners[0]
    let owner_name = process_name(owner)
    return Err(
      "127.0.0.1:\{port} is held by \{owner_name} (PID \{owner}), not SolidCraft",
    )
  }
  let pid = mine[0]
  if !@fs.exists(token_path(port)) {
    return Err(
      "SolidCraft (PID \{pid}) is on 127.0.0.1:\{port} but its token file \{token_path(port)} is missing; its control server may not have started",
    )
  }
  Ok(pid)
}

///|
fn parse_port(text : String) -> Int32? {
  let t = text.trim().to_owned()
  if t == "" {
    return None
  }
  let v = @string.parse_int(t) catch { _ => return None }
  Some(v)
}

///|
/// Return the running GUI's verified control port.
pub async fn find_control_port() -> Result[Int32, String] {
  let pids = solidcraft_pids()
  if pids.is_empty() {
    return Err(
      "SolidCraft GUI not running. Start /Applications/SolidCraft.app first; without --control it picks a free port (default \{DEFAULT_APP_PORT}).",
    )
  }
  let candidates : Array[Int32] = []
  let current_path = control_dir() + "/current.port"
  if @fs.exists(current_path) {
    let text = @fs.read_file(current_path).text() catch { _ => "" }
    match parse_port(text) {
      Some(p) => candidates.push(p)
      None => ()
    }
  }
  for pid in pids {
    for port in listening_ports(pid) {
      if !candidates.contains(port) {
        candidates.push(port)
      }
    }
  }
  let reasons : Array[String] = []
  for port in candidates {
    match port_is_solidcraft(port) {
      Ok(_) => return Ok(port)
      Err(why) => reasons.push(why)
    }
  }
  let detail = if reasons.is_empty() {
    "no loopback control port"
  } else {
    reasons.join("; ")
  }
  Err(
    "SolidCraft is running but has no usable control port: \{detail}. If it was launched with --control PORT and printed `control server failed to bind`, restart it without --control so it picks a free port.",
  )
}

///|
/// Absolute version of `path` (relative paths are joined to the current
/// directory).
pub async fn resolve_abs_path(path : String) -> String {
  if path.has_prefix("/") {
    return path
  }
  let cwd = run_text("pwd", [])
  if cwd == "" {
    path
  } else {
    cwd + "/" + path
  }
}

///|
/// The directory part of `path` (`.` when there is no slash).
pub fn dirname_path(path : String) -> String {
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
/// The repository root: the nearest ancestor of the current directory that
/// contains `moon.mod`.
pub async fn repo_root() -> String? {
  let mut dir = run_text("pwd", [])
  if dir == "" {
    return None
  }
  while dir != "" && dir != "/" {
    if @fs.exists(dir + "/moon.mod") {
      return Some(dir)
    }
    dir = dirname_path(dir)
  }
  None
}

///|
/// Default directories the proxy may read: the current directory and the
/// repository root.
pub async fn default_allow_paths() -> Array[String] {
  let out : Array[String] = []
  let cwd = run_text("pwd", [])
  if cwd != "" {
    out.push(cwd)
  }
  match repo_root() {
    Some(root) if !out.contains(root) => out.push(root)
    _ => ()
  }
  out
}
