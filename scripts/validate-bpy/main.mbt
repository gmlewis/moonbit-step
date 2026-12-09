///|
/// Validate a Blender Python script by running Blender headlessly.
///
/// Usage:
///   moon run scripts/validate-bpy -- path/to/script.py
///   moon run scripts/validate-bpy -- path/to/script.py --blend out.blend [--timeout SECS]

///|
fn build_command(script : String, blend : String?) -> Array[String] {
  let cmd : Array[String] = [
    "blender", "--background", "--factory-startup", "--python", script,
  ]
  match blend {
    Some(b) => {
      let expr = "import bpy; bpy.ops.wm.save_as_mainfile(filepath=r'\{b}')"
      cmd.push("--python-expr")
      cmd.push(expr)
    }
    None => ()
  }
  cmd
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
fn usage() -> Unit {
  println(
    "Usage: validate_bpy <script.py> [--blend out.blend] [--timeout SECS]",
  )
}

///|
async fn main {
  let args = @env.args()
  let mut script : String? = None
  let mut blend : String? = None
  let mut timeout_secs : Double? = None
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--blend" && i < args.length() {
      blend = Some(args[i])
      i = i + 1
    } else if arg == "--timeout" && i < args.length() {
      let t = @string.parse_double(args[i]) catch {
        _ => {
          @builtin.eprintln("error: invalid --timeout: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      timeout_secs = Some(t)
      i = i + 1
    } else if arg.has_prefix("-") {
      @builtin.eprintln("error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      script = Some(arg)
    }
  }

  let script_path = match script {
    Some(s) => s
    None => {
      usage()
      @env.exit(2)
      return
    }
  }
  if !@fs.exists(script_path) {
    @builtin.eprintln("Script not found: \{script_path}")
    @env.exit(2)
    return
  }

  let py_code = @process.run("python3", ["-m", "py_compile", script_path]) catch {
    err => {
      @builtin.eprintln("Failed to run Python syntax check: \{err}")
      @env.exit(2)
      return
    }
  }
  if py_code != 0 {
    @builtin.eprintln("Python syntax check failed.")
    @env.exit(py_code)
    return
  }

  let cmd = build_command(script_path, blend)
  println("Running: " + cmd.join(" "))

  if which_tool("blender") is None {
    @builtin.eprintln("Blender not found in PATH (expected 'blender').")
    @env.exit(127)
    return
  }

  let blender_args : Array[String] = Array()
  for k in 1..<cmd.length() {
    blender_args.push(cmd[k])
  }

  let exit_code : Int32 = match timeout_secs {
    Some(secs) => {
      let ms = (secs * 1000.0).to_int()
      match
        (@async.with_timeout_opt(ms, async fn() {
          @process.run("blender", blender_args)
        }) catch {
          _ => None
        }) {
        Some(c) => c
        None => {
          @builtin.eprintln("Blender run timed out.")
          @env.exit(124)
          return
        }
      }
    }
    None =>
      @process.run("blender", blender_args) catch {
        err => {
          @builtin.eprintln("Failed to run Blender: \{err}")
          @env.exit(1)
          return
        }
      }
  }

  if exit_code != 0 {
    @builtin.eprintln("Blender exited with code \{exit_code}")
  }
  @env.exit(exit_code)
}
