///|
/// Air-only ballpark effective capacitance estimate for BFEM.
///
/// Usage:
///   moon run scripts/bfem-capacitance-air -- [--wireGap 0.2 --wireWidth 1.0 ...]

///|
const EPS0_F_PER_M : Double = 8.8541878128e-12

///|
struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
struct Seg {
  a : Vec3
  b : Vec3
  mid : Vec3
  dir : Vec3
  length_m : Double
  s_mid : Double
}

///|
#derive(Eq, Hash)
struct CellKey {
  x : Int32
  y : Int32
  z : Int32
}

///|
struct Options {
  inner_diam : Double
  num_pairs : Int32
  num_segs : Int32
  vert_turns : Double
  wire_width : Double
  wire_gap : Double
  nocage : Bool
  nocoil : Bool
  nowires : Bool
  nosupport : Bool
  search_mm : Double
  min_index_sep : Int32
  parallel_cos : Double
  k : Double
  dump_json : Bool
}

///|
fn default_options() -> Options {
  {
    inner_diam: 6.0,
    num_pairs: 10,
    num_segs: 36,
    vert_turns: 15.0,
    wire_width: 1.0,
    wire_gap: 0.2,
    nocage: false,
    nocoil: false,
    nowires: false,
    nosupport: false,
    search_mm: 3.0,
    min_index_sep: 50,
    parallel_cos: 0.95,
    k: 0.35,
    dump_json: false,
  }
}

///|
fn mm_to_m(mm : Double) -> Double {
  mm * 1.0e-3
}

///|
fn vsub(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z, }
}

///|
fn vadd(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z, }
}

///|
fn vscale(a : Vec3, s : Double) -> Vec3 {
  { x: a.x * s, y: a.y * s, z: a.z * s, }
}

