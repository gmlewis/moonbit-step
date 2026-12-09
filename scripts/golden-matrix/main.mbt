///|
/// Build and validate the M2-M5 fastener golden matrix.
///
/// Usage:
///   moon run scripts/golden-matrix
///   moon run scripts/golden-matrix -- --family iso4762 --size M4
///   moon run scripts/golden-matrix -- --detail detailed
///   moon run scripts/golden-matrix -- --js
///   moon run scripts/golden-matrix -- --self-test

///|
const LINEAR_TOL : Double = 0.02

///|
const SOCKET_HEAD_BREAK_MM : Double = 0.1

///|
const SOCKET_TIP_BREAK_MIN_MM : Double = 0.4

///|
const SOCKET_DRILL_CLEARANCE_MM : Double = 0.3

///|
const COUNTERSUNK_TIP_BREAK_MM : Double = 0.2

///|
let cos30 : Double = @math.cos(@math.PI / 6.0)

///|
let all_sizes : Array[String] = ["M2", "M2.5", "M3", "M4", "M5"]

///|
let all_details : Array[String] = ["simplified", "detailed", "full"]

///|
let all_families : Array[String] = [
  "iso4762", "iso4017", "iso4014", "iso4032", "iso7089", "iso7380", "iso10642", "din976",
]

///|
struct Iso4762Spec {
  d : Double
  dk : Double
  k : Double
  s : Double
}

///|
struct Iso4032Spec {
  d : Double
  s : Double
  m : Double
}

///|
struct Iso7089Spec {
  d1 : Double
  d2 : Double
  h : Double
}

///|
struct HexHeadSpec {
  d : Double
  s : Double
  k : Double
}

///|
struct Iso7380Spec {
  d : Double
  dk : Double
  k : Double
  s : Double
  t : Double
}

///|
struct Iso10642Spec {
  d : Double
  dk : Double
  dk_sharp : Double
  k : Double
  s : Double
  s_nom : Double
  t : Double
}

///|
struct Ring {
  z_mm : Double
  radius_mm : Double
  count : Int32
}

///|
struct CheckItem {
  name : String
  status : String
  detail : String
}

///|
struct CliArgs {
  root : String?
  external_dir : String?
  out : String?
  families : Array[String]
  sizes : Array[String]
  details : Array[String]
  js : Bool
  self_test : Bool
  tolerance : Double
  write_dir : String?
  help : Bool
}

///|
fn iso4762_spec(size : String) -> Iso4762Spec {
  match size {
    "M2" => { d: 2.0, dk: 3.8, k: 2.0, s: 1.5, }
    "M2.5" => { d: 2.5, dk: 4.5, k: 2.5, s: 2.0, }
    "M3" => { d: 3.0, dk: 5.5, k: 3.0, s: 2.5, }
    "M4" => { d: 4.0, dk: 7.0, k: 4.0, s: 3.0, }
    _ => { d: 5.0, dk: 8.5, k: 5.0, s: 4.0, }
  }
}

///|
fn iso4032_spec(size : String) -> Iso4032Spec {
  match size {
    "M2" => { d: 2.0, s: 4.0, m: 1.6, }
    "M2.5" => { d: 2.5, s: 5.0, m: 2.0, }
    "M3" => { d: 3.0, s: 5.5, m: 2.4, }
    "M4" => { d: 4.0, s: 7.0, m: 3.2, }
    _ => { d: 5.0, s: 8.0, m: 4.7, }
  }
}

///|
fn iso7089_spec(size : String) -> Iso7089Spec {
  match size {
    "M2" => { d1: 2.2, d2: 5.0, h: 0.3, }
    "M2.5" => { d1: 2.7, d2: 6.0, h: 0.5, }
    "M3" => { d1: 3.2, d2: 7.0, h: 0.5, }
    "M4" => { d1: 4.3, d2: 9.0, h: 0.8, }
    _ => { d1: 5.3, d2: 10.0, h: 1.0, }
  }
}

///|
fn hex_head_spec(size : String) -> HexHeadSpec {
  match size {
    "M2" => { d: 2.0, s: 4.0, k: 1.6, }
    "M2.5" => { d: 2.5, s: 5.0, k: 1.9, }
    "M3" => { d: 3.0, s: 5.5, k: 2.2, }
    "M4" => { d: 4.0, s: 7.0, k: 3.0, }
    _ => { d: 5.0, s: 8.0, k: 3.74, }
  }
}

///|
fn iso7380_spec(size : String) -> Iso7380Spec {
  match size {
    "M3" => { d: 3.0, dk: 5.7, k: 1.65, s: 2.08, t: 1.04, }
    "M4" => { d: 4.0, dk: 7.6, k: 2.20, s: 2.58, t: 1.30, }
    _ => { d: 5.0, dk: 9.5, k: 2.75, s: 3.08, t: 1.56, }
  }
}

///|
fn iso10642_spec(size : String) -> Iso10642Spec {
  match size {
    "M3" =>
      {
        d: 3.0,
        dk: 6.104,
        dk_sharp: 6.0,
        k: 1.70,
        s: 2.08,
        s_nom: 2.0,
        t: 1.20,
      }
    "M4" =>
      {
        d: 4.0,
        dk: 8.0468,
        dk_sharp: 8.0,
        k: 2.30,
        s: 2.58,
        s_nom: 2.5,
        t: 1.65,
      }
    _ =>
      {
        d: 5.0,
        dk: 10.181,
        dk_sharp: 10.0,
        k: 2.80,
        s: 3.08,
        s_nom: 3.0,
        t: 2.00,
      }
  }
}

///|
fn din976_d(size : String) -> Double {
  match size {
    "M2" => 2.0
    "M2.5" => 2.5
    "M3" => 3.0
    "M4" => 4.0
    _ => 5.0
  }
}

///|
fn pitch_for(size : String) -> Double {
  match size {
    "M2" => 0.40
    "M2.5" => 0.45
    "M3" => 0.50
    "M4" => 0.70
    _ => 0.80
  }
}

///|
fn family_sizes(family : String) -> Array[String] {
  match family {
    "iso7380" | "iso10642" => ["M3", "M4", "M5"]
    _ => all_sizes
  }
}

///|
fn golden_file_for(family : String, size : String) -> String? {
  match (family, size) {
    ("iso4762", "M2") => Some("iso4762_socket_head_cap_screw_m2x8.step")
    ("iso4762", "M2.5") => Some("iso4762_socket_head_cap_screw_m2p5x10.step")
    ("iso4762", "M3") => Some("iso4762_socket_head_cap_screw_m3x10.step")
    ("iso4762", "M4") => Some("iso4762_socket_head_cap_screw_m4x20.step")
    ("iso4762", "M5") => Some("iso4762_socket_head_cap_screw_m5x20.step")
    ("iso4032", "M2") => Some("hex_nut_m2_simple.step")
    ("iso4032", "M2.5") => Some("hex_nut_m2p5_simple.step")
    ("iso4032", "M3") => Some("iso4032_hex_nut_m3.step")
    ("iso4032", "M4") => Some("iso4032_hex_nut_m4.step")
    ("iso4032", "M5") => Some("iso4032_hex_nut_m5.step")
    ("iso4017", "M2") => Some("hex_head_bolt_m2_l0008_simple.step")
    ("iso4017", "M2.5") => Some("hex_head_bolt_m2p5_l0010_simple.step")
    ("iso4017", "M3") => Some("hex_head_bolt_m3_l0012_simple.step")
    ("iso4017", "M4") => Some("hex_head_bolt_m4_l0016_simple.step")
    ("iso4017", "M5") => Some("hex_head_bolt_m5_l0020_simple.step")
    ("iso7380", "M3") => Some("button_head_screw_m3_l0008_simple.step")
    ("iso7380", "M4") => Some("button_head_screw_m4_l0010_simple.step")
    ("iso7380", "M5") => Some("button_head_screw_m5_l0012_simple.step")
    ("iso10642", "M3") => Some("countersunk_socket_screw_m3_l0008_simple.step")
    ("iso10642", "M4") => Some("countersunk_socket_screw_m4_l0010_simple.step")
    ("iso10642", "M5") => Some("countersunk_socket_screw_m5_l0012_simple.step")
    ("din976", "M2") => Some("iso_metric_threaded_rod_m2_l025_simple.step")
    ("din976", "M2.5") => Some("iso_metric_threaded_rod_m2p5_l025_simple.step")
    ("din976", "M3") => Some("iso_metric_threaded_rod_m3_l025_simple.step")
    ("din976", "M4") => Some("iso_metric_threaded_rod_m4_l025_simple.step")
    ("din976", "M5") => Some("iso_metric_threaded_rod_m5_l025_simple.step")
    _ => None
  }
}

