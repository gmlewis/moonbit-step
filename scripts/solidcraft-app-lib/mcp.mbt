///|
/// Minimal MCP client for a running SolidCraft desktop app.
///
/// It spawns `solidcraft-cli mcp --connect 127.0.0.1:<port>` and speaks the
/// MCP JSON-RPC handshake over the child's stdio. The port is discovered in
/// `port.mbt`, and both the CLI and `scripts/open-with-connectors` use the same
/// session type.

///|
/// What one `open` call returned for a file: the component name, its body
/// count, and the app's errors and warnings.
pub(all) struct ScOpenInfo {
  /// The component name the app created for the imported file.
  component : String
  /// Number of bodies in the imported component.
  bodies : Int32
  /// The app's `errors` field (usually null or a list).
  errors : @json.Json
  /// The app's `warnings` field.
  warnings : @json.Json
}

///|
/// An open MCP session to the running GUI. Create it with `with_session` and
/// use its `tool`, `open`, `execute` and `screenshot` methods.
pub struct ScSession {
  mut next_id : Int32
  stdin : @process.WriteToProcess
  stdout : @process.ReadFromProcess
  timeout_ms : Int32
}

///|
fn json_field(j : @json.Json, key : String) -> @json.Json? {
  match j {
    Object(m) => m.get(key)
    _ => None
  }
}

///|
fn json_field_str(j : @json.Json, key : String) -> String? {
  match json_field(j, key) {
    Some(String(value)) => Some(value)
    _ => None
  }
}

///|
fn content_text(result : @json.Json) -> String {
  let buf = StringBuilder()
  match json_field(result, "content") {
    Some(content) =>
      match content {
        Array(items) =>
          for block in items {
            if json_field_str(block, "type") == Some("text") {
              match json_field_str(block, "text") {
                Some(text) => buf.write_string(text)
                None => ()
              }
            }
          }
        _ => ()
      }
    None => ()
  }

  //
  buf.to_string()
}

///|
async fn read_response(
  self : ScSession,
  want : Int32,
) -> Result[@json.Json, String] {
  let mut attempts = 0
  while attempts < 100000 {
    attempts = attempts + 1
    let read = @async.with_timeout_opt(self.timeout_ms, async fn() {
      self.stdout.read_until("\n")
    }) catch {
      _ => None
    }
    let line = match read {
      Some(Some(l)) => l
      Some(None) => return Err("the MCP proxy exited before answering")
      None => return Err("timed out waiting for an MCP response")
    }
    let trimmed = line.trim().to_owned()
    if trimmed == "" {
      continue
    }
    let message = @json.parse(trimmed) catch { _ => continue }
    match json_field(message, "id") {
      Some(@json.Json::Number(n, ..)) if n.to_int() == want =>
        return Ok(message)
      _ => ()
    }
  }

  //
  Err("the MCP proxy sent no matching response")
}

///|
async fn rpc(
  self : ScSession,
  rpc_name : String,
  params : @json.Json?,
) -> Result[@json.Json, String] {
  self.next_id = self.next_id + 1
  let id = self.next_id
  let fields : Array[(String, @json.Json)] = [
    ("jsonrpc", @json.Json::string("2.0")),
    ("id", @json.Json::number(id.to_double())),
    ("method", @json.Json::string(rpc_name)),
  ]
  match params {
    Some(p) => fields.push(("params", p))
    None => ()
  }
  let message = @json.Json::object(Map(fields))
  self.stdin.write(message.stringify() + "\n") catch {
    _ => return Err("the MCP proxy closed its input")
  }
  let response = match read_response(self, id) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match json_field(response, "error") {
    Some(err) => Err(rpc_name + ": " + err.stringify())
    None =>
      match json_field(response, "result") {
        Some(result) => Ok(result)
        None => Err(rpc_name + ": response has no result")
      }
  }
}

