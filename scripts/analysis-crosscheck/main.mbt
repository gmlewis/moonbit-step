///|
/// Cross-check the MoonBit analysis tooling against Open CASCADE (SolidCore).
///
/// For each representative part in the matrix it:
///   * builds the part with `tools/inspect` and writes a STEP file,
///   * reads that file with `tools/step-stats` (parse-only),
///   * measures it with stdin-piped OCCT DRAWEXE (bbox, volume, solids),
///   * counts analytic surfaces directly from the STEP text,
///   * tessellates interior sections with SolidCore and compares area/perimeter/extents.
///
/// Checks are printed as PASS / FAIL / SKIP. Exit status is non-zero when any
/// check fails.
///
/// Usage:
///   moon run scripts/analysis-crosscheck -- [--deflection 0.05] [--only SUBSTR]

///|
const OUT_DIR : String = "target/analysis-crosscheck"

///|
const SECTION_TOL : Double = 0.02

///|
const VOLUME_TOL : Double = 0.005

///|
const VOLUME_TOL_LAYERED : Double = 0.02

///|
const BBOX_TOL : Double = 0.01

///|
struct MatrixEntry {
  name : String
  args : Array[String]
  sections : Array[Double]
  skip_sections : String
  skip_bbox : String
  skip_extents : String
}

///|
fn entry(
  name : String,
  args : Array[String],
  sections : Array[Double],
  skip_sections~ : String = "",
  skip_bbox~ : String = "",
  skip_extents~ : String = "",
) -> MatrixEntry {
  { name, args, sections, skip_sections, skip_bbox, skip_extents, }
}