///|
fn vdot(a : Vec3, b : Vec3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
fn vlen(a : Vec3) -> Double {
  vdot(a, a).sqrt()
}

///|
fn vunit(a : Vec3) -> Vec3 {
  let n = vlen(a)
  if n == 0.0 {
    { x: 0.0, y: 0.0, z: 0.0, }
  } else {
    { x: a.x / n, y: a.y / n, z: a.z / n, }
  }
}

///|
fn clamp(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn segment_distance_m(p1 : Vec3, q1 : Vec3, p2 : Vec3, q2 : Vec3) -> Double {
  let d1 = vsub(q1, p1)
  let d2 = vsub(q2, p2)
  let r = vsub(p1, p2)
  let a = vdot(d1, d1)
  let e = vdot(d2, d2)
  let f = vdot(d2, r)

  if a <= 1.0e-18 && e <= 1.0e-18 {
    return vlen(vsub(p1, p2))
  }
  if a <= 1.0e-18 {
    let t = clamp(f / e, 0.0, 1.0)
    let c2 = vadd(p2, vscale(d2, t))
    return vlen(vsub(p1, c2))
  }

  let c = vdot(d1, r)
  if e <= 1.0e-18 {
    let s = clamp(-c / a, 0.0, 1.0)
    let c1 = vadd(p1, vscale(d1, s))
    return vlen(vsub(c1, p2))
  }

  let b = vdot(d1, d2)
  let denom = a * e - b * b

  let mut s = if denom != 0.0 {
    clamp((b * f - c * e) / denom, 0.0, 1.0)
  } else {
    0.0
  }
  let mut t = (b * s + f) / e

  if t < 0.0 {
    t = 0.0
    s = clamp(-c / a, 0.0, 1.0)
  } else if t > 1.0 {
    t = 1.0
    s = clamp((b - c) / a, 0.0, 1.0)
  }

  let c1 = vadd(p1, vscale(d1, s))
  let c2 = vadd(p2, vscale(d2, t))
  vlen(vsub(c1, c2))
}

///|
fn json_as_double(j : Json) -> Double? {
  match j {
    Json::Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn load_series_from_json(text : String) -> (Array[Vec3], Double) raise Failure {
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
  let wire_width_mm = match obj.get("params") {
    Some(Json::Object(params)) =>
      match params.get("wireWidth_mm") {
        Some(v) =>
          match json_as_double(v) {
            Some(w) => w
            None =>
              raise Failure::Failure("Missing numeric params.wireWidth_mm")
          }
        None => raise Failure::Failure("Missing params.wireWidth_mm")
      }
    _ => raise Failure::Failure("Missing params object")
  }
  let paths = match obj.get("paths") {
    Some(Json::Array(arr)) if !arr.is_empty() => arr
    _ => raise Failure::Failure("No paths in JSON")
  }
  let path_obj = match paths[0] {
    Json::Object(m) => m
    _ => raise Failure::Failure("First path must be an object")
  }
  let pts = match path_obj.get("points") {
    Some(Json::Array(arr)) if arr.length() >= 2 => arr
    _ => raise Failure::Failure("Path has insufficient points")
  }
  let points_m : Array[Vec3] = Array()
  for p in pts {
    match p {
      Json::Array(coords) if coords.length() == 3 =>
        match
          (
            json_as_double(coords[0]),
            json_as_double(coords[1]),
            json_as_double(coords[2]),
          ) {
          (Some(x), Some(y), Some(z)) =>
            points_m.push({ x: mm_to_m(x), y: mm_to_m(y), z: mm_to_m(z), })
          _ => raise Failure::Failure("Invalid point coordinates")
        }
      _ => raise Failure::Failure("Invalid point")
    }
  }
  (points_m, mm_to_m(wire_width_mm))
}

///|
fn build_segments(points_m : Array[Vec3]) -> (Array[Seg], Double) raise Failure {
  let mut total = 0.0
  for i in 1..<points_m.length() {
    total += vlen(vsub(points_m[i], points_m[i - 1]))
  }
  if total <= 0.0 {
    raise Failure::Failure("Total length is zero")
  }
  let segs : Array[Seg] = Array()
  let mut s_acc = 0.0
  for i in 1..<points_m.length() {
    let a = points_m[i - 1]
    let b = points_m[i]
    let d = vsub(b, a)
    let len = vlen(d)
    if len <= 0.0 {
      continue
    }
    let mid = vadd(a, vscale(d, 0.5))
    let s_mid = (s_acc + 0.5 * len) / total
    segs.push({ a, b, mid, dir: vunit(d), length_m: len, s_mid, })
    s_acc += len
  }
  (segs, total)
}

///|
fn cell_key(p : Vec3, cell_m : Double) -> CellKey {
  {
    x: (p.x / cell_m).floor().to_int(),
    y: (p.y / cell_m).floor().to_int(),
    z: (p.z / cell_m).floor().to_int(),
  }
}

///|
fn estimate_ceff_air(
  segs : Array[Seg],
  wire_width_m : Double,
  search_m : Double,
  min_index_sep : Int32,
  parallel_cos : Double,
  k_factor : Double,
) -> (Double, Int32) {
  let cell_m = search_m
  let grid : Map[CellKey, Array[Int32]] = Map([])
  for i in 0..<segs.length() {
    let key = cell_key(segs[i].mid, cell_m)
    match grid.get(key) {
      Some(bucket) => bucket.push(i)
      None => grid[key] = [i]
    }
  }

  let mut ceff = 0.0
  let mut pairs = 0
  for i in 0..<segs.length() {
    let si = segs[i]
    let k0 = cell_key(si.mid, cell_m)
    for dx in -1..<=1 {
      for dy in -1..<=1 {
        for dz in -1..<=1 {
          let nk : CellKey = { x: k0.x + dx, y: k0.y + dy, z: k0.z + dz, }
          match grid.get(nk) {
            None => ()
            Some(bucket) =>
              for j in bucket {
                if j <= i {
                  continue
                }
                if j - i <= min_index_sep {
                  continue
                }
                let sj = segs[j]
                if vlen(vsub(si.mid, sj.mid)) > search_m {
                  continue
                }
                if vdot(si.dir, sj.dir).abs() < parallel_cos {
                  continue
                }
                let d_center = segment_distance_m(si.a, si.b, sj.a, sj.b)
                let raw_gap = d_center - wire_width_m
                let gap = if raw_gap > 1.0e-6 { raw_gap } else { 1.0e-6 }
                let overlap = if si.length_m < sj.length_m {
                  si.length_m
                } else {
                  sj.length_m
                }
                let area = wire_width_m * overlap
                let cij = k_factor * EPS0_F_PER_M * area / gap
                let ds = si.s_mid - sj.s_mid
                ceff += cij * (ds * ds)
                pairs += 1
              }
          }
        }
      }
    }
  }
  (ceff, pairs)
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
fn split_flag_eq(arg : String) -> (String, String?) {
  match arg.find("=") {
    Some(idx) => (arg[:idx].to_owned(), Some(arg[idx + 1:].to_owned()))
    None => (arg, None)
  }
}

///|
fn usage() -> String {
  "Usage: bfem_capacitance_air [--innerDiam 6.0] [--numPairs 10] [--numSegs 36] [--vertTurns 15.0] [--wireWidth 1.0] [--wireGap 0.2] [--nocage] [--nocoil] [--nowires] [--nosupport] [--search-mm 3.0] [--min-index-sep 50] [--parallel-cos 0.95] [--k 0.35] [--dump-json]"
}

///|
fn parse_args(args : Array[String]) -> Result[Options?, (Int32, String)] {
  let mut opts = default_options()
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
          Ok(v) => opts = { ..opts, inner_diam: v, }
          Err(e) => return Err(e)
        }
      "--numPairs" =>
        match parse_i() {
          Ok(v) => opts = { ..opts, num_pairs: v, }
          Err(e) => return Err(e)
        }
      "--numSegs" =>
        match parse_i() {
          Ok(v) => opts = { ..opts, num_segs: v, }
          Err(e) => return Err(e)
        }
      "--vertTurns" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, vert_turns: v, }
          Err(e) => return Err(e)
        }
      "--wireWidth" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, wire_width: v, }
          Err(e) => return Err(e)
        }
      "--wireGap" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, wire_gap: v, }
          Err(e) => return Err(e)
        }
      "--nocage" => opts = { ..opts, nocage: true, }
      "--nocoil" => opts = { ..opts, nocoil: true, }
      "--nowires" => opts = { ..opts, nowires: true, }
      "--nosupport" => opts = { ..opts, nosupport: true, }
      "--search-mm" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, search_mm: v, }
          Err(e) => return Err(e)
        }
      "--min-index-sep" =>
        match parse_i() {
          Ok(v) => opts = { ..opts, min_index_sep: v, }
          Err(e) => return Err(e)
        }
      "--parallel-cos" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, parallel_cos: v, }
          Err(e) => return Err(e)
        }
      "--k" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, k: v, }
          Err(e) => return Err(e)
        }
      "--dump-json" => opts = { ..opts, dump_json: true, }
      _ => return Err((2, "error: unrecognized argument: \{raw}"))
    }
    i += 1
  }
  Ok(Some(opts))
}

