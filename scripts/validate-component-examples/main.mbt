///|
/// Generate and validate every component example's STEP output.
///
/// Lightweight CI counterpart to `components/examples/generate_all.sh`:
/// runs each example with a plain `-o` and checks the resulting STEP with
/// `moon run scripts/validate-step -- <file>`, including OCCT `checkshape`
/// and tessellation. OCCT is therefore required. Writes only to a temporary
/// directory.
///
/// Usage:
///   moon run scripts/validate-component-examples
///   moon run scripts/validate-component-examples -- --only bearing,pvc
///   moon run scripts/validate-component-examples -- --no-mesh --shard 0/8

///|
fn is_stack_frame(line : String) -> Bool {
  // Matches ^\s{4}(?:at |\.\.\.$)
  let cs = line.to_array()
  if cs.length() < 4 {
    return false
  }
  for i in 0..<4 {
    let ch = cs[i]
    if ch != ' ' && ch != '\t' && ch != '\r' {
      return false
    }
  }
  let rest_sb = StringBuilder()
  for i in 4..<cs.length() {
    rest_sb.write_char(cs[i])
  }
  let rest = rest_sb.to_string()
  rest.has_prefix("at ") || rest == "..."
}

///|
fn tail_output(text : String, limit~ : Int32 = 8) -> String {
  let lines : Array[String] = Array()
  for line_view in text.trim().to_owned().split("\n") {
    let line = line_view.to_owned()
    if line.trim().to_owned() != "" {
      lines.push(line)
    }
  }
  if lines.is_empty() {
    return "(no output)"
  }
  let start = if lines.length() > limit { lines.length() - limit } else { 0 }
  let out : Array[String] = Array()
  for i in start..<lines.length() {
    out.push(lines[i])
  }
  out.join("\n")
}

///|
fn diagnose(text : String, limit~ : Int32 = 6) -> String {
  let lines : Array[String] = Array()
  for line_view in text.trim().to_owned().split("\n") {
    let line = line_view.to_owned()
    if line.trim().to_owned() != "" && !is_stack_frame(line) {
      lines.push(line)
    }
  }
  if lines.is_empty() {
    return "(no output)"
  }
  let start = if lines.length() > limit { lines.length() - limit } else { 0 }
  let out : Array[String] = Array()
  for i in start..<lines.length() {
    out.push(lines[i])
  }
  out.join("\n")
}

///|
fn filter_examples(
  all_names : Array[String],
  only : String?,
) -> Result[Array[String], String] {
  match only {
    None => Ok(all_names)
    Some(spec) => {
      let wanted : Map[String, Bool] = Map([])
      for part in spec.split(",") {
        let name = part.trim().to_owned()
        if name != "" {
          wanted.set(name, true)
        }
      }
      let known : Map[String, Bool] = Map([])
      for name in all_names {
        known.set(name, true)
      }
      let unknown : Array[String] = Array()
      for entry in wanted {
        if !known.contains(entry.0) {
          unknown.push(entry.0)
        }
      }
      if unknown.length() > 0 {
        unknown.sort()
        return Err("error: unknown example(s): " + unknown.join(", "))
      }
      let filtered : Array[String] = Array()
      for name in all_names {
        if wanted.contains(name) {
          filtered.push(name)
        }
      }
      Ok(filtered)
    }
  }
}

///|
async fn discover_examples(examples_dir : String) -> Array[String] {
  let entries = @fs.readdir(examples_dir, sort=true) catch {
    _ => return Array()
  }
  let names : Array[String] = Array()
  for name in entries {
    let main_mbt = examples_dir + "/" + name + "/main.mbt"

    //
    // Plain files (e.g. README.md) make exists() raise ENOTDIR instead of
    // returning false, so treat any lookup failure as "not an example".
    let has_main = @fs.exists(main_mbt) catch { _ => false }
    if has_main {
      names.push(name)
    }
  }
  names
}

///|
fn usage() -> Unit {
  println(
    "Usage: validate_component_examples [--only name1,name2,...] [--shard INDEX/COUNT] [--no-mesh]",
  )
}

///|
fn parse_nonneg_int(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let mut n = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
    n = n * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(n)
}

