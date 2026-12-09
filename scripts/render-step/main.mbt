///|
/// Render a STEP file to a four-view PNG preview.
///
/// Prefers headless `solidcraft-cli` (importing the STEP once into a temporary
/// `.sc` file before snapping all four views; checking `~/tools/bin` first,
/// then `$PATH`) + `vectorcraft-cli` for fast cross-platform GPU rendering on
/// macOS and Linux. Falls back to OCCT `DRAWEXE`/`occt-draw` (piped via stdin)
/// and Inkscape when unavailable.
///
/// Usage:
///   moon run scripts/render-step -- <model.step> <preview.png>

///|
let sc_views : Array[(String, String)] = [
  ("iso", "iso"),
  ("top", "top"),
  ("front", "front"),
  ("side", "right"),
]

///|
let occt_views : Array[(String, String)] = [
  ("iso", "vviewparams -proj 1 -1 1 -up 0 0 1"),
  ("top", "vtop"),
  ("front", "vfront"),
  ("side", "vleft"),
]

///|
fn usage() -> Unit {
  println("Usage: render_step <step> <png>")
}

///|
fn path_parent(path : String) -> String {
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
fn path_basename(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  if last_slash >= 0 {
    path.unsafe_substring(start=last_slash + 1, end=path.length())
  } else {
    path
  }
}

///|
fn replace_all(s : String, old : String, replacement : String) -> String {
  if old == "" {
    return s
  }
  s.replace_all(old~, new=replacement)
}

///|
fn build_occt_draw_commands(
  step_path : String,
  ppm_path : String,
  view_cmd : String,
) -> String {
  "\npload ALL\nvinit V -width 512 -height 512\nvbackground -color WHITE\nReadStep D \{step_path}\nXDisplay D\nvsetdispmode 1\n\{view_cmd}\nvfit\n# Shading and lighting\nvlight clear\nvlight add directional -dir -1 -1 -1 -color WHITE\nvlight add ambient -color WHITE\nvfit\nvdump \{ppm_path}\nvclose ALL\nexit\n"
}

///|
fn apply_svg_template(template : String, views : Map[String, String]) -> String {
  let mut out = template
  for
    pair in [
      ("iso", "iso.png"),
      ("top", "top.png"),
      ("front", "front.png"),
      ("side", "side.png"),
    ] {
    let (key, placeholder) = pair
    match views.get(key) {
      Some(path) =>
        out = replace_all(
          out,
          "xlink:href=\"\{placeholder}\"",
          "xlink:href=\"\{path}\"",
        )
      None => ()
    }
  }
  out
}

///|
async fn is_regular_file(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let k = @fs.kind(path) catch { _ => return false }
  k == @fs.FileKind::Regular
}

///|
async fn is_dir(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let k = @fs.kind(path) catch { _ => return false }
  k == @fs.FileKind::Directory
}

///|
async fn non_empty_file(path : String) -> Bool {
  if !is_regular_file(path) {
    return false
  }
  let sz = @fs.file_size(path) catch { _ => 0L }
  sz > 0L
}

///|
async fn resolve_abs_path(p : String) -> String {
  let real = @fs.realpath(p) catch { _ => "" }
  if real != "" {
    return real
  }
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
async fn which_bin(name : String) -> String? {
  let (code, stdout) = @process.collect_stdout("which", [name]) catch {
    _ => return None
  }
  if code == 0 {
    let text = (stdout.text() catch { _ => "" }).trim().to_owned()
    if text != "" {
      return Some(text)
    }
  }
  None
}

///|
async fn find_tool(name : String) -> String? {
  let env_vars = @env.get_env_vars()
  match env_vars.get("HOME") {
    Some(home) => {
      let home_bin = home + "/tools/bin/" + name
      if is_regular_file(home_bin) &&
        (@fs.can_execute(home_bin) catch { _ => false }) {
        return Some(home_bin)
      }
    }
    None => ()
  }
  which_bin(name)
}

///|
async fn find_occt() -> String? {
  for cand in ["occt-draw", "DRAWEXE"] {
    match which_bin(cand) {
      Some(path) => return Some(path)
      None => ()
    }
  }
  None
}

///|
async fn find_template_path() -> String? {
  let candidates = ["scripts/view_template.svg", "view_template.svg"]
  for cand in candidates {
    if is_regular_file(cand) {
      return Some(resolve_abs_path(cand))
    }
  }
  let (code, stdout) = @process.collect_stdout("git", [
    "rev-parse", "--show-toplevel",
  ]) catch {
    _ => return None
  }
  if code == 0 {
    let root = (stdout.text() catch { _ => "" }).trim().to_owned()
    if root != "" {
      let p = root + "/scripts/view_template.svg"
      if is_regular_file(p) {
        return Some(p)
      }
    }
  }
  None
}

///|
async fn import_step_to_sc(
  sc : String,
  abs_step : String,
  sc_path : String,
) -> Bool {
  let result = @async.with_timeout_opt(120000, () => {
    let (code, _, _) = @process.collect_output(sc, [
      "--max-file-size", "2GB", "run", "--in", abs_step, "--save", sc_path, "--validation",
      "off", "--quiet",
    ]) catch {
      _ => return false
    }
    code == 0 && non_empty_file(sc_path)
  }) catch {
    _ => None
  }
  result.unwrap_or(false)
}

///|
async fn render_view_solidcraft(
  sc : String,
  input_path : String,
  png_path : String,
  view : String,
) -> Bool {
  let result = @async.with_timeout_opt(120000, () => {
    let (code, _, _) = @process.collect_output(sc, [
      "--max-file-size", "2GB", "snapshot", input_path, "--out", png_path, "--view",
      view, "--width", "800", "--height", "800", "--no-grid", "--no-axes",
    ]) catch {
      _ => return false
    }
    code == 0 && non_empty_file(png_path)
  }) catch {
    _ => None
  }
  result.unwrap_or(false)
}

///|
async fn render_view_occt(
  occt_bin : String,
  step_path : String,
  png_path : String,
  view_cmd : String,
) -> Bool {
  let ppm_path = replace_all(png_path, ".png", ".ppm")
  let draw_commands = build_occt_draw_commands(step_path, ppm_path, view_cmd)
  let ok = @async.with_timeout_opt(30000, () => {
    let (r_in, w_in) = @process.write_to_process() catch { _ => return false }
    let _ = w_in.write(draw_commands) catch { _ => () }
    w_in.close()
    let _ = @process.collect_output(occt_bin, [], stdin=r_in) catch {
      _ => return false
    }
    if is_regular_file(ppm_path) {
      let (sips_code, _, _) = @process.collect_output("sips", [
        "-s", "format", "png", ppm_path, "--out", png_path,
      ]) catch {
        _ => return false
      }
      @fs.remove(ppm_path, allow_missing=true) catch {
        _ => ()
      }
      return sips_code == 0 && non_empty_file(png_path)
    }
    false
  }) catch {
    _ => None
  }
  ok.unwrap_or(false)
}

///|
async fn composite_views(
  exporter_bin : String,
  views : Map[String, String],
  output_png : String,
  tmpdir : String,
) -> Bool {
  let template_path = match find_template_path() {
    Some(p) => p
    None => return false
  }
  let template_data = @fs.read_file(template_path) catch { _ => return false }
  let template_text = template_data.text() catch { _ => return false }
  let svg_content = apply_svg_template(template_text, views)
  let tmp_svg = tmpdir + "/composite.svg"
  @fs.write_file(tmp_svg, svg_content, create_mode=@fs.CreateOrTruncate) catch {
    _ => return false
  }
  let base = path_basename(exporter_bin)
  let args : Array[String] = if base.has_prefix("vectorcraft") {
    ["run", "--in", tmp_svg, "--export", output_png]
  } else {
    ["--export-filename=" + output_png, tmp_svg]
  }
  let (code, _, _) = @process.collect_output(exporter_bin, args) catch {
    _ => return false
  }
  @fs.remove(tmp_svg, allow_missing=true) catch {
    _ => ()
  }
  code == 0 && non_empty_file(output_png)
}

///|
async fn copy_file(src : String, dst : String) -> Bool {
  let data = @fs.read_file(src) catch { _ => return false }
  @fs.write_file(dst, data.binary(), create_mode=@fs.CreateOrTruncate) catch {
    _ => return false
  }
  true
}

///|
async fn main {
  let args = @env.args()
  let positional : Array[String] = Array()
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg.has_prefix("-") {
      @cli.eprintln("Error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      positional.push(arg)
    }
  }
  if positional.length() != 2 {
    usage()
    @env.exit(2)
    return
  }

  let step_path = positional[0]
  let out_path = positional[1]

  if !is_regular_file(step_path) {
    @cli.eprintln("Error: STEP file not found: \{step_path}")
    @env.exit(1)
    return
  }

  let out_parent = path_parent(out_path)
  if !is_dir(out_parent) {
    @cli.eprintln("Error: output directory does not exist: \{out_parent}")
    @env.exit(1)
    return
  }

  let sc = find_tool("solidcraft-cli")
  let occt = match sc {
    Some(_) => None
    None => find_occt()
  }
  if sc is None && occt is None {
    @cli.eprintln(
      "Error: neither solidcraft-cli nor occt-draw/DRAWEXE found (checked ~/tools/bin and PATH).",
    )
    @env.exit(1)
    return
  }

  let tmpdir = @fs.tmpdir(prefix="render-step-") catch {
    err => {
      @cli.eprintln("Error: failed to create temp directory: \{err}")
      @env.exit(1)
      return
    }
  }

  let mut exit_code = 0
  let views : Map[String, String] = Map([])
  match sc {
    Some(sc_bin) => {
      let abs_step = resolve_abs_path(step_path)
      let sc_model = tmpdir + "/model.sc"
      let sc_input = if import_step_to_sc(sc_bin, abs_step, sc_model) {
        sc_model
      } else {
        abs_step
      }
      for pair in sc_views {
        let (suffix, sc_view) = pair
        let png_path = tmpdir + "/" + suffix + ".png"
        if !render_view_solidcraft(sc_bin, sc_input, png_path, sc_view) {
          @cli.eprintln(
            "Error: solidcraft-cli failed to render \{suffix} view.",
          )
          exit_code = 1
          break
        }
        views[suffix] = png_path
      }
    }
    None =>
      match occt {
        Some(occt_bin) =>
          for pair in occt_views {
            let (suffix, view_cmd) = pair
            let png_path = tmpdir + "/" + suffix + ".png"
            if !render_view_occt(occt_bin, step_path, png_path, view_cmd) {
              @cli.eprintln("Error: failed to render the \{suffix} view.")
              exit_code = 1
              break
            }
            views[suffix] = png_path
          }
        None => exit_code = 1
      }
  }

  if exit_code == 0 {
    let compositor = match find_tool("vectorcraft-cli") {
      Some(vc) => Some(vc)
      None => which_bin("inkscape")
    }
    let composited = match compositor {
      Some(comp_bin) => composite_views(comp_bin, views, out_path, tmpdir)
      None => false
    }
    if !composited {
      match views.get("iso") {
        Some(iso_png) => {
          let _ = copy_file(iso_png, out_path)
          match compositor {
            Some(_) =>
              @cli.eprintln(
                "Note: compositing failed; wrote the isometric view only.",
              )
            None =>
              @cli.eprintln(
                "Note: neither vectorcraft-cli nor Inkscape found; wrote the isometric view only.",
              )
          }
        }
        None => exit_code = 1
      }
    }
  }

  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if exit_code != 0 {
    @env.exit(exit_code)
  }
}
