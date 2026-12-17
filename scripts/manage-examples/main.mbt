///|
/// Manage, validate, render, and update READMEs for curated moonbit-step examples.
///
/// Usage:
///   moon run scripts/manage-examples -- [target] [options]
///
/// Options:
///   target                Example number or 'all' (default: all)
///   --validate            Validate generated STEP files via scripts/validate-step
///   --no-mesh             Skip OCCT tessellation watertightness checks
///   --gmsh                Also tessellate with gmsh (requires gmsh)
///   --planarity-tol MM    Maximum PLANE-face deviation in mm (default: 0.01)
///   --render              Render four-view PNG previews into example directories
///   --readme              Update example README.md with variant commands & previews
///   --bpy                 Generate Blender Python scripts into bpy-out/
///   --blend               Generate and validate .blend files into bpy-out/
///   --no-check            Skip the internal `moon check` and `./test-all.sh` runs
///   --variant N           Process only variant N (1-based) of the target example
///   -h, --help            Show help

///|
struct CliOptions {
  target : String
  validate : Bool
  no_mesh : Bool
  gmsh : Bool
  planarity_tol : String
  render : Bool
  readme : Bool
  bpy : Bool
  blend : Bool
  no_check : Bool
  variant : Int32?
  show_help : Bool
}

///|
struct VariantData {
  config : Array[String]
  preview : String?
}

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
fn suite() -> Map[String, Array[Array[String]]] {
  Map([
    (
      "12",
      [
        ["--nocage", "--numPairs", "2", "--wireGap", "0.5", "--vertTurns", "1"],
        ["--nocoil", "--nowires", "--nosupport"],
        [],
      ],
    ),
    (
      "38",
      [
        ["--numTeeth", "12"],
        ["--numTeeth", "13", "--planetTeeth", "11", "--numElbows", "2"],
      ],
    ),
  ])
}

///|
fn usage() -> Unit {
  println(
    "Usage: manage_examples [target] [--validate] [--no-mesh] [--gmsh] [--planarity-tol MM] [--render] [--readme] [--bpy] [--blend] [--no-check] [--variant N]",
  )
}

///|
fn parse_positive_int(s : String) -> Result[Int32, String] {
  if s.length() == 0 {
    return Err("empty number")
  }
  let mut n = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return Err("not a positive integer: " + s)
    }
    n = n * 10 + (ch.to_int() - '0'.to_int())
  }
  if n < 1 {
    return Err("must be >= 1")
  }
  Ok(n)
}

///|
fn parse_args(args : Array[String]) -> Result[CliOptions, String] {
  let mut target = "all"
  let mut has_target = false
  let mut validate = false
  let mut no_mesh = false
  let mut gmsh = false
  let mut planarity_tol = "0.01"
  let mut render = false
  let mut readme = false
  let mut bpy = false
  let mut blend = false
  let mut no_check = false
  let mut variant : Int32? = None
  let mut show_help = false
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      show_help = true
    } else if arg == "--validate" {
      validate = true
    } else if arg == "--no-mesh" {
      no_mesh = true
    } else if arg == "--gmsh" {
      gmsh = true
    } else if arg == "--no-check" {
      no_check = true
    } else if arg == "--variant" {
      if i >= args.length() {
        return Err("missing value for --variant")
      }
      let parsed = match parse_positive_int(args[i]) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      variant = Some(parsed)
      i = i + 1
    } else if arg.has_prefix("--variant=") {
      let rest = arg.unsafe_substring(start=10, end=arg.length())
      let parsed = match parse_positive_int(rest) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      variant = Some(parsed)
    } else if arg == "--planarity-tol" {
      if i >= args.length() {
        return Err("missing value for --planarity-tol")
      }
      planarity_tol = args[i]
      i = i + 1
    } else if arg.has_prefix("--planarity-tol=") {
      planarity_tol = arg.unsafe_substring(start=16, end=arg.length())
    } else if arg == "--render" {
      render = true
    } else if arg == "--readme" {
      readme = true
    } else if arg == "--bpy" {
      bpy = true
    } else if arg == "--blend" {
      blend = true
    } else if arg.has_prefix("-") {
      return Err("unknown option: \{arg}")
    } else if !has_target {
      target = arg
      has_target = true
    } else {
      return Err("unexpected positional argument: \{arg}")
    }
  }
  Ok({
    target,
    validate,
    no_mesh,
    gmsh,
    planarity_tol,
    render,
    readme,
    bpy,
    blend,
    no_check,
    variant,
    show_help,
  })
}

