///|
/// Reach a *running* SolidCraft desktop app (the visible GUI, not the headless
/// MCP session) and drive it through its control port.
///
/// ```bash
/// moon run scripts/solidcraft-app -- port
/// moon run scripts/solidcraft-app -- open model.step --up z
/// moon run scripts/solidcraft-app -- shot /tmp/solidcraft.png
/// moon run scripts/solidcraft-app -- exec document.inspect '{}'
/// moon run scripts/solidcraft-app -- call running
/// moon run scripts/solidcraft-app -- list-commands --filter fillet
/// ```
///
/// No hidden helper and no helper-path environment variable: this program
/// discovers the app's control port, spawns
/// `solidcraft-cli mcp --connect 127.0.0.1:<port>`, and speaks MCP.
///
/// `open` adds a tab in the GUI (up to the app's open-design limit). The other
/// commands act on the active design.

///|
fn usage() -> Unit {
  @builtin.eprintln(
    "Usage: solidcraft-app [--port N] [--allow-path DIR]... [--timeout SEC] <command>\n\nCommands:\n  port                         discover and print the GUI control port\n  open <file>... [--up z|y] [--names auto|solid|product|instance] [--continue-on-error]\n  shot <out.png> [--source window|model]\n  call <mcp-tool> [arguments-json]\n  exec <solidcraft-command> [params-json]\n  inspect                      inspect_design of the active design\n  list-commands [--filter TEXT]\n\nWithout --allow-path, the current directory and the repository root are\nallowed. The app's port and token are verified before any call.",
  )
}

///|
fn json_or_default(text : String) -> @json.Json {
  match text.trim().to_owned() {
    "" => @json.Json::object(Map([]))
    t => @json.parse(t) catch { _ => @json.Json::object(Map([])) }
  }
}

///|
fn open_summary(file : String, info : @sc_app.ScOpenInfo) -> @json.Json {
  @json.Json::object(
    Map([
      ("file", @json.Json::string(file)),
      ("component", @json.Json::string(info.component)),
      ("bodies", @json.Json::number(info.bodies.to_double())),
      ("errors", info.errors),
      ("warnings", info.warnings),
    ]),
  )
}

///|
async fn call_open(
  session : @sc_app.ScSession,
  file : String,
  up : String?,
  names : String?,
) -> Result[@sc_app.ScOpenInfo, String] {
  match (up, names) {
    (Some(u), Some(n)) => session.open(file, up=u, names=n)
    (Some(u), None) => session.open(file, up=u)
    (None, Some(n)) => session.open(file, names=n)
    (None, None) => session.open(file)
  }
}

///|
async fn run_open(
  allows : Array[String],
  port : Int32?,
  timeout_ms : Int32,
  files : Array[String],
  up : String?,
  names : String?,
  continue_on_error : Bool,
) -> Result[Unit, String] {
  let callback = async fn(
    session : @sc_app.ScSession,
  ) -> Result[Int32, String] {
    let mut failures = 0
    for file in files {
      match call_open(session, file, up, names) {
        Ok(info) => println(open_summary(file, info).stringify())
        Err(why) => {
          failures = failures + 1
          @builtin.eprintln(file + ": " + why)
          if !continue_on_error {
            break
          }
        }
      }
    }
    Ok(failures)
  }
  let result = match port {
    Some(p) =>
      @sc_app.with_session(callback, allow_paths=allows, port=p, timeout_ms~)
    None => @sc_app.with_session(callback, allow_paths=allows, timeout_ms~)
  }
  match result {
    Ok(failures) =>
      if failures > 0 {
        Err("\{failures} file(s) failed to open")
      } else {
        Ok(())
      }
    Err(why) => Err(why)
  }
}

///|
async fn run_simple(
  allows : Array[String],
  port : Int32?,
  timeout_ms : Int32,
  callback : async (@sc_app.ScSession) -> Result[Unit, String],
) -> Result[Unit, String] {
  match port {
    Some(p) =>
      @sc_app.with_session(callback, allow_paths=allows, port=p, timeout_ms~)
    None => @sc_app.with_session(callback, allow_paths=allows, timeout_ms~)
  }
}

