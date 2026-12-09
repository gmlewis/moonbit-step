///|
/// Compute BFEM resonant frequency from equivalent L and C.
///
/// Usage:
///   moon run scripts/bfem-resonance -- --L-uH 120 --C-pF 800
///   moon run scripts/bfem-resonance -- --L-mH 1.0 --target-f0-hz 10000

///|
struct LC {
  l_h : Double
  c_f : Double
}

///|
struct Options {
  l_h : Double
  c_f : Double?
  target_f0_hz : Double?
}

///|
fn f0_hz(lc : LC) -> Double raise Failure {
  if lc.l_h <= 0.0 || lc.c_f <= 0.0 {
    raise Failure::Failure("L and C must be > 0")
  }
  1.0 / (2.0 * @math.PI * (lc.l_h * lc.c_f).sqrt())
}

///|
fn required_c_f(l_h : Double, target_f0_hz : Double) -> Double raise Failure {
  if l_h <= 0.0 || target_f0_hz <= 0.0 {
    raise Failure::Failure("L and target f0 must be > 0")
  }
  let w = 2.0 * @math.PI * target_f0_hz
  1.0 / (w * w * l_h)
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
  "Usage: bfem_resonance (--L-h VAL | --L-mH VAL | --L-uH VAL) [--C-f VAL | --C-nF VAL | --C-pF VAL] [--target-f0-hz VAL]"
}

///|
fn parse_args(args : Array[String]) -> Result[Options?, (Int32, String)] {
  let mut l_h : Double? = None
  let mut c_f : Double? = None
  let mut target_f0_hz : Double? = None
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
    match flag {
      "--L-h" | "--L-mH" | "--L-uH" => {
        if l_h is Some(_) {
          return Err(
            (2, "error: argument \{flag}: not allowed with other --L-* option"),
          )
        }
        let val_s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(val_s) catch {
          _ =>
            return Err(
              (2, "error: argument \{flag}: invalid float value: '\{val_s}'"),
            )
        }
        let scale = match flag {
          "--L-h" => 1.0
          "--L-mH" => 1.0e-3
          _ => 1.0e-6
        }
        l_h = Some(v * scale)
      }
      "--C-f" | "--C-nF" | "--C-pF" => {
        if c_f is Some(_) {
          return Err(
            (2, "error: argument \{flag}: not allowed with other --C-* option"),
          )
        }
        let val_s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(val_s) catch {
          _ =>
            return Err(
              (2, "error: argument \{flag}: invalid float value: '\{val_s}'"),
            )
        }
        let scale = match flag {
          "--C-f" => 1.0
          "--C-nF" => 1.0e-9
          _ => 1.0e-12
        }
        c_f = Some(v * scale)
      }
      "--target-f0-hz" => {
        let val_s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(val_s) catch {
          _ =>
            return Err(
              (2, "error: argument \{flag}: invalid float value: '\{val_s}'"),
            )
        }
        target_f0_hz = Some(v)
      }
      _ => return Err((2, "error: unrecognized argument: \{raw}"))
    }
    i += 1
  }
  match l_h {
    Some(l) => Ok(Some({ l_h: l, c_f, target_f0_hz, }))
    None =>
      Err((2, "error: one of the arguments --L-h --L-mH --L-uH is required"))
  }
}

///|
fn run_resonance(opts : Options) -> (Array[String], String?) {
  let out : Array[String] = Array()
  out.push("L = \{fmt_g(opts.l_h, 6)} H")
  match opts.c_f {
    Some(c) => {
      out.push("C = \{fmt_g(c, 6)} F")
      let f0 = f0_hz({ l_h: opts.l_h, c_f: c, }) catch {
        err => return (out, Some("\{err}"))
      }
      out.push("f0 = \{fmt_g(f0, 6)} Hz")
    }
    None => ()
  }
  match opts.target_f0_hz {
    Some(tf0) => {
      let c_req = required_c_f(opts.l_h, tf0) catch {
        err => return (out, Some("\{err}"))
      }
      out.push("C_required_for_f0(\{fmt_g(tf0, 6)} Hz) = \{fmt_g(c_req, 6)} F")
      out.push("  = \{fmt_g(c_req * 1.0e12, 6)} pF")
    }
    None => ()
  }
  if opts.c_f is None && opts.target_f0_hz is None {
    return (out, Some("Provide capacitance (--C-*) and/or --target-f0-hz"))
  }
  (out, None)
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
      let (lines, err_opt) = run_resonance(opts)
      for line in lines {
        println(line)
      }
      match err_opt {
        Some(msg) => {
          @stdio.stderr.write("\{msg}\n") catch {
            _ => ()
          }
          @env.exit(1)
        }
        None => ()
      }
    }
  }
}
