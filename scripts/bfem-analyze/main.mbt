///|
/// Quick electrical estimation helper for Example 12 (bifilar electromagnet).
///
/// Usage:
///   moon run scripts/bfem-analyze -- --numPairs 10 --vertTurns 15 --wireWidth 1.0 --wireGap 0.2 \
///     --innerDiam 6.0 --rho 1.724e-8 --target-f0-hz 10000 --assumed-L-h 1e-3

///|
struct BfemReport {
  wire_width_mm : Double
  area_mm2 : Double
  area_m2 : Double
  helix_length_mm : Double
  helix_length_m : Double
  rho_ohm_m : Double
  rdc_est_ohm : Double
  cage_length_mm : Double?
  cage_volume_mm3 : Double?
  cage_segments : Int32?
  cage_rdc_est_ohm : Double?
  exit_length_mm : Double?
  exit_volume_mm3 : Double?
  exit_segments : Int32?
  exit_rdc_est_ohm : Double?
}

///|
struct Options {
  inner_diam : Double
  num_pairs : Int32
  num_segs : Int32
  vert_turns : Double
  wire_width : Double
  wire_gap : Double
  rho : Double
  nocoil : Bool
  nocage : Bool
  nowires : Bool
  nosupport : Bool
  target_f0_hz : Double?
  assumed_l_h : Double?
  sweep : Bool
  sweep_num_pairs : String?
  sweep_vert_turns : String?
  sweep_wire_width : String?
  sweep_wire_gap : String?
  top : Int32
}

///|
struct SweepRow {
  num_pairs : Int32
  vert_turns : Double
  wire_width : Double
  wire_gap : Double
  helix_length_m : Double
  rdc_ohm : Double
  c_proxy : Double
  cage_rdc_ohm : Double
  exit_rdc_ohm : Double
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
    rho: 1.724e-8,
    nocoil: false,
    nocage: false,
    nowires: false,
    nosupport: false,
    target_f0_hz: None,
    assumed_l_h: None,
    sweep: false,
    sweep_num_pairs: None,
    sweep_vert_turns: None,
    sweep_wire_width: None,
    sweep_wire_gap: None,
    top: 10,
  }
}

///|
fn parse_report_stderr(stderr_text : String) -> BfemReport raise Failure {
  let kv : Map[String, String] = Map([])
  let prefix = "bfem:report:"
  for raw in stderr_text.split("\n") {
    let line = raw.trim().to_owned()
    if !line.has_prefix(prefix) {
      continue
    }
    let rest = line[prefix.length():].to_owned()
    match rest.find("=") {
      Some(eq_idx) if eq_idx > 0 => {
        let key = rest[:eq_idx].to_owned()
        let val = rest[eq_idx + 1:].to_owned()
        kv[key] = val
      }
      _ => ()
    }
  }
  let required = [
    "wire_width_mm", "area_mm2", "area_m2", "helix_length_mm", "helix_length_m",
    "rho_ohm_m", "rdc_est_ohm",
  ]
  let missing : Array[String] = Array()
  for k in required {
    if !kv.contains(k) {
      missing.push(k)
    }
  }
  if !missing.is_empty() {
    let joined = missing.join(", ")
    raise Failure::Failure("Missing report keys: [\{joined}]")
  }
  let freq = fn(k : String) -> Double raise Failure {
    @string.parse_double(kv[k]) catch {
      _ => raise Failure::Failure("Invalid float for key \{k}: \{kv[k]}")
    }
  }
  let fopt = fn(k : String) -> Double? raise Failure {
    match kv.get(k) {
      Some(v) =>
        Some(
          @string.parse_double(v) catch {
            _ => raise Failure::Failure("Invalid float for key \{k}: \{v}")
          },
        )
      None => None
    }
  }
  let iopt = fn(k : String) -> Int32? raise Failure {
    match kv.get(k) {
      Some(v) => {
        let f = @string.parse_double(v) catch {
          _ => raise Failure::Failure("Invalid number for key \{k}: \{v}")
        }
        Some(f.to_int())
      }
      None => None
    }
  }
  {
    wire_width_mm: freq("wire_width_mm"),
    area_mm2: freq("area_mm2"),
    area_m2: freq("area_m2"),
    helix_length_mm: freq("helix_length_mm"),
    helix_length_m: freq("helix_length_m"),
    rho_ohm_m: freq("rho_ohm_m"),
    rdc_est_ohm: freq("rdc_est_ohm"),
    cage_length_mm: fopt("cage_length_mm"),
    cage_volume_mm3: fopt("cage_volume_mm3"),
    cage_segments: iopt("cage_segments"),
    cage_rdc_est_ohm: fopt("cage_rdc_est_ohm"),
    exit_length_mm: fopt("exit_length_mm"),
    exit_volume_mm3: fopt("exit_volume_mm3"),
    exit_segments: iopt("exit_segments"),
    exit_rdc_est_ohm: fopt("exit_rdc_est_ohm"),
  }
}

