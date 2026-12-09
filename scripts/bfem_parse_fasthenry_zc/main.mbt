///|
/// Parse FastHenry `Zc.mat` for a 1-port BFEM deck and derive R/L.
///
/// Usage:
///   moon run scripts/bfem_parse_fasthenry_zc -- <path/to/Zc.mat>

///|
struct ZPoint {
  f_hz : Double
  r_ohm : Double
  x_ohm : Double
}

///|
fn is_digit(c : UInt16) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn floats_in_line(line : String) -> Array[Double] {
  let out : Array[Double] = Array()
  let n = line.length()
  let mut i = 0
  while i < n {
    let start = i
    let mut j = i
    let c0 = line[j]
    if c0 == '+' || c0 == '-' {
      j += 1
    }
    let digits_before_start = j
    while j < n && is_digit(line[j]) {
      j += 1
    }
    let has_before = j > digits_before_start
    let mut end_mantissa = if has_before { j } else { -1 }
    if j < n && line[j] == '.' {
      let after_dot = j + 1
      let mut k = after_dot
      while k < n && is_digit(line[k]) {
        k += 1
      }
      if k > after_dot {
        end_mantissa = k
      }
    }
    if end_mantissa < 0 {
      i += 1
      continue
    }
    let mut end = end_mantissa
    if end < n && (line[end] == 'e' || line[end] == 'E') {
      let mut k = end + 1
      if k < n && (line[k] == '+' || line[k] == '-') {
        k += 1
      }
      let exp_digits_start = k
      while k < n && is_digit(line[k]) {
        k += 1
      }
      if k > exp_digits_start {
        end = k
      }
    }
    let tok = line[start:end].to_owned()
    let parsed = Some(@string.parse_double(tok)) catch { _ => None }
    match parsed {
      Some(v) => {
        out.push(v)
        i = end
      }
      None => i += 1
    }
  }
  out
}

///|
fn looks_like_freq_line(line : String) -> Double? {
  if !line.to_lower().contains("freq") {
    return None
  }
  let nums = floats_in_line(line)
  if nums.is_empty() {
    None
  } else {
    Some(nums[nums.length() - 1])
  }
}

///|
fn parse_zpoints_from_text(text : String) -> Array[ZPoint] raise Failure {
  let points : Array[ZPoint] = Array()
  let mut cur_f : Double? = None
  for raw in text.split("\n") {
    let line = raw.trim().to_owned()
    if line.is_empty() {
      continue
    }
    match looks_like_freq_line(line) {
      Some(f) => {
        cur_f = Some(f)
        continue
      }
      None => ()
    }
    match cur_f {
      Some(f) => {
        let nums = floats_in_line(line)
        if nums.length() >= 2 {
          points.push({ f_hz: f, r_ohm: nums[0], x_ohm: nums[1], })
          cur_f = None
        }
      }
      None => ()
    }
  }
  if points.is_empty() {
    raise Failure::Failure("Could not find any (freq, Re, Im) data in Zc.mat")
  }
  points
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
fn format_table(pts : Array[ZPoint]) -> Array[String] {
  let out : Array[String] = Array()
  out.push("f_Hz\tR_ohm\tX_ohm\tL_H")
  for p in pts {
    let l_h = if p.f_hz <= 0.0 {
      0.0 / 0.0
    } else {
      p.x_ohm / (2.0 * @math.PI * p.f_hz)
    }
    out.push(
      "\{fmt_g(p.f_hz, 12)}\t\{fmt_g(p.r_ohm, 12)}\t\{fmt_g(p.x_ohm, 12)}\t\{fmt_g(l_h, 12)}",
    )
  }
  out
}

///|
fn usage() -> String {
  "Usage: bfem_parse_fasthenry_zc <Zc.mat>"
}

///|
fn parse_args(args : Array[String]) -> Result[String?, (Int32, String)] {
  let mut zc_path : String? = None
  for arg in args {
    if arg == "-h" || arg == "--help" {
      return Ok(None)
    }
    if arg.has_prefix("-") {
      return Err((2, "error: unrecognized argument: \{arg}"))
    }
    match zc_path {
      None => zc_path = Some(arg)
      Some(_) => return Err((2, "error: unexpected extra argument: \{arg}"))
    }
  }
  match zc_path {
    Some(p) => Ok(Some(p))
    None => Err((2, "error: the following arguments are required: zc"))
  }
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
    Ok(Some(path)) => {
      let data = @fs.read_file(path) catch {
        err => {
          @stdio.stderr.write("error: cannot read \{path}: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let text = data.text() catch {
        err => {
          @stdio.stderr.write("error: cannot decode \{path}: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let pts = parse_zpoints_from_text(text) catch {
        err => {
          @stdio.stderr.write("\{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      for line in format_table(pts) {
        println(line)
      }
    }
  }
}