///|
async fn notify(self : ScSession, rpc_name : String) -> Result[Unit, String] {
  let message = @json.Json::object(
    Map([
      ("jsonrpc", @json.Json::string("2.0")),
      ("method", @json.Json::string(rpc_name)),
    ]),
  )
  self.stdin.write(message.stringify() + "\n") catch {
    _ => return Err("the MCP proxy closed its input")
  }
  Ok(())
}

///|
/// Call an MCP tool. An `isError` result becomes a `Result::Err` carrying the
/// tool's text.
pub async fn ScSession::tool(
  self : ScSession,
  name : String,
  arguments : @json.Json,
) -> Result[@json.Json, String] {
  let params = @json.Json::object(
    Map([("name", @json.Json::string(name)), ("arguments", arguments)]),
  )
  let result = match rpc(self, "tools/call", Some(params)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let is_error = match json_field(result, "isError") {
    Some(@json.Json::True) => true
    _ => false
  }
  if is_error {
    let text = content_text(result)
    if text != "" {
      return Err(name + ": " + text)
    }
    return Err(name + ": " + result.stringify())
  }

  //
  Ok(result)
}

///|
/// Open one STEP/design file as a GUI tab.
pub async fn ScSession::open(
  self : ScSession,
  path : String,
  up? : String,
  names? : String,
) -> Result[ScOpenInfo, String] {
  let abs = resolve_abs_path(path)
  let fields : Array[(String, @json.Json)] = [("path", @json.Json::string(abs))]
  match up {
    Some(value) => fields.push(("up", @json.Json::string(value)))
    None => ()
  }
  match names {
    Some(value) => fields.push(("names", @json.Json::string(value)))
    None => ()
  }
  let result = match self.tool("open", @json.Json::object(Map(fields))) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let text = content_text(result)
  if text == "" {
    return Err(
      "open returned no content (the app is likely at its 32-open-design limit; take a window screenshot to see the toast)",
    )
  }
  let info = @json.parse(text) catch {
    _ => return Err("open returned invalid JSON: " + text)
  }
  let component = match json_field_str(info, "component_name") {
    Some(name) => name
    None => ""
  }
  let body_count = match json_field(info, "bodies") {
    Some(bodies) =>
      match bodies {
        Array(items) => items.length()
        _ => 0
      }
    None => 0
  }
  Ok({
    component,
    bodies: body_count,
    errors: json_field(info, "errors").unwrap_or(@json.Json::null()),
    warnings: json_field(info, "warnings").unwrap_or(@json.Json::null()),
  })
}

///|
/// Run any SolidCraft command (`execute`).
pub async fn ScSession::execute(
  self : ScSession,
  command : String,
  params : @json.Json,
) -> Result[@json.Json, String] {
  let arguments = @json.Json::object(
    Map([("command", @json.Json::string(command)), ("params", params)]),
  )
  self.tool("execute", arguments)
}

///|
/// Save a PNG of the app window (or a model render) to `out_path`.
pub async fn ScSession::screenshot(
  self : ScSession,
  out_path : String,
  source? : String,
) -> Result[@json.Json, String] {
  let src = source.unwrap_or("window")
  let result = match
    self.tool(
      "screenshot",
      @json.Json::object(Map([("source", @json.Json::string(src))])),
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let mut metadata = @json.Json::object(Map([]))
  let mut wrote_image = false
  match json_field(result, "content") {
    Some(content) =>
      match content {
        Array(blocks) =>
          for block in blocks {
            let kind = json_field_str(block, "type")
            match kind {
              Some("image") =>
                match json_field_str(block, "data") {
                  Some(data) => {
                    let bytes = @base64.std_decode2bytes(data) catch {
                      _ => return Err("screenshot returned invalid base64")
                    }
                    @fs.write_file(out_path, bytes) catch {
                      _ => return Err("cannot write screenshot to " + out_path)
                    }
                    wrote_image = true
                  }
                  None => ()
                }
              Some("text") =>
                match json_field_str(block, "text") {
                  Some(text) => {
                    let parsed = @json.parse(text) catch { _ => metadata }
                    metadata = parsed
                  }
                  None => ()
                }
              _ => ()
            }
          }
        _ => ()
      }
    None => ()
  }
  if !wrote_image {
    return Err("screenshot returned no image (no window in headless mode?)")
  }
  Ok(
    @json.Json::object(
      Map([("path", @json.Json::string(out_path)), ("metadata", metadata)]),
    ),
  )
}

///|
fn init_params() -> @json.Json {
  @json.Json::object(
    Map([
      ("protocolVersion", @json.Json::string("2025-06-18")),
      ("capabilities", @json.Json::object(Map([]))),
      (
        "clientInfo",
        @json.Json::object(
          Map([
            ("name", @json.Json::string("solidcraft-app")),
            ("version", @json.Json::string("1.0")),
          ]),
        ),
      ),
    ]),
  )
}

///|
async fn normalized_allow(paths : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for path in paths {
    let abs = resolve_abs_path(path)
    if abs != "" && !out.contains(abs) {
      out.push(abs)
    }
  }
  if out.is_empty() {
    return default_allow_paths()
  }

  //
  out
}

///|
/// Open one MCP session to the running GUI and run `f` with it. The child
/// proxy is closed when `f` returns.
pub async fn[X] with_session(
  f : async (ScSession) -> Result[X, String],
  allow_paths~ : Array[String],
  port? : Int32,
  timeout_ms~ : Int32 = 600000,
) -> Result[X, String] {
  let control_port = match port {
    Some(p) =>
      match port_is_solidcraft(p) {
        Ok(_) => p
        Err(why) =>
          return Err(
            "refusing port \{p}: \{why}. SolidCraft's control port is chosen at launch; pass --port only after it has been verified.",
          )
      }
    None =>
      match find_control_port() {
        Ok(p) => p
        Err(e) => return Err(e)
      }
  }
  let cli = match solidcraft_cli_path() {
    Some(path) => path
    None =>
      return Err(
        "solidcraft-cli not found (install it, add it to PATH, or set SOLIDCRAFT_CLI); it is required to reach the running SolidCraft app",
      )
  }
  let allow = normalized_allow(allow_paths)
  @async.with_task_group() <| group => {
    let (child_in, writer) = @process.write_to_process() catch {
      _ => return Err("cannot create the MCP proxy stdin pipe")
    }
    let (reader, child_out) = @process.read_from_process() catch {
      _ => {
        writer.close()
        return Err("cannot create the MCP proxy stdout pipe")
      }
    }
    let args : Array[String] = [
      "mcp",
      "--connect",
      "127.0.0.1:" + control_port.to_string(),
    ]
    for path in allow {
      args.push("--allow-path")
      args.push(path)
    }
    let log_path = "/tmp/solidcraft-app-mcp-" +
      control_port.to_string() +
      ".stderr"
    let stderr_out : &@process.ProcessOutput = @process.redirect_to_file(
      log_path,
      create_mode=@fs.CreateMode::CreateOrTruncate,
    ) catch {
      _ => @stdio.stderr
    }
    let process = @process.spawn(
      group,
      cli,
      args,
      stdin=child_in,
      stdout=child_out,
      stderr=stderr_out,
    ) catch {
      err => {
        writer.close()
        reader.close()
        return Err("cannot start solidcraft-cli: " + err.to_string())
      }
    }
    let session : ScSession = {
      next_id: 0,
      stdin: writer,
      stdout: reader,
      timeout_ms,
    }
    let initialized = rpc(session, "initialize", Some(init_params()))
    let result = match initialized {
      Ok(_) => {
        let _ = notify(session, "notifications/initialized")
        f(session)
      }
      Err(e) => Err(e)
    }
    writer.close()
    reader.close()
    let waited : Int32? = @async.with_timeout_opt(5000, async fn() {
      process.wait()
    }) catch {
      _ => None
    }
    match waited {
      Some(_) => ()
      None => process.cancel()
    }
    result
  }
}
