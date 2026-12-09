///|
/// One-command proof: export BFEM conductor network and verify connectivity.
///
/// Usage:
///   moon run scripts/bfem-prove-single-wire -- [--numPairs 10 --vertTurns 15 ...]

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
  tol_mm : Double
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
    tol_mm: 1.0e-3,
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
  "Usage: bfem_prove_single_wire [--innerDiam 6.0] [--numPairs 10] [--numSegs 36] [--vertTurns 15.0] [--wireWidth 1.0] [--wireGap 0.2] [--nocage] [--nocoil] [--nowires] [--nosupport] [--tol-mm 1e-3]"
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
    match flag {
      "--innerDiam" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid float: '\{s}'"))
        }
        opts = { ..opts, inner_diam: v, }
      }
      "--numPairs" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_int(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid int: '\{s}'"))
        }
        opts = { ..opts, num_pairs: v, }
      }
      "--numSegs" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_int(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid int: '\{s}'"))
        }
        opts = { ..opts, num_segs: v, }
      }
      "--vertTurns" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid float: '\{s}'"))
        }
        opts = { ..opts, vert_turns: v, }
      }
      "--wireWidth" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid float: '\{s}'"))
        }
        opts = { ..opts, wire_width: v, }
      }
      "--wireGap" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid float: '\{s}'"))
        }
        opts = { ..opts, wire_gap: v, }
      }
      "--tol-mm" => {
        let s = match next_val() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let v = @string.parse_double(s) catch {
          _ => return Err((2, "error: argument \{flag}: invalid float: '\{s}'"))
        }
        opts = { ..opts, tol_mm: v, }
      }
      "--nocage" => opts = { ..opts, nocage: true, }
      "--nocoil" => opts = { ..opts, nocoil: true, }
      "--nowires" => opts = { ..opts, nowires: true, }
      "--nosupport" => opts = { ..opts, nosupport: true, }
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
fn build_verify_args(json_path : String, tol_mm : Double) -> Array[String] {
  [
    "run",
    "scripts/bfem-verify-connectivity",
    "--",
    json_path,
    "--tol-mm",
    tol_mm.to_string(),
  ]
}

///|
async fn run_passthrough(cmd : String, args : Array[String]) -> Int32 {
  let (code, out_data, err_data) = @process.collect_output(cmd, args) catch {
    err => {
      @stdio.stderr.write("error: failed to run \{cmd}: \{err}\n") catch {
        _ => ()
      }
      return 1
    }
  }
  let out_s = out_data.text() catch { _ => "" }
  let err_s = err_data.text() catch { _ => "" }
  if !out_s.is_empty() {
    @stdio.stdout.write(out_s) catch {
      _ => ()
    }
  }
  if !err_s.is_empty() {
    @stdio.stderr.write(err_s) catch {
      _ => ()
    }
  }
  code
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
        "-d", "/tmp/bfem_single_wire_XXXXXX",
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

      println("Exporting conductor network: \{json_path}")
      let export_code = run_passthrough(
        "moon",
        build_export_args(opts, json_path),
      )
      if export_code != 0 {
        let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
        @env.exit(export_code)
        return
      }

      println("\nVerifying connectivity...")
      let verify_code = run_passthrough(
        "moon",
        build_verify_args(json_path, opts.tol_mm),
      )
      let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
      if verify_code != 0 {
        @env.exit(verify_code)
      }
    }
  }
}
