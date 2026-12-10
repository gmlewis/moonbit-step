///|
/// Measure a STEP file with Open CASCADE and print JSON.
///
/// Development-time helper for golden-reference comparison. The component
/// library does not depend on OCCT.
///
/// Usage:
///   moon run scripts/measure-step-occt -- file.step [file.step ...]
///
/// Output (one JSON object per file):
///   {"path": ..., "solids": N, "bbox": [xmin,xmax,ymin,ymax,zmin,zmax],
///    "volume": V, "center_of_mass": [x,y,z], "solid_bboxes": [...],
///    "solid_volumes": [...]}
///
/// Exits 2 when OCCT is unavailable or no files are given.

///|
fn usage() -> Unit {
  println(
    "Measure a STEP file with Open CASCADE and print JSON.\n\nUsage:\n    measure_step_occt file.step [file.step ...]\n\nOutput (one JSON object per file):\n    {\"path\": ..., \"solids\": N, \"bbox\": [xmin,xmax,ymin,ymax,zmin,zmax],\n     \"volume\": V, \"solid_bboxes\": [...], \"solid_volumes\": [...]}\n\nExits 2 when OCCT is unavailable.",
  )
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
async fn find_draw() -> String? {
  for candidate in ["occt-draw", "DRAWEXE"] {
    let (code, stdout) = @process.collect_stdout("which", [candidate]) catch {
      _ => continue
    }
    if code == 0 {
      let path = (stdout.text() catch { _ => "" }).trim().to_owned()
      if path != "" {
        return Some(path)
      }
    }
  }
  None
}

///|
fn tcl_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch == '"' {
      sb.write_string("\\\"")
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn split_whitespace(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in s {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      if sb.to_string() != "" {
        out.push(sb.to_string())
        sb.reset()
      }
    } else {
      sb.write_char(ch)
    }
  }
  let rem = sb.to_string()
  if rem != "" {
    out.push(rem)
  }
  out
}

///|
fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in s {
    if ch == '\n' {
      let line = sb.to_string()
      if line.has_suffix("\r") {
        out.push(line.unsafe_substring(start=0, end=line.length() - 1))
      } else {
        out.push(line)
      }
      sb.reset()
    } else {
      sb.write_char(ch)
    }
  }
  let rem = sb.to_string()
  if rem != "" {
    if rem.has_suffix("\r") {
      out.push(rem.unsafe_substring(start=0, end=rem.length() - 1))
    } else {
      out.push(rem)
    }
  }
  out
}

