///|
/// Headless pure-MoonBit 3D animated GIF renderer CLI for glTF 2.0 +
/// `motions.json` (`gmlewis/step/motions@1`) + optional `explode.json`.

///|
priv struct CliArgs {
  gltf_path : String
  motions_path : String
  explode_path : String
  motion_name : String
  out_path : String
  width : Int32
  height : Int32
  frames : Int32
  delay_cs : Int32
  target_min_mb : Double
  target_max_mb : Double
  no_explode : Bool
  no_hud : Bool
  no_upscale : Bool
  show_help : Bool
}

///|
fn usage_text() -> String {
  let s =
    #|Usage: motion-gif --gltf <model.gltf|model.glb> --motions <motions.json> --out <out.gif> [options]
    #|
    #|Options:
    #|  --gltf <path>          Input glTF 2.0 (.gltf or uncompressed .glb) [required]
    #|  --motions <path>       Input motions.json (gmlewis/step/motions@1) [required]
    #|  --explode <path>       Optional explode.json for assembled <-> exploded demo
    #|  --motion <name>        Motion clip name (defaults to first clip)
    #|  --out <path.gif>       Output animated GIF path [required]
    #|  --width <px>           Base width in pixels (default: 640)
    #|  --height <px>          Base height in pixels (default: 480)
    #|  --frames <N>           Frame count (default: 72)
    #|  --delay-cs <cs>        Frame delay in centiseconds (default: 5 = 50ms / 20fps)
    #|  --target-min-mb <f>    Target minimum GIF size in MiB (default: 3.0)
    #|  --target-max-mb <f>    Target maximum GIF size in MiB (default: 10.0)
    #|  --no-explode           Disable exploded-view scheduling even if explode.json is passed
    #|  --no-hud               Disable top-left badge and bottom progress bar
    #|  --no-upscale           Disable automatic resolution/frame upscaling when under target-min-mb
    #|  -h, --help             Show this help
  s
}

///|
fn parse_int_arg(flag : String, raw : String) -> Result[Int32, String] {
  match parse_double_arg(flag, raw) {
    Ok(v) =>
      if v.floor() == v {
        Ok(v.to_int())
      } else {
        Err("invalid integer for \{flag}: \{raw}")
      }
    Err(e) => Err(e)
  }
}

///|
fn parse_double_arg(flag : String, raw : String) -> Result[Double, String] {
  let j = @json.parse(raw) catch {
    _ => return Err("invalid number for \{flag}: \{raw}")
  }
  match j {
    @json.Json::Number(v, ..) => Ok(v)
    _ => Err("invalid number for \{flag}: \{raw}")
  }
}

///|
fn parse_cli_args(args : Array[String]) -> Result[CliArgs, String] {
  let mut gltf_path = ""
  let mut motions_path = ""
  let mut explode_path = ""
  let mut motion_name = ""
  let mut out_path = ""
  let mut width = 640
  let mut height = 480
  let mut frames = 72
  let mut delay_cs = 5
  let mut target_min_mb = 3.0
  let mut target_max_mb = 10.0
  let mut no_explode = false
  let mut no_hud = false
  let mut no_upscale = false
  let mut show_help = false

  //
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    match arg {
      "-h" | "--help" => {
        show_help = true
        i += 1
      }
      "--no-explode" => {
        no_explode = true
        i += 1
      }
      "--no-hud" => {
        no_hud = true
        i += 1
      }
      "--no-upscale" => {
        no_upscale = true
        i += 1
      }
      "--gltf"
      | "--motions"
      | "--explode"
      | "--motion"
      | "--out"
      | "--width"
      | "--height"
      | "--frames"
      | "--delay-cs"
      | "--target-min-mb"
      | "--target-max-mb" => {
        if i + 1 >= args.length() {
          return Err("missing value for \{arg}")
        }
        let val = args[i + 1]
        match arg {
          "--gltf" => gltf_path = val
          "--motions" => motions_path = val
          "--explode" => explode_path = val
          "--motion" => motion_name = val
          "--out" => out_path = val
          "--width" =>
            match parse_int_arg(arg, val) {
              Ok(v) => width = v
              Err(e) => return Err(e)
            }
          "--height" =>
            match parse_int_arg(arg, val) {
              Ok(v) => height = v
              Err(e) => return Err(e)
            }
          "--frames" =>
            match parse_int_arg(arg, val) {
              Ok(v) => frames = v
              Err(e) => return Err(e)
            }
          "--delay-cs" =>
            match parse_int_arg(arg, val) {
              Ok(v) => delay_cs = v
              Err(e) => return Err(e)
            }
          "--target-min-mb" =>
            match parse_double_arg(arg, val) {
              Ok(v) => target_min_mb = v
              Err(e) => return Err(e)
            }
          "--target-max-mb" =>
            match parse_double_arg(arg, val) {
              Ok(v) => target_max_mb = v
              Err(e) => return Err(e)
            }
          _ => ()
        }
        i += 2
      }
      _ => return Err("unknown argument: \{arg}")
    }
  }

  //
  if show_help {
    return Ok({
      gltf_path,
      motions_path,
      explode_path,
      motion_name,
      out_path,
      width,
      height,
      frames,
      delay_cs,
      target_min_mb,
      target_max_mb,
      no_explode,
      no_hud,
      no_upscale,
      show_help,
    })
  }
  if gltf_path == "" {
    return Err("--gltf is required")
  }
  if motions_path == "" {
    return Err("--motions is required")
  }
  if out_path == "" {
    return Err("--out is required")
  }
  if width < 32 || height < 32 {
    return Err("--width and --height must be at least 32")
  }
  if frames < 1 {
    return Err("--frames must be at least 1")
  }
  if delay_cs < 2 {
    return Err("--delay-cs must be at least 2 (20ms)")
  }
  if target_max_mb <= 0.0 {
    return Err("--target-max-mb must be positive")
  }
  Ok({
    gltf_path,
    motions_path,
    explode_path,
    motion_name,
    out_path,
    width,
    height,
    frames,
    delay_cs,
    target_min_mb,
    target_max_mb,
    no_explode,
    no_hud,
    no_upscale,
    show_help,
  })
}