///|
fn zfill2(s : String) -> String {
  if s.length() == 1 {
    "0" + s
  } else {
    s
  }
}

///|
fn join_strings(items : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i in 0..<items.length() {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(items[i])
  }
  sb.to_string()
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
fn is_old_multi_view_preview(name : String) -> Bool {
  if !name.has_prefix("preview-") || !name.has_suffix(".png") {
    return false
  }
  let stem = name.unsafe_substring(start=8, end=name.length() - 4)
  stem.contains("-")
}

///|
fn format_readme_update(
  existing_content : String,
  example_dir_name : String,
  variants : Array[VariantData],
) -> String {
  let before_marker = match existing_content.find("---") {
    Some(idx) => existing_content.unsafe_substring(start=0, end=idx)
    None => existing_content
  }
  let trimmed = before_marker.trim_end().to_owned()
  let num_part = match example_dir_name.find("-") {
    Some(idx) => example_dir_name.unsafe_substring(start=0, end=idx)
    None => example_dir_name
  }
  let sb = StringBuilder()
  sb.write_string(trimmed)
  sb.write_string("\n\n---\n")
  for idx in 0..<variants.length() {
    let i = idx + 1
    let data = variants[idx]
    let arg_str = join_strings(data.config, " ")
    sb.write_string("\n### Variant \{i}\n\n")
    sb.write_string(
      "Command line: `./run-example.sh \{num_part} \{arg_str}`\n\n",
    )
    match data.preview {
      Some(preview) => sb.write_string("![](\{preview})\n")
      None => sb.write_string("_[Render Failed]_\n")
    }
  }
  sb.write_string("\n")
  sb.to_string()
}

///|
fn build_validate_args(
  step_path : String,
  mesh : Bool,
  gmsh : Bool,
  planarity_tol : String,
) -> Array[String] {
  let args : Array[String] = ["run", "scripts/validate-step", "--"]
  if !mesh {
    args.push("--no-mesh")
  }
  if gmsh {
    args.push("--gmsh")
  }
  args.push("--planarity-tol")
  args.push(planarity_tol)
  args.push(step_path)
  args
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
        out = out.replace_all(
          old="xlink:href=\"\{placeholder}\"",
          new="xlink:href=\"\{path}\"",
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
async fn get_repo_root() -> String {
  let (code, stdout) = @process.collect_stdout("git", [
    "rev-parse", "--show-toplevel",
  ]) catch {
    _ => (1, b"")
  }
  if code == 0 {
    let root = (stdout.text() catch { _ => "" }).trim().to_owned()
    if root != "" {
      return root
    }
  }
  let (pcode, pout) = @process.collect_stdout("pwd", []) catch { _ => (1, b"") }
  if pcode == 0 {
    let cwd = (pout.text() catch { _ => "" }).trim().to_owned()
    if cwd != "" {
      return cwd
    }
  }
  "."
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
async fn find_svg_exporter() -> String? {
  match find_tool("vectorcraft-cli") {
    Some(vc) => Some(vc)
    None => which_bin("inkscape")
  }
}

///|
async fn find_example_dir(root : String, num : String) -> String? {
  let examples_root = root + "/examples"
  let entries = @fs.readdir(examples_root, sort=true) catch { _ => return None }
  let prefix = num + "-"
  for name in entries {
    if name.has_prefix(prefix) {
      let full = examples_root + "/" + name
      if is_dir(full) {
        return Some(full)
      }
    }
  }
  None
}

///|
async fn generate_step(
  root : String,
  num : String,
  config : Array[String],
  output_path : String,
) -> Bool {
  let run_script = root + "/run-example.sh"
  let cmd_args : Array[String] = [num]
  for c in config {
    cmd_args.push(c)
  }
  let out_fd = @process.redirect_to_file(
    output_path,
    create_mode=@fs.CreateOrTruncate,
  ) catch {
    err => {
      println("    FAILED: \{err}")
      return false
    }
  }
  let (code, stderr) = @process.collect_stderr(
    run_script,
    cmd_args,
    stdout=out_fd,
    cwd=root,
  ) catch {
    err => {
      println("    FAILED: \{err}")
      return false
    }
  }
  if code != 0 {
    let err_txt = (stderr.text() catch { _ => "" }).trim().to_owned()
    println("    FAILED: \{err_txt}")
    return false
  }
  true
}

///|
async fn generate_bpy(
  root : String,
  num : String,
  config : Array[String],
  bpy_path : String,
) -> Bool {
  let run_script = root + "/run-example.sh"
  let cmd_args : Array[String] = [num]
  for c in config {
    cmd_args.push(c)
  }
  cmd_args.push("--bpy")
  cmd_args.push(bpy_path)
  let (code, _, stderr) = @process.collect_output(
    run_script,
    cmd_args,
    cwd=root,
  ) catch {
    err => {
      println("    FAILED: \{err}")
      return false
    }
  }
  if code != 0 {
    let err_txt = (stderr.text() catch { _ => "" }).trim().to_owned()
    println("    FAILED: \{err_txt}")
    return false
  }
  true
}

///|
async fn validate_bpy(
  root : String,
  bpy_path : String,
  blend_path : String,
) -> Bool {
  let (code, _, stderr) = @process.collect_output(
    "moon",
    [
      "run", "--quiet", "scripts/validate-bpy", "--", "--blend", blend_path, bpy_path,
    ],
    cwd=root,
  ) catch {
    err => {
      println("    Blender validation FAILED: \{err}")
      return false
    }
  }
  if code != 0 {
    let err_txt = (stderr.text() catch { _ => "" }).trim().to_owned()
    println("    Blender validation FAILED: \{err_txt}")
    return false
  }
  true
}

///|
async fn validate_step(
  root : String,
  step_path : String,
  mesh : Bool,
  gmsh : Bool,
  planarity_tol : String,
) -> Bool {
  let args = build_validate_args(step_path, mesh, gmsh, planarity_tol)
  let (code, stdout, stderr) = @process.collect_output("moon", args, cwd=root) catch {
    err => {
      println("      validate_step error: \{err}")
      return false
    }
  }
  if code != 0 {
    let out_txt = stdout.text() catch { _ => "" }
    let mut printed_fail = false
    for line in out_txt.split("\n") {
      let s = line.trim().to_owned()
      if s.has_prefix("[FAIL]") {
        let rest = s.unsafe_substring(start=6, end=s.length()).trim().to_owned()
        println("      \{rest}")
        printed_fail = true
      }
    }
    if !printed_fail {
      let err_txt = (stderr.text() catch { _ => "" }).trim().to_owned()
      if err_txt != "" {
        println("      \{err_txt}")
      }
    }
    return false
  }
  true
}

///|
async fn import_step_to_sc(
  sc : String,
  step_path : String,
  sc_path : String,
) -> Bool {
  let result = @async.with_timeout_opt(120000, () => {
    let (code, _, _) = @process.collect_output(sc, [
      "run", "--in", step_path, "--save", sc_path, "--validation", "off", "--quiet",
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
      "snapshot", input_path, "--out", png_path, "--view", view, "--width", "800",
      "--height", "800", "--no-grid", "--no-axes",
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
  let ppm_path = png_path.replace_all(old=".png", new=".ppm")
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
  root : String,
  exporter_bin : String,
  views : Map[String, String],
  output_png : String,
  tmpdir : String,
) -> Bool {
  let template_path = root + "/scripts/view_template.svg"
  if !is_regular_file(template_path) {
    println("      SVG template not found at \{template_path}")
    return false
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
  let (code, _, stderr) = @process.collect_output(exporter_bin, args) catch {
    err => {
      println("      Compositing FAILED: \{err}")
      return false
    }
  }
  @fs.remove(tmp_svg, allow_missing=true) catch {
    _ => ()
  }
  if code != 0 {
    let err_txt = (stderr.text() catch { _ => "" }).trim().to_owned()
    println("      Compositing FAILED: \{err_txt}")
    return false
  }
  true
}

///|
async fn render_variant(
  root : String,
  sc_bin : String?,
  occt_bin : String?,
  exporter_bin : String,
  step_path : String,
  example_dir : String,
  idx : Int32,
) -> String? {
  let tmpdir = @fs.tmpdir(prefix="manage-examples-render-") catch {
    _ => return None
  }
  let temp_pngs : Map[String, String] = Map([])
  let mut rendered_ok = true
  match sc_bin {
    Some(sc) => {
      let sc_model = tmpdir + "/model.sc"
      let sc_input = if import_step_to_sc(sc, step_path, sc_model) {
        sc_model
      } else {
        step_path
      }
      for pair in sc_views {
        let (suffix, sc_view) = pair
        let png_path = tmpdir + "/" + suffix + ".png"
        if render_view_solidcraft(sc, sc_input, png_path, sc_view) {
          temp_pngs[suffix] = png_path
        } else {
          println("      Failed to render view \{suffix}")
          rendered_ok = false
          break
        }
      }
    }
    None =>
      match occt_bin {
        Some(occt) =>
          for pair in occt_views {
            let (suffix, cmd) = pair
            let png_path = tmpdir + "/" + suffix + ".png"
            if render_view_occt(occt, step_path, png_path, cmd) {
              temp_pngs[suffix] = png_path
            } else {
              println("      Failed to render view \{suffix}")
              rendered_ok = false
              break
            }
          }
        None => {
          println(
            "      Failed to render: neither solidcraft-cli nor occt-draw/DRAWEXE found",
          )
          rendered_ok = false
        }
      }
  }

  let mut result : String? = None
  if rendered_ok {
    let final_png_name = "preview-\{idx}.png"
    let final_png_path = example_dir + "/" + final_png_name
    if composite_views(root, exporter_bin, temp_pngs, final_png_path, tmpdir) {
      result = Some(final_png_name)
    }
  }
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  result
}

///|
async fn update_readme(
  example_dir : String,
  variants : Array[VariantData],
) -> Unit {
  let readme_path = example_dir + "/README.md"
  if !is_regular_file(readme_path) {
    return
  }
  let data = @fs.read_file(readme_path) catch { _ => return }
  let content = data.text() catch { _ => return }
  let updated = format_readme_update(
    content,
    path_basename(example_dir),
    variants,
  )
  @fs.write_file(readme_path, updated, create_mode=@fs.CreateOrTruncate) catch {
    _ => ()
  }
}

///|
async fn main {
  let opts = match parse_args(@env.args()) {
    Ok(o) => o
    Err(msg) => {
      @cli.eprintln("Error: \{msg}")
      usage()
      @env.exit(2)
      return
    }
  }
  if opts.show_help {
    usage()
    return
  }

  let root = get_repo_root()

  if !opts.no_check {
    // Run moon check first
    println("Running 'moon check'...")
    let (chk_code, chk_out, chk_err) = @process.collect_output(
      "moon",
      ["check"],
      cwd=root,
    ) catch {
      err => {
        println(
          "\nERROR: 'moon check' failed. Please fix the following errors before running this script again:\n",
        )
        println("\{err}")
        @env.exit(1)
        return
      }
    }
    if chk_code != 0 {
      println(
        "\nERROR: 'moon check' failed. Please fix the following errors before running this script again:\n",
      )
      println(chk_out.text() catch { _ => "" })
      println(chk_err.text() catch { _ => "" })
      @env.exit(1)
      return
    }
    println("  Check: OK")

    // Run test-all.sh
    println("Running './test-all.sh'...")
    let (test_code, test_out_data, test_err_data) = @process.collect_output(
      "./test-all.sh",
      [],
      cwd=root,
    ) catch {
      err => {
        println("\nERROR: './test-all.sh' failed to execute correctly:\n")
        println("\{err}")
        @env.exit(1)
        return
      }
    }
    let test_out = test_out_data.text() catch { _ => "" }
    if test_code != 0 {
      println("\nERROR: './test-all.sh' failed to execute correctly:\n")
      println(test_out)
      println(test_err_data.text() catch { _ => "" })
      @env.exit(1)
      return
    }
    if test_out.contains("failed: 0") {
      println("  Tests: OK")
    } else {
      println("\nERROR: './test-all.sh' reported failures:\n")
      for line in test_out.split("\n") {
        if line.contains("Total tests:") {
          println(line.to_owned())
        }
      }
      @env.exit(1)
      return
    }
  }

  let sc_bin = find_tool("solidcraft-cli")
  let occt_bin = find_occt()
  let exporter_bin = find_svg_exporter()

  if opts.render && exporter_bin is None {
    println(
      "Error: neither 'vectorcraft-cli' nor 'inkscape' found in PATH. Required for rendering.",
    )
    @env.exit(1)
    return
  }

  let all_suite = suite()
  let targets : Array[String] = if opts.target == "all" {
    let keys : Array[String] = Array()
    for k, _ in all_suite {
      keys.push(k)
    }
    keys.sort_by((a, b) => a.lexical_compare(b))
    keys
  } else {
    [opts.target]
  }

  let bpy_output_dir = root + "/bpy-out"
  if opts.bpy || opts.blend {
    @fs.mkdir(bpy_output_dir, recursive=true, allow_exist=true) catch {
      _ => ()
    }
  }

  for num in targets {
    let padded_num = zfill2(num)
    let configs = match all_suite.get(padded_num) {
      Some(c) => c
      None => {
        println("Example \{num} (padded: \{padded_num}) not found in SUITE.")
        @env.exit(1)
        return
      }
    }
    let example_dir = match find_example_dir(root, padded_num) {
      Some(d) => d
      None => {
        println("Example directory for \{padded_num} not found.")
        @env.exit(1)
        return
      }
    }

    println("Processing Example \{padded_num}...")

    // Cleanup old individual views if they exist
    if opts.render {
      let entries = @fs.readdir(example_dir, sort=true) catch { _ => [] }
      for name in entries {
        if is_old_multi_view_preview(name) {
          @fs.remove(example_dir + "/" + name, allow_missing=true) catch {
            _ => ()
          }
        }
      }
    }

    let selected_indices : Array[Int32] = match opts.variant {
      Some(v) => {
        if v < 1 || v > configs.length() {
          println(
            "Example \{padded_num} has \{configs.length()} variant(s); cannot select \{v}.",
          )
          @env.exit(1)
          return
        }
        [v - 1]
      }
      None => {
        let indices : Array[Int32] = Array()
        for i in 0..<configs.length() {
          indices.push(i)
        }
        indices
      }
    }

    let variants_processed : Array[VariantData] = Array()
    for idx in selected_indices {
      let i = idx + 1
      let config = configs[idx]
      let args_str = join_strings(config, " ")
      println("  [Set \{i}] Args: \{args_str}")
      if opts.bpy || opts.blend {
        let base_name = "example-\{padded_num}-\{i}"
        let bpy_file = bpy_output_dir + "/" + base_name + ".py"
        let blend_file = bpy_output_dir + "/" + base_name + ".blend"
        println("    Generating \{base_name}.py ...")
        if !generate_bpy(root, padded_num, config, bpy_file) {
          @env.exit(1)
          return
        }
        println(
          "    Validating \{base_name}.py and generating \{base_name}.blend ...",
        )
        if !validate_bpy(root, bpy_file, blend_file) {
          @env.exit(1)
          return
        }
      }

      let step_file = "/tmp/example-\{padded_num}-\{i}.step"
      if !generate_step(root, padded_num, config, step_file) {
        @env.exit(1)
        return
      }

      if opts.validate {
        if validate_step(
            root,
            step_file,
            !opts.no_mesh,
            opts.gmsh,
            opts.planarity_tol,
          ) {
          println("    Topology: OK")
        } else {
          println("    Topology: FAILED")
          @env.exit(1)
          return
        }
      }

      let mut preview : String? = None
      if opts.render {
        match exporter_bin {
          Some(exp_bin) => {
            preview = render_variant(
              root, sc_bin, occt_bin, exp_bin, step_file, example_dir, i,
            )
            match preview {
              Some(p) => println("    Render: SUCCESS (\{p})")
              None => {
                println("    Render: FAILED")
                @env.exit(1)
                return
              }
            }
          }
          None => {
            println("    Render: FAILED")
            @env.exit(1)
            return
          }
        }
      }

      variants_processed.push({ config, preview, })
    }

    if opts.readme {
      println("  Updating README.md...")
      update_readme(example_dir, variants_processed)
    }
  }
}