///|
fn required_capacitance_f0(
  assumed_l_h : Double,
  target_f0_hz : Double,
) -> Double {
  let w = 2.0 * @math.PI * target_f0_hz
  1.0 / (w * w * assumed_l_h)
}

///|
fn capacitance_proxy(
  helix_length_mm : Double,
  wire_width_mm : Double,
  wire_gap_mm : Double,
) -> Double {
  let eps = 1.0e-9
  let denom = if wire_gap_mm > eps { wire_gap_mm } else { eps }
  helix_length_mm * wire_width_mm / denom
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
fn fmt_fixed(value : Double, decimals : Int32) -> String {
  if value.is_nan() {
    return "nan"
  }
  if value.is_inf() {
    return if value < 0.0 { "-inf" } else { "inf" }
  }
  let neg = value < 0.0
  let abs_v = if neg { -value } else { value }
  let factor = @math.pow(10.0, decimals.to_double())
  let scaled = (abs_v * factor + 0.5).floor().to_int64()
  let mut divisor = 1L
  for _ in 0..<decimals {
    divisor *= 10L
  }
  let int_part = scaled / divisor
  let frac_part = scaled % divisor
  let sign = if neg && scaled != 0L { "-" } else { "" }
  if decimals <= 0 {
    return "\{sign}\{int_part}"
  }
  let frac_s = frac_part.to_string()
  let sb = StringBuilder()
  sb.write_string(sign)
  sb.write_string(int_part.to_string())
  sb.write_char('.')
  for _ in 0..<(decimals - frac_s.length()) {
    sb.write_char('0')
  }
  sb.write_string(frac_s)
  sb.to_string()
}

///|
fn pad_left(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let sb = StringBuilder()
  for _ in 0..<(width - s.length()) {
    sb.write_char(' ')
  }
  sb.write_string(s)
  sb.to_string()
}

///|
fn fmt_si(value : Double, unit : String) -> String {
  if value == 0.0 {
    return "0 \{unit}"
  }
  let prefixes : Array[(Double, String)] = [
    (1.0e-12, "p"),
    (1.0e-9, "n"),
    (1.0e-6, "µ"),
    (1.0e-3, "m"),
    (1.0, ""),
    (1.0e3, "k"),
    (1.0e6, "M"),
    (1.0e9, "G"),
  ]
  let abs_v = value.abs()
  let mut best_scale = 1.0
  let mut best_prefix = ""
  for item in prefixes {
    if abs_v >= item.0 {
      best_scale = item.0
      best_prefix = item.1
    }
  }
  "\{fmt_g(value / best_scale, 6)} \{best_prefix}\{unit}"
}

///|
fn parse_csv_ints(s : String?, default : Int32) -> Array[Int32] raise Failure {
  match s {
    None => [default]
    Some(raw) if raw.trim().is_empty() => [default]
    Some(raw) => {
      let out : Array[Int32] = Array()
      for part in raw.split(",") {
        let t = part.trim().to_owned()
        if t.is_empty() {
          continue
        }
        let v = @string.parse_int(t) catch {
          _ => raise Failure::Failure("Invalid int in CSV list: '\{t}'")
        }
        out.push(v)
      }
      out
    }
  }
}

///|
fn parse_csv_floats(
  s : String?,
  default : Double,
) -> Array[Double] raise Failure {
  match s {
    None => [default]
    Some(raw) if raw.trim().is_empty() => [default]
    Some(raw) => {
      let out : Array[Double] = Array()
      for part in raw.split(",") {
        let t = part.trim().to_owned()
        if t.is_empty() {
          continue
        }
        let v = @string.parse_double(t) catch {
          _ => raise Failure::Failure("Invalid float in CSV list: '\{t}'")
        }
        out.push(v)
      }
      out
    }
  }
}

///|
fn cmp_double(a : Double, b : Double) -> Int32 {
  if a < b {
    -1
  } else if a > b {
    1
  } else {
    0
  }
}

///|
fn format_sweep_results(rows : Array[SweepRow], top_n : Int32) -> Array[String] {
  let out : Array[String] = Array()
  if rows.is_empty() {
    out.push("no sweep results")
    return out
  }
  let sorted = rows.copy()
  sorted.sort_by(fn(a, b) {
    let c1 = cmp_double(-a.c_proxy, -b.c_proxy)
    if c1 != 0 {
      return c1
    }
    let c2 = cmp_double(a.rdc_ohm, b.rdc_ohm)
    if c2 != 0 {
      return c2
    }
    cmp_double(a.helix_length_m, b.helix_length_m)
  })
  out.push("\nsweep ranking (higher C_proxy better; lower Rdc better)")
  let header = "  numPairs vertTurns wireWidth wireGap | helix_m  Rdc_ohm  C_proxy | cage_Rdc exit_Rdc"
  out.push(header)
  let dashes = StringBuilder()
  dashes.write_string("  ")
  for _ in 0..<(header.length() - 2) {
    dashes.write_char('-')
  }
  out.push(dashes.to_string())
  let limit = if top_n > 1 { top_n } else { 1 }
  let count = if sorted.length() < limit { sorted.length() } else { limit }
  for idx in 0..<count {
    let r = sorted[idx]
    let line = "  " +
      pad_left(r.num_pairs.to_string(), 7) +
      " " +
      pad_left(fmt_g(r.vert_turns, 3), 8) +
      " " +
      pad_left(fmt_g(r.wire_width, 3), 8) +
      " " +
      pad_left(fmt_g(r.wire_gap, 3), 7) +
      " | " +
      pad_left(fmt_fixed(r.helix_length_m, 3), 6) +
      " " +
      pad_left(fmt_fixed(r.rdc_ohm, 4), 8) +
      " " +
      pad_left(fmt_g(r.c_proxy, 3), 7) +
      " | " +
      pad_left(fmt_fixed(r.cage_rdc_ohm, 4), 7) +
      " " +
      pad_left(fmt_fixed(r.exit_rdc_ohm, 4), 7)
    out.push(line)
  }
  out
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
  "Usage: bfem_analyze [--innerDiam 6.0] [--numPairs 10] [--numSegs 36] [--vertTurns 15.0] [--wireWidth 1.0] [--wireGap 0.2] [--rho 1.724e-8] [--nocoil] [--nocage] [--nowires] [--nosupport] [--target-f0-hz HZ --assumed-L-h H] [--sweep --sweep-numPairs ... --top 10]"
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
      "--rho" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, rho: v, }
          Err(e) => return Err(e)
        }
      "--nocoil" => opts = { ..opts, nocoil: true, }
      "--nocage" => opts = { ..opts, nocage: true, }
      "--nowires" => opts = { ..opts, nowires: true, }
      "--nosupport" => opts = { ..opts, nosupport: true, }
      "--target-f0-hz" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, target_f0_hz: Some(v), }
          Err(e) => return Err(e)
        }
      "--assumed-L-h" =>
        match parse_f() {
          Ok(v) => opts = { ..opts, assumed_l_h: Some(v), }
          Err(e) => return Err(e)
        }
      "--sweep" => opts = { ..opts, sweep: true, }
      "--sweep-numPairs" =>
        match next_val() {
          Ok(v) => opts = { ..opts, sweep_num_pairs: Some(v), }
          Err(e) => return Err(e)
        }
      "--sweep-vertTurns" =>
        match next_val() {
          Ok(v) => opts = { ..opts, sweep_vert_turns: Some(v), }
          Err(e) => return Err(e)
        }
      "--sweep-wireWidth" =>
        match next_val() {
          Ok(v) => opts = { ..opts, sweep_wire_width: Some(v), }
          Err(e) => return Err(e)
        }
      "--sweep-wireGap" =>
        match next_val() {
          Ok(v) => opts = { ..opts, sweep_wire_gap: Some(v), }
          Err(e) => return Err(e)
        }
      "--top" =>
        match parse_i() {
          Ok(v) => opts = { ..opts, top: v, }
          Err(e) => return Err(e)
        }
      _ => return Err((2, "error: unrecognized argument: \{raw}"))
    }
    i += 1
  }
  Ok(Some(opts))
}