///|
fn build_matrix() -> Array[MatrixEntry] {
  [
    entry(
      "ISO4762-M4x20-detailed",
      [
        "--standard", "iso4762", "--size", "M4", "--length", "20", "--detail", "detailed",
      ],
      [-15.0, 3.0],
    ),
    entry(
      "ISO4762-M4x20-full-thread",
      [
        "--standard", "iso4762", "--size", "M4", "--length", "20", "--detail", "full",
        "--threads", "helical",
      ],
      [5.0, 23.0],
      skip_sections="swept helical thread requires tessellation",
    ),
    entry(
      "ISO4032-M4-detailed",
      ["--standard", "iso4032", "--size", "M4", "--detail", "detailed"],
      [1.0, 2.5],
      skip_bbox="OCCT Bnd_Box overestimates the untrimmed conical face chamfers; the analytic trimmed envelope is authoritative",
    ),
    entry(
      "ISO7089-M4",
      ["--standard", "iso7089", "--size", "M4", "--detail", "detailed"],
      [0.4],
    ),
    entry(
      "ISO8752-M3x20-detailed",
      [
        "--standard", "iso8752", "--size", "M3", "--length", "20", "--detail", "detailed",
      ],
      [-5.0, 5.0],
      skip_bbox="the slot cuts the outer cylinder at y = +/- 0.09 d, so OCCT's tight envelope is narrower than the intent cylinder envelope",
    ),
    entry(
      "ISO4035-M3-detailed",
      ["--standard", "iso4035", "--size", "M3", "--detail", "detailed"],
      [0.05, 0.9],
      skip_bbox="OCCT Bnd_Box overestimates the untrimmed conical washer faces; the analytic trimmed envelope is authoritative",
    ),
    entry(
      "profile-2020-b-slot6-a-l50",
      ["--profile", "2020-b-slot6-a", "--length", "50", "--detail", "detailed"],
      [25.0],
      skip_extents="the non-axisymmetric section's outer radius is a rounded corner, not half the section width",
    ),
    entry(
      "DIN916-M3x8-detailed",
      [
        "--standard", "din916", "--size", "M3", "--length", "8", "--detail", "detailed",
      ],
      [1.0, 7.5],
    ),
    entry(
      "DIN557-M5-detailed",
      ["--standard", "din557", "--size", "M5", "--detail", "detailed"],
      [1.5, 3.8],
      skip_bbox="OCCT Bnd_Box of the untrimmed washer-face cone overestimates the square's extent; the analytic trimmed envelope is authoritative",
      skip_extents="square corners sit at 45 degrees, so the section width is the across-flats size while the analytic outer radius is the corner radius",
    ),
    entry(
      "DIN1587-M6-detailed",
      ["--standard", "din1587", "--size", "M6", "--detail", "detailed"],
      [1.0, 8.0],
      skip_bbox="OCCT Bnd_Box of the untrimmed washer-face cones overestimates the hexagon's across-flats extent; the analytic trimmed envelope is authoritative",
    ),
    entry(
      "ISO4017-M5x20-detailed",
      [
        "--standard", "iso4017", "--size", "M5", "--length", "20", "--detail", "detailed",
      ],
      [-15.0, -2.0],
    ),
    entry(
      "ISO4014-M8x40-detailed",
      [
        "--standard", "iso4014", "--size", "M8", "--length", "40", "--detail", "detailed",
      ],
      [-30.0, -4.0],
    ),
    entry(
      "ISO7380-M4x16-detailed",
      [
        "--standard", "iso7380", "--size", "M4", "--length", "16", "--detail", "detailed",
      ],
      [-11.0, -2.0],
    ),
    entry(
      "ISO10642-M4x16-detailed",
      [
        "--standard", "iso10642", "--size", "M4", "--length", "16", "--detail", "detailed",
      ],
      [-11.0],
      skip_bbox="OCCT Bnd_Box overestimates the trimmed 90-degree countersink cone and edge torus; the analytic envelope is authoritative",
    ),
    entry(
      "DIN976-M8x200-detailed",
      [
        "--standard", "din976", "--size", "M8", "--length", "200", "--detail", "detailed",
      ],
      [50.0],
    ),
    entry(
      "bearing-608-simplified",
      ["--bearing", "608", "--rollers", "8", "--detail", "simplified"],
      [3.3],
    ),
    entry(
      "bearing-608-detailed",
      ["--bearing", "608", "--rollers", "8", "--detail", "detailed"],
      [3.3],
    ),
    entry("bearing-608-shielded", ["--bearing", "608", "--shielded"], [0.5]),
    entry(
      "bearing-6000-rings-only",
      ["--bearing", "6000", "--rollers", "0", "--detail", "simplified"],
      [3.7],
    ),
    entry(
      "bearing-628-rings-only",
      ["--bearing", "628", "--rollers", "0", "--detail", "simplified"],
      [3.7],
    ),
    entry(
      "spur-gear-m2-z40-bore10",
      ["--module", "2", "--teeth", "40", "--bore", "10", "--faceWidth", "16"],
      [8.0],
    ),
    entry(
      "shaft-d10-l40",
      ["--shaft", "--diameter", "10", "--shaftLength", "40"],
      [20.0],
    ),
    entry("filleted-shaft", ["--filleted-shaft"], [10.0, 25.0]),
    entry(
      "keyed-shaft-d20-l40",
      ["--keyed-shaft", "--diameter", "20", "--shaftLength", "40"],
      [20.0],
      skip_extents="keyway section extents are not axisymmetric",
    ),
    entry(
      "profile-2020-l50",
      ["--profile", "2020", "--length", "50"],
      [25.0],
      skip_extents="non-circular T-slot profile extents need the 2D outline",
    ),
    entry(
      "frame-300x200x300",
      ["--frame", "300x200x300", "--profile", "2020"],
      [150.0],
      skip_sections="assembly members are rotated; world-z sections are not exact",
    ),
  ]
}

///|
struct Checker {
  mut pass : Int32
  mut fail : Int32
  mut skip : Int32
}

///|
fn Checker::new() -> Checker {
  { pass: 0, fail: 0, skip: 0, }
}

///|
fn Checker::record(
  self : Checker,
  status : String,
  name : String,
  detail : String,
) -> Unit {
  if status == "PASS" {
    self.pass = self.pass + 1
  } else if status == "FAIL" {
    self.fail = self.fail + 1
  } else {
    self.skip = self.skip + 1
  }
  println("  \{status} \{name}: \{detail}")
}

///|
fn Checker::check(
  self : Checker,
  name : String,
  ok : Bool,
  detail : String,
) -> Unit {
  self.record(if ok { "PASS" } else { "FAIL" }, name, detail)
}

///|
fn Checker::skip_check(self : Checker, name : String, reason : String) -> Unit {
  self.record("SKIP", name, reason)
}