///|
fn fmt_fixed(v : Double, digits : Int32) -> String {
  let mut factor = 1.0
  for _ in 0..<digits {
    factor = factor * 10.0
  }
  let neg = v < 0.0
  let scaled = ((if neg { -v } else { v }) * factor + 0.5).to_int()
  let denom = factor.to_int()
  let whole = scaled / denom
  let frac = scaled % denom
  if digits <= 0 {
    return if neg { "-\{whole}" } else { "\{whole}" }
  }
  let mut frac_str = frac.to_string()
  for _ in 0..<(digits - frac_str.length()) {
    frac_str = "0" + frac_str
  }
  let sign = if neg { "-" } else { "" }
  "\{sign}\{whole}.\{frac_str}"
}

///|
fn ensure_parent_dir(path : String) -> Result[Unit, String] {
  let dir = path_dirname(path)
  if dir == "" || dir == "." || @fs.path_exists(dir) {
    return Ok(())
  }
  let mut cur = if dir.has_prefix("/") { "/" } else { "" }
  for part_view in dir.split("/") {
    let part = part_view.to_owned()
    if part == "" {
      continue
    }
    cur = if cur == "" {
      part
    } else if cur == "/" {
      "/" + part
    } else {
      cur + "/" + part
    }
    if !@fs.path_exists(cur) {
      @fs.create_dir(cur) catch {
        _ => return Err("cannot create directory: \{cur}")
      }
    }
  }
  Ok(())
}

///|
fn select_clip(
  doc : MotionsDoc,
  requested : String,
) -> Result[MotionClip, String] {
  if doc.motions.length() == 0 {
    return Err("motions.json contains no motion clips")
  }
  if requested == "" {
    return Ok(doc.motions[0])
  }
  for clip in doc.motions {
    if clip.name == requested || clip.label == requested {
      return Ok(clip)
    }
  }
  Err("motion clip not found: \{requested}")
}

///|
fn main {
  let cli = match parse_cli_args(@env.args()) {
    Ok(c) => c
    Err(e) => abort("error: \{e}\n\n\{usage_text()}")
  }
  if cli.show_help {
    println(usage_text())
    return
  }

  //
  // 1. Load glTF 2.0 scene, motions.json, and optional explode.json.
  let scene = match load_gltf_file(cli.gltf_path) {
    Ok(s) => s
    Err(e) => abort("error: \{e}")
  }
  if scene.parts.length() == 0 {
    abort("error: glTF scene contains no renderable triangle meshes")
  }
  let motions_doc = match load_motions_file(cli.motions_path) {
    Ok(m) => m
    Err(e) => abort("error: \{e}")
  }
  let clip = match select_clip(motions_doc, cli.motion_name) {
    Ok(c) => c
    Err(e) => abort("error: \{e}")
  }
  let explode_doc = if cli.explode_path != "" {
    match load_explode_file(cli.explode_path) {
      Ok(ed) => Some(ed)
      Err(e) => abort("error: \{e}")
    }
  } else {
    None
  }

  //
  // 2. Bind scene parts to motion tracks and optional explode specs.
  let (bound, has_explode) = bind_scene_motions(scene, clip, explode_doc)
  let use_explode = !cli.no_explode && has_explode && clip.supports_exploded
  let cfg : RenderConfig = {
    width: cli.width,
    height: cli.height,
    frames: cli.frames,
    delay_cs: cli.delay_cs,
    target_min_mb: cli.target_min_mb,
    target_max_mb: cli.target_max_mb,
    use_explode,
    show_hud: !cli.no_hud,
    auto_upscale: !cli.no_upscale,
  }

  //
  // 3. Render and encode tuned animated GIF.
  let res = match render_and_encode_tuned(scene, bound, clip, cfg) {
    Ok(r) => r
    Err(e) => abort("error: \{e}")
  }

  //
  // 4. Write output GIF and print summary line.
  match ensure_parent_dir(cli.out_path) {
    Ok(_) => ()
    Err(e) => abort("error: \{e}")
  }
  @fs.write_bytes_to_file(cli.out_path, res.bytes) catch {
    _ => abort("error: failed to write GIF to \{cli.out_path}")
  }
  let size_mb = res.bytes.length().to_double() / (1024.0 * 1024.0)
  let delay_ms = res.delay_cs * 10
  println(
    "\{cli.out_path} \{res.width}x\{res.height} N=\{res.frames} d=\{delay_ms}ms pal=\{res.palette_colors} size=\{fmt_fixed(size_mb, 2)}MB",
  )
}
