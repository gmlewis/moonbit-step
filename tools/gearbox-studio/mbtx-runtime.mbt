///|
/// Shared CLI runtime embedded in Gearbox Studio's generated `.mbtx` scripts.
///
/// The generated script calls `mbtx_run_design_cli` with a builder closure.
/// The runtime provides the same common command-line behaviour as
/// `examples/run-example.sh` (`-o/--out`, `--step`, `--3mf`, `--stl`, `--png`,
/// `--view`, `--bake`, `--eval`, `--gltf`, `--blend`, `--bpy`, `--headless`,
/// `--verbose`, `--nostep`, and `--help`) so studio exports have the same UX
/// as every showcase example.
fn mbtx_runtime_src() -> String {
  (
    #|///|
    #|priv struct MbtxOptions {
    #|  step : String?
    #|  stl : String?
    #|  threemf : String?
    #|  png : String?
    #|  view_requested : Bool
    #|  view : String?
    #|  view_preprocess : Bool
    #|  eval : String?
    #|  gltf : String?
    #|  blend : String?
    #|  bpy : String?
    #|  no_step_output : Bool
    #|  headless : Bool
    #|  verbose : Bool
    #|  stl_requested : Bool
    #|  threemf_requested : Bool
    #|  png_requested : Bool
    #|}
    #|
    #|///|
    #|fn[T] mbtx_fail(message : String, code : Int32) -> T {
    #|  @builtin.eprintln("error: " + message)
    #|  @env.exit(code)
    #|  abort("")
    #|}
    #|
    #|///|
    #|fn mbtx_basename(path : String) -> String {
    #|  match path.rev_find("/") {
    #|    Some(index) => path[index + 1:].to_owned()
    #|    None => path
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_dirname(path : String) -> String {
    #|  match path.rev_find("/") {
    #|    Some(index) => if index == 0 { "/" } else { path[:index].to_owned() }
    #|    None => "."
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_stem(path : String) -> String {
    #|  let base = mbtx_basename(path)
    #|  match base.rev_find(".") {
    #|    Some(index) => if index > 0 { base[:index].to_owned() } else { base }
    #|    None => base
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_path_ext(path : String) -> String {
    #|  let base = mbtx_basename(path)
    #|  match base.rev_find(".") {
    #|    Some(index) if index > 0 => base[index + 1:].to_owned().to_lower()
    #|    _ => ""
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_sibling_output(base_path : String?, default_name : String, ext : String) -> String {
    #|  match base_path {
    #|    Some(path) =>
    #|      mbtx_dirname(path) + "/" + mbtx_stem(path) + "." + ext
    #|    None => default_name + "." + ext
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_tilde(path : String) -> String {
    #|  match @env.get_env_var("HOME") {
    #|    Some(home) if home != "" =>
    #|      if path == "~" {
    #|        home
    #|      } else if path.has_prefix("~/") {
    #|        home + path[1:].to_owned()
    #|      } else {
    #|        path
    #|      }
    #|    _ => path
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_abs_path(path : String) -> String {
    #|  if path.has_prefix("/") {
    #|    path
    #|  } else {
    #|    match @env.current_dir() {
    #|      Some(dir) => dir + "/" + path
    #|      None => path
    #|    }
    #|  }
    #|}
    #|
    #|///|
    #|async fn mbtx_is_file(path : String) -> Bool {
    #|  @fs.exists(path) catch { _ => false }
    #|}
    #|
    #|///|
    #|async fn mbtx_mkdir_parent(path : String) -> Unit {
    #|  match path.rev_find("/") {
    #|    Some(index) =>
    #|      if index > 0 {
    #|        @fs.mkdir(
    #|          path[:index].to_owned(),
    #|          recursive=true,
    #|          allow_exist=true,
    #|        ) catch {
    #|          _ => ()
    #|        }
    #|      }
    #|    None => ()
    #|  }
    #|}
    #|
    #|///|
    #|async fn mbtx_find_executable(names : Array[String]) -> String? {
    #|  let home = @env.get_env_var("HOME").unwrap_or("")
    #|  for name in names {
    #|    if home != "" {
    #|      let candidate = home + "/tools/bin/" + name
    #|      if mbtx_is_file(candidate) &&
    #|        (@fs.can_execute(candidate) catch { _ => false }) {
    #|        return Some(candidate)
    #|      }
    #|    }
    #|    match @env.get_env_var("PATH") {
    #|      Some(path) =>
    #|        for dir in path.split(":") {
    #|          let part = dir.to_owned()
    #|          if part != "" {
    #|            let candidate = part + "/" + name
    #|            if mbtx_is_file(candidate) &&
    #|              (@fs.can_execute(candidate) catch { _ => false }) {
    #|              return Some(candidate)
    #|            }
    #|          }
    #|        }
    #|      None => ()
    #|    }
    #|  }
    #|  None
    #|}
    #|
    #|///|
    #|fn mbtx_json_escape(s : String) -> String {
    #|  s.replace_all(old="\\", new="\\\\").replace_all(old="\"", new="\\\"")
    #|}
    #|
    #|///|
    #|fn mbtx_tcl_quote(s : String) -> String {
    #|  "\"" + s.replace(old="\\", new="\\\\").replace(old="\"", new="\\\"") + "\""
    #|}
    #|
    #|///|
    #|fn mbtx_claim(label : String, current : String?, path : String) -> Bool {
    #|  match current {
    #|    None => true
    #|    Some(cur) =>
    #|      if cur == path {
    #|        false
    #|      } else {
    #|        mbtx_fail(
    #|          label + " output already requested as " + cur + " (got " + path + ")",
    #|          2,
    #|        )
    #|      }
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_take_required(
    #|  inline : String?,
    #|  args : Array[String],
    #|  i : Int32,
    #|  option : String,
    #|) -> (String, Int32) {
    #|  match inline {
    #|    Some(value) => (value, i)
    #|    None =>
    #|      if i < args.length() && args[i] != "--" && !args[i].has_prefix("-") {
    #|        (args[i], i + 1)
    #|      } else {
    #|        mbtx_fail(option + " needs a path, e.g. " + option + " out.step", 2)
    #|      }
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_take_optional(
    #|  inline : String?,
    #|  args : Array[String],
    #|  i : Int32,
    #|) -> (String?, Int32) {
    #|  match inline {
    #|    Some(value) => (Some(value), i)
    #|    None =>
    #|      if i < args.length() && args[i] != "--" && !args[i].has_prefix("-") {
    #|        (Some(args[i]), i + 1)
    #|      } else {
    #|        (None, i)
    #|      }
    #|  }
    #|}
    #|
    #|///|
    #|fn mbtx_help_text(
    #|  prog : String,
    #|  description : String,
    #|  default_name : String,
    #|) -> String {
    #|  let head = if description == "" { prog } else { prog + ": " + description }
    #|  let lines : Array[String] = [
    #|    head,
    #|    "",
    #|    "Usage:",
    #|    "  " + prog + " [options]",
    #|    "",
    #|    "Options:",
    #|    "  -o, --out <path>        write the output named by <path>'s extension (.step/.stp, .stl, .3mf, .png, .gltf, .blend, .py)",
    #|    "  --step <path>           write the STEP document to <path> instead of stdout",
    #|    "  --stl [<path>]          also write a binary STL (default: " + default_name + ".stl; alias: -stl)",
    #|    "  --3mf [<path>]          also write an OrcaSlicer-ready 3MF (default: " + default_name + ".3mf; alias: -3mf)",
    #|    "  --png [<path>]          also render a four-view PNG preview (default: " + default_name + ".png; alias: -png)",
    #|    "  --eval [<path>]         evaluate booleans locally with SolidCore and write a trimmed STEP (default: " + default_name + ".step)",
    #|    "  --view [<path>]         open the design in SolidCraft (default: a live SolidCraft script in _build/solidcraft-view)",
    #|    "  --view-with-preprocess [<path>]  write an evaluated STEP and open it in SolidCraft",
    #|    "  --bake [<path>]         write an evaluated, trimmed STEP (default: /tmp/" + default_name + ".step) and open it in SolidCraft",
    #|    "  --gltf [<path>]         write a Z-up glTF 2.0 preview (default: " + default_name + ".gltf)",
    #|    "  --blend [<path>]        create a Blender .blend file (default: " + default_name + ".blend)",
    #|    "  --bpy [<path>]          write a Blender Python script (default: " + default_name + ".py)",
    #|    "  --nostep                do not write STEP output",
    #|    "  --headless, --no-open   generate only; never open or raise SolidCraft",
    #|    "  --verbose               print per-command progress while streaming into SolidCraft",
    #|    "  --no-connectors         omit connector sidecars and SolidCraft joint origins",
    #|    "  --release               accepted for run-example.sh compatibility (no effect at runtime)",
    #|    "  -h, --help              print this help",
    #|    "",
    #|    "Outputs: STEP goes to stdout by default. -o/--out selects the format from the extension.",
    #|    "Combining --stl/--3mf/--png with --gltf/--blend/--bpy/--nostep is an error.",
    #|  ]
    #|  lines.join("\n")
    #|}
    #|
    #|///|
    #|fn mbtx_parse_args(
    #|  args : Array[String],
    #|  prog : String,
    #|  description : String,
    #|  default_name : String,
    #|) -> MbtxOptions? {
    #|  let mut step : String? = None
    #|  let mut stl : String? = None
    #|  let mut threemf : String? = None
    #|  let mut png : String? = None
    #|  let mut view_requested = false
    #|  let mut view : String? = None
    #|  let mut view_preprocess = false
    #|  let mut eval : String? = None
    #|  let mut gltf : String? = None
    #|  let mut blend : String? = None
    #|  let mut bpy : String? = None
    #|  let mut no_step_output = false
    #|  let mut headless = false
    #|  let mut verbose = false
    #|  let mut stl_requested = false
    #|  let mut threemf_requested = false
    #|  let mut png_requested = false
    #|  let mut i = 0
    #|  while i < args.length() {
    #|    let token = args[i]
    #|    i += 1
    #|    let mut option = token
    #|    let mut inline : String? = None
    #|    if token.has_prefix("-") {
    #|      match token.find("=") {
    #|        Some(eq) => {
    #|          option = token[:eq].to_owned()
    #|          inline = Some(token[eq + 1:].to_owned())
    #|        }
    #|        None => ()
    #|      }
    #|    }
    #|    if option == "--" {
    #|      continue
    #|    }
    #|    if option == "-h" || option == "--help" {
    #|      println(mbtx_help_text(prog, description, default_name))
    #|      return None
    #|    } else if option == "--headless" || option == "--no-open" {
    #|      headless = true
    #|    } else if option == "--verbose" {
    #|      verbose = true
    #|    } else if option == "--release" {
    #|      ()
    #|    } else if option == "--no-connectors" {
    #|      ()
    #|    } else if option == "--connectors" {
    #|      ()
    #|    } else if option == "--nostep" {
    #|      no_step_output = true
    #|    } else if option == "--live" {
    #|      mbtx_fail(
    #|        "--live was removed. Use --view for the fast live stream, or --bake for the evaluated STEP.",
    #|        2,
    #|      )
    #|    } else if option == "-o" || option == "--out" || option == "--step" {
    #|      let (value, next_i) = mbtx_take_required(inline, args, i, option)
    #|      i = next_i
    #|      let path = mbtx_tilde(value)
    #|      let ext = mbtx_path_ext(path)
    #|      let foreign = ext == "stl" ||
    #|        ext == "3mf" ||
    #|        ext == "png" ||
    #|        ext == "gltf" ||
    #|        ext == "blend" ||
    #|        ext == "py"
    #|      if option == "--step" && foreign {
    #|        mbtx_fail(
    #|          "--step wants a STEP file, but " + path + " ends in ." + ext + "; use -o " + path + " to let the extension choose the output",
    #|          2,
    #|        )
    #|      }
    #|      if option == "--step" {
    #|        if mbtx_claim("STEP", step, path) {
    #|          step = Some(path)
    #|        }
    #|      } else {
    #|        match ext {
    #|          "stl" => {
    #|            stl_requested = true
    #|            if mbtx_claim("STL", stl, path) {
    #|              stl = Some(path)
    #|            }
    #|          }
    #|          "3mf" => {
    #|            threemf_requested = true
    #|            if mbtx_claim("3MF", threemf, path) {
    #|              threemf = Some(path)
    #|            }
    #|          }
    #|          "png" => {
    #|            png_requested = true
    #|            if mbtx_claim("PNG", png, path) {
    #|              png = Some(path)
    #|            }
    #|          }
    #|          "gltf" => {
    #|            if mbtx_claim(".gltf", gltf, path) {
    #|              gltf = Some(path)
    #|            }
    #|            no_step_output = true
    #|          }
    #|          "blend" => {
    #|            if mbtx_claim(".blend", blend, path) {
    #|              blend = Some(path)
    #|            }
    #|            no_step_output = true
    #|          }
    #|          "py" => {
    #|            if mbtx_claim(".py", bpy, path) {
    #|              bpy = Some(path)
    #|            }
    #|            no_step_output = true
    #|          }
    #|          _ => {
    #|            if mbtx_claim("STEP", step, path) {
    #|              step = Some(path)
    #|            }
    #|          }
    #|        }
    #|      }
    #|    } else if option == "-stl" || option == "--stl" {
    #|      stl_requested = true
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      match value {
    #|        Some(v) => {
    #|          let path = mbtx_tilde(v)
    #|          if mbtx_claim("STL", stl, path) {
    #|            stl = Some(path)
    #|          }
    #|        }
    #|        None => ()
    #|      }
    #|    } else if option == "-3mf" || option == "--3mf" {
    #|      threemf_requested = true
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      match value {
    #|        Some(v) => {
    #|          let path = mbtx_tilde(v)
    #|          if mbtx_claim("3MF", threemf, path) {
    #|            threemf = Some(path)
    #|          }
    #|        }
    #|        None => ()
    #|      }
    #|    } else if option == "-png" || option == "--png" {
    #|      png_requested = true
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      match value {
    #|        Some(v) => {
    #|          let path = mbtx_tilde(v)
    #|          if mbtx_claim("PNG", png, path) {
    #|            png = Some(path)
    #|          }
    #|        }
    #|        None => ()
    #|      }
    #|    } else if option == "-eval" || option == "--eval" {
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      let path = match value {
    #|        Some(v) => mbtx_tilde(v)
    #|        None => default_name + ".step"
    #|      }
    #|      if mbtx_claim("evaluated STEP", eval, path) {
    #|        eval = Some(path)
    #|      }
    #|    } else if option == "--view" || option == "--view-with-preprocess" {
    #|      view_requested = true
    #|      if option == "--view-with-preprocess" {
    #|        view_preprocess = true
    #|      }
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      match value {
    #|        Some(v) => {
    #|          let path = mbtx_tilde(v)
    #|          if mbtx_claim("view", view, path) {
    #|            view = Some(path)
    #|          }
    #|          view_preprocess = true
    #|        }
    #|        None => ()
    #|      }
    #|    } else if option == "--bake" {
    #|      view_requested = true
    #|      view_preprocess = true
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      let path = match value {
    #|        Some(v) => mbtx_tilde(v)
    #|        None => "/tmp/" + default_name + ".step"
    #|      }
    #|      if mbtx_claim("baked STEP", view, path) {
    #|        view = Some(path)
    #|      }
    #|    } else if option == "--gltf" {
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      let path = match value {
    #|        Some(v) => mbtx_tilde(v)
    #|        None => default_name + ".gltf"
    #|      }
    #|      if mbtx_claim(".gltf", gltf, path) {
    #|        gltf = Some(path)
    #|      }
    #|      no_step_output = true
    #|    } else if option == "--blend" {
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      let path = match value {
    #|        Some(v) => mbtx_tilde(v)
    #|        None => default_name + ".blend"
    #|      }
    #|      if mbtx_claim(".blend", blend, path) {
    #|        blend = Some(path)
    #|      }
    #|      no_step_output = true
    #|    } else if option == "--bpy" || option == "--blender" {
    #|      let (value, next_i) = mbtx_take_optional(inline, args, i)
    #|      i = next_i
    #|      let path = match value {
    #|        Some(v) => mbtx_tilde(v)
    #|        None => default_name + ".py"
    #|      }
    #|      if mbtx_claim(".py", bpy, path) {
    #|        bpy = Some(path)
    #|      }
    #|      no_step_output = true
    #|    } else if option.has_prefix("-") && option.length() >= 2 &&
    #|      !(option.has_prefix("--") && option.length() == 2) {
    #|      mbtx_fail("unknown flag '" + option + "' (run --help to list flags)", 2)
    #|    } else {
    #|      mbtx_fail("unexpected argument: " + token + " (run --help to list flags)", 2)
    #|    }
    #|  }
    #|  if no_step_output {
    #|    match step {
    #|      Some(path) =>
    #|        mbtx_fail(
    #|          "cannot write STEP to " + path + " together with --blend, --bpy, --gltf, or --nostep",
    #|          2,
    #|        )
    #|      None => ()
    #|    }
    #|  }
    #|  let derived_requested = stl_requested || threemf_requested || png_requested
    #|  if derived_requested && no_step_output {
    #|    mbtx_fail(
    #|      "--stl, --3mf, and --png cannot be combined with --blend, --bpy, --gltf, or --nostep",
    #|      2,
    #|    )
    #|  }
    #|  if view_requested && no_step_output {
    #|    mbtx_fail(
    #|      "--view/--bake cannot be combined with --blend, --bpy, --gltf, or --nostep",
    #|      2,
    #|    )
    #|  }
    #|  match view {
    #|    Some(_) =>
    #|      match step {
    #|        Some(_) =>
    #|          mbtx_fail(
    #|            "use either --view/--bake <path> or -o <path>, not both",
    #|            2,
    #|          )
    #|        None => ()
    #|      }
    #|    None => ()
    #|  }
    #|  Some({
    #|    step,
    #|    stl,
    #|    threemf,
    #|    png,
    #|    view_requested,
    #|    view,
    #|    view_preprocess,
    #|    eval,
    #|    gltf,
    #|    blend,
    #|    bpy,
    #|    no_step_output,
    #|    headless,
    #|    verbose,
    #|    stl_requested,
    #|    threemf_requested,
    #|    png_requested,
    #|  })
    #|}
    #|
    #|///|
    #|fn mbtx_nominal_step(design : @cad.Design) -> String {
    #|  match design.to_step_file_checked_result() {
    #|    Ok(text) => text
    #|    Err(diagnostic) =>
    #|      mbtx_fail("design diagnostics: " + diagnostic.message(), 1)
    #|  }
    #|}
    #|
    #|///|
    #|async fn mbtx_eval_step(
    #|  design : @cad.Design,
    #|  repo_root : String,
    #|) -> Result[String, String] {
    #|  let root : String? = if repo_root == "" || repo_root == "." {
    #|    None
    #|  } else {
    #|    Some(repo_root)
    #|  }
    #|  let text = design.to_step_evaluated(root~) catch {
    #|    @cad.CsgEvalError(msg) => return Err(msg)
    #|    err => return Err(err.to_string())
    #|  }
    #|  Ok(text)
    #|}
    #|
    #|///|
    #|async fn mbtx_write_step_file(
    #|  design : @cad.Design,
    #|  path : String,
    #|  repo_root : String,
    #|  strict~ : Bool,
    #|) -> Unit {
    #|  mbtx_mkdir_parent(path)
    #|  match mbtx_eval_step(design, repo_root) {
    #|    Ok(text) => @cad.write_text_file(text, Some(path))
    #|    Err(msg) =>
    #|      if strict {
    #|        mbtx_fail(msg, 1)
    #|      } else {
    #|        @builtin.eprintln(
    #|          "warning: " + msg + "; keeping nominal STEP at " + path,
    #|        )
    #|        @cad.write_text_file(mbtx_nominal_step(design), Some(path))
    #|      }
    #|  }
    #|}
    #|
    #|///|
    #|async fn mbtx_sc_step_to_stl(
    #|  sc : String,
    #|  step_path : String,
    #|  stl_path : String,
    #|) -> Bool {
    #|  let tmp = "/tmp/mbtx-stl-" + @env.now().to_string() + ".json"
    #|  let abs_step = mbtx_abs_path(step_path)
    #|  let abs_stl = mbtx_abs_path(stl_path)
    #|  let script = "[{\"command\":\"file.insert_step\",\"params\":{\"path\":\"" +
    #|    mbtx_json_escape(abs_step) +
    #|    "\",\"flatten\":true}},{\"command\":\"file.export_stl\",\"params\":{\"path\":\"" +
    #|    mbtx_json_escape(abs_stl) +
    #|    "\",\"quality\":\"fine\"}}]\n"
    #|  @cad.write_text_file(script, Some(tmp))
    #|  let code = @process.run(sc, [
    #|    "run", tmp, "--validation", "off", "--quiet",
    #|  ]) catch {
    #|    _ => -1
    #|  }
    #|  @fs.remove(tmp, allow_missing=true) catch {
    #|    _ => ()
    #|  }
    #|  if code != 0 || !mbtx_is_file(abs_stl) {
    #|    return false
    #|  }
    #|  let size = @fs.file_size(abs_stl) catch { _ => 0L }
    #|  size > 84L
    #|}
    #|
    #|///|
    #|async fn mbtx_occt_step_to_stl(
    #|  occt : String,
    #|  step_path : String,
    #|  stl_path : String,
    #|) -> Bool {
    #|  let abs_step = mbtx_abs_path(step_path)
    #|  let abs_stl = mbtx_abs_path(stl_path)
    #|  let tcl = "pload ALL\ntestreadstep " +
    #|    mbtx_tcl_quote(abs_step) +
    #|    " a\nincmesh a 0.01 -a 5 -parallel\nwritestl a " +
    #|    mbtx_tcl_quote(abs_stl) +
    #|    "\nexit\n"
    #|  let (r_in, w_in) = @process.write_to_process() catch {
    #|    _ => return false
    #|  }
    #|  w_in.write(tcl) catch {
    #|    _ => ()
    #|  }
    #|  w_in.close()
    #|  let (code, _out) = @process.collect_output_merged(
    #|    occt,
    #|    ["-b"],
    #|    extra_env=Map([("TK_SILENCE_DEPRECATION", "1")]),
    #|    stdin=r_in,
    #|  ) catch {
    #|    _ => return false
    #|  }
    #|  if code != 0 || !mbtx_is_file(abs_stl) {
    #|    return false
    #|  }
    #|  let size = @fs.file_size(abs_stl) catch { _ => 0L }
    #|  size > 0L
    #|}
    #|
    #|///|
    #|async fn mbtx_step_to_stl(step_path : String, stl_path : String) -> Unit {
    #|  if !mbtx_is_file(step_path) {
    #|    mbtx_fail("no STEP file at " + step_path + "; cannot export STL", 1)
    #|  }
    #|  mbtx_mkdir_parent(stl_path)
    #|  match mbtx_find_executable(["solidcraft-cli"]) {
    #|    Some(sc) =>
    #|      if mbtx_sc_step_to_stl(sc, step_path, stl_path) {
    #|        return
    #|      }
    #|    None => ()
    #|  }
    #|  match mbtx_find_executable(["occt-draw", "DRAWEXE", "draw"]) {
    #|    Some(occt) =>
    #|      if mbtx_occt_step_to_stl(occt, step_path, stl_path) {
    #|        return
    #|      }
    #|    None => ()
    #|  }
    #|  mbtx_fail(
    #|    "neither solidcraft-cli nor occt-draw/DRAWEXE found (checked ~/tools/bin and PATH)",
    #|    1,
    #|  )
    #|}
    #|
    #|///|
    #|async fn mbtx_moon_run(
    #|  repo_root : String,
    #|  script_rel : String,
    #|  script_args : Array[String],
    #|) -> (Int32, String) {
    #|  let script = repo_root + "/" + script_rel
    #|  if repo_root == "" || repo_root == "." || !mbtx_is_file(script) {
    #|    return (-1, "repository helper not found: " + script)
    #|  }
    #|  let args : Array[String] = ["run", "--quiet", script, "--"]
    #|  for arg in script_args {
    #|    args.push(arg)
    #|  }
    #|  let result = @process.collect_output_merged("moon", args) catch {
    #|    err => return (-1, err.to_string())
    #|  }
    #|  let (code, output) = result
    #|  (code, output.text())
    #|}
    #|
    #|///|
    #|async fn mbtx_open_in_solidcraft(step_path : String) -> Unit {
    #|  let open_code = @process.run("open", [
    #|    "-a", "SolidCraft", mbtx_abs_path(step_path),
    #|  ]) catch {
    #|    _ => -1
    #|  }
    #|  if open_code != 0 {
    #|    mbtx_fail(
    #|      "could not open SolidCraft. Is the app installed? The view file is at: " +
    #|      step_path,
    #|      1,
    #|    )
    #|  }
    #|  let _ = @process.run("osascript", [
    #|    "-e", "tell application \"SolidCraft\" to activate",
    #|  ]) catch {
    #|    _ => -1
    #|  }
    #|}
    #|
    #|///|
    #|async fn mbtx_run_design_cli(
    #|  args : Array[String],
    #|  prog : String,
    #|  description : String,
    #|  default_name : String,
    #|  repo_root_arg : String,
    #|  build : () -> @cad.Design,
    #|) -> Unit {
    #|  let opts = match mbtx_parse_args(args, prog, description, default_name) {
    #|    None => return
    #|    Some(value) => value
    #|  }
    #|  let repo_root = if repo_root_arg != "" {
    #|    repo_root_arg
    #|  } else {
    #|    match @env.get_env_var("MOONBIT_STEP_ROOT") {
    #|      Some(value) if value != "" => value
    #|      _ => "."
    #|    }
    #|  }
    #|  let design = build()
    #|  let derived_requested = opts.stl_requested ||
    #|    opts.threemf_requested ||
    #|    opts.png_requested
    #|  let default_view_base = if repo_root != "." && repo_root != "" {
    #|    repo_root + "/_build/solidcraft-view/" + default_name
    #|  } else {
    #|    "_build/solidcraft-view/" + default_name
    #|  }
    #|  let live_view = opts.view_requested &&
    #|    opts.view is None &&
    #|    !opts.view_preprocess &&
    #|    !opts.headless &&
    #|    !derived_requested &&
    #|    !opts.no_step_output &&
    #|    opts.step is None &&
    #|    opts.eval is None
    #|  if live_view {
    #|    let script_path = default_view_base + ".json"
    #|    let leaves_dir = default_view_base + ".leaves"
    #|    mbtx_mkdir_parent(script_path)
    #|    design.write_solidcraft_script(script_path, leaves_dir=leaves_dir)
    #|    @builtin.eprintln("Wrote SolidCraft command script: " + script_path)
    #|    let python = repo_root + "/scripts/run_solidcraft_live.py"
    #|    if !mbtx_is_file(python) {
    #|      mbtx_fail(
    #|        "SolidCraft live runner not found at " + python,
    #|        1,
    #|      )
    #|    }
    #|    let py_args : Array[String] = [python, script_path]
    #|    if opts.verbose {
    #|      py_args.push("--verbose")
    #|    }
    #|    let result = @process.collect_output_merged("python3", py_args) catch {
    #|      err => mbtx_fail("failed to run SolidCraft live streamer: " + err.to_string(), 1)
    #|    }
    #|    let (code, output) = result
    #|    if code != 0 {
    #|      mbtx_fail(
    #|        "failed to stream " + script_path + " into SolidCraft: " + output.text(),
    #|        1,
    #|      )
    #|    } else if output.text().trim() != "" {
    #|      @builtin.eprintln(output.text().trim())
    #|    }
    #|    return
    #|  }
    #|  let mut written_step : String? = None
    #|  let mut step_source : String? = None
    #|  let mut temp_step : String? = None
    #|  let mut view_step : String? = None
    #|  let mut user_step_for_siblings : String? = None
    #|  if opts.eval is Some(path) {
    #|    mbtx_write_step_file(design, path, repo_root, strict=true)
    #|    written_step = Some(path)
    #|    step_source = Some(path)
    #|    user_step_for_siblings = Some(path)
    #|  } else if opts.view_requested {
    #|    let path = match opts.view {
    #|      Some(value) => value
    #|      None =>
    #|        match opts.step {
    #|          Some(value) => value
    #|          None => default_view_base + ".step"
    #|        }
    #|    }
    #|    mbtx_write_step_file(design, path, repo_root, strict=false)
    #|    written_step = Some(path)
    #|    step_source = Some(path)
    #|    view_step = Some(path)
    #|    user_step_for_siblings = Some(path)
    #|  } else if opts.step is Some(path) {
    #|    mbtx_write_step_file(design, path, repo_root, strict=false)
    #|    written_step = Some(path)
    #|    step_source = Some(path)
    #|    user_step_for_siblings = Some(path)
    #|  } else if derived_requested {
    #|    let path = "/tmp/mbtx-" + default_name + "-" + @env.now().to_string() +
    #|      ".step"
    #|    mbtx_write_step_file(design, path, repo_root, strict=false)
    #|    step_source = Some(path)
    #|    temp_step = Some(path)
    #|  } else if opts.headless {
    #|    let path = "/tmp/" + default_name + ".step"
    #|    mbtx_write_step_file(design, path, repo_root, strict=false)
    #|    written_step = Some(path)
    #|    step_source = Some(path)
    #|    user_step_for_siblings = Some(path)
    #|  } else if opts.no_step_output {
    #|    ()
    #|  } else {
    #|    @cad.write_text_file(mbtx_nominal_step(design), None)
    #|  }
    #|  match opts.gltf {
    #|    Some(path) => {
    #|      mbtx_mkdir_parent(path)
    #|      let text = design.to_gltf_checked() catch {
    #|        @cad.ExportError(msg) => mbtx_fail("glTF export failed: " + msg, 1)
    #|      }
    #|      @cad.write_text_file(text, Some(path))
    #|    }
    #|    None => ()
    #|  }
    #|  match opts.blend {
    #|    Some(path) => {
    #|      mbtx_mkdir_parent(path)
    #|      design.create_blender_file(path)
    #|    }
    #|    None => ()
    #|  }
    #|  match opts.bpy {
    #|    Some(path) => {
    #|      mbtx_mkdir_parent(path)
    #|      design.write_blender_python(Some(path))
    #|    }
    #|    None => ()
    #|  }
    #|  if derived_requested {
    #|    let source = match step_source {
    #|      Some(path) => path
    #|      None => {
    #|        let path = "/tmp/mbtx-" + default_name + "-" +
    #|          @env.now().to_string() + ".step"
    #|        mbtx_write_step_file(design, path, repo_root, strict=false)
    #|        temp_step = Some(path)
    #|        path
    #|      }
    #|    }
    #|    if opts.stl_requested {
    #|      let stl_path = match opts.stl {
    #|        Some(path) => path
    #|        None => mbtx_sibling_output(user_step_for_siblings, default_name, "stl")
    #|      }
    #|      mbtx_step_to_stl(source, stl_path)
    #|      @builtin.eprintln("Wrote " + stl_path)
    #|    }
    #|    if opts.threemf_requested {
    #|      let out_path = match opts.threemf {
    #|        Some(path) => path
    #|        None => mbtx_sibling_output(user_step_for_siblings, default_name, "3mf")
    #|      }
    #|      mbtx_mkdir_parent(out_path)
    #|      let command = prog + " " + args.join(" ")
    #|      let (code, output) = mbtx_moon_run(repo_root, "scripts/step-to-3mf", [
    #|        source, out_path, "--command", command, "--repo-dir", repo_root,
    #|      ])
    #|      if code != 0 {
    #|        mbtx_fail("failed to export 3MF from " + source + ": " + output, 1)
    #|      }
    #|      @builtin.eprintln("Wrote " + out_path)
    #|    }
    #|    if opts.png_requested {
    #|      let out_path = match opts.png {
    #|        Some(path) => path
    #|        None => mbtx_sibling_output(user_step_for_siblings, default_name, "png")
    #|      }
    #|      mbtx_mkdir_parent(out_path)
    #|      let (code, output) = mbtx_moon_run(repo_root, "scripts/render-step", [
    #|        source, out_path,
    #|      ])
    #|      if code != 0 {
    #|        mbtx_fail("failed to render PNG preview of " + source + ": " + output, 1)
    #|      }
    #|      @builtin.eprintln("Wrote " + out_path)
    #|    }
    #|  }
    #|  match temp_step {
    #|    Some(path) =>
    #|      @fs.remove(path, allow_missing=true) catch {
    #|        _ => ()
    #|      }
    #|    None => ()
    #|  }
    #|  if opts.view_requested && !opts.headless {
    #|    match view_step {
    #|      Some(path) => mbtx_open_in_solidcraft(path)
    #|      None => ()
    #|    }
    #|  }
    #|  if opts.headless {
    #|    match written_step {
    #|      Some(path) => println("Generated " + path)
    #|      None => ()
    #|    }
    #|  }
    #|}
  )
}