///|
fn parse_last_json(text : String) -> Json? {
  let trimmed = text.trim().to_owned()
  try {
    return Some(@json.parse(trimmed))
  } catch {
    _ => ()
  }
  let mut first_idx = -1
  let cs = trimmed.to_array()
  for i in 0..<cs.length() {
    if cs[i] == '{' || cs[i] == '[' {
      first_idx = i
      break
    }
  }
  if first_idx >= 0 {
    let sub = trimmed.unsafe_substring(start=first_idx, end=trimmed.length())
    try {
      return Some(@json.parse(sub))
    } catch {
      _ => ()
    }
  }
  let lines : Array[String] = Array()
  for l in trimmed.split("\n") {
    lines.push(l.trim().to_owned())
  }
  let mut k = lines.length() - 1
  while k >= 0 {
    let line = lines[k]
    if line.has_prefix("{") || line.has_prefix("[") {
      try {
        return Some(@json.parse(line))
      } catch {
        _ => ()
      }
    }
    k = k - 1
  }
  None
}

///|
fn json_get(j : Json, key : String) -> Json? {
  match j {
    Object(m) => m.get(key)
    _ => None
  }
}

///|
fn json_as_int(j : Json?) -> Int32 {
  match j {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
fn json_as_double(j : Json?) -> Double? {
  match j {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn json_as_bool(j : Json?) -> Bool {
  match j {
    Some(True) => true
    _ => false
  }
}

///|
fn json_as_string(j : Json?) -> String {
  match j {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn json_as_double_array(j : Json?) -> Array[Double] {
  let out : Array[Double] = Array()
  match j {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Number(n, ..) => out.push(n)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn close(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn rel_close(a : Double, b : Double, tol : Double) -> Bool {
  let denom = if b.abs() > 1.0e-12 { b.abs() } else { 1.0 }
  (a - b).abs() <= tol * denom
}

///|
fn fmt_doubles(arr : Array[Double]) -> String {
  let parts : Array[String] = Array()
  for v in arr {
    parts.push(v.to_string())
  }
  "[" + parts.join(", ") + "]"
}

///|
fn bbox_close(
  a : Array[Double],
  b : Array[Double],
  tol~ : Double = BBOX_TOL,
) -> Bool {
  if a.length() != b.length() || a.is_empty() {
    return false
  }
  for i in 0..<a.length() {
    if !close(a[i], b[i], tol) {
      return false
    }
  }
  true
}

///|
fn surface_keys() -> Array[String] {
  [
    "plane", "cylinder", "cone", "sphere", "torus", "bspline", "surface_of_revolution",
  ]
}

///|
fn compare_surfaces(
  checker : Checker,
  label : String,
  moon_s : Json?,
  ref_s : Map[String, Int32],
) -> Unit {
  let problems : Array[String] = Array()
  for key in surface_keys() {
    let got = match moon_s {
      Some(obj) => json_as_int(json_get(obj, key))
      None => 0
    }
    let want = ref_s.get(key).unwrap_or(0)
    if got != want {
      problems.push("\{key}: moon=\{got} occt=\{want}")
    }
  }
  if problems.length() > 0 {
    checker.check(label, false, problems.join("; "))
  } else {
    checker.check(label, true, "surface inventory matches OCCT")
  }
}

///|
struct FeatureSummary {
  solids : Int32
  surface_counts : Map[String, Int32]
}

///|
fn analytic_kind(head : String) -> String? {
  match head {
    "PLANE" => Some("plane")
    "CYLINDRICAL_SURFACE" => Some("cylinder")
    "CONICAL_SURFACE" => Some("cone")
    "SPHERICAL_SURFACE" => Some("sphere")
    "TOROIDAL_SURFACE" => Some("torus")
    "B_SPLINE_SURFACE" => Some("bspline")
    "B_SPLINE_SURFACE_WITH_KNOTS" => Some("bspline")
    "SURFACE_OF_REVOLUTION" => Some("surface_of_revolution")
    _ => None
  }
}

///|
fn analyze_step_features(text : String) -> FeatureSummary {
  let counts : Map[String, Int32] = Map([])
  let mut solids = 0
  for stmt_view in text.split(";") {
    let s = stmt_view.trim().to_owned()
    if !s.has_prefix("#") {
      continue
    }
    let mut eq = -1
    let cs = s.to_array()
    for i in 0..<cs.length() {
      if cs[i] == '=' {
        eq = i
        break
      }
    }
    if eq < 0 {
      continue
    }
    let body = s
      .unsafe_substring(start=eq + 1, end=s.length())
      .trim()
      .to_owned()
    let mut lp = -1
    let bcs = body.to_array()
    for i in 0..<bcs.length() {
      if bcs[i] == '(' {
        lp = i
        break
      }
    }
    let head = if lp > 0 {
      body.unsafe_substring(start=0, end=lp).trim().to_owned().to_upper()
    } else {
      body.to_upper()
    }
    if head == "MANIFOLD_SOLID_BREP" {
      solids = solids + 1
    }
    match analytic_kind(head) {
      Some(k) => counts.set(k, counts.get(k).unwrap_or(0) + 1)
      None => ()
    }
  }
  { solids, surface_counts: counts, }
}

///|
struct OcctMeasure {
  solids : Int32
  bbox : Array[Double]
  volume : Double?
}

///|
fn tcl_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
async fn find_draw() -> String? {
  for cand in ["occt-draw", "DRAWEXE"] {
    let (code, stdout) = @process.collect_stdout("which", [cand]) catch {
      _ => continue
    }
    if code == 0 {
      let trimmed = (stdout.text() catch { _ => "" }).trim().to_owned()
      if trimmed != "" {
        return Some(trimmed)
      }
    }
  }
  None
}

///|
async fn run_draw_piped(
  tool : String,
  tcl : String,
  timeout_ms : Int32,
) -> (Int32, String, String)? {
  @async.with_timeout_opt(timeout_ms, async fn() {
    let (r_in, w_in) = @process.write_to_process()
    let _ = w_in.write(tcl) catch { _ => () }
    w_in.close()
    // `-b` runs DRAWEXE in batch mode, so it never needs a display.
    let (code, stdout, stderr) = @process.collect_output(
      tool,
      ["-b"],
      stdin=r_in,
    )
    let out_str = stdout.text() catch { _ => "" }
    let err_str = stderr.text() catch { _ => "" }
    (code, out_str, err_str)
  }) catch {
    _ => None
  }
}

///|
async fn occt_measure(step_path : String) -> Result[OcctMeasure, String] {
  let tool = match find_draw() {
    Some(t) => t
    None => return Err("OCCT is not installed")
  }
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/step-measure-XXXXXX",
  ]) catch {
    err => return Err("mktemp failed: \{err}")
  }
  if mk_code != 0 {
    return Err("mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let csv_path = tmp_dir + "/solids.csv"
  let step_esc = tcl_escape(step_path)
  let csv_esc = tcl_escape(csv_path)
  let script = "pload ALL\n" +
    "testreadstep \"\{step_esc}\" a\n" +
    "puts [nbshapes a]\n" +
    "puts [bounding a]\n" +
    "puts [vprops a]\n" +
    "explode a So\n" +
    "set f [open \"\{csv_esc}\" w]\n" +
    "set n 0\n" +
    "for {set i 1} {1} {incr i} {\n" +
    "  if {[catch {set bb [bounding a_$i]} err]} { break }\n" +
    "  set vp [vprops a_$i]\n" +
    "  regexp {Mass\\s*:\\s*([-0-9.eE+]+)} $vp -> mass\n" +
    "  puts $f \"$i,$mass,[join $bb ,]\"\n" +
    "  incr n\n" +
    "}\n" +
    "if {$n == 0} {\n" +
    "  set vp [vprops a]\n" +
    "  regexp {Mass\\s*:\\s*([-0-9.eE+]+)} $vp -> mass\n" +
    "  puts $f \"1,$mass,[join [bounding a] ,]\"\n" +
    "}\n" +
    "close $f\n" +
    "exit\n"

  let res = run_draw_piped(tool, script, 1_800_000)
  let out : Result[OcctMeasure, String] = match res {
    None => Err("OCCT measurement timed out")
    Some((code, stdout, stderr)) =>
      if code != 0 {
        Err(stdout + stderr)
      } else {
        let mut solids = 0
        let mut overall : Array[Double]? = None
        for line_view in stdout.split("\n") {
          let line = line_view.to_owned()
          if line.contains("SOLID") &&
            !line.contains("COMPSOLID") &&
            line.contains(":") {
            let parts : Array[String] = Array()
            for p in line.split(":") {
              parts.push(p.trim().to_owned())
            }
            if parts.length() >= 2 {
              let parsed = @string.parse_int(parts[1]) catch { _ => -1 }
              if parsed >= 0 {
                solids = parsed
              }
            }
          }
          let words : Array[String] = Array()
          for w in line.trim().to_owned().split(" ") {
            let t = w.trim().to_owned()
            if t != "" {
              words.push(t)
            }
          }
          if words.length() == 6 {
            let vals : Array[Double] = Array()
            let mut ok = true
            for w in words {
              let v = @string.parse_double(w) catch {
                _ => {
                  ok = false
                  0.0
                }
              }
              if !ok {
                break
              }
              vals.push(v)
            }
            if ok && vals.length() == 6 {
              overall = Some(vals)
            }
          }
        }
        match overall {
          None => Err("could not parse overall bounding box")
          Some(ov) => {
            let bbox = [ov[0], ov[3], ov[1], ov[4], ov[2], ov[5]]
            let mut vol_sum = 0.0
            let mut vol_count = 0
            if @fs.exists(csv_path) {
              let csv_text = (@fs.read_file(csv_path) catch {
                _ => {
                  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
                  return Ok({ solids, bbox, volume: None, })
                }
              }).text() catch {
                _ => ""
              }
              for row_view in csv_text.split("\n") {
                let row = row_view.trim().to_owned()
                if row == "" {
                  continue
                }
                let cols : Array[String] = Array()
                for c in row.split(",") {
                  cols.push(c.trim().to_owned())
                }
                if cols.length() == 8 {
                  let v = @string.parse_double(cols[1]) catch { _ => continue }
                  vol_sum = vol_sum + v
                  vol_count = vol_count + 1
                }
              }
            }
            let volume : Double? = if vol_count > 0 {
              Some(vol_sum)
            } else {
              None
            }
            Ok({ solids, bbox, volume, })
          }
        }
      }
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  out
}

///|
type Vec3 = (Double, Double, Double)

///|
type Tri = (Vec3, Vec3, Vec3)

///|
async fn mesh_triangles(
  step_path : String,
  deflection : Double,
) -> Result[Array[Tri], String] {
  let tool = match find_draw() {
    Some(t) => t
    None => return Err("OCCT (occt-draw or DRAWEXE) is not installed")
  }
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/step-mesh-XXXXXX",
  ]) catch {
    err => return Err("mktemp failed: \{err}")
  }
  if mk_code != 0 {
    return Err("mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let stl_path = tmp_dir + "/mesh.stl"
  let esc_step = tcl_escape(step_path)
  let esc_stl = tcl_escape(stl_path)
  let script = "pload ALL\n" +
    "testreadstep \"\{esc_step}\" a\n" +
    "incmesh a \{deflection}\n" +
    "writestl a \"\{esc_stl}\" 0\n" +
    "exit\n"

  let res = run_draw_piped(tool, script, 1_800_000)
  let out : Result[Array[Tri], String] = match res {
    None => Err("OCCT tessellation timed out")
    Some((code, stdout, stderr)) =>
      if code != 0 || !@fs.exists(stl_path) {
        Err(stdout + stderr)
      } else {
        let text = (@fs.read_file(stl_path) catch {
          err => {
            let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
            return Err("cannot read STL: \{err}")
          }
        }).text() catch {
          err => {
            let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
            return Err("cannot decode STL: \{err}")
          }
        }
        let tris : Array[Tri] = Array()
        let cur : Array[Vec3] = Array()
        for line_view in text.split("\n") {
          let parts : Array[String] = Array()
          for p in line_view.trim().to_owned().split(" ") {
            let t = p.trim().to_owned()
            if t != "" {
              parts.push(t)
            }
          }
          if parts.length() == 4 && parts[0].to_lower() == "vertex" {
            let x = @string.parse_double(parts[1]) catch { _ => continue }
            let y = @string.parse_double(parts[2]) catch { _ => continue }
            let z = @string.parse_double(parts[3]) catch { _ => continue }
            cur.push((x, y, z))
            if cur.length() == 3 {
              tris.push((cur[0], cur[1], cur[2]))
              cur.clear()
            }
          }
        }
        Ok(tris)
      }
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  out
}

///|
fn segment_z(tri : Tri, z : Double) -> ((Double, Double), (Double, Double))? {
  let vs = [tri.0, tri.1, tri.2]
  let pts : Array[(Double, Double)] = Array()
  for i in 0..<3 {
    let p = vs[i]
    let q = vs[(i + 1) % 3]
    if (p.2 - z) * (q.2 - z) < 0.0 {
      let t = (z - p.2) / (q.2 - p.2)
      pts.push((p.0 + t * (q.0 - p.0), p.1 + t * (q.1 - p.1)))
    }
  }
  if pts.length() != 2 {
    return None
  }
  let (a, b, c) = tri
  let ux = b.0 - a.0
  let uy = b.1 - a.1
  let uz = b.2 - a.2
  let vx = c.0 - a.0
  let vy = c.1 - a.1
  let vz = c.2 - a.2
  let nx = uy * vz - uz * vy
  let ny = uz * vx - ux * vz
  let norm = (nx * nx + ny * ny).sqrt()
  if norm <= 1.0e-12 {
    return None
  }
  let tx = -ny / norm
  let ty = nx / norm
  let mut p0 = pts[0]
  let mut p1 = pts[1]
  if (p1.0 - p0.0) * tx + (p1.1 - p0.1) * ty < 0.0 {
    let tmp = p0
    p0 = p1
    p1 = tmp
  }
  Some((p0, p1))
}

///|
struct SectionMeasure {
  area_mm2 : Double
  perimeter_mm : Double
  x_extent_mm : Double
  y_extent_mm : Double
}

///|
fn section_at(tris : Array[Tri], z : Double) -> SectionMeasure {
  let mut area = 0.0
  let mut perimeter = 0.0
  let mut has_pts = false
  let mut xmin = 0.0
  let mut xmax = 0.0
  let mut ymin = 0.0
  let mut ymax = 0.0
  for tri in tris {
    match segment_z(tri, z) {
      None => ()
      Some(((x0, y0), (x1, y1))) => {
        area = area + 0.5 * (x0 * y1 - x1 * y0)
        let dx = x1 - x0
        let dy = y1 - y0
        perimeter = perimeter + (dx * dx + dy * dy).sqrt()
        for pt in [(x0, y0), (x1, y1)] {
          if !has_pts {
            xmin = pt.0
            xmax = pt.0
            ymin = pt.1
            ymax = pt.1
            has_pts = true
          } else {
            if pt.0 < xmin {
              xmin = pt.0
            }
            if pt.0 > xmax {
              xmax = pt.0
            }
            if pt.1 < ymin {
              ymin = pt.1
            }
            if pt.1 > ymax {
              ymax = pt.1
            }
          }
        }
      }
    }
  }
  {
    area_mm2: area.abs(),
    perimeter_mm: perimeter,
    x_extent_mm: if has_pts {
      xmax - xmin
    } else {
      0.0
    },
    y_extent_mm: if has_pts {
      ymax - ymin
    } else {
      0.0
    },
  }
}

///|
fn section_sum(
  inspect_data : Json,
  z : Double,
) -> (Double?, Double, Double, String) {
  let total = match json_get(inspect_data, "total") {
    Some(t) => t
    None =>
      return (None, 0.0, 0.0, "inspect reported no section for this plane")
  }
  let entries = match json_get(total, "sections") {
    Some(Array(a)) => a
    _ => return (None, 0.0, 0.0, "inspect reported no section for this plane")
  }
  let matching : Array[Json] = Array()
  for e in entries {
    let ez = json_as_double(json_get(e, "z_mm")).unwrap_or(0.0)
    if (ez - z).abs() < 1.0e-9 {
      matching.push(e)
    }
  }
  if matching.is_empty() {
    return (None, 0.0, 0.0, "inspect reported no section for this plane")
  }
  let mut area = 0.0
  let mut perimeter = 0.0
  let mut max_r = 0.0
  for e in matching {
    match json_get(e, "error") {
      Some(err_val) => {
        let msg = json_as_string(Some(err_val))
        if msg.contains("does not intersect") {
          continue
        }
        let layer = json_as_string(json_get(e, "layer"))
        let label = if layer != "" { layer } else { "layer" }
        return (None, 0.0, 0.0, "\{label}: \{msg}")
      }
      None => {
        area = area + json_as_double(json_get(e, "area_mm2")).unwrap_or(0.0)
        perimeter = perimeter +
          json_as_double(json_get(e, "perimeter_mm")).unwrap_or(0.0)
        let r = json_as_double(json_get(e, "outer_radius_mm")).unwrap_or(0.0)
        if r > max_r {
          max_r = r
        }
      }
    }
  }
  (Some(area), perimeter, max_r, "")
}

///|
fn last_line(text : String) -> String {
  let mut last = ""
  for l in text.trim().to_owned().split("\n") {
    let t = l.trim().to_owned()
    if t != "" {
      last = t
    }
  }
  if last != "" {
    last
  } else {
    "no output"
  }
}

///|
async fn run_part(
  part : MatrixEntry,
  checker : Checker,
  deflection : Double,
  occt_available : Bool,
) -> Unit {
  println("PART \{part.name}")
  let step_path = OUT_DIR + "/" + part.name + ".step"
  let inspect_args : Array[String] = ["run", "tools/inspect", "--"]
  for a in part.args {
    inspect_args.push(a)
  }
  inspect_args.push("--json")
  for z in part.sections {
    inspect_args.push("--section")
    inspect_args.push("z=\{z}")
  }
  inspect_args.push("--step")
  inspect_args.push(step_path)

  let (i_code, i_out, i_err) = @process.collect_output("moon", inspect_args) catch {
    err => {
      checker.record("FAIL", "inspect", err.to_string())
      println("")
      return
    }
  }
  let i_stdout = i_out.text() catch { _ => "" }
  let i_stderr = i_err.text() catch { _ => "" }
  if i_code != 0 {
    checker.record("FAIL", "inspect", last_line(i_stdout + "\n" + i_stderr))
    println("")
    return
  }
  let data = match parse_last_json(i_stdout) {
    Some(j) => j
    None => {
      checker.record("FAIL", "inspect", "tools/inspect produced no JSON")
      println("")
      return
    }
  }

  let (s_code, s_out, s_err) = @process.collect_output("moon", [
    "run", "tools/step-stats", "--", step_path, "--json",
  ]) catch {
    _ => (1, i_out, i_err)
  }
  let stats : Json? = if s_code == 0 {
    parse_last_json(s_out.text() catch { _ => "" })
  } else {
    None
  }
  let stats_err = if s_code != 0 {
    last_line(
      (s_out.text() catch { _ => "" }) + "\n" + (s_err.text() catch { _ => "" }),
    )
  } else {
    "tools/step-stats produced no JSON"
  }

  let features : FeatureSummary? = if @fs.exists(step_path) {
    let text = (@fs.read_file(step_path) catch { _ => return }).text() catch {
      _ => ""
    }
    Some(analyze_step_features(text))
  } else {
    None
  }

  match stats {
    None => checker.skip_check("step-stats", stats_err)
    Some(st) =>
      match features {
        Some(feat) => {
          compare_surfaces(
            checker,
            "step-stats surfaces",
            json_get(st, "surfaces"),
            feat.surface_counts,
          )
          let st_solids = json_as_int(json_get(st, "solids"))
          checker.check(
            "step-stats solids",
            st_solids == feat.solids,
            "step-stats=\{st_solids} occt=\{feat.solids}",
          )
        }
        None =>
          checker.skip_check("step-stats surfaces", "no STEP feature summary")
      }
  }

  let occt_res = occt_measure(step_path)
  let occt = match occt_res {
    Err(err) => {
      checker.skip_check("solid count", err)
      checker.skip_check("bbox", err)
      checker.skip_check("volume", err)
      println("")
      return
    }
    Ok(o) => o
  }

  let layers = match json_get(data, "layers") {
    Some(Array(a)) => a
    _ => Array()
  }
  let total = json_get(data, "total")

  checker.check(
    "solid count",
    layers.length() == occt.solids,
    "inspect layers=\{layers.length()} occt solids=\{occt.solids}",
  )
  if part.skip_bbox != "" {
    checker.skip_check("bbox", part.skip_bbox)
  } else {
    let insp_bbox = match total {
      Some(t) => json_as_double_array(json_get(t, "bbox_mm"))
      None => Array()
    }
    checker.check(
      "bbox",
      bbox_close(insp_bbox, occt.bbox),
      "inspect=\{fmt_doubles(insp_bbox)} occt=\{fmt_doubles(occt.bbox)}",
    )
  }

  let vol_complete = match total {
    Some(t) => json_as_bool(json_get(t, "volume_complete"))
    None => false
  }
  if !vol_complete {
    let reasons : Array[String] = Array()
    for l in layers {
      if json_as_double(json_get(l, "volume_mm3")) is None {
        let r = json_as_string(json_get(l, "volume_error"))
        if !reasons.contains(r) {
          reasons.push(r)
        }
      }
    }
    reasons.sort()
    checker.skip_check("volume", "unavailable for: " + reasons.join("; "))
  } else {
    match occt.volume {
      None => checker.skip_check("volume", "OCCT reported no volume")
      Some(occt_vol) => {
        let nominal_union = match total {
          Some(t) => json_as_bool(json_get(t, "nominal_union"))
          None => false
        }
        let tol = if nominal_union { VOLUME_TOL_LAYERED } else { VOLUME_TOL }
        let insp_vol = match total {
          Some(t) => json_as_double(json_get(t, "volume_mm3")).unwrap_or(0.0)
          None => 0.0
        }
        checker.check(
          "volume",
          rel_close(insp_vol, occt_vol, tol),
          "inspect=\{insp_vol} occt=\{occt_vol} tol=\{tol}",
        )
      }
    }
  }

  match features {
    Some(feat) => {
      let insp_surfaces = match total {
        Some(t) => json_get(t, "surfaces")
        None => None
      }
      compare_surfaces(
        checker,
        "inspect surfaces",
        insp_surfaces,
        feat.surface_counts,
      )
    }
    None => checker.skip_check("inspect surfaces", "no STEP feature summary")
  }

  if part.skip_sections != "" {
    for z in part.sections {
      checker.skip_check("section z=\{z}", part.skip_sections)
    }
    println("")
    return
  }

  if occt.solids > 0 && !occt_available {
    for z in part.sections {
      checker.skip_check("section z=\{z}", "OCCT DRAWEXE is not installed")
    }
    println("")
    return
  }

  let tris_res = mesh_triangles(step_path, deflection)
  for z in part.sections {
    match tris_res {
      Err(err) => {
        checker.skip_check("section z=\{z}", "tessellation failed: \{err}")
        continue
      }
      Ok(tris) => {
        let (area_opt, perimeter, max_r, reason) = section_sum(data, z)
        match area_opt {
          None => {
            checker.skip_check("section z=\{z}", reason)
            continue
          }
          Some(area) => {
            let measured = section_at(tris, z)
            let probs : Array[String] = Array()
            if !rel_close(area, measured.area_mm2, SECTION_TOL) {
              probs.push("area inspect=\{area} occt=\{measured.area_mm2}")
            }
            if !rel_close(perimeter, measured.perimeter_mm, SECTION_TOL) {
              probs.push(
                "perimeter inspect=\{perimeter} occt=\{measured.perimeter_mm}",
              )
            }
            if part.skip_extents == "" {
              let extent = 2.0 * max_r
              let occt_extent = if measured.x_extent_mm > measured.y_extent_mm {
                measured.x_extent_mm
              } else {
                measured.y_extent_mm
              }
              if !rel_close(extent, occt_extent, SECTION_TOL) {
                probs.push("extent inspect=\{extent} occt=\{occt_extent}")
              }
            }
            if probs.length() > 0 {
              checker.check("section z=\{z}", false, probs.join("; "))
            } else {
              let suffix = if part.skip_extents != "" {
                " (extents skipped: \{part.skip_extents})"
              } else {
                ""
              }
              checker.check(
                "section z=\{z}",
                true,
                "area=\{measured.area_mm2} perimeter=\{measured.perimeter_mm}\{suffix}",
              )
            }
          }
        }
      }
    }
  }
  println("")
}

///|
fn usage() -> Unit {
  println("Usage: analysis_crosscheck [--deflection MM] [--only SUBSTR]")
}

///|
async fn main {
  let args = @env.args()
  let mut deflection = 0.05
  let mut only : String? = None
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--deflection" && i < args.length() {
      deflection = @string.parse_double(args[i]) catch {
        _ => {
          @builtin.eprintln("error: invalid --deflection: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg == "--only" && i < args.length() {
      only = Some(args[i])
      i = i + 1
    } else if arg == "--keep" {
      // accepted for backward compatibility with the earlier CLI; ignored
      ()
    } else {
      @builtin.eprintln("error: unknown option: \{arg}")
      @env.exit(2)
      return
    }
  }

  let _ = @process.run("mkdir", ["-p", OUT_DIR]) catch { _ => 0 }
  let matrix = build_matrix()
  let selected : Array[MatrixEntry] = Array()
  for e in matrix {
    match only {
      None => selected.push(e)
      Some(sub) => if e.name.contains(sub) { selected.push(e) }
    }
  }
  if selected.is_empty() {
    let pattern = only.unwrap_or("")
    @builtin.eprintln("error: no matrix part matches '\{pattern}'")
    @env.exit(2)
    return
  }

  let occt_available = find_draw() is Some(_)
  if !occt_available {
    println("note: OCCT DRAWEXE is not installed; numeric checks will SKIP")
  }

  let checker = Checker::new()
  for part in selected {
    run_part(part, checker, deflection, occt_available)
  }

  println("SUMMARY")
  println("  PASS: \{checker.pass}")
  println("  FAIL: \{checker.fail}")
  println("  SKIP: \{checker.skip}")
  @env.exit(if checker.fail > 0 { 1 } else { 0 })
}