///|
fn build_report_args(opts : Options) -> Array[String] {
  let cmd : Array[String] = [
    "run", "examples/12-bifilar-electromagnet", "--", "--report",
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
  cmd.push("--rho")
  cmd.push(opts.rho.to_string())
  cmd
}

///|
async fn run_bfem_report(opts : Options) -> Result[BfemReport, (Int32, String)] {
  let (code, _out_data, err_data) = @process.collect_output(
    "moon",
    build_report_args(opts),
  ) catch {
    err => return Err((1, "error: moon run failed: \{err}"))
  }
  let err_s = err_data.text() catch { _ => "" }
  if code != 0 {
    return Err((code, err_s))
  }
  let report = parse_report_stderr(err_s) catch {
    err => return Err((1, "\{err}"))
  }
  Ok(report)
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
    Ok(Some(opts)) =>
      if opts.sweep {
        let num_pairs_list = parse_csv_ints(
          opts.sweep_num_pairs,
          opts.num_pairs,
        ) catch {
          err => {
            @stdio.stderr.write("\{err}\n") catch {
              _ => ()
            }
            @env.exit(2)
            return
          }
        }
        let vert_turns_list = parse_csv_floats(
          opts.sweep_vert_turns,
          opts.vert_turns,
        ) catch {
          err => {
            @stdio.stderr.write("\{err}\n") catch {
              _ => ()
            }
            @env.exit(2)
            return
          }
        }
        let wire_width_list = parse_csv_floats(
          opts.sweep_wire_width,
          opts.wire_width,
        ) catch {
          err => {
            @stdio.stderr.write("\{err}\n") catch {
              _ => ()
            }
            @env.exit(2)
            return
          }
        }
        let wire_gap_list = parse_csv_floats(opts.sweep_wire_gap, opts.wire_gap) catch {
          err => {
            @stdio.stderr.write("\{err}\n") catch {
              _ => ()
            }
            @env.exit(2)
            return
          }
        }
        let total = num_pairs_list.length() *
          vert_turns_list.length() *
          wire_width_list.length() *
          wire_gap_list.length()
        println(
          "bfem_analyze: sweep variants=\{total} (this runs moon for each variant; first run may be slower)",
        )
        let rows : Array[SweepRow] = Array()
        for np in num_pairs_list {
          for vt in vert_turns_list {
            for ww in wire_width_list {
              for wg in wire_gap_list {
                let variant_opts = {
                  ..opts,
                  num_pairs: np,
                  vert_turns: vt,
                  wire_width: ww,
                  wire_gap: wg,
                }
                let report = match run_bfem_report(variant_opts) {
                  Ok(r) => r
                  Err((code, msg)) => {
                    @stdio.stderr.write(msg) catch {
                      _ => ()
                    }
                    @env.exit(code)
                    return
                  }
                }
                let c_proxy = capacitance_proxy(
                  report.helix_length_mm,
                  report.wire_width_mm,
                  wg,
                )
                rows.push({
                  num_pairs: np,
                  vert_turns: vt,
                  wire_width: ww,
                  wire_gap: wg,
                  helix_length_m: report.helix_length_m,
                  rdc_ohm: report.rdc_est_ohm,
                  c_proxy,
                  cage_rdc_ohm: report.cage_rdc_est_ohm.unwrap_or(0.0),
                  exit_rdc_ohm: report.exit_rdc_est_ohm.unwrap_or(0.0),
                })
              }
            }
          }
        }
        for line in format_sweep_results(rows, opts.top) {
          println(line)
        }
      } else {
        let report = match run_bfem_report(opts) {
          Ok(r) => r
          Err((code, msg)) => {
            @stdio.stderr.write(msg) catch {
              _ => ()
            }
            @env.exit(code)
            return
          }
        }
        println("bfem_analyze: helix-only geometry")
        println(
          "  helix length: \{fmt_g(report.helix_length_mm, 6)} mm (\{fmt_si(report.helix_length_m, "m")})",
        )
        println(
          "  cross-section area: \{fmt_g(report.area_mm2, 6)} mm^2 (\{fmt_g(report.area_m2, 6)} m^2)",
        )
        println("  rho: \{fmt_g(report.rho_ohm_m, 6)} ohm*m")
        println("  Rdc (helix-only): \{fmt_g(report.rdc_est_ohm, 6)} ohm")

        match report.cage_length_mm {
          Some(cage_len) => {
            println(
              "\nadditional conductors (rough, extrusion-axis assumption)",
            )
            println(
              "  cage: length \{fmt_g(cage_len, 6)} mm, volume \{fmt_g(report.cage_volume_mm3.unwrap_or(0.0), 6)} mm^3, segments \{report.cage_segments.unwrap_or(0)}, Rdc \{fmt_g(report.cage_rdc_est_ohm.unwrap_or(0.0), 6)} ohm",
            )
            println(
              "  exit wires: length \{fmt_g(report.exit_length_mm.unwrap_or(0.0), 6)} mm, volume \{fmt_g(report.exit_volume_mm3.unwrap_or(0.0), 6)} mm^3, segments \{report.exit_segments.unwrap_or(0)}, Rdc \{fmt_g(report.exit_rdc_est_ohm.unwrap_or(0.0), 6)} ohm",
            )
          }
          None => ()
        }

        match (opts.target_f0_hz, opts.assumed_l_h) {
          (Some(_), None) | (None, Some(_)) => {
            @stdio.stderr.write(
              "\nerror: provide both --target-f0-hz and --assumed-L-h (or neither)\n",
            ) catch {
              _ => ()
            }
            @env.exit(2)
          }
          (Some(tf0), Some(al)) => {
            let c_req = required_capacitance_f0(al, tf0)
            println("\nresonance feasibility (simple LC)")
            println("  assumed L: \{fmt_si(al, "H")}")
            println("  target f0: \{fmt_si(tf0, "Hz")}")
            println("  required C: \{fmt_si(c_req, "F")}")
          }
          (None, None) => ()
        }
      }
  }
}