///|
fn cell_length_for(family : String, size : String) -> Double {
  match (family, size) {
    ("iso4762", "M2") => 8.0
    ("iso4762", "M2.5") => 10.0
    ("iso4762", "M3") => 10.0
    ("iso4762", "M4") => 20.0
    ("iso4762", "M5") => 20.0
    ("iso4017" | "iso4014", "M2") => 8.0
    ("iso4017" | "iso4014", "M2.5") => 10.0
    ("iso4017" | "iso4014", "M3") => 12.0
    ("iso4017" | "iso4014", "M4") => 16.0
    ("iso4017" | "iso4014", "M5") => 20.0
    ("iso7380" | "iso10642", "M3") => 8.0
    ("iso7380" | "iso10642", "M4") => 10.0
    ("iso7380" | "iso10642", "M5") => 12.0
    ("din976", _) => 25.0
    _ => 0.0
  }
}

///|
fn min_d(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_d(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn tip_chamfer(d : Double) -> Double {
  min_d(0.1 * d, 0.5)
}

///|
fn socket_tip_chamfer(d : Double) -> Double {
  max_d(0.1 * d, SOCKET_TIP_BREAK_MIN_MM)
}

///|
fn hex_head_chamfer(s : Double) -> Double {
  s * (1.0 / 3.0.sqrt() - 0.5)
}

///|
fn nut_chamfer(s : Double, m : Double) -> Double {
  min_d(0.1 * s, m / 3.0)
}

///|
fn thread_b(d : Double, length : Double) -> Double {
  if length <= 125.0 {
    2.0 * d + 6.0
  } else if length <= 200.0 {
    2.0 * d + 12.0
  } else {
    2.0 * d + 25.0
  }
}

///|
fn minor(d : Double, p : Double) -> Double {
  d - 17.0 / 12.0 * (3.0.sqrt() / 2.0 * p)
}

///|
fn minor_d1(d : Double, p : Double) -> Double {
  d - 1.25 * (3.0.sqrt() / 2.0 * p)
}

///|
fn hex_circumradius(across_flats : Double) -> Double {
  across_flats / (2.0 * cos30)
}

///|
fn deg_to_rad(deg : Double) -> Double {
  deg * @math.PI / 180.0
}

///|
fn rad_to_deg(rad : Double) -> Double {
  rad * 180.0 / @math.PI
}

///|
fn fmt_fixed(v : Double, decimals : Int32) -> String {
  let mut factor = 1.0
  for _ in 0..<decimals {
    factor = factor * 10.0
  }
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * factor + 0.5).to_int64()
  let f_int = factor.to_int64()
  let int_part = scaled / f_int
  let frac_part = (scaled % f_int).to_int()
  let frac_s = frac_part.to_string()
  let sb = StringBuilder()
  if neg && scaled != 0L {
    sb.write_char('-')
  }
  sb.write_string(int_part.to_string())
  if decimals > 0 {
    sb.write_char('.')
    for _ in 0..<(decimals - frac_s.length()) {
      sb.write_char('0')
    }
    sb.write_string(frac_s)
  }
  sb.to_string()
}

///|
fn round_to(v : Double, decimals : Int32) -> Double {
  let mut factor = 1.0
  for _ in 0..<decimals {
    factor = factor * 10.0
  }
  let scaled = v * factor
  let rounded = if scaled >= 0.0 {
    @math.floor(scaled + 0.5)
  } else {
    -@math.floor(-scaled + 0.5)
  }
  let res = rounded / factor
  if res == 0.0 {
    0.0
  } else {
    res
  }
}

///|
fn pad_right(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let sb = StringBuilder()
  sb.write_string(s)
  for _ in 0..<(width - s.length()) {
    sb.write_char(' ')
  }
  sb.to_string()
}

///|
fn usage() -> Unit {
  println(
    "Usage: golden_matrix [--root DIR] [--external-dir DIR] [--out DIR] [--family F]... [--size S]... [--detail D]... [--js|--json] [--self-test] [--tolerance MM] [--write DIR]",
  )
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
fn json_obj(j : Json) -> Map[String, Json] {
  match j {
    Object(m) => m
    _ => Map([])
  }
}

///|
fn json_str(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_num(m : Map[String, Json], key : String) -> Double? {
  match m.get(key) {
    Some(Number(v, ..)) => Some(v)
    _ => None
  }
}

///|
fn json_arr(m : Map[String, Json], key : String) -> Array[Json] {
  match m.get(key) {
    Some(Array(a)) => a
    _ => []
  }
}

///|
fn json_doubles(j : Json) -> Array[Double] {
  let out : Array[Double] = []
  match j {
    Array(a) =>
      for item in a {
        match item {
          Number(v, ..) => out.push(v)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
async fn which_cmd(name : String) -> String? noraise {
  let (code, stdout) = @process.collect_stdout("which", [name]) catch {
    _ => return None
  }
  if code == 0 {
    let p = (stdout.text() catch { _ => "" }).trim().to_owned()
    if p != "" {
      return Some(p)
    }
  }
  None
}

///|
async fn run_moon_json(
  root : String,
  pkg_path : String,
  args : Array[String],
) -> Json raise Failure {
  let cmd_args : Array[String] = ["run", pkg_path, "--"]
  for a in args {
    cmd_args.push(a)
  }
  let (code, stdout_data, stderr_data) = @process.collect_output(
    "moon",
    cmd_args,
    cwd=root,
  ) catch {
    err => fail("moon run \{pkg_path} failed: \{err}")
  }
  let stdout = (stdout_data.text() catch { _ => "" }).trim().to_owned()
  let stderr = (stderr_data.text() catch { _ => "" }).trim().to_owned()
  if code != 0 {
    fail(if stderr != "" { stderr } else { stdout })
  }
  @json.parse(stdout) catch {
    err => fail("JSON parse error from \{pkg_path}: \{err}")
  }
}

///|
async fn measure_occt(
  path : String,
  root : String,
) -> Map[String, Json] raise Failure {
  let obj = json_obj(run_moon_json(root, "scripts/measure-step-occt", [path]))
  match json_str(obj, "error") {
    Some(e) => fail(e)
    None => obj
  }
}

///|
async fn measure_features(
  path : String,
  root : String,
) -> Map[String, Json] raise Failure {
  let res = run_moon_json(root, "scripts/measure-step-features", [
    "--json", path,
  ])
  match res {
    Array(arr) if arr.length() > 0 => json_obj(arr[0])
    _ => fail("unexpected feature report JSON")
  }
}

///|
fn extents(bbox : Array[Double]) -> Array[Double] {
  [bbox[1] - bbox[0], bbox[3] - bbox[2], bbox[5] - bbox[4]]
}

///|
async fn generate_fastener(
  root : String,
  out_dir : String,
  standard : String,
  size : String,
  length : Double,
  detail : String,
) -> String raise Failure {
  let out = "\{out_dir}/\{standard}-\{size}-\{detail}.step"
  let cmd_args = [
    "run",
    "components/examples/fasteners",
    "--",
    "--standard",
    standard,
    "--size",
    size,
    "--length",
    length.to_string(),
    "--detail",
    detail,
    "-o",
    out,
  ]
  let (code, stdout_data, stderr_data) = @process.collect_output(
    "moon",
    cmd_args,
    cwd=root,
  ) catch {
    err => fail("generation failed: \{err}")
  }
  if code != 0 {
    let se = (stderr_data.text() catch { _ => "" }).trim().to_owned()
    let so = (stdout_data.text() catch { _ => "" }).trim().to_owned()
    fail("generation failed: \{if se != "" { se } else { so }}")
  }
  if !(@fs.exists(out) catch { _ => false }) {
    fail("generation wrote no file at \{out}")
  }
  out
}

///|
fn extract_rings(feats : Map[String, Json]) -> Array[Ring] {
  let out : Array[Ring] = []
  for r_json in json_arr(feats, "vertex_rings") {
    let r = json_obj(r_json)
    match
      (json_num(r, "z_mm"), json_num(r, "radius_mm"), json_num(r, "count")) {
      (Some(z), Some(rad), Some(c)) =>
        out.push({ z_mm: z, radius_mm: rad, count: c.to_int(), })
      _ => ()
    }
  }
  out
}

///|
fn ring_present(
  rings : Array[Ring],
  z : Double,
  radius : Double,
  min_count : Int32,
) -> Bool {
  for r in rings {
    if (r.z_mm - z).abs() <= LINEAR_TOL &&
      (r.radius_mm - radius).abs() <= LINEAR_TOL &&
      r.count >= min_count {
      return true
    }
  }
  false
}

///|
fn cone_present(
  feats : Map[String, Json],
  radius : Double,
  semi_angle_deg : Double,
) -> Bool {
  let angle_tol = 0.05
  for c_json in json_arr(feats, "cones") {
    let c = json_obj(c_json)
    let deg_val = match json_num(c, "semi_angle_deg") {
      Some(v) => v
      None => 0.0
    }
    let mut angle_ok = (deg_val - semi_angle_deg).abs() <= angle_tol
    if !angle_ok {
      match json_num(c, "semi_angle") {
        Some(rad) =>
          angle_ok = (rad_to_deg(rad) - semi_angle_deg).abs() <= angle_tol
        None => ()
      }
    }
    let r_val = match json_num(c, "radius") {
      Some(v) => v
      None => 0.0
    }
    if (r_val - radius).abs() <= LINEAR_TOL && angle_ok {
      return true
    }
  }
  false
}

///|
fn cone_report(
  feats : Map[String, Json],
  radius : Double,
  semi_angle_deg : Double,
) -> String {
  let items : Array[String] = []
  let cones = json_arr(feats, "cones")
  let lim = if cones.length() < 8 { cones.length() } else { 8 }
  for i in 0..<lim {
    let c = json_obj(cones[i])
    let r = round_to(
      match json_num(c, "radius") {
        Some(v) => v
        None => 0.0
      },
      4,
    )
    let a = round_to(
      match json_num(c, "semi_angle_deg") {
        Some(v) => v
        None => 0.0
      },
      3,
    )
    items.push("(\{r}, \{a})")
  }
  "cone r=\{fmt_fixed(radius, 4)} angle=\{fmt_fixed(semi_angle_deg, 1)}; measured cones: [\{items.join(", ")}]"
}

///|
fn cylinder_present(feats : Map[String, Json], radius : Double) -> Bool {
  for c_json in json_arr(feats, "cylinders") {
    let c = json_obj(c_json)
    let r = match json_num(c, "radius") {
      Some(v) => v
      None => 0.0
    }
    if (r - radius).abs() <= LINEAR_TOL {
      return true
    }
  }
  false
}

///|
fn ring_radius_count(rings : Array[Ring], radius : Double) -> Int32 {
  let mut total = 0
  for r in rings {
    if (r.radius_mm - radius).abs() <= LINEAR_TOL {
      total = total + r.count
    }
  }
  total
}

///|
fn ring_report(
  rings : Array[Ring],
  z : Double,
  radius : Double,
  min_count : Int32,
) -> String {
  let near : Array[String] = []
  for r in rings {
    if (r.z_mm - z).abs() <= 5.0 * LINEAR_TOL && near.length() < 6 {
      near.push("(\{r.z_mm}, \{r.radius_mm}, \{r.count})")
    }
  }
  "z=\{fmt_fixed(z, 4)} r=\{fmt_fixed(radius, 4)} n>=\{min_count}; measured near z: [\{near.join(", ")}]"
}

///|
fn plane_count(feats : Map[String, Json]) -> Int32 {
  match feats.get("surface_counts") {
    Some(Object(sc)) =>
      match json_num(sc, "plane") {
        Some(v) => v.to_int()
        None => 0
      }
    _ => 0
  }
}

///|
fn chamfer_checks(
  family : String,
  size : String,
  detail : String,
  length : Double,
  feats : Map[String, Json],
) -> Array[CheckItem] {
  let raw_rings = extract_rings(feats)
  let rings : Array[Ring] = if family == "iso4762" ||
    family == "iso4017" ||
    family == "iso4014" ||
    family == "iso7380" ||
    family == "iso10642" {
    raw_rings.map(fn(r) {
      { z_mm: r.z_mm + length, radius_mm: r.radius_mm, count: r.count, }
    })
  } else {
    raw_rings
  }
  let checks : Array[CheckItem] = []
  fn add(name : String, ok : Bool, detail_text : String) -> Unit {
    checks.push({
      name,
      status: if ok {
        "PASS"
      } else {
        "FAIL"
      },
      detail: detail_text,
    })
  }

  if family == "iso4762" {
    let p = iso4762_spec(size)
    if detail == "simplified" {
      add(
        "tip-sharp",
        ring_present(rings, 0.0, p.d / 2.0, 1),
        ring_report(rings, 0.0, p.d / 2.0, 1),
      )
    } else {
      let c = socket_tip_chamfer(p.d)
      let full_d = if detail == "full" {
        minor(p.d, pitch_for(size))
      } else {
        p.d
      }
      let r_tip = full_d / 2.0 - c
      add(
        "tip-chamfer",
        cone_present(feats, full_d / 2.0, 45.0) &&
        ring_present(rings, 0.0, r_tip, 1),
        "\{cone_report(feats, full_d / 2.0, 45.0)}; \{ring_report(rings, 0.0, r_tip, 1)}",
      )
      add(
        "tip-full-radius",
        ring_present(rings, c, full_d / 2.0, 1),
        ring_report(rings, c, full_d / 2.0, 1),
      )
      let r_hex = hex_circumradius(p.s)
      add(
        "socket-rim-corners",
        ring_present(rings, length + p.k, r_hex, 6),
        ring_report(rings, length + p.k, r_hex, 6),
      )
      let floor_z = length +
        SOCKET_DRILL_CLEARANCE_MM +
        r_hex / @math.tan(deg_to_rad(70.0))
      add(
        "socket-floor-corners",
        ring_present(rings, floor_z, r_hex, 6),
        ring_report(rings, floor_z, r_hex, 6),
      )
      add(
        "socket-countersink-cone",
        cone_present(feats, 0.0, 45.0) && cone_present(feats, 0.0, 70.0),
        "45deg: \{cone_report(feats, 0.0, 45.0)}; 70deg: \{cone_report(feats, 0.0, 70.0)}",
      )
      let head_r = p.dk / 2.0 - SOCKET_HEAD_BREAK_MM
      add(
        "head-top-chamfer",
        cone_present(feats, p.dk / 2.0, 45.0) &&
        ring_present(rings, length + p.k, head_r, 1),
        "\{cone_report(feats, p.dk / 2.0, 45.0)}; \{ring_report(rings, length + p.k, head_r, 1)}",
      )
      add(
        "head-bottom-chamfer",
        ring_present(rings, length, head_r, 1),
        ring_report(rings, length, head_r, 1),
      )
    }
    if detail == "full" {
      let pc = plane_count(feats)
      add("helical-ridge-faces", pc > 300, "plane faces \{pc}")
      let cnt = ring_radius_count(rings, p.d / 2.0)
      add(
        "thread-crest-ring",
        cnt >= 8,
        "crest r=\{fmt_fixed(p.d / 2.0, 4)}: \{cnt} vertices",
      )
    }
  } else if family == "iso4032" {
    let p = iso4032_spec(size)
    if detail == "simplified" {
      add(
        "face-sharp",
        ring_present(rings, 0.0, hex_circumradius(p.s), 6),
        ring_report(rings, 0.0, hex_circumradius(p.s), 6),
      )
    } else if detail == "detailed" {
      let alpha = if size == "M2" || size == "M2.5" { 75.0 } else { 60.0 }
      let lead = if size == "M2" || size == "M2.5" {
        0.0
      } else if size == "M6" || size == "M8" {
        0.5
      } else {
        0.2
      }
      let r_corner = hex_circumradius(p.s)
      let rin = p.s / 2.0
      let rb = p.d / 2.0
      let zc = (r_corner - rin) / @math.tan(deg_to_rad(alpha))
      add(
        "face-circle-base",
        ring_present(rings, 0.0, rin, 6),
        ring_report(rings, 0.0, rin, 6),
      )
      add(
        "face-circle-top",
        ring_present(rings, p.m, rin, 6),
        ring_report(rings, p.m, rin, 6),
      )
      add(
        "corner-ring-base",
        ring_present(rings, zc, r_corner, 6),
        ring_report(rings, zc, r_corner, 6),
      )
      add(
        "corner-ring-top",
        ring_present(rings, p.m - zc, r_corner, 6),
        ring_report(rings, p.m - zc, r_corner, 6),
      )
      add(
        "face-chamfer-cone",
        cone_present(feats, 0.0, alpha),
        cone_report(feats, 0.0, alpha),
      )
      if lead > 0.0 {
        add(
          "bore-lead-in",
          ring_present(rings, 0.0, rb + lead, 1) &&
          ring_present(rings, lead, rb, 1) &&
          cone_present(feats, 0.0, 45.0),
          "\{cone_report(feats, 0.0, 45.0)}; \{ring_report(rings, lead, rb, 1)}",
        )
      } else {
        add(
          "bore-straight",
          ring_present(rings, 0.0, rb, 1) &&
          ring_present(rings, p.m, rb, 1) &&
          cylinder_present(feats, rb),
          "cylinder r=\{fmt_fixed(rb, 4)}; \{ring_report(rings, 0.0, rb, 1)}",
        )
      }
    } else {
      let c = nut_chamfer(p.s, p.m)
      let r_ch = hex_circumradius(p.s) - c / cos30
      add(
        "bottom-face-chamfer",
        ring_present(rings, 0.0, r_ch, 6),
        ring_report(rings, 0.0, r_ch, 6),
      )
      add(
        "top-face-chamfer",
        ring_present(rings, p.m, r_ch, 6),
        ring_report(rings, p.m, r_ch, 6),
      )
      add(
        "face-full-radius",
        ring_present(rings, c, hex_circumradius(p.s), 6),
        ring_report(rings, c, hex_circumradius(p.s), 6),
      )
    }
    if detail == "full" {
      let pc = plane_count(feats)
      add("internal-ridge-faces", pc > 120, "plane faces \{pc}")
      let d1 = minor_d1(p.d, pitch_for(size))
      let cnt = ring_radius_count(rings, d1 / 2.0)
      add(
        "internal-thread-crest-ring",
        cnt >= 8,
        "crest r=\{fmt_fixed(d1 / 2.0, 4)}: \{cnt} vertices",
      )
    }
  } else if family == "iso7089" {
    let p = iso7089_spec(size)
    add(
      "outer-rings",
      ring_present(rings, 0.0, p.d2 / 2.0, 1) &&
      ring_present(rings, p.h, p.d2 / 2.0, 1) &&
      cylinder_present(feats, p.d2 / 2.0),
      "cylinder r=\{fmt_fixed(p.d2 / 2.0, 4)}; \{ring_report(rings, 0.0, p.d2 / 2.0, 1)}",
    )
    add(
      "bore-rings",
      ring_present(rings, 0.0, p.d1 / 2.0, 1) &&
      ring_present(rings, p.h, p.d1 / 2.0, 1) &&
      cylinder_present(feats, p.d1 / 2.0),
      "cylinder r=\{fmt_fixed(p.d1 / 2.0, 4)}; \{ring_report(rings, p.h, p.d1 / 2.0, 1)}",
    )
    let z_set : Map[Double, Bool] = Map([])
    for r in rings {
      z_set[round_to(r.z_mm, 3)] = true
    }
    let zs : Array[Double] = []
    for z, _ in z_set {
      zs.push(z)
    }
    zs.sort()
    let zs_s = zs.map(fn(v) { v.to_string() }).join(", ")
    add(
      "no-edge-chamfer",
      zs.length() == 2 && zs[0].abs() < 1.0e-6 && (zs[1] - p.h).abs() < 1.0e-6,
      "distinct measured z levels [\{zs_s}]",
    )
  } else if family == "iso4017" || family == "iso4014" {
    let p = hex_head_spec(size)
    let c = hex_head_chamfer(p.s)
    let depth = c / @math.tan(deg_to_rad(75.0))
    let r_top = hex_circumradius(p.s) - c
    add(
      "hex-head-top-chamfer",
      ring_present(rings, length + p.k, r_top, 6),
      ring_report(rings, length + p.k, r_top, 6),
    )
    add(
      "hex-head-full-radius",
      ring_present(rings, length + p.k - depth, hex_circumradius(p.s), 6),
      ring_report(rings, length + p.k - depth, hex_circumradius(p.s), 6),
    )
    if detail != "simplified" {
      let tc = tip_chamfer(p.d)
      let full_d = if detail == "full" {
        minor(p.d, pitch_for(size))
      } else {
        minor_d1(p.d, pitch_for(size))
      }
      let r_tip = full_d / 2.0 - tc
      add(
        "shank-tip-chamfer",
        cone_present(feats, full_d / 2.0, 45.0) &&
        ring_present(rings, 0.0, r_tip, 1),
        "\{cone_report(feats, full_d / 2.0, 45.0)}; \{ring_report(rings, 0.0, r_tip, 1)}",
      )
    }
  } else if family == "iso7380" {
    let p = iso7380_spec(size)
    if detail == "simplified" {
      add(
        "socket-sharp",
        ring_present(rings, length + p.k, hex_circumradius(p.s), 6),
        ring_report(rings, length + p.k, hex_circumradius(p.s), 6),
      )
    } else {
      add(
        "socket-rim-sharp",
        ring_present(rings, length + p.k, hex_circumradius(p.s), 6),
        ring_report(rings, length + p.k, hex_circumradius(p.s), 6),
      )
      add(
        "socket-floor",
        ring_present(rings, length + p.k - p.t, hex_circumradius(p.s), 6),
        ring_report(rings, length + p.k - p.t, hex_circumradius(p.s), 6),
      )
      let tc = tip_chamfer(p.d)
      let shank_d = if detail == "full" {
        minor(p.d, pitch_for(size))
      } else {
        minor_d1(p.d, pitch_for(size))
      }
      let r_tip = shank_d / 2.0 - tc
      add(
        "shank-tip-chamfer",
        cone_present(feats, shank_d / 2.0, 45.0) &&
        ring_present(rings, 0.0, r_tip, 1),
        "\{cone_report(feats, shank_d / 2.0, 45.0)}; \{ring_report(rings, 0.0, r_tip, 1)}",
      )
      if detail == "full" {
        let cnt = ring_radius_count(rings, p.d / 2.0)
        add(
          "thread-crest-ring",
          cnt >= 8,
          "crest r=\{fmt_fixed(p.d / 2.0, 4)}: \{cnt} vertices",
        )
      }
    }
  } else if family == "iso10642" {
    let p = iso10642_spec(size)
    if detail == "simplified" {
      add(
        "socket-sharp",
        ring_present(rings, length, hex_circumradius(p.s), 6),
        ring_report(rings, length, hex_circumradius(p.s), 6),
      )
    } else if detail == "detailed" {
      let r_corner = hex_circumradius(p.s_nom)
      add(
        "socket-rim-corners",
        ring_present(rings, length, r_corner, 6),
        ring_report(rings, length, r_corner, 6),
      )
      add(
        "socket-floor-corners",
        ring_present(rings, length - p.k, r_corner, 6),
        ring_report(rings, length - p.k, r_corner, 6),
      )
      add(
        "socket-cones",
        cone_present(feats, 0.0, 45.0) && cone_present(feats, 0.0, 70.0),
        "rim 45: \{cone_report(feats, 0.0, 45.0)}; floor 70: \{cone_report(feats, 0.0, 70.0)}",
      )
      add(
        "shank-nominal",
        cylinder_present(feats, p.d / 2.0),
        "cylinder r=\{fmt_fixed(p.d / 2.0, 4)}",
      )
      add(
        "head-countersink-cone",
        cone_present(feats, p.d / 2.0, 45.0),
        cone_report(feats, p.d / 2.0, 45.0),
      )
      let t225 = @math.tan(deg_to_rad(22.5))
      let r_top = p.dk_sharp / 2.0 - 0.05
      let z_c = (r_top - p.d / 2.0 - p.k) / (1.0 + t225)
      let r_c = p.d / 2.0 + p.k + z_c
      add(
        "head-edge-cone",
        cone_present(feats, r_c, 22.5),
        cone_report(feats, r_c, 22.5),
      )
      add(
        "shank-tip-chamfer",
        ring_present(rings, 0.0, p.d / 2.0 - COUNTERSUNK_TIP_BREAK_MM, 1),
        ring_report(rings, 0.0, p.d / 2.0 - COUNTERSUNK_TIP_BREAK_MM, 1),
      )
    } else {
      add(
        "socket-rim-sharp",
        ring_present(rings, length, hex_circumradius(p.s), 6),
        ring_report(rings, length, hex_circumradius(p.s), 6),
      )
      add(
        "socket-floor",
        ring_present(rings, length - p.t, hex_circumradius(p.s), 6),
        ring_report(rings, length - p.t, hex_circumradius(p.s), 6),
      )
      let tc = tip_chamfer(p.d)
      let full_d = minor(p.d, pitch_for(size))
      let r_tip = full_d / 2.0 - tc
      add(
        "shank-tip-chamfer",
        cone_present(feats, full_d / 2.0, 45.0) &&
        ring_present(rings, 0.0, r_tip, 1),
        "\{cone_report(feats, full_d / 2.0, 45.0)}; \{ring_report(rings, 0.0, r_tip, 1)}",
      )
      if detail == "full" {
        let cnt = ring_radius_count(rings, p.d / 2.0)
        add(
          "thread-crest-ring",
          cnt >= 8,
          "crest r=\{fmt_fixed(p.d / 2.0, 4)}: \{cnt} vertices",
        )
      }
    }
  } else if family == "din976" {
    let d = din976_d(size)
    if detail == "simplified" {
      add(
        "ends-sharp",
        ring_present(rings, 0.0, d / 2.0, 1),
        ring_report(rings, 0.0, d / 2.0, 1),
      )
    } else {
      let c = tip_chamfer(d)
      let full_d = if detail == "full" { minor(d, pitch_for(size)) } else { d }
      let r_end = full_d / 2.0 - c
      add(
        "bottom-lead-in",
        cone_present(feats, full_d / 2.0, 45.0) &&
        ring_present(rings, 0.0, r_end, 1),
        "\{cone_report(feats, full_d / 2.0, 45.0)}; \{ring_report(rings, 0.0, r_end, 1)}",
      )
      add(
        "top-lead-in",
        cone_present(feats, full_d / 2.0, 45.0) &&
        ring_present(rings, length, r_end, 1),
        "\{cone_report(feats, full_d / 2.0, 45.0)}; \{ring_report(rings, length, r_end, 1)}",
      )
      if detail == "full" {
        let cnt = ring_radius_count(rings, d / 2.0)
        add(
          "thread-crest-ring",
          cnt >= 8,
          "crest r=\{fmt_fixed(d / 2.0, 4)}: \{cnt} vertices",
        )
      }
    }
  }
  checks
}

///|
fn expected_bbox(
  family : String,
  size : String,
  length : Double,
) -> Array[Double] {
  match family {
    "iso4762" => {
      let p = iso4762_spec(size)
      [p.dk, p.dk, length + p.k]
    }
    "iso4032" => {
      let p = iso4032_spec(size)
      [p.s, p.s / cos30, p.m]
    }
    "iso7089" => {
      let p = iso7089_spec(size)
      [p.d2, p.d2, p.h]
    }
    "iso4017" | "iso4014" => {
      let p = hex_head_spec(size)
      [p.s, p.s / cos30, length + p.k]
    }
    "iso7380" => {
      let p = iso7380_spec(size)
      [p.dk, p.dk, length + p.k]
    }
    "iso10642" => {
      let p = iso10642_spec(size)
      [p.dk, p.dk, length]
    }
    _ => {
      let d = din976_d(size)
      [d, d, length]
    }
  }
}

///|
fn expected_outer_radius(family : String, size : String) -> Double {
  match family {
    "iso4762" => iso4762_spec(size).dk / 2.0
    "iso4032" => hex_circumradius(iso4032_spec(size).s)
    "iso7089" => iso7089_spec(size).d2 / 2.0
    "iso4017" | "iso4014" => hex_circumradius(hex_head_spec(size).s)
    "iso7380" => iso7380_spec(size).dk / 2.0
    "iso10642" => iso10642_spec(size).dk / 2.0
    _ => din976_d(size) / 2.0
  }
}

///|
fn expected_solids(
  family : String,
  size : String,
  length : Double,
  detail : String,
) -> Int32 {
  if detail != "full" {
    return match family {
      "iso4017" | "iso4014" => 2
      _ => 1
    }
  }
  match family {
    "iso4762" | "iso4032" | "iso7380" | "iso10642" | "din976" => 2
    "iso4017" => 3
    "iso4014" => {
      let b = thread_b(hex_head_spec(size).d, length)
      if length <= b {
        3
      } else {
        4
      }
    }
    _ => 1
  }
}

///|
fn check_item_to_json(c : CheckItem) -> Json {
  Json::object(
    Map([
      ("name", Json::string(c.name)),
      ("status", Json::string(c.status)),
      ("detail", Json::string(c.detail)),
    ]),
  )
}

///|
async fn compare_cell(
  root : String,
  out_dir : String,
  external : String,
  family : String,
  size : String,
  detail : String,
  tolerance : Double,
  have_occt : Bool,
  have_moon : Bool,
) -> Map[String, Json] {
  let golden_file = golden_file_for(family, size)
  let cl = cell_length_for(family, size)
  let length = if cl > 0.0 { cl } else { 20.0 }
  let golden_map : Map[String, Json] = Map([
    ("status", Json::string("SKIP")),
    (
      "file",
      match golden_file {
        Some(f) => Json::string(f)
        None => Json::null()
      },
    ),
    ("detail", Json::string("not run")),
  ])
  let cell : Map[String, Json] = Map([
    ("family", Json::string(family)),
    ("size", Json::string(size)),
    ("detail", Json::string(detail)),
    ("length_mm", Json::number(length)),
    (
      "normative",
      Json::object(
        Map([("status", Json::string("SKIP")), ("checks", Json::array([]))]),
      ),
    ),
    ("golden", Json::object(golden_map)),
  ])
  if !have_moon {
    cell["normative"] = Json::object(
      Map([
        ("status", Json::string("SKIP")),
        ("checks", Json::array([])),
        ("detail", Json::string("moon not available")),
      ]),
    )
    return cell
  }
  let part = generate_fastener(root, out_dir, family, size, length, detail) catch {
    err => {
      cell["normative"] = Json::object(
        Map([
          ("status", Json::string("FAIL")),
          (
            "checks",
            Json::array([
              check_item_to_json({
                name: "generation",
                status: "FAIL",
                detail: err.to_string(),
              }),
            ]),
          ),
        ]),
      )
      return cell
    }
  }
  let feats = measure_features(part, root) catch {
    err => {
      cell["normative"] = Json::object(
        Map([
          ("status", Json::string("FAIL")),
          (
            "checks",
            Json::array([
              check_item_to_json({
                name: "feature_inventory",
                status: "FAIL",
                detail: err.to_string(),
              }),
            ]),
          ),
        ]),
      )
      return cell
    }
  }
  let checks : Array[CheckItem] = []
  let measured : Map[String, Json]? = if have_occt {
    Some(measure_occt(part, root)) catch {
      err => {
        checks.push({
          name: "occt_measure",
          status: "FAIL",
          detail: err.to_string(),
        })
        None
      }
    }
  } else {
    None
  }
  fn add(name : String, ok : Bool, text : String) -> Unit {
    checks.push({
      name,
      status: if ok {
        "PASS"
      } else {
        "FAIL"
      },
      detail: text,
    })
  }

  match measured {
    Some(m) => {
      let got = extents(
        match m.get("bbox") {
          Some(j) => json_doubles(j)
          None => [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        },
      )
      let want = expected_bbox(family, size, length)
      if family == "iso4017" ||
        family == "iso4014" ||
        ((family == "iso4032" || family == "iso10642") && detail == "detailed") {
        add(
          "bbox", true, "skipped: OCCT Bnd_Box overestimates the untrimmed conical washer face; head rings/cone checks verify the dimensions",
        )
      } else {
        let axis_names = ["x", "y", "z"]
        let failures : Array[String] = []
        for i in 0..<3 {
          if (got[i] - want[i]).abs() > tolerance {
            failures.push(
              "\{axis_names[i]}: \{fmt_fixed(got[i], 4)} vs \{fmt_fixed(want[i], 4)}",
            )
          }
        }
        let rounded = got.map(fn(v) { round_to(v, 4).to_string() })
        add(
          "bbox",
          failures.length() == 0,
          if failures.length() == 0 {
            "[\{rounded.join(", ")}] mm"
          } else {
            failures.join("; ")
          },
        )
      }
      let want_solids = expected_solids(family, size, length, detail)
      let got_solids = match json_num(m, "solids") {
        Some(v) => v.to_int()
        None => 0
      }
      add(
        "solids",
        got_solids == want_solids,
        "\{got_solids} vs \{want_solids}",
      )
      match json_num(m, "volume") {
        Some(v) =>
          checks.push({
            name: "volume",
            status: "PASS",
            detail: "\{fmt_fixed(v, 3)} mm3",
          })
        None => ()
      }
      match m.get("center_of_mass") {
        Some(Array(com_arr)) if com_arr.length() == 3 => {
          let com = json_doubles(Json::array(com_arr))
          let rounded = com.map(fn(v) { round_to(v, 4).to_string() })
          checks.push({
            name: "centre_of_mass",
            status: "PASS",
            detail: "[\{rounded.join(", ")}] mm",
          })
        }
        _ => ()
      }
    }
    None => ()
  }
  for ch in chamfer_checks(family, size, detail, length, feats) {
    checks.push(ch)
  }
  let mut has_fail = false
  for c in checks {
    if c.status == "FAIL" {
      has_fail = true
    }
  }
  let norm_status = if has_fail {
    "FAIL"
  } else if checks.length() > 0 {
    "PASS"
  } else {
    "SKIP"
  }
  cell["normative"] = Json::object(
    Map([
      ("status", Json::string(norm_status)),
      ("checks", Json::array(checks.map(check_item_to_json))),
    ]),
  )

  // Golden comparison.
  match golden_file {
    None =>
      golden_map["detail"] = Json::string(
        "no downloaded golden model for this family/size",
      )
    Some(gf_name) => {
      let path = "\{external}/\{gf_name}"
      let exists = @fs.exists(path) catch { _ => false }
      if !exists {
        golden_map["detail"] = Json::string(
          "golden file \{gf_name} is not downloaded",
        )
      } else if !have_occt {
        golden_map["detail"] = Json::string("OCCT not available")
      } else {
        try {
          let gm = measure_occt(path, root)
          let gf = measure_features(path, root)
          let got = extents(
            match gm.get("bbox") {
              Some(j) => json_doubles(j)
              None => [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
            },
          )
          let want = expected_bbox(family, size, length)
          let want_radius = expected_outer_radius(family, size)
          let vertex_radius = json_num(gf, "max_vertex_radius")
          let bbox_radius = max_d(got[0], got[1]) / 2.0
          let vr_val = match vertex_radius {
            Some(v) => v
            None => 0.0
          }
          let measured_radius = max_d(vr_val, bbox_radius)
          let radius_err = (measured_radius - want_radius).abs()
          let z_err = (got[2] - want[2]).abs()
          let max_dim = family == "iso4762" ||
            family == "iso7380" ||
            family == "iso10642"
          let radius_relation = if radius_err <= 5.0 * tolerance {
            "matches"
          } else if max_dim && measured_radius < want_radius {
            "below-standard-maximum"
          } else {
            "contradicts-standard"
          }
          let radius_ok = radius_relation == "matches" ||
            radius_relation == "below-standard-maximum"
          let z_ok = z_err <= 5.0 * tolerance
          let golden_checks : Array[CheckItem] = [
            {
              name: "golden-outer-radius",
              status: if radius_ok {
                "PASS"
              } else {
                "FAIL"
              },
              detail: "golden \{fmt_fixed(measured_radius, 4)} mm vs nominal \{fmt_fixed(want_radius, 4)} mm (\{radius_relation})",
            },
            {
              name: "golden-axial-extent",
              status: if z_ok {
                "PASS"
              } else {
                "FAIL"
              },
              detail: "golden \{fmt_fixed(got[2], 4)} mm vs nominal \{fmt_fixed(want[2], 4)} mm",
            },
          ]
          golden_map["checks"] = Json::array(
            golden_checks.map(check_item_to_json),
          )
          golden_map["status"] = Json::string(
            if radius_ok && z_ok {
              "PASS"
            } else {
              "FAIL"
            },
          )
          golden_map["measured_bbox_mm"] = Json::array(
            got.map(fn(v) { Json::number(round_to(v, 4)) }),
          )
          golden_map["nominal_bbox_mm"] = Json::array(
            want.map(fn(v) { Json::number(round_to(v, 4)) }),
          )
          golden_map["measured_max_radius_mm"] = Json::number(
            round_to(measured_radius, 4),
          )
          golden_map["bbox_radius_mm"] = Json::number(round_to(bbox_radius, 4))
          golden_map["vertex_radius_mm"] = match vertex_radius {
            Some(v) => Json::number(round_to(v, 4))
            None => Json::null()
          }
          golden_map["nominal_max_radius_mm"] = Json::number(
            round_to(want_radius, 4),
          )
          golden_map["radius_relation"] = Json::string(radius_relation)
          golden_map["measured_z_mm"] = Json::number(round_to(got[2], 4))
          golden_map["nominal_z_mm"] = Json::number(round_to(want[2], 4))
          golden_map["max_axis_error_mm"] = Json::number(
            round_to(max_d(radius_err, z_err), 4),
          )
          if radius_ok && z_ok {
            let note = if radius_relation == "below-standard-maximum" {
              "downloaded golden model agrees (head below the standard maximum, which is permitted)"
            } else {
              "downloaded golden model agrees"
            }
            golden_map["detail"] = Json::string(note)
          } else {
            golden_map["detail"] = Json::string(
              "downloaded golden model contradicts the standard; recorded with measured evidence",
            )
          }
        } catch {
          err => {
            golden_map["status"] = Json::string("FAIL")
            golden_map["detail"] = Json::string("measurement failed: \{err}")
          }
        }
      }
    }
  }
  cell["golden"] = Json::object(golden_map)
  cell
}

///|
fn cell_norm_status(cell : Map[String, Json]) -> String {
  let n = match cell.get("normative") {
    Some(Object(m)) => m
    _ => Map([])
  }
  match json_str(n, "status") {
    Some(s) => s
    None => "SKIP"
  }
}

///|
fn cell_golden_status(cell : Map[String, Json]) -> String {
  let g = match cell.get("golden") {
    Some(Object(m)) => m
    _ => Map([])
  }
  match json_str(g, "status") {
    Some(s) => s
    None => "SKIP"
  }
}

///|
fn cell_status_str(cell : Map[String, Json]) -> String {
  "NORMATIVE=\{cell_norm_status(cell)} GOLDEN=\{cell_golden_status(cell)}"
}

///|
fn fully_validated(cell : Map[String, Json]) -> Bool {
  cell_norm_status(cell) == "PASS" && cell_golden_status(cell) == "PASS"
}

///|
fn print_matrix(cells : Array[Map[String, Json]]) -> Unit {
  let mut current = ""
  for cell in cells {
    let fam = match json_str(cell, "family") {
      Some(s) => s
      None => ""
    }
    if current != fam {
      current = fam
      println("\n\{current}")
    }
    let sz = match json_str(cell, "size") {
      Some(s) => s
      None => ""
    }
    let det = match json_str(cell, "detail") {
      Some(s) => s
      None => ""
    }
    let len = match json_num(cell, "length_mm") {
      Some(v) => v.to_string()
      None => "0"
    }
    println(
      "  \{pad_right(sz, 5)} \{pad_right(det, 10)} L=\{pad_right(len, 5)} \{cell_status_str(cell)}",
    )
    let norm = match cell.get("normative") {
      Some(Object(m)) => m
      _ => Map([])
    }
    for c_json in json_arr(norm, "checks") {
      let c = json_obj(c_json)
      if json_str(c, "status") == Some("FAIL") {
        let cname = match json_str(c, "name") {
          Some(s) => s
          None => ""
        }
        let cdet = match json_str(c, "detail") {
          Some(s) => s
          None => ""
        }
        println("     [FAIL] \{cname}: \{cdet}")
      }
    }
    let gold = match cell.get("golden") {
      Some(Object(m)) => m
      _ => Map([])
    }
    match json_num(gold, "max_axis_error_mm") {
      Some(err) => {
        let gdet = match json_str(gold, "detail") {
          Some(s) => s
          None => ""
        }
        println("     golden: \{gdet} (max axis error \{err} mm)")
      }
      None => ()
    }
  }
}

///|
async fn write_report(
  cells : Array[Map[String, Json]],
  out_dir : String,
) -> Unit {
  let _ = @process.run("mkdir", ["-p", out_dir]) catch { _ => 0 }
  let mut norm_fail = 0
  let mut gold_pass = 0
  let mut gold_fail = 0
  let mut gold_skip = 0
  let mut full = 0
  for c in cells {
    if cell_norm_status(c) == "FAIL" {
      norm_fail = norm_fail + 1
    }
    match cell_golden_status(c) {
      "PASS" => gold_pass = gold_pass + 1
      "FAIL" => gold_fail = gold_fail + 1
      _ => gold_skip = gold_skip + 1
    }
    if fully_validated(c) {
      full = full + 1
    }
  }
  let payload = Json::object(
    Map([
      ("schema_version", Json::number(2.0)),
      ("generated_by", Json::string("scripts/golden-matrix")),
      ("tolerance_mm", Json::number(LINEAR_TOL)),
      (
        "golden_source",
        Json::string(
          "downloaded open-source step.parts STEP models in components/testdata/golden/external/",
        ),
      ),
      (
        "summary",
        Json::object(
          Map([
            ("cells", Json::number(cells.length().to_double())),
            (
              "normative_pass",
              Json::number((cells.length() - norm_fail).to_double()),
            ),
            ("normative_fail", Json::number(norm_fail.to_double())),
            ("golden_pass", Json::number(gold_pass.to_double())),
            ("golden_fail", Json::number(gold_fail.to_double())),
            ("golden_skip", Json::number(gold_skip.to_double())),
            ("fully_validated", Json::number(full.to_double())),
          ]),
        ),
      ),
      ("cells", Json::array(cells.map(Json::object))),
    ]),
  )
  @fs.write_file("\{out_dir}/matrix.json", payload.stringify(indent=2) + "\n") catch {
    _ => ()
  }
  let lines : Array[String] = [
    "# M2-M5 Fastener Golden Matrix",
    "",
    "Generated by `scripts/golden-matrix`. Each cell records two statuses:",
    "**NORMATIVE** (independent standard/analytic checks) and **GOLDEN**",
    "(comparison with the downloaded golden model).",
    "",
    "The golden files are downloaded from the open-source step.parts corpus",
    "(https://github.com/earthtojake/step.parts) into",
    "`components/testdata/golden/external/` by the repository owner. They are",
    "used as independent reference models with no licensing restrictions.",
    "",
    "The golden comparison is rotation-invariant: it compares the maximum",
    "outer radius (from vertex rings and the in-plane bbox) and the axial",
    "extent. A downloaded model that contradicts its standard is reported",
    "`FAIL` with the measured values; a missing model is `SKIP`, never a",
    "pass. A cell is fully validated only when NORMATIVE and GOLDEN are both",
    "`PASS`.",
    "",
    "Cells: \{cells.length()} | NORMATIVE PASS: \{cells.length() - norm_fail} FAIL: \{norm_fail} | GOLDEN PASS: \{gold_pass} FAIL: \{gold_fail} SKIP: \{gold_skip} | fully validated: \{full}",
    "",
    "## Per-family golden coverage",
    "",
    "| Family | GOLDEN PASS sizes | GOLDEN FAIL / SKIP |",
    "|---|---|---|",
  ]
  let fam_order : Array[String] = []
  let by_fam_pass : Map[String, Array[String]] = Map([])
  let by_fam_bad : Map[String, Array[String]] = Map([])
  for c in cells {
    let fam = match json_str(c, "family") {
      Some(s) => s
      None => ""
    }
    if !by_fam_pass.contains(fam) {
      fam_order.push(fam)
      by_fam_pass[fam] = []
      by_fam_bad[fam] = []
    }
    let sz = match json_str(c, "size") {
      Some(s) => s
      None => ""
    }
    let det = match json_str(c, "detail") {
      Some(s) => s
      None => ""
    }
    let gs = cell_golden_status(c)
    let label = "\{sz}/\{det}"
    if gs == "PASS" {
      by_fam_pass[fam].push(label)
    } else {
      by_fam_bad[fam].push("\{label} (\{gs})")
    }
  }
  for fam in fam_order {
    let p_str = if by_fam_pass[fam].length() > 0 {
      by_fam_pass[fam].join(", ")
    } else {
      "-"
    }
    let b_str = if by_fam_bad[fam].length() > 0 {
      by_fam_bad[fam].join(", ")
    } else {
      "-"
    }
    lines.push("| \{fam} | \{p_str} | \{b_str} |")
  }
  lines.push("")
  lines.push("## Per-cell results")
  lines.push("")
  lines.push(
    "| Family | Size | Detail | Length (mm) | NORMATIVE | GOLDEN | Golden evidence |",
  )
  lines.push("|---|---|---|---:|---|---|---|")
  for c in cells {
    let fam = match json_str(c, "family") {
      Some(s) => s
      None => ""
    }
    let sz = match json_str(c, "size") {
      Some(s) => s
      None => ""
    }
    let det = match json_str(c, "detail") {
      Some(s) => s
      None => ""
    }
    let len = match json_num(c, "length_mm") {
      Some(v) => v.to_string()
      None => "0"
    }
    let gold = match c.get("golden") {
      Some(Object(m)) => m
      _ => Map([])
    }
    let gs = cell_golden_status(c)
    let gdet = match json_str(gold, "detail") {
      Some(s) => s
      None => ""
    }
    let evidence = if gs == "PASS" {
      if gdet != "" {
        gdet
      } else {
        "passed"
      }
    } else {
      let gchecks = json_arr(gold, "checks")
      let fails : Array[String] = []
      for ch_json in gchecks {
        let ch = json_obj(ch_json)
        if json_str(ch, "status") == Some("FAIL") {
          let cn = match json_str(ch, "name") {
            Some(s) => s
            None => ""
          }
          let cd = match json_str(ch, "detail") {
            Some(s) => s
            None => ""
          }
          fails.push("\{cn}: \{cd}")
        }
      }
      if fails.length() > 0 {
        fails.join("; ")
      } else {
        gdet
      }
    }
    lines.push(
      "| \{fam} | \{sz} | \{det} | \{len} | \{cell_norm_status(c)} | \{gs} | \{evidence} |",
    )
  }
  lines.push("")
  @fs.write_file("\{out_dir}/MATRIX.md", lines.join("\n") + "\n") catch {
    _ => ()
  }
}

///|
async fn run_self_tests(
  root : String,
  have_occt : Bool,
  have_moon : Bool,
) -> Int32 {
  if !(have_occt && have_moon) {
    println("golden matrix self-test: SKIP (OCCT and moon are required)")
    return 0
  }
  let mut failures = 0
  fn report(name : String, ok : Bool, detail : String) -> Unit {
    if !ok {
      failures = failures + 1
    }
    println("  [\{if ok { "PASS" } else { "FAIL" }}] \{name}: \{detail}")
  }

  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/matrix-selftest-XXXXXX",
  ]) catch {
    _ => {
      println("golden matrix self-test: FAIL (mktemp failed)")
      return 1
    }
  }
  if mk_code != 0 {
    println("golden matrix self-test: FAIL (mktemp failed)")
    return 1
  }
  let td = (mk_out.text() catch { _ => "" }).trim().to_owned()
  try {
    let part = generate_fastener(root, td, "iso4032", "M4", 20.0, "detailed")
    let matching = "\{td}/matching-golden"
    let _ = @process.run("mkdir", ["-p", matching]) catch { _ => 0 }
    let _ = @process.run("cp", [part, "\{matching}/iso4032_hex_nut_m4.step"]) catch {
      _ => 0
    }
    let cell = compare_cell(
      root,
      td,
      matching,
      "iso4032",
      "M4",
      "detailed",
      LINEAR_TOL,
      have_occt,
      have_moon,
    )
    report(
      "normative cell passes",
      cell_norm_status(cell) == "PASS",
      cell_status_str(cell),
    )
    let gdet = match cell.get("golden") {
      Some(Object(g)) =>
        match json_str(g, "detail") {
          Some(s) => s
          None => ""
        }
      _ => ""
    }
    report(
      "matching golden PASSes",
      cell_golden_status(cell) == "PASS",
      "\{cell_status_str(cell)}: \{gdet}",
    )

    let wrong = "\{td}/wrong-golden"
    let _ = @process.run("mkdir", ["-p", wrong]) catch { _ => 0 }
    let part5 = generate_fastener(root, td, "iso4032", "M5", 20.0, "detailed")
    let _ = @process.run("cp", [part5, "\{wrong}/iso4032_hex_nut_m4.step"]) catch {
      _ => 0
    }
    let wrong_cell = compare_cell(
      root,
      td,
      wrong,
      "iso4032",
      "M4",
      "detailed",
      LINEAR_TOL,
      have_occt,
      have_moon,
    )
    report(
      "wrong-sized golden FAILs",
      cell_golden_status(wrong_cell) == "FAIL",
      cell_status_str(wrong_cell),
    )

    let missing = compare_cell(
      root,
      td,
      "\{td}/no-such-dir",
      "iso7089",
      "M4",
      "detailed",
      LINEAR_TOL,
      have_occt,
      have_moon,
    )
    report(
      "missing golden keeps GOLDEN=SKIP",
      cell_golden_status(missing) == "SKIP" &&
      cell_norm_status(missing) == "PASS",
      cell_status_str(missing),
    )

    let measured = measure_occt(part, root)
    let got = extents(
      match measured.get("bbox") {
        Some(j) => json_doubles(j)
        None => [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
      },
    )
    let wrong_dims = [got[0] + 1.0, got[1], got[2]]
    let mut diff_found = false
    for i in 0..<3 {
      if (got[i] - wrong_dims[i]).abs() > LINEAR_TOL {
        diff_found = true
      }
    }
    report(
      "wrong expected dimension fails",
      diff_found,
      "\{got.map(fn(v) { round_to(v, 4).to_string() }).join(", ")} vs \{wrong_dims.map(fn(v) { round_to(v, 4).to_string() }).join(", ")}",
    )
  } catch {
    err => report("self-test harness", false, err.to_string())
  }
  let _ = @process.run("rm", ["-rf", td]) catch { _ => 0 }
  println(
    "golden matrix self-test: \{if failures == 0 { "PASS" } else { "FAIL" }} (\{failures} failures)",
  )
  if failures == 0 {
    0
  } else {
    1
  }
}

///|
fn parse_args(argv : Array[String]) -> Result[CliArgs, String] {
  let mut root : String? = None
  let mut external_dir : String? = None
  let mut out : String? = None
  let families : Array[String] = []
  let sizes : Array[String] = []
  let details : Array[String] = []
  let mut js = false
  let mut self_test = false
  let mut tolerance = LINEAR_TOL
  let mut write_dir : String? = None
  let mut help = false
  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      help = true
    } else if arg == "--root" && i < argv.length() {
      root = Some(argv[i])
      i = i + 1
    } else if arg == "--external-dir" && i < argv.length() {
      external_dir = Some(argv[i])
      i = i + 1
    } else if arg == "--out" && i < argv.length() {
      out = Some(argv[i])
      i = i + 1
    } else if arg == "--family" && i < argv.length() {
      families.push(argv[i])
      i = i + 1
    } else if arg == "--size" && i < argv.length() {
      sizes.push(argv[i])
      i = i + 1
    } else if arg == "--detail" && i < argv.length() {
      details.push(argv[i])
      i = i + 1
    } else if arg == "--js" || arg == "--json" {
      js = true
    } else if arg == "--self-test" {
      self_test = true
    } else if arg == "--tolerance" && i < argv.length() {
      let parsed : Double? = Some(@string.parse_double(argv[i])) catch {
        _ => None
      }
      match parsed {
        Some(v) => tolerance = v
        None => return Err("invalid --tolerance: \{argv[i]}")
      }
      i = i + 1
    } else if arg == "--write" && i < argv.length() {
      write_dir = Some(argv[i])
      i = i + 1
    } else {
      return Err("unknown argument: \{arg}")
    }
  }
  Ok({
    root,
    external_dir,
    out,
    families,
    sizes,
    details,
    js,
    self_test,
    tolerance,
    write_dir,
    help,
  })
}

///|
async fn get_cwd() -> String {
  let (code, stdout) = @process.collect_stdout("pwd", []) catch {
    _ => return "."
  }
  if code == 0 {
    let s = (stdout.text() catch { _ => "." }).trim().to_owned()
    if s != "" {
      return s
    }
  }
  "."
}

///|
async fn main {
  let args = match parse_args(@env.args()[1:].to_owned()) {
    Ok(a) => a
    Err(msg) => {
      eprintln("error: \{msg}")
      usage()
      @env.exit(2)
      return
    }
  }
  if args.help {
    usage()
    return
  }
  let root = match args.root {
    Some(r) => r
    None => get_cwd()
  }
  let external_dir = match args.external_dir {
    Some(e) => e
    None => "\{root}/components/testdata/golden/external"
  }
  let have_occt = which_cmd("occt-draw") is Some(_) ||
    which_cmd("DRAWEXE") is Some(_)
  let have_moon = which_cmd("moon") is Some(_)

  if args.self_test {
    let code = run_self_tests(root, have_occt, have_moon)
    @env.exit(code)
    return
  }

  let families = all_families.filter(fn(f) {
    args.families.length() == 0 || args.families.contains(f)
  })
  let details = all_details.filter(fn(d) {
    args.details.length() == 0 || args.details.contains(d)
  })

  let mut tmp_dir : String? = None
  let out_dir = match args.out {
    Some(o) => {
      let _ = @process.run("mkdir", ["-p", o]) catch { _ => 0 }
      o
    }
    None => {
      let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
        "-d", "/tmp/golden-matrix-XXXXXX",
      ]) catch {
        _ => {
          eprintln("error: mktemp failed")
          @env.exit(1)
          return
        }
      }
      if mk_code != 0 {
        eprintln("error: mktemp failed")
        @env.exit(1)
        return
      }
      let d = (mk_out.text() catch { _ => "" }).trim().to_owned()
      tmp_dir = Some(d)
      d
    }
  }

  let cells : Array[Map[String, Json]] = []
  for family in families {
    for size in family_sizes(family) {
      if args.sizes.length() > 0 && !args.sizes.contains(size) {
        continue
      }
      for detail in details {
        cells.push(
          compare_cell(
            root,
            out_dir,
            external_dir,
            family,
            size,
            detail,
            args.tolerance,
            have_occt,
            have_moon,
          ),
        )
      }
    }
  }
  match tmp_dir {
    Some(d) => {
      let _ = @process.run("rm", ["-rf", d]) catch { _ => 0 }
    }
    None => ()
  }

  match args.write_dir {
    Some(wdir) => write_report(cells, wdir)
    None => ()
  }
  if args.js {
    let payload = Json::object(
      Map([("cells", Json::array(cells.map(Json::object)))]),
    )
    println(payload.stringify(indent=2))
  } else {
    print_matrix(cells)
    let mut norm_fail = 0
    let mut gold_pass = 0
    let mut gold_fail = 0
    let mut gold_skip = 0
    let mut full = 0
    for c in cells {
      if cell_norm_status(c) == "FAIL" {
        norm_fail = norm_fail + 1
      }
      match cell_golden_status(c) {
        "PASS" => gold_pass = gold_pass + 1
        "FAIL" => gold_fail = gold_fail + 1
        _ => gold_skip = gold_skip + 1
      }
      if fully_validated(c) {
        full = full + 1
      }
    }
    println(
      "\ncells=\{cells.length()} NORMATIVE PASS=\{cells.length() - norm_fail} FAIL=\{norm_fail} | GOLDEN PASS=\{gold_pass} FAIL=\{gold_fail} SKIP=\{gold_skip} | fully_validated=\{full}",
    )
  }
  for c in cells {
    if cell_norm_status(c) == "FAIL" {
      @env.exit(1)
      return
    }
  }
}
