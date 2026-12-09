///|
/// Generate a FastHenry2 input deck from Example 12 conductor-network export.
///
/// Usage:
///   moon run scripts/bfem_fasthenry -- --out-inp /tmp/bfem.inp [--numPairs 10 ...]

///|
struct Options {
  inner_diam : Double
  num_pairs : Int32
  num_segs : Int32
  vert_turns : Double
  wire_width : Double
  wire_gap : Double
  nocoil : Bool
  nocage : Bool
  nowires : Bool
  nosupport : Bool
  out_inp : String
  sigma : Double
  nhinc : Int32
  nwinc : Int32
  fmin : Double
  fmax : Double
  ndec : Int32
}

///|
fn mm_to_m(mm : Double) -> Double {
  mm * 1.0e-3
}

///|
fn is_alnum(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9')
}

///|
fn sanitize_name(name : String) -> String {
  let sb = StringBuilder()
  let mut count = 0
  for ch in name {
    if count >= 40 {
      break
    }
    if is_alnum(ch) {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
    count += 1
  }
  sb.to_string()
}

///|
fn fmt_g(value : Double, sig : Int32) -> String {
  if value.is_nan() {
    return "nan"
  }
  if value.is_inf() {
    return if value < 0.0 { "-inf" } else { "inf" }
  }
  if value == 0.0 {
    return "0"
  }
  let neg = value < 0.0
  let abs_v = if neg { -value } else { value }
  let exp_f = @math.log10(abs_v).floor()
  let mut exp = exp_f.to_int()
  let scale = @math.pow(10.0, (sig - 1 - exp).to_double())
  let mut scaled = (abs_v * scale + 0.5).floor()
  let limit = @math.pow(10.0, sig.to_double())
  if scaled >= limit {
    scaled = scaled / 10.0
    exp += 1
  }
  let mut digits = scaled.to_int64().to_string()
  while digits.length() < sig {
    digits = "0" + digits
  }
  let mut end = digits.length()
  while end > 1 && digits[end - 1] == '0' {
    end -= 1
  }
  let trimmed = digits[:end].to_owned()
  let sign = if neg { "-" } else { "" }
  if exp < -4 || exp >= sig {
    let sb = StringBuilder()
    sb.write_string(sign)
    sb.write_view(trimmed[:1])
    if trimmed.length() > 1 {
      sb.write_char('.')
      sb.write_view(trimmed[1:])
    }
    sb.write_char('e')
    if exp >= 0 {
      sb.write_char('+')
    } else {
      sb.write_char('-')
    }
    let abs_exp = if exp < 0 { -exp } else { exp }
    if abs_exp < 10 {
      sb.write_char('0')
    }
    sb.write_string(abs_exp.to_string())
    sb.to_string()
  } else if exp >= 0 {
    let int_digits = exp + 1
    if trimmed.length() <= int_digits {
      let sb = StringBuilder()
      sb.write_string(sign)
      sb.write_string(trimmed)
      for _ in 0..<(int_digits - trimmed.length()) {
        sb.write_char('0')
      }
      sb.to_string()
    } else {
      let sb = StringBuilder()
      sb.write_string(sign)
      sb.write_view(trimmed[:int_digits])
      sb.write_char('.')
      sb.write_view(trimmed[int_digits:])
      sb.to_string()
    }
  } else {
    let sb = StringBuilder()
    sb.write_string(sign)
    sb.write_string("0.")
    for _ in 0..<(-exp - 1) {
      sb.write_char('0')
    }
    sb.write_string(trimmed)
    sb.to_string()
  }
}

///|
fn format_float(v : Double) -> String {
  fmt_g(v, 12)
}

///|
fn json_as_double(j : Json) -> Double? {
  match j {
    Json::Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn build_fasthenry_deck_from_json(
  text : String,
  sigma_s_per_m : Double,
  nhinc : Int32,
  nwinc : Int32,
  fmin_hz : Double,
  fmax_hz : Double,
  ndec : Int32,
) -> String raise Failure {
  let parsed = @json.parse(text) catch {
    err => raise Failure::Failure("Invalid JSON: \{err}")
  }
  let obj = match parsed {
    Json::Object(m) => m
    _ => raise Failure::Failure("JSON root must be an object")
  }
  match obj.get("schema") {
    Some(Json::String("bfem:conductor-network:v1")) => ()
    Some(other) =>
      raise Failure::Failure("Unexpected schema: \{other.stringify()}")
    None => raise Failure::Failure("Unexpected schema: None")
  }
  match obj.get("units") {
    Some(Json::String("mm")) => ()
    Some(other) =>
      raise Failure::Failure("Unexpected units: \{other.stringify()}")
    None => raise Failure::Failure("Unexpected units: None")
  }
  let width_mm = match obj.get("cross_section") {
    Some(Json::Object(cs)) =>
      match cs.get("width_mm") {
        Some(v) =>
          match json_as_double(v) {
            Some(w) => w
            None =>
              raise Failure::Failure("Missing numeric cross_section.width_mm")
          }
        None => raise Failure::Failure("Missing cross_section.width_mm")
      }
    _ => raise Failure::Failure("Missing cross_section object")
  }
  let w_m = mm_to_m(width_mm)
  let h_m = w_m

  let paths = match obj.get("paths") {
    Some(Json::Array(arr)) if !arr.is_empty() => arr
    _ => raise Failure::Failure("No paths found in conductor-network JSON")
  }
  let path_obj = match paths[0] {
    Json::Object(m) => m
    _ => raise Failure::Failure("First path must be an object")
  }
  let name = match path_obj.get("name") {
    Some(Json::String(s)) => s
    _ => "bfem:conductor:series"
  }
  let safe = sanitize_name(name)
  let pts = match path_obj.get("points") {
    Some(Json::Array(arr)) if arr.length() >= 2 => arr
    _ => raise Failure::Failure("Series path must have at least 2 points")
  }

  let sb = StringBuilder()
  sb.write_string(
    "* bfem FastHenry2 deck generated by scripts/bfem_fasthenry\n",
  )
  sb.write_string(".units m\n")
  sb.write_string(
    ".default sigma=\{format_float(sigma_s_per_m)} w=\{format_float(w_m)} h=\{format_float(h_m)} nhinc=\{nhinc} nwinc=\{nwinc}\n",
  )
  sb.write_string("\n")

  let node_names : Array[String] = Array()
  for i in 0..<pts.length() {
    match pts[i] {
      Json::Array(coords) if coords.length() == 3 =>
        match
          (
            json_as_double(coords[0]),
            json_as_double(coords[1]),
            json_as_double(coords[2]),
          ) {
          (Some(x_mm), Some(y_mm), Some(z_mm)) => {
            let node = "N_\{safe}_\{i}"
            node_names.push(node)
            sb.write_string(
              "\{node} x=\{format_float(mm_to_m(x_mm))} y=\{format_float(mm_to_m(y_mm))} z=\{format_float(mm_to_m(z_mm))}\n",
            )
          }
          _ => raise Failure::Failure("Invalid point coordinates at index \{i}")
        }
      _ => raise Failure::Failure("Invalid point at index \{i}")
    }
  }

  for i in 1..<node_names.length() {
    sb.write_string(
      "E_\{safe}_\{i - 1}_\{i} \{node_names[i - 1]} \{node_names[i]}\n",
    )
  }

  sb.write_string("\n")
  sb.write_string(
    ".external \{node_names[0]} \{node_names[node_names.length() - 1]} BFEM_IN_OUT\n",
  )
  sb.write_string(
    ".freq fmin=\{format_float(fmin_hz)} fmax=\{format_float(fmax_hz)} ndec=\{ndec}\n",
  )
  sb.write_string(".end\n")
  sb.to_string()
}

///|
fn split_flag_eq(arg : String) -> (String, String?) {
  match arg.find("=") {
    Some(idx) => (arg[:idx].to_owned(), Some(arg[idx + 1:].to_owned()))
    None => (arg, None)
  }
}

///|
fn usage() -> String {
  "Usage: bfem_fasthenry --out-inp <path.inp> [--innerDiam 6.0] [--numPairs 10] [--numSegs 36] [--vertTurns 15.0] [--wireWidth 1.0] [--wireGap 0.2] [--nocoil] [--nocage] [--nowires] [--nosupport] [--sigma 5.8e7] [--nhinc 1] [--nwinc 1] [--fmin 1.0] [--fmax 1.0] [--ndec 1]"
}

///|
fn parse_args(args : Array[String]) -> Result[Options?, (Int32, String)] {
  let mut inner_diam = 6.0
  let mut num_pairs = 10
  let mut num_segs = 36
  let mut vert_turns = 15.0
  let mut wire_width = 1.0
  let mut wire_gap = 0.2
  let mut nocoil = false
  let mut nocage = false
  let mut nowires = false
  let mut nosupport = false
  let mut out_inp : String? = None
  let mut sigma = 5.8e7
  let mut nhinc = 1
  let mut nwinc = 1
  let mut fmin = 1.0
  let mut fmax = 1.0
  let mut ndec = 1

  let mut i = 0
  while i < args.length() {
    let raw = args[i]
    if raw == "-h" || raw == "--help" {
      return Ok(None)
    }
    let (flag, eq_val) = split_flag_eq(raw)
    let next_val = fn() -> Result[String, (Int32, String)] {
      match eq_val {
        Some(v) => Ok(v)
        None => {
          i += 1
          if i >= args.length() {
            Err((2, "error: argument \{flag}: expected one argument"))
          } else {
            Ok(args[i])
          }
        }
      }
    }
    let parse_f = fn() -> Result[Double, (Int32, String)] {
      let s = match next_val() {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let v = @string.parse_double(s) catch {
        _ => return Err((2, "error: argument \{flag}: invalid float: '\{s}'"))
      }
      Ok(v)
    }
    let parse_i = fn() -> Result[Int32, (Int32, String)] {
      let s = match next_val() {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let v = @string.parse_int(s) catch {
        _ => return Err((2, "error: argument \{flag}: invalid int: '\{s}'"))
      }
      Ok(v)
    }
    match flag {
      "--innerDiam" =>
        match parse_f() {
          Ok(v) => inner_diam = v
          Err(e) => return Err(e)
        }
      "--numPairs" =>
        match parse_i() {
          Ok(v) => num_pairs = v
          Err(e) => return Err(e)
        }
      "--numSegs" =>
        match parse_i() {
          Ok(v) => num_segs = v
          Err(e) => return Err(e)
        }
      "--vertTurns" =>
        match parse_f() {
          Ok(v) => vert_turns = v
          Err(e) => return Err(e)
        }
      "--wireWidth" =>
        match parse_f() {
          Ok(v) => wire_width = v
          Err(e) => return Err(e)
        }
      "--wireGap" =>
        match parse_f() {
          Ok(v) => wire_gap = v
          Err(e) => return Err(e)
        }
      "--nocoil" => nocoil = true
      "--nocage" => nocage = true
      "--nowires" => nowires = true
      "--nosupport" => nosupport = true
      "--out-inp" =>
        match next_val() {
          Ok(v) => out_inp = Some(v)
          Err(e) => return Err(e)
        }
      "--sigma" =>
        match parse_f() {
          Ok(v) => sigma = v
          Err(e) => return Err(e)
        }
      "--nhinc" =>
        match parse_i() {
          Ok(v) => nhinc = v
          Err(e) => return Err(e)
        }
      "--nwinc" =>
        match parse_i() {
          Ok(v) => nwinc = v
          Err(e) => return Err(e)
        }
      "--fmin" =>
        match parse_f() {
          Ok(v) => fmin = v
          Err(e) => return Err(e)
        }
      "--fmax" =>
        match parse_f() {
          Ok(v) => fmax = v
          Err(e) => return Err(e)
        }
      "--ndec" =>
        match parse_i() {
          Ok(v) => ndec = v
          Err(e) => return Err(e)
        }
      _ => return Err((2, "error: unrecognized argument: \{raw}"))
    }
    i += 1
  }
  match out_inp {
    Some(p) =>
      Ok(
        Some({
          inner_diam,
          num_pairs,
          num_segs,
          vert_turns,
          wire_width,
          wire_gap,
          nocoil,
          nocage,
          nowires,
          nosupport,
          out_inp: p,
          sigma,
          nhinc,
          nwinc,
          fmin,
          fmax,
          ndec,
        }),
      )
    None => Err((2, "error: the following arguments are required: --out-inp"))
  }
}

///|
fn build_export_args(opts : Options, json_path : String) -> Array[String] {
  let cmd : Array[String] = [
    "run", "examples/12-bifilar-electromagnet", "--", "--export_conductor_network",
    json_path,
  ]
  if opts.nocoil {
    cmd.push("--nocoil")
  }
  if opts.nocage {
    cmd.push("--nocage")
  }
  if opts.nowires {
    cmd.push("--nowires")
  }
  if opts.nosupport {
    cmd.push("--nosupport")
  }
  cmd.push("--numPairs")
  cmd.push(opts.num_pairs.to_string())
  cmd.push("--vertTurns")
  cmd.push(opts.vert_turns.to_string())
  cmd.push("--wireWidth")
  cmd.push(opts.wire_width.to_string())
  cmd.push("--wireGap")
  cmd.push(opts.wire_gap.to_string())
  cmd.push("--innerDiam")
  cmd.push(opts.inner_diam.to_string())
  cmd.push("--numSegs")
  cmd.push(opts.num_segs.to_string())
  cmd
}

///|
async fn main {
  let args = @env.args()[1:].to_owned()
  match parse_args(args) {
    Ok(None) => println(usage())
    Err((code, msg)) => {
      @stdio.stderr.write("\{msg}\n") catch {
        _ => ()
      }
      @env.exit(code)
    }
    Ok(Some(opts)) => {
      let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
        "-d", "/tmp/bfem_centerlines_XXXXXX",
      ]) catch {
        err => {
          @stdio.stderr.write("error: mktemp failed: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      if mk_code != 0 {
        @stdio.stderr.write("error: mktemp failed\n") catch {
          _ => ()
        }
        @env.exit(1)
        return
      }
      let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
      let json_path = tmp_dir + "/centerlines.json"

      let (code, _out_data, err_data) = @process.collect_output(
        "moon",
        build_export_args(opts, json_path),
      ) catch {
        err => {
          let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
          @stdio.stderr.write("error: moon run failed: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      if code != 0 {
        let err_s = err_data.text() catch { _ => "" }
        @stdio.stderr.write(err_s) catch {
          _ => ()
        }
        let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
        @env.exit(code)
        return
      }

      let data = @fs.read_file(json_path) catch {
        err => {
          let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
          @stdio.stderr.write("error: cannot read \{json_path}: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let text = data.text() catch { _ => "" }
      let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }

      let deck = build_fasthenry_deck_from_json(
        text,
        opts.sigma,
        opts.nhinc,
        opts.nwinc,
        opts.fmin,
        opts.fmax,
        opts.ndec,
      ) catch {
        err => {
          @stdio.stderr.write("\{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      @fs.write_file(opts.out_inp, deck) catch {
        err => {
          @stdio.stderr.write("error: cannot write \{opts.out_inp}: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      println("Wrote: \{opts.out_inp}")
      println("Note: This deck defines a single .external between BFEM IN/OUT.")
    }
  }
}