///|
fn build_export_args(opts : Options, json_path : String) -> Array[String] {
  let cmd : Array[String] = [
    "run",
    "examples/12-bifilar-electromagnet",
    "--",
    "--nostep",
    "--export_conductor_network",
    json_path,
    "--innerDiam",
    opts.inner_diam.to_string(),
    "--numPairs",
    opts.num_pairs.to_string(),
    "--numSegs",
    opts.num_segs.to_string(),
    "--vertTurns",
    opts.vert_turns.to_string(),
    "--wireWidth",
    opts.wire_width.to_string(),
    "--wireGap",
    opts.wire_gap.to_string(),
  ]
  if opts.nocage {
    cmd.push("--nocage")
  }
  if opts.nocoil {
    cmd.push("--nocoil")
  }
  if opts.nowires {
    cmd.push("--nowires")
  }
  if opts.nosupport {
    cmd.push("--nosupport")
  }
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
        "-d", "/tmp/bfem_cap_air_XXXXXX",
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
      let json_path = tmp_dir + "/bfem_conductor_network.json"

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
      if opts.dump_json {
        println("json: \{json_path}")
      }
      let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }

      let (points_m, wire_width_m) = load_series_from_json(text) catch {
        err => {
          @stdio.stderr.write("\{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let (segs, total_len) = build_segments(points_m) catch {
        err => {
          @stdio.stderr.write("\{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let (ceff, pairs) = estimate_ceff_air(
        segs,
        wire_width_m,
        mm_to_m(opts.search_mm),
        opts.min_index_sep,
        opts.parallel_cos,
        opts.k,
      )

      println("segments: \{segs.length()}")
      println("length_total: \{fmt_g(total_len, 6)} m")
      println("pairs_used: \{pairs}")
      println("C_eff_air_est: \{fmt_g(ceff, 6)} F")
      println("C_eff_air_est: \{fmt_g(ceff * 1.0e12, 6)} pF")
    }
  }
}