///|
async fn main {
  let args = @env.args()
  let mut port : Int32? = None
  let allows : Array[String] = []
  let mut timeout_ms : Int32 = 600000
  let positional : Array[String] = []
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--port" && i + 1 < args.length() {
      let value = @string.parse_int(args[i + 1]) catch {
        _ => {
          @builtin.eprintln("error: --port needs an integer")
          @env.exit(2)
          return
        }
      }
      port = Some(value)
      i = i + 2
    } else if arg == "--allow-path" && i + 1 < args.length() {
      allows.push(args[i + 1])
      i = i + 2
    } else if arg == "--timeout" && i + 1 < args.length() {
      let seconds = @string.parse_double(args[i + 1]) catch {
        _ => {
          @builtin.eprintln("error: --timeout needs a number of seconds")
          @env.exit(2)
          return
        }
      }
      timeout_ms = (seconds * 1000.0).to_int()
      i = i + 2
    } else {
      positional.push(arg)
      i = i + 1
    }
  }
  if positional.is_empty() {
    usage()
    @env.exit(2)
    return
  }
  let command = positional[0]
  if command == "port" {
    match @sc_app.find_control_port() {
      Ok(value) => println(value.to_string())
      Err(why) => {
        @builtin.eprintln("error: " + why)
        @env.exit(1)
      }
    }
    return
  }
  if command == "open" {
    let files : Array[String] = []
    let mut up : String? = None
    let mut names : String? = None
    let mut continue_on_error = false
    let mut j = 1
    while j < positional.length() {
      match positional[j] {
        "--up" if j + 1 < positional.length() => {
          up = Some(positional[j + 1])
          j = j + 2
        }
        "--names" if j + 1 < positional.length() => {
          names = Some(positional[j + 1])
          j = j + 2
        }
        "--continue-on-error" => {
          continue_on_error = true
          j = j + 1
        }
        file => {
          files.push(file)
          j = j + 1
        }
      }
    }
    if files.is_empty() {
      @builtin.eprintln("error: open needs at least one file")
      @env.exit(2)
      return
    }
    match
      run_open(allows, port, timeout_ms, files, up, names, continue_on_error) {
      Ok(_) => ()
      Err(why) => {
        @builtin.eprintln("error: " + why)
        @env.exit(1)
      }
    }
    return
  }
  if command == "shot" {
    if positional.length() < 2 {
      @builtin.eprintln("error: shot needs an output path")
      @env.exit(2)
      return
    }
    let out = positional[1]
    let mut source = "window"
    let mut j = 2
    while j < positional.length() {
      if positional[j] == "--source" && j + 1 < positional.length() {
        source = positional[j + 1]
        j = j + 2
      } else {
        j = j + 1
      }
    }
    let callback = async fn(
      session : @sc_app.ScSession,
    ) -> Result[Unit, String] {
      match session.screenshot(out, source~) {
        Ok(meta) => {
          println(meta.stringify(indent=2))
          Ok(())
        }
        Err(why) => Err(why)
      }
    }
    match run_simple(allows, port, timeout_ms, callback) {
      Ok(_) => ()
      Err(why) => {
        @builtin.eprintln("error: " + why)
        @env.exit(1)
      }
    }
    return
  }
  let mut tool_name = ""
  let mut tool_args = @json.Json::object(Map([]))
  if command == "call" {
    if positional.length() < 2 {
      @builtin.eprintln("error: call needs a tool name")
      @env.exit(2)
      return
    }
    tool_name = positional[1]
    tool_args = json_or_default(
      if positional.length() > 2 {
        positional[2]
      } else {
        ""
      },
    )
  } else if command == "exec" {
    if positional.length() < 2 {
      @builtin.eprintln("error: exec needs a SolidCraft command")
      @env.exit(2)
      return
    }
    let params = json_or_default(
      if positional.length() > 2 {
        positional[2]
      } else {
        ""
      },
    )
    let callback = async fn(
      session : @sc_app.ScSession,
    ) -> Result[Unit, String] {
      match session.execute(positional[1], params) {
        Ok(result) => {
          println(result.stringify(indent=2))
          Ok(())
        }
        Err(why) => Err(why)
      }
    }
    match run_simple(allows, port, timeout_ms, callback) {
      Ok(_) => ()
      Err(why) => {
        @builtin.eprintln("error: " + why)
        @env.exit(1)
      }
    }
    return
  } else if command == "inspect" {
    tool_name = "inspect_design"
    tool_args = @json.Json::object(Map([]))
  } else if command == "list-commands" {
    tool_name = "list_commands"
    let mut filter : String? = None
    let mut j = 1
    while j < positional.length() {
      if positional[j] == "--filter" && j + 1 < positional.length() {
        filter = Some(positional[j + 1])
        j = j + 2
      } else {
        j = j + 1
      }
    }
    tool_args = match filter {
      Some(value) =>
        @json.Json::object(Map([("filter", @json.Json::string(value))]))
      None => @json.Json::object(Map([]))
    }
  } else {
    @builtin.eprintln("error: unknown command " + command)
    usage()
    @env.exit(2)
    return
  }
  let callback = async fn(session : @sc_app.ScSession) -> Result[Unit, String] {
    match session.tool(tool_name, tool_args) {
      Ok(result) => {
        println(result.stringify(indent=2))
        Ok(())
      }
      Err(why) => Err(why)
    }
  }
  match run_simple(allows, port, timeout_ms, callback) {
    Ok(_) => ()
    Err(why) => {
      @builtin.eprintln("error: " + why)
      @env.exit(1)
    }
  }
}