///|
fn parse_shard(spec : String) -> Result[(Int32, Int32), String] {
  let slash = match spec.find("/") {
    Some(idx) => idx
    None => return Err("--shard expects INDEX/COUNT, got: " + spec)
  }
  let left = spec.unsafe_substring(start=0, end=slash)
  let right = spec.unsafe_substring(start=slash + 1, end=spec.length())
  let index = match parse_nonneg_int(left) {
    Some(v) => v
    None => return Err("invalid shard index: " + spec)
  }
  let count = match parse_nonneg_int(right) {
    Some(v) => v
    None => return Err("invalid shard count: " + spec)
  }
  if count < 1 || index >= count {
    return Err("--shard INDEX/COUNT out of range: " + spec)
  }
  Ok((index, count))
}

///|
fn select_shard(dirs : Array[String], shard : (Int32, Int32)?) -> Array[String] {
  match shard {
    None => dirs
    Some((index, count)) => {
      let out : Array[String] = Array()
      for i in 0..<dirs.length() {
        if i % count == index {
          out.push(dirs[i])
        }
      }
      out
    }
  }
}

///|
async fn main {
  let args = @env.args()
  let mut only : String? = None
  let mut shard : (Int32, Int32)? = None
  let mut no_mesh = false
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--only" && i < args.length() {
      only = Some(args[i])
      i = i + 1
    } else if arg == "--shard" && i < args.length() {
      match parse_shard(args[i]) {
        Ok(s) => shard = Some(s)
        Err(msg) => {
          @builtin.eprintln("error: " + msg)
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg.has_prefix("--shard=") {
      let rest = arg.unsafe_substring(start=8, end=arg.length())
      match parse_shard(rest) {
        Ok(s) => shard = Some(s)
        Err(msg) => {
          @builtin.eprintln("error: " + msg)
          @env.exit(2)
          return
        }
      }
    } else if arg == "--no-mesh" {
      no_mesh = true
    } else {
      @builtin.eprintln("error: unknown option: \{arg}")
      @env.exit(2)
      return
    }
  }

  let all_names = discover_examples("components/examples")
  let filtered = match filter_examples(all_names, only) {
    Ok(d) => d
    Err(msg) => {
      @builtin.eprintln(msg)
      @env.exit(1)
      return
    }
  }
  let dirs = select_shard(filtered, shard)
  if dirs.is_empty() {
    @builtin.eprintln("error: no component examples found")
    @env.exit(1)
    return
  }

  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/component-examples-XXXXXX",
  ]) catch {
    err => {
      @builtin.eprintln("error: mktemp failed: \{err}")
      @env.exit(1)
      return
    }
  }
  if mk_code != 0 {
    @builtin.eprintln("error: mktemp failed")
    @env.exit(1)
    return
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()

  let failures : Array[String] = Array()
  for name in dirs {
    let out = tmp_dir + "/" + name + ".step"
    let (gen_code, gen_out, gen_err) = @process.collect_output("moon", [
      "run",
      "components/examples/" + name,
      "--",
      "-o",
      out,
    ]) catch {
      err => {
        failures.push("\{name}: generation failed\n\{err}")
        continue
      }
    }
    if gen_code != 0 {
      let combined = (gen_err.text() catch { _ => "" }) +
        (gen_out.text() catch { _ => "" })
      failures.push("\{name}: generation failed\n\{diagnose(combined)}")
      continue
    }
    let val_args : Array[String] = ["run", "scripts/validate-step", "--"]
    if no_mesh {
      val_args.push("--no-mesh")
    }
    val_args.push(out)
    let (val_code, val_out, val_err) = @process.collect_output("moon", val_args) catch {
      err => {
        failures.push("\{name}: STEP validation failed\n\{err}")
        continue
      }
    }
    if val_code != 0 {
      let combined = (val_out.text() catch { _ => "" }) +
        (val_err.text() catch { _ => "" })
      failures.push("\{name}: STEP validation failed\n\{tail_output(combined)}")
      continue
    }
    println("OK   \{name}")
  }

  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }

  if failures.length() > 0 {
    @builtin.eprintln(
      "\n\{failures.length()} of \{dirs.length()} component examples failed:",
    )
    for failure in failures {
      @builtin.eprintln("FAIL \{failure}")
    }
    @env.exit(1)
    return
  }
  println("\nall \{dirs.length()} component examples generated and validated")
}