///|
fn split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in s {
    if ch == sep {
      out.push(sb.to_string())
      sb.reset()
    } else {
      sb.write_char(ch)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn parse_double_opt(s : String) -> Double? {
  let t = s.trim().to_owned()
  if t == "" {
    return None
  }
  Some(@string.parse_double(t)) catch {
    _ => None
  }
}

///|
fn parse_int_opt(s : String) -> Int32? {
  let t = s.trim().to_owned()
  if t == "" {
    return None
  }
  Some(@string.parse_int(t)) catch {
    _ => None
  }
}

///|
fn strip_draw_prompt(line : String) -> String {
  // DRAWEXE in interactive/stdin mode may prefix lines with "Draw[1]> ".
  let trimmed = line.trim().to_owned()
  if trimmed.has_prefix("Draw[") {
    let mut i = 0
    for ch in trimmed {
      if ch == '>' {
        return trimmed
          .unsafe_substring(start=i + 1, end=trimmed.length())
          .trim()
          .to_owned()
      }
      i = i + 1
    }
  }
  trimmed
}

///|
fn is_num_char(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') ||
  ch == '-' ||
  ch == '+' ||
  ch == '.' ||
  ch == 'e' ||
  ch == 'E'
}

///|
fn extract_next_number(s : String, start : Int32) -> (Double, Int32)? {
  let n = s.length()
  let mut i = start
  while i < n {
    let c = s[i].to_int().unsafe_to_char()
    if is_num_char(c) {
      let mut j = i
      while j < n && is_num_char(s[j].to_int().unsafe_to_char()) {
        j = j + 1
      }
      let tok = s.unsafe_substring(start=i, end=j)
      match parse_double_opt(tok) {
        Some(v) => return Some((v, j))
        None => i = j
      }
    } else {
      i = i + 1
    }
  }
  None
}

///|
fn find_substring(haystack : String, needle : String) -> Int32? {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return Some(0)
  }
  if nlen > hlen {
    return None
  }
  for i in 0..<(hlen - nlen + 1) {
    let mut ok = true
    for j in 0..<nlen {
      if haystack[i + j] != needle[j] {
        ok = false
        break
      }
    }
    if ok {
      return Some(i)
    }
  }
  None
}

///|
fn parse_center_of_mass(stdout : String) -> Array[Double]? {
  let pos = match find_substring(stdout, "Center of Mass") {
    Some(p) => Some(p)
    None => find_substring(stdout, "Center of gravity")
  }
  match pos {
    None => None
    Some(p) => {
      let tail = stdout.unsafe_substring(start=p, end=stdout.length())
      let colon = match find_substring(tail, ":") {
        Some(c) => c + 1
        None => return None
      }
      let after = tail.unsafe_substring(start=colon, end=tail.length())
      let nums : Array[Double] = []
      let mut idx = 0
      while nums.length() < 3 {
        match extract_next_number(after, idx) {
          Some((v, next_idx)) => {
            nums.push(v)
            idx = next_idx
          }
          None => break
        }
      }
      if nums.length() == 3 {
        Some(nums)
      } else {
        None
      }
    }
  }
}

///|
fn parse_occt_output(
  path : String,
  stdout : String,
  csv_text : String,
) -> Json raise Failure {
  let mut solids = 0
  let lines = split_lines(stdout)
  for raw_line in lines {
    let line = strip_draw_prompt(raw_line)
    if line.contains("SOLID") &&
      !line.contains("COMPSOLID") &&
      line.contains(":") {
      let parts = split_char(line, ':')
      if parts.length() >= 2 {
        match parse_int_opt(parts[1]) {
          Some(n) => solids = n
          None => ()
        }
      }
    }
  }
  let mut overall : Array[Double]? = None
  for raw_line in lines {
    let line = strip_draw_prompt(raw_line)
    let parts = split_whitespace(line)
    if parts.length() == 6 {
      let vals : Array[Double] = []
      let mut all_ok = true
      for p in parts {
        match parse_double_opt(p) {
          Some(v) => vals.push(v)
          None => {
            all_ok = false
            break
          }
        }
      }
      if all_ok {
        overall = Some(vals)
      }
    }
  }
  let ov = match overall {
    Some(v) => v
    None => fail("could not parse overall bounding box")
  }
  // DRAW prints bbox as Xmin Ymin Zmin Xmax Ymax Zmax.
  let xmin = ov[0]
  let ymin = ov[1]
  let zmin = ov[2]
  let xmax = ov[3]
  let ymax = ov[4]
  let zmax = ov[5]

  let solid_bboxes : Array[Json] = []
  let solid_volumes : Array[Double] = []
  if csv_text != "" {
    for row in split_lines(csv_text) {
      let cols = split_char(row, ',')
      if cols.length() != 8 {
        continue
      }
      match
        (
          parse_double_opt(cols[1]),
          parse_double_opt(cols[2]),
          parse_double_opt(cols[3]),
          parse_double_opt(cols[4]),
          parse_double_opt(cols[5]),
          parse_double_opt(cols[6]),
          parse_double_opt(cols[7]),
        ) {
        (Some(vol), Some(x0), Some(y0), Some(z0), Some(x1), Some(y1), Some(z1)) => {
          solid_volumes.push(vol)
          solid_bboxes.push(
            Json::array([
              Json::number(x0),
              Json::number(x1),
              Json::number(y0),
              Json::number(y1),
              Json::number(z0),
              Json::number(z1),
            ]),
          )
        }
        _ => continue
      }
    }
  }
  let vol_json = if solid_volumes.length() > 0 {
    let mut total = 0.0
    for v in solid_volumes {
      total = total + v
    }
    Json::number(total)
  } else {
    Json::null()
  }
  let com_json = match parse_center_of_mass(stdout) {
    Some(com) =>
      Json::array([
        Json::number(com[0]),
        Json::number(com[1]),
        Json::number(com[2]),
      ])
    None => Json::null()
  }
  let solid_vols_json : Array[Json] = solid_volumes.map(fn(v) {
    Json::number(v)
  })
  let obj : Map[String, Json] = Map([
    ("path", Json::string(path)),
    ("solids", Json::number(solids.to_double())),
    (
      "bbox",
      Json::array([
        Json::number(xmin),
        Json::number(xmax),
        Json::number(ymin),
        Json::number(ymax),
        Json::number(zmin),
        Json::number(zmax),
      ]),
    ),
    ("volume", vol_json),
    ("center_of_mass", com_json),
    ("solid_bboxes", Json::array(solid_bboxes)),
    ("solid_volumes", Json::array(solid_vols_json)),
  ])
  Json::object(obj)
}

///|
fn build_tcl_script(step_path : String, csv_path : String) -> String {
  let step_escaped = tcl_escape(step_path)
  let csv_escaped = tcl_escape(csv_path)
  let sb = StringBuilder()
  sb.write_string("pload ALL\n")
  sb.write_string("testreadstep \"\{step_escaped}\" a\n")
  sb.write_string("puts [nbshapes a]\n")
  sb.write_string("puts [bounding a]\n")
  sb.write_string("puts [vprops a]\n")
  sb.write_string("explode a So\n")
  sb.write_string("set f [open \"\{csv_escaped}\" w]\n")
  sb.write_string("set n 0\n")
  sb.write_string("for {set i 1} {1} {incr i} {\n")
  sb.write_string("  if {[catch {set bb [bounding a_$i]} err]} { break }\n")
  sb.write_string("  set vp [vprops a_$i]\n")
  sb.write_string("  set mass 0\n")
  sb.write_string("  regexp {Mass\\s*:\\s*([-0-9.eE+]+)} $vp -> mass\n")
  sb.write_string("  puts $f \"$i,$mass,[join $bb ,]\"\n")
  sb.write_string("  incr n\n")
  sb.write_string("}\n")
  sb.write_string("if {$n == 0} {\n")
  sb.write_string("  set vp [vprops a]\n")
  sb.write_string("  set mass 0\n")
  sb.write_string("  regexp {Mass\\s*:\\s*([-0-9.eE+]+)} $vp -> mass\n")
  sb.write_string("  puts $f \"1,$mass,[join [bounding a] ,]\"\n")
  sb.write_string("}\n")
  sb.write_string("close $f\n")
  sb.write_string("exit\n")
  sb.to_string()
}

///|
async fn measure(path : String, tool : String) -> Json raise Failure {
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/step-measure-XXXXXX",
  ]) catch {
    err => fail("mktemp failed: \{err}")
  }
  if mk_code != 0 {
    fail("mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let csv_path = tmp_dir + "/solids.csv"
  let tcl = build_tcl_script(path, csv_path)
  let (r_in, w_in) = @process.write_to_process() catch {
    err => {
      let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
      fail("pipe failed: \{err}")
    }
  }
  let _ = w_in.write(tcl) catch { _ => () }
  w_in.close()
  // `-b` runs DRAWEXE in batch mode, so it never needs a display.
  let (code, stdout_data, stderr_data) = @process.collect_output(
    tool,
    ["-b"],
    stdin=r_in,
  ) catch {
    err => {
      let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
      fail("OCCT execution failed: \{err}")
    }
  }
  let stdout = stdout_data.text() catch { _ => "" }
  let stderr = stderr_data.text() catch { _ => "" }
  let csv_text = if (@fs.exists(csv_path) catch { _ => false }) {
    let data = @fs.read_file(csv_path) catch { _ => fail("cannot read csv") }
    data.text() catch {
      _ => ""
    }
  } else {
    ""
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  if code != 0 {
    fail(stdout + stderr)
  }
  parse_occt_output(path, stdout, csv_text)
}

///|
async fn main {
  let args = @env.args()
  if args.length() < 2 {
    usage()
    @env.exit(2)
    return
  }
  let tool = match find_draw() {
    Some(t) => t
    None => {
      eprintln("SKIP: OCCT (occt-draw or DRAWEXE) is not installed")
      @env.exit(2)
      return
    }
  }
  for i in 1..<args.length() {
    let arg = args[i]
    let exists = @fs.exists(arg) catch { _ => false }
    if !exists {
      let obj : Map[String, Json] = Map([
        ("path", Json::string(arg)),
        ("error", Json::string("file not found")),
      ])
      println(Json::object(obj).stringify())
      continue
    }
    let result : Json = measure(arg, tool) catch {
      err => {
        let obj : Map[String, Json] = Map([
          ("path", Json::string(arg)),
          ("error", Json::string(err.to_string())),
        ])
        Json::object(obj)
      }
    }
    println(result.stringify())
  }
}
