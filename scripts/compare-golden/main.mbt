///|
/// Compare parametric components against golden-reference fixtures.
///
/// Usage:
///   moon run scripts/compare-golden
///   moon run scripts/compare-golden -- --fixture bearings/608zz
///   moon run scripts/compare-golden -- --json
///   moon run scripts/compare-golden -- --self-test

///|
struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
struct Tri {
  a : Vec3
  b : Vec3
  c : Vec3
}

///|
struct SectionResult {
  area_mm2 : Double
  perimeter_mm : Double
  x_extent_mm : Double
}

///|
struct Tolerance {
  linear_mm : Double
  volume_relative : Double
  contact_mm : Double
  surface_deviation_mm : Double
}

///|
struct CheckResult {
  status : String
  detail : String
}

///|
struct FixtureResult {
  fixture_id : String
  checks : Array[(String, CheckResult)]
  verdict : String
  notes : Array[String]
}

///|
struct CliArgs {
  manifest : String?
  external_dir : String?
  root : String?
  fixtures : Array[String]
  out : String?
  json_mode : Bool
  self_test : Bool
  help : Bool
}

///|
fn default_tolerance() -> Tolerance {
  {
    linear_mm: 0.01,
    volume_relative: 0.05,
    contact_mm: 0.001,
    surface_deviation_mm: 0.01,
  }
}

///|
fn usage() -> Unit {
  println(
    "Usage: compare_golden [--manifest PATH] [--external-dir DIR] [--root DIR] [--fixture ID]... [--out DIR] [--json] [--self-test]",
  )
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
fn to_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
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
fn path_parent(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1].to_int().unsafe_to_char() == '/' {
    end = end - 1
  }
  let trimmed = p.unsafe_substring(start=0, end~)
  let mut last = -1
  for i in 0..<trimmed.length() {
    if trimmed[i].to_int().unsafe_to_char() == '/' {
      last = i
    }
  }
  if last <= 0 {
    if trimmed.has_prefix("/") {
      "/"
    } else {
      "."
    }
  } else {
    trimmed.unsafe_substring(start=0, end=last)
  }
}

///|
fn path_basename(p : String) -> String {
  let mut last = -1
  for i in 0..<p.length() {
    if p[i].to_int().unsafe_to_char() == '/' {
      last = i
    }
  }
  if last >= 0 {
    p.unsafe_substring(start=last + 1, end=p.length())
  } else {
    p
  }
}

///|
fn replace_all(s : String, needle : String, replacement : String) -> String {
  if needle.length() == 0 {
    return s
  }
  let sb = StringBuilder()
  let slen = s.length()
  let nlen = needle.length()
  let mut i = 0
  while i < slen {
    if i + nlen <= slen {
      let mut ok = true
      for j in 0..<nlen {
        if s[i + j] != needle[j] {
          ok = false
          break
        }
      }
      if ok {
        sb.write_string(replacement)
        i = i + nlen
        continue
      }
    }
    sb.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  sb.to_string()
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
fn bytes_to_hex(digest : FixedArray[Byte]) -> String {
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for b in digest {
    let v = b.to_int()
    sb.write_char(hex[(v >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[v & 0xF].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
async fn sha256_and_size(path : String) -> (String, Int32) raise Failure {
  let data = @fs.read_file(path) catch {
    err => fail("cannot read \{path}: \{err}")
  }
  let bytes = data.binary()
  (bytes_to_hex(@crypto.sha256(bytes)), bytes.length())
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
async fn find_draw() -> String? noraise {
  match which_cmd("occt-draw") {
    Some(p) => Some(p)
    None => which_cmd("DRAWEXE")
  }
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
    err => fail("JSON parse error from \{pkg_path}: \{err}\nstdout: \{stdout}")
  }
}

///|
async fn measure_occt(
  path : String,
  root : String,
) -> Map[String, Json] raise Failure {
  let res = run_moon_json(root, "scripts/measure-step-occt", [path])
  let obj = json_obj(res)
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
// --- Inlined mesh measurement helpers (using DRAWEXE via stdin pipe) ---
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
      let tok = sb.to_string()
      if tok != "" {
        out.push(tok)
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
    out.push(rem)
  }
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
async fn mesh_triangles(
  path : String,
  deflection : Double,
) -> Array[Tri] raise Failure {
  let tool = match find_draw() {
    Some(t) => t
    None => fail("OCCT (occt-draw or DRAWEXE) is not installed")
  }
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/step-mesh-XXXXXX",
  ]) catch {
    err => fail("mktemp failed: \{err}")
  }
  if mk_code != 0 {
    fail("mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let stl_path = tmp_dir + "/mesh.stl"
  let tcl = "pload ALL\ntestreadstep \"\{tcl_escape(path)}\" a\nincmesh a \{deflection}\nwritestl a \"\{tcl_escape(stl_path)}\" 0\nexit\n"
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
  let stl_text = if (@fs.exists(stl_path) catch { _ => false }) {
    let data = @fs.read_file(stl_path) catch { _ => fail("cannot read STL") }
    data.text() catch {
      _ => ""
    }
  } else {
    ""
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  if code != 0 {
    let so = stdout_data.text() catch { _ => "" }
    let se = stderr_data.text() catch { _ => "" }
    fail(so + se)
  }
  let tris : Array[Tri] = []
  let cur : Array[Vec3] = []
  for line in split_lines(stl_text) {
    let parts = split_whitespace(line)
    if parts.length() == 4 && to_ascii_lower(parts[0]) == "vertex" {
      match
        (
          parse_double_opt(parts[1]),
          parse_double_opt(parts[2]),
          parse_double_opt(parts[3]),
        ) {
        (Some(x), Some(y), Some(z)) => {
          cur.push({ x, y, z, })
          if cur.length() == 3 {
            tris.push({ a: cur[0], b: cur[1], c: cur[2], })
            cur.clear()
          }
        }
        _ => ()
      }
    }
  }
  tris
}

///|
fn vsub(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z, }
}

///|
fn vdot(a : Vec3, b : Vec3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
fn vdist(a : Vec3, b : Vec3) -> Double {
  let dx = a.x - b.x
  let dy = a.y - b.y
  let dz = a.z - b.z
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
fn dist_point_triangle(p : Vec3, tri : Tri) -> Double {
  let a = tri.a
  let b = tri.b
  let c = tri.c
  let ab = vsub(b, a)
  let ac = vsub(c, a)
  let ap = vsub(p, a)
  let d1 = vdot(ab, ap)
  let d2 = vdot(ac, ap)
  if d1 <= 0.0 && d2 <= 0.0 {
    return vdist(p, a)
  }
  let bp = vsub(p, b)
  let d3 = vdot(ab, bp)
  let d4 = vdot(ac, bp)
  if d3 >= 0.0 && d4 <= d3 {
    return vdist(p, b)
  }
  let vc = d1 * d4 - d3 * d2
  if vc <= 0.0 && d1 >= 0.0 && d3 <= 0.0 {
    let v = d1 / (d1 - d3)
    return vdist(p, { x: a.x + v * ab.x, y: a.y + v * ab.y, z: a.z + v * ab.z, })
  }
  let cp = vsub(p, c)
  let d5 = vdot(ab, cp)
  let d6 = vdot(ac, cp)
  if d6 >= 0.0 && d5 <= d6 {
    return vdist(p, c)
  }
  let vb = d5 * d2 - d1 * d6
  if vb <= 0.0 && d2 >= 0.0 && d6 <= 0.0 {
    let w = d2 / (d2 - d6)
    return vdist(p, { x: a.x + w * ac.x, y: a.y + w * ac.y, z: a.z + w * ac.z, })
  }
  let va = d3 * d6 - d5 * d4
  if va <= 0.0 && d4 - d3 >= 0.0 && d5 - d6 >= 0.0 {
    let w = (d4 - d3) / (d4 - d3 + (d5 - d6))
    let bc = vsub(c, b)
    return vdist(p, { x: b.x + w * bc.x, y: b.y + w * bc.y, z: b.z + w * bc.z, })
  }
  let denom = 1.0 / (va + vb + vc)
  let v = vb * denom
  let w = vc * denom
  vdist(p, {
    x: a.x + ab.x * v + ac.x * w,
    y: a.y + ab.y * v + ac.y * w,
    z: a.z + ab.z * v + ac.z * w,
  })
}

///|
fn cell_key(v : Vec3, cell : Double) -> (Int32, Int32, Int32) {
  (
    @math.floor(v.x / cell).to_int(),
    @math.floor(v.y / cell).to_int(),
    @math.floor(v.z / cell).to_int(),
  )
}

///|
fn one_way_max(
  points : Array[Vec3],
  tris : Array[Tri],
  cell : Double,
) -> Double {
  let grid : Map[(Int32, Int32, Int32), Array[Tri]] = Map([])
  for tri in tris {
    let k0 = cell_key(tri.a, cell)
    let k1 = cell_key(tri.b, cell)
    let k2 = cell_key(tri.c, cell)
    let keys : Array[(Int32, Int32, Int32)] = [k0]
    if k1 != k0 {
      keys.push(k1)
    }
    if k2 != k0 && k2 != k1 {
      keys.push(k2)
    }
    for k in keys {
      match grid.get(k) {
        Some(arr) => arr.push(tri)
        None => grid[k] = [tri]
      }
    }
  }
  let mut worst = 0.0
  for p in points {
    let key = cell_key(p, cell)
    let candidates : Array[Tri] = []
    for dx in -1..<=1 {
      for dy in -1..<=1 {
        for dz in -1..<=1 {
          match grid.get((key.0 + dx, key.1 + dy, key.2 + dz)) {
            Some(arr) =>
              for t in arr {
                candidates.push(t)
              }
            None => ()
          }
        }
      }
    }
    let search = if candidates.length() > 0 { candidates } else { tris }
    let mut best = dist_point_triangle(p, search[0])
    for i in 1..<search.length() {
      let d = dist_point_triangle(p, search[i])
      if d < best {
        best = d
      }
    }
    if best > worst {
      worst = best
    }
  }
  worst
}

///|
fn subsample_points(points : Array[Vec3], samples : Int32) -> Array[Vec3] {
  if points.length() <= samples {
    return points
  }
  let step = points.length().to_double() / samples.to_double()
  let out : Array[Vec3] = []
  for i in 0..<samples {
    out.push(points[(i.to_double() * step).to_int()])
  }
  out
}

///|
async fn surface_deviation_max(
  a_path : String,
  b_path : String,
  deflection : Double,
  samples : Int32,
) -> Double raise Failure {
  let a = mesh_triangles(a_path, deflection)
  let b = mesh_triangles(b_path, deflection)
  if a.length() == 0 || b.length() == 0 {
    fail("empty tessellation")
  }
  let pa : Array[Vec3] = []
  for tri in a {
    pa.push(tri.a)
    pa.push(tri.b)
    pa.push(tri.c)
  }
  let pb : Array[Vec3] = []
  for tri in b {
    pb.push(tri.a)
    pb.push(tri.b)
    pb.push(tri.c)
  }
  let limit = if a.length() < 200 { a.length() } else { 200 }
  let mut avg = 0.0
  for i in 0..<limit {
    avg = avg + vdist(a[i].a, a[i].b) + vdist(a[i].b, a[i].c)
  }
  let denom = if limit * 2 > 1 { limit * 2 } else { 1 }
  avg = avg / denom.to_double()
  if avg < 1.0e-3 {
    avg = 1.0e-3
  }
  let cell = if avg * 4.0 > deflection { avg * 4.0 } else { deflection }
  let ab = one_way_max(subsample_points(pa, samples), b, cell)
  let ba = one_way_max(subsample_points(pb, samples), a, cell)
  if ab > ba {
    ab
  } else {
    ba
  }
}

///|
fn section_at(tris : Array[Tri], z : Double) -> SectionResult {
  let mut area = 0.0
  let mut perimeter = 0.0
  let mut has_pts = false
  let mut xmin = 0.0
  let mut xmax = 0.0
  for tri in tris {
    let verts = [tri.a, tri.b, tri.c]
    let pts : Array[(Double, Double)] = []
    for i in 0..<3 {
      let p = verts[i]
      let q = verts[(i + 1) % 3]
      if (p.z - z) * (q.z - z) < 0.0 {
        let t = (z - p.z) / (q.z - p.z)
        pts.push((p.x + t * (q.x - p.x), p.y + t * (q.y - p.y)))
      }
    }
    if pts.length() != 2 {
      continue
    }
    let u = vsub(tri.b, tri.a)
    let v = vsub(tri.c, tri.a)
    let nx = u.y * v.z - u.z * v.y
    let ny = u.z * v.x - u.x * v.z
    let norm = (nx * nx + ny * ny).sqrt()
    if norm <= 1.0e-12 {
      continue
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
    let (x0, y0) = p0
    let (x1, y1) = p1
    area = area + 0.5 * (x0 * y1 - x1 * y0)
    let dx = x1 - x0
    let dy = y1 - y0
    perimeter = perimeter + (dx * dx + dy * dy).sqrt()
    if !has_pts {
      has_pts = true
      xmin = if x0 < x1 { x0 } else { x1 }
      xmax = if x0 > x1 { x0 } else { x1 }
    } else {
      if x0 < xmin {
        xmin = x0
      }
      if x1 < xmin {
        xmin = x1
      }
      if x0 > xmax {
        xmax = x0
      }
      if x1 > xmax {
        xmax = x1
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
  }
}

///|
// --- Comparison logic ---
fn bbox_extents(bbox : Array[Double]) -> Array[Double] {
  [bbox[1] - bbox[0], bbox[3] - bbox[2], bbox[5] - bbox[4]]
}

///|
fn unit_to_mm(unit : String) -> Double? {
  match unit {
    "mm" | "millimetre" | "millimeter" => Some(1.0)
    "cm" => Some(10.0)
    "m" => Some(1000.0)
    "inch" | "in" => Some(25.4)
    _ => None
  }
}

///|
fn normalize_extents(
  bbox : Array[Double],
  frame : Map[String, Json]?,
) -> Array[Double] raise Failure {
  let mut ext = bbox_extents(bbox)
  match frame {
    None => return ext
    Some(f) => {
      let units = to_ascii_lower(
        match json_str(f, "units") {
          Some(u) => u
          None => "mm"
        },
      )
      let scale = match unit_to_mm(units) {
        Some(s) => s
        None => fail("unknown reference units '\{units}'")
      }
      ext = [ext[0] * scale, ext[1] * scale, ext[2] * scale]
      let up = to_ascii_lower(
        match json_str(f, "up_axis") {
          Some(u) => u
          None => "z"
        },
      )
      if up == "y" {
        ext = [ext[0], ext[2], ext[1]]
      } else if up != "z" {
        fail("unknown reference up axis '\{up}'")
      }
      ext
    }
  }
}

///|
fn mk_check(
  condition : Bool,
  detail : String,
  skipped~ : Bool = false,
) -> CheckResult {
  if skipped {
    { status: "SKIP", detail, }
  } else {
    { status: if condition { "PASS" } else { "FAIL" }, detail, }
  }
}

///|
async fn generate_part(
  manifest_fixture : Map[String, Json],
  out_dir : String,
  root : String,
) -> String raise Failure {
  let generation = match manifest_fixture.get("generation") {
    Some(Object(m)) => m
    _ => fail("fixture has no generation tool")
  }
  let tool = match json_str(generation, "tool") {
    Some(t) if t != "" => t
    _ => fail("fixture has no generation tool")
  }
  let output = match json_str(generation, "output") {
    Some(o) if o != "" => o
    _ => fail("fixture generation has no output name")
  }
  let out_path = "\{out_dir}/\{output}"
  let cmd_args : Array[String] = ["run", tool, "--"]
  for a in json_arr(generation, "args") {
    match a {
      String(s) => cmd_args.push(replace_all(s, "{out}", out_path))
      _ => ()
    }
  }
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
    fail(
      "generation failed (moon \{cmd_args.join(" ")}): \{if se != "" { se } else { so }}",
    )
  }
  let exists = @fs.exists(out_path) catch { _ => false }
  if !exists {
    fail("generation wrote no file at \{out_path}")
  }
  out_path
}

///|
fn check_recorded_reference(
  fixture : Map[String, Json],
  measured : Map[String, Json],
  tol : Tolerance,
) -> CheckResult {
  let recorded = match fixture.get("measured_dimensions") {
    Some(Object(m)) => m
    _ => Map([])
  }
  let recorded_bbox = match recorded.get("bbox_mm") {
    Some(j) => json_doubles(j)
    None => []
  }
  if recorded_bbox.length() < 3 {
    return mk_check(true, "no recorded bbox", skipped=true)
  }
  let frame : Map[String, Json]? = match fixture.get("reference_frame") {
    Some(Object(m)) => Some(m)
    _ => None
  }
  let measured_bbox = match measured.get("bbox") {
    Some(j) => json_doubles(j)
    None => return mk_check(false, "no measured bbox")
  }
  let extents = normalize_extents(measured_bbox, frame) catch {
    err => return mk_check(false, err.to_string())
  }
  let failures : Array[String] = []
  for i in 0..<3 {
    if (extents[i] - recorded_bbox[i]).abs() > tol.linear_mm {
      failures.push(
        "axis \{i}: \{fmt_fixed(extents[i], 4)} vs \{fmt_fixed(recorded_bbox[i], 4)} mm",
      )
    }
  }
  let m_solids = match json_num(measured, "solids") {
    Some(v) => v.to_int()
    None => -1
  }
  let r_solids = match json_num(recorded, "solids") {
    Some(v) => Some(v.to_int())
    None => None
  }
  match (json_num(measured, "volume"), json_num(recorded, "volume_mm3")) {
    (Some(mv), Some(rv)) if rv != 0.0 => {
      let denom = if rv > 1.0e-9 { rv } else { 1.0e-9 }
      let rel = (mv - rv).abs() / denom
      if rel > tol.volume_relative {
        failures.push("volume rel \{fmt_fixed(rel, 4)}")
      }
    }
    _ => ()
  }
  match r_solids {
    Some(rs) =>
      if m_solids != rs {
        failures.push("solids \{m_solids} vs \{rs}")
      }
    None => failures.push("solids \{m_solids} vs None")
  }
  let detail = if failures.length() == 0 {
    "recorded reference matches"
  } else {
    failures.join("; ")
  }
  mk_check(failures.length() == 0, detail)
}

///|
fn check_feature_spec(
  spec : Map[String, Json],
  features : Map[String, Json],
  tol : Tolerance,
) -> CheckResult {
  let kind = match json_str(spec, "kind") {
    Some(k) => k
    None => ""
  }
  if kind == "vertex_ring" {
    let rings = json_arr(features, "vertex_rings")
    let t = match json_num(spec, "tol_mm") {
      Some(v) => v
      None => tol.linear_mm
    }
    let min_count = match json_num(spec, "min_count") {
      Some(v) => v.to_int()
      None => 1
    }
    let want_z = match json_num(spec, "z_mm") {
      Some(v) => v
      None => 0.0
    }
    let want_r = match json_num(spec, "radius_mm") {
      Some(v) => v
      None => 0.0
    }
    let mut ok = false
    for r_json in rings {
      let r = json_obj(r_json)
      match
        (json_num(r, "z_mm"), json_num(r, "radius_mm"), json_num(r, "count")) {
        (Some(rz), Some(rr), Some(rc)) =>
          if (rz - want_z).abs() <= t &&
            (rr - want_r).abs() <= t &&
            rc.to_int() >= min_count {
            ok = true
            break
          }
        _ => ()
      }
    }
    return mk_check(ok, "ring at z=\{want_z} r=\{want_r} n>=\{min_count}")
  }
  if kind == "sphere_radius_present_mm" {
    let spheres = json_arr(features, "spheres")
    let t = match json_num(spec, "tol_mm") {
      Some(v) => v
      None => tol.linear_mm
    }
    let expected = match json_num(spec, "expected") {
      Some(v) => v
      None => 0.0
    }
    let radii : Array[Double] = []
    let mut ok = false
    for s_json in spheres {
      match json_num(json_obj(s_json), "radius") {
        Some(r) => {
          radii.push(r)
          if (r - expected).abs() <= t {
            ok = true
          }
        }
        None => ()
      }
    }
    let preview : Array[String] = []
    let lim = if radii.length() < 4 { radii.length() } else { 4 }
    for i in 0..<lim {
      preview.push(round_to(radii[i], 4).to_string())
    }
    return mk_check(
      ok,
      "sphere radius \{fmt_fixed(expected, 4)} present among \{radii.length()} spheres [\{preview.join(", ")}]",
    )
  }
  if kind == "surface_min" {
    let surface = match json_str(spec, "surface") {
      Some(s) => s
      None => ""
    }
    let sc = match features.get("surface_counts") {
      Some(Object(m)) => m
      _ => Map([])
    }
    let count = match json_num(sc, surface) {
      Some(v) => v.to_int()
      None => 0
    }
    let min_c = match json_num(spec, "min_count") {
      Some(v) => v.to_int()
      None => 0
    }
    return mk_check(count >= min_c, "\{surface} count \{count} >= \{min_c}")
  }
  if kind == "cylinder_radius_present_mm" {
    let cyls = json_arr(features, "cylinders")
    let t = match json_num(spec, "tol_mm") {
      Some(v) => v
      None => tol.linear_mm
    }
    let expected = match json_num(spec, "expected") {
      Some(v) => v
      None => 0.0
    }
    let radii : Array[Double] = []
    let mut ok = false
    for c_json in cyls {
      match json_num(json_obj(c_json), "radius") {
        Some(r) => {
          radii.push(r)
          if (r - expected).abs() <= t {
            ok = true
          }
        }
        None => ()
      }
    }
    let preview : Array[String] = []
    let lim = if radii.length() < 6 { radii.length() } else { 6 }
    for i in 0..<lim {
      preview.push(round_to(radii[i], 4).to_string())
    }
    return mk_check(
      ok,
      "cylinder radius \{fmt_fixed(expected, 4)} present among \{radii.length()} cylinders [\{preview.join(", ")}]",
    )
  }
  if kind == "min_vertex_radius_mm" {
    let t = match json_num(spec, "tol_mm") {
      Some(v) => v
      None => tol.linear_mm
    }
    let expected = match json_num(spec, "expected") {
      Some(v) => v
      None => 0.0
    }
    match json_num(features, "min_vertex_radius") {
      None => return mk_check(false, "no vertex radii")
      Some(val) =>
        return mk_check(
          (val - expected).abs() <= t,
          "min vertex radius \{fmt_fixed(val, 4)} vs \{fmt_fixed(expected, 4)} mm",
        )
    }
  }
  if kind == "max_vertex_radius_mm" {
    let t = match json_num(spec, "tol_mm") {
      Some(v) => v
      None => tol.linear_mm
    }
    let expected = match json_num(spec, "expected") {
      Some(v) => v
      None => 0.0
    }
    match json_num(features, "max_vertex_radius") {
      None => return mk_check(false, "no vertex radii")
      Some(val) =>
        return mk_check(
          (val - expected).abs() <= t,
          "max vertex radius \{fmt_fixed(val, 4)} vs \{fmt_fixed(expected, 4)} mm",
        )
    }
  }
  if kind == "cone_semi_angle_deg" {
    let cones = json_arr(features, "cones")
    let t = match json_num(spec, "tol_deg") {
      Some(v) => v
      None => 0.5
    }
    let expected = match json_num(spec, "expected") {
      Some(v) => v
      None => 0.0
    }
    let angles : Array[Double] = []
    let mut ok = false
    for c_json in cones {
      match json_num(json_obj(c_json), "semi_angle_deg") {
        Some(a) => {
          angles.push(a)
          if (a - expected).abs() <= t {
            ok = true
          }
        }
        None => ()
      }
    }
    let preview = angles.map(fn(a) { round_to(a, 4).to_string() })
    return mk_check(
      ok,
      "cone half-angles [\{preview.join(", ")}] vs \{expected} deg",
    )
  }
  if kind == "cone_min_count" {
    let cones = json_arr(features, "cones")
    let min_c = match json_num(spec, "min_count") {
      Some(v) => v.to_int()
      None => 0
    }
    return mk_check(
      cones.length() >= min_c,
      "cone count \{cones.length()} >= \{min_c}",
    )
  }
  if kind == "vertex_radius_present_mm" {
    let clusters = json_arr(features, "vertex_radius_clusters")
    let t = match json_num(spec, "tol_mm") {
      Some(v) => v
      None => tol.linear_mm
    }
    let expected = match json_num(spec, "expected") {
      Some(v) => v
      None => 0.0
    }
    let mut ok = false
    let dists : Array[(Double, Double)] = []
    for c_json in clusters {
      match json_num(json_obj(c_json), "radius_mm") {
        Some(r) => {
          let d = (r - expected).abs()
          if d <= t {
            ok = true
          }
          dists.push((d, r))
        }
        None => ()
      }
    }
    dists.sort_by(fn(a, b) { a.0.compare(b.0) })
    let nearest : Array[String] = []
    let lim = if dists.length() < 3 { dists.length() } else { 3 }
    for i in 0..<lim {
      nearest.push(round_to(dists[i].1, 3).to_string())
    }
    return mk_check(
      ok,
      "radius \{fmt_fixed(expected, 3)} present; nearest [\{nearest.join(", ")}]",
    )
  }
  mk_check(false, "unknown feature check kind '\{kind}'")
}

///|
fn is_essential(name : String) -> Bool {
  name == "generation" ||
  name == "bbox" ||
  name == "solids" ||
  name == "features"
}

///|
fn compute_verdict(checks : Array[(String, CheckResult)]) -> String {
  let mut has_pass = false
  let mut has_essential = false
  let mut all_essential_skip = true
  for pair in checks {
    let (k, c) = pair
    if c.status == "FAIL" {
      return "FAIL"
    }
    if c.status == "PASS" {
      has_pass = true
    }
    if is_essential(k) {
      has_essential = true
      if c.status != "SKIP" {
        all_essential_skip = false
      }
    }
  }
  if has_essential && all_essential_skip {
    return "SKIP"
  }
  if has_pass {
    return "PASS"
  }
  "SKIP"
}

///|
async fn compare_fixture(
  fixture : Map[String, Json],
  root : String,
  external_dir : String,
  out_dir : String,
  tol : Tolerance,
  have_occt : Bool,
  have_moon : Bool,
) -> FixtureResult {
  let fixture_id = match json_str(fixture, "fixture_id") {
    Some(s) => s
    None => "?"
  }
  let checks : Array[(String, CheckResult)] = []
  let notes : Array[String] = []

  // 1. External golden file: checksum.
  let external_path : String? = match json_str(fixture, "local_filename") {
    Some(local_name) if local_name != "" =>
      Some("\{path_parent(external_dir)}/\{local_name}")
    _ => None
  }
  let present = match external_path {
    Some(p) => @fs.exists(p) catch { _ => false }
    None => false
  }
  if present {
    match external_path {
      Some(ep) => {
        let (actual_hash, actual_size) = sha256_and_size(ep) catch {
          err => {
            checks.push(("checksum", mk_check(false, err.to_string())))
            ("", -1)
          }
        }
        if actual_size >= 0 {
          let expected_hash = match json_str(fixture, "sha256") {
            Some(h) => h
            None => ""
          }
          let expected_size = match json_num(fixture, "byte_size") {
            Some(v) => v.to_int()
            None => -1
          }
          let hash_ok = actual_hash == expected_hash
          let size_ok = actual_size == expected_size
          checks.push(
            (
              "checksum",
              mk_check(
                hash_ok && size_ok,
                "sha256 \{if hash_ok { "match" } else { "MISMATCH" }}, size \{if size_ok { "match" } else { "MISMATCH" }}",
              ),
            ),
          )
        }
      }
      None => ()
    }
  } else {
    checks.push(
      ("checksum", mk_check(true, "external file absent", skipped=true)),
    )
  }

  // 2. External geometry comparison against the downloaded golden model.
  if !present {
    checks.push(
      (
        "external_geometry",
        mk_check(true, "external file absent", skipped=true),
      ),
    )
  } else if !have_occt {
    checks.push(
      ("external_geometry", mk_check(true, "OCCT not available", skipped=true)),
    )
  } else {
    match external_path {
      Some(ep) => {
        let chk = try {
          let measured = measure_occt(ep, root)
          check_recorded_reference(fixture, measured, tol)
        } catch {
          err => mk_check(false, err.to_string())
        }
        checks.push(("external_geometry", chk))
      }
      None => ()
    }
  }

  // 3. Generation of the parametric part.
  if !fixture.contains("generation") {
    checks.push(
      (
        "generation",
        mk_check(true, "fixture has no generation recipe", skipped=true),
      ),
    )
    return { fixture_id, checks, verdict: compute_verdict(checks), notes, }
  }
  if !have_moon {
    checks.push(
      ("generation", mk_check(true, "moon not available", skipped=true)),
    )
    return { fixture_id, checks, verdict: compute_verdict(checks), notes, }
  }
  let part_path = generate_part(fixture, out_dir, root) catch {
    err => {
      checks.push(("generation", mk_check(false, err.to_string())))
      return { fixture_id, checks, verdict: compute_verdict(checks), notes, }
    }
  }
  checks.push(
    ("generation", mk_check(true, "generated \{path_basename(part_path)}")),
  )

  // 4. Measurements of the parametric part.
  let features : Map[String, Json]? = Some(measure_features(part_path, root)) catch {
    err => {
      checks.push(("feature_inventory", mk_check(false, err.to_string())))
      None
    }
  }
  let measured_part : Map[String, Json]? = if have_occt {
    Some(measure_occt(part_path, root)) catch {
      err => {
        checks.push(("occt_measure", mk_check(false, err.to_string())))
        None
      }
    }
  } else {
    checks.push(
      ("occt_measure", mk_check(true, "OCCT not available", skipped=true)),
    )
    None
  }

  let spec = match fixture.get("comparison") {
    Some(Object(m)) => m
    _ => Map([])
  }

  // 5. Normative bounding box.
  if spec.contains("bbox_axes") {
    match measured_part {
      None =>
        checks.push(
          ("bbox", mk_check(true, "OCCT not available", skipped=true)),
        )
      Some(mp) => {
        let bbox = match mp.get("bbox") {
          Some(j) => json_doubles(j)
          None => []
        }
        let extents = bbox_extents(bbox)
        let failures : Array[String] = []
        for item_json in json_arr(spec, "bbox_axes") {
          let item = json_obj(item_json)
          let axis = match json_num(item, "axis") {
            Some(v) => v.to_int()
            None => 0
          }
          let expected = match json_num(item, "expected_mm") {
            Some(v) => v
            None => 0.0
          }
          let t = match json_num(item, "tol_mm") {
            Some(v) => v
            None => tol.linear_mm
          }
          let got = extents[axis]
          if (got - expected).abs() > t {
            let lbl = match json_str(item, "label") {
              Some(l) => l
              None => "axis \{axis}"
            }
            failures.push(
              "\{lbl}: \{fmt_fixed(got, 4)} vs \{fmt_fixed(expected, 4)} mm",
            )
          }
        }
        checks.push(
          (
            "bbox",
            mk_check(
              failures.length() == 0,
              if failures.length() == 0 {
                "all bbox extents match"
              } else {
                failures.join("; ")
              },
            ),
          ),
        )
      }
    }
  }

  // 6. Solid count.
  if spec.contains("solids") {
    match measured_part {
      None =>
        checks.push(
          ("solids", mk_check(true, "OCCT not available", skipped=true)),
        )
      Some(mp) => {
        let got = match json_num(mp, "solids") {
          Some(v) => v.to_int()
          None => 0
        }
        let want = match json_num(spec, "solids") {
          Some(v) => v.to_int()
          None => 0
        }
        checks.push(
          ("solids", mk_check(got == want, "\{got} vs \{want} solids")),
        )
      }
    }
  }

  // 6b. Volume.
  if spec.contains("volume_mm3") {
    let mp_vol = match measured_part {
      Some(mp) => json_num(mp, "volume")
      None => None
    }
    match mp_vol {
      None =>
        checks.push(
          ("volume", mk_check(true, "OCCT volume unavailable", skipped=true)),
        )
      Some(got) => {
        let expected = match json_num(spec, "volume_mm3") {
          Some(v) => v
          None => 0.0
        }
        let denom = if expected.abs() > 1.0e-9 {
          expected.abs()
        } else {
          1.0e-9
        }
        let rel = (got - expected).abs() / denom
        let vtol = match json_num(spec, "volume_relative_tol") {
          Some(v) => v
          None => tol.volume_relative
        }
        checks.push(
          (
            "volume",
            mk_check(
              rel <= vtol,
              "volume \{fmt_fixed(got, 3)} vs \{fmt_fixed(expected, 3)} mm3 (rel \{fmt_fixed(rel, 4)}, tol \{vtol})",
            ),
          ),
        )
      }
    }
  }

  // 6c. Mass properties.
  match spec.get("mass_properties") {
    Some(Object(mp_spec)) =>
      match measured_part {
        None =>
          checks.push(
            (
              "mass_properties",
              mk_check(true, "OCCT not available", skipped=true),
            ),
          )
        Some(mp) => {
          let failures : Array[String] = []
          match (json_num(mp_spec, "volume_mm3"), json_num(mp, "volume")) {
            (Some(expected), Some(got)) => {
              let denom = if expected.abs() > 1.0e-9 {
                expected.abs()
              } else {
                1.0e-9
              }
              let rel = (got - expected).abs() / denom
              let vtol = match json_num(mp_spec, "volume_relative_tol") {
                Some(v) => v
                None => tol.volume_relative
              }
              if rel > vtol {
                failures.push(
                  "volume \{fmt_fixed(got, 3)} vs \{fmt_fixed(expected, 3)} (rel \{fmt_fixed(rel, 4)})",
                )
              }
            }
            _ => ()
          }
          if mp_spec.contains("center_of_mass_mm") {
            let got = match mp.get("center_of_mass") {
              Some(j) => json_doubles(j)
              None => []
            }
            if got.length() < 3 {
              failures.push("centre of mass unavailable")
            } else {
              let ctol = match json_num(mp_spec, "center_of_mass_tol_mm") {
                Some(v) => v
                None => tol.linear_mm
              }
              let want = match mp_spec.get("center_of_mass_mm") {
                Some(j) => json_doubles(j)
                None => [0.0, 0.0, 0.0]
              }
              for i in 0..<3 {
                if (got[i] - want[i]).abs() > ctol {
                  failures.push(
                    "com[\{i}] \{fmt_fixed(got[i], 4)} vs \{fmt_fixed(want[i], 4)}",
                  )
                }
              }
            }
          }
          checks.push(
            (
              "mass_properties",
              mk_check(
                failures.length() == 0,
                if failures.length() == 0 {
                  "mass properties match"
                } else {
                  failures.join("; ")
                },
              ),
            ),
          )
        }
      }
    _ => ()
  }

  // 6d. Cross-section slices.
  let sections = json_arr(spec, "sections")
  if sections.length() > 0 {
    let chk = try {
      let defl = match json_num(spec, "section_deflection_mm") {
        Some(v) => v
        None => 0.01
      }
      let tris = mesh_triangles(part_path, defl)
      let failures : Array[String] = []
      for s_json in sections {
        let s = json_obj(s_json)
        let z = match json_num(s, "z_mm") {
          Some(v) => v
          None => 0.0
        }
        let sec = section_at(tris, z)
        let rel_tol = match json_num(s, "area_relative_tol") {
          Some(v) => v
          None => 0.02
        }
        match json_num(s, "area_mm2") {
          Some(expected) => {
            let denom = if expected.abs() > 1.0e-9 {
              expected.abs()
            } else {
              1.0e-9
            }
            let rel = (sec.area_mm2 - expected).abs() / denom
            if rel > rel_tol {
              failures.push(
                "z=\{z}: area \{fmt_fixed(sec.area_mm2, 3)} vs \{fmt_fixed(expected, 3)} (rel \{fmt_fixed(rel, 4)})",
              )
            }
          }
          None => ()
        }
        match json_num(s, "perimeter_mm") {
          Some(expected) => {
            let denom = if expected.abs() > 1.0e-9 {
              expected.abs()
            } else {
              1.0e-9
            }
            let rel = (sec.perimeter_mm - expected).abs() / denom
            let ptol = match json_num(s, "perimeter_relative_tol") {
              Some(v) => v
              None => 0.02
            }
            if rel > ptol {
              failures.push(
                "z=\{z}: perimeter \{fmt_fixed(sec.perimeter_mm, 3)} vs \{fmt_fixed(expected, 3)}",
              )
            }
          }
          None => ()
        }
        match json_num(s, "x_extent_mm") {
          Some(expected) => {
            let etol = match json_num(s, "extent_tol_mm") {
              Some(v) => v
              None => 5.0 * tol.linear_mm
            }
            if (sec.x_extent_mm - expected).abs() > etol {
              failures.push(
                "z=\{z}: x \{fmt_fixed(sec.x_extent_mm, 3)} vs \{fmt_fixed(expected, 3)}",
              )
            }
          }
          None => ()
        }
      }
      mk_check(
        failures.length() == 0,
        if failures.length() == 0 {
          "section areas match"
        } else {
          failures.join("; ")
        },
      )
    } catch {
      err => mk_check(false, err.to_string())
    }
    checks.push(("sections", chk))
  }

  // 6e. Surface deviation.
  match spec.get("surface_deviation") {
    Some(Object(sd)) => {
      let ref_kind = match json_str(sd, "reference") {
        Some(r) => r
        None => "external"
      }
      let sd_tol = match json_num(sd, "max_mm") {
        Some(v) => v
        None => tol.surface_deviation_mm
      }
      let defl = match json_num(sd, "deflection_mm") {
        Some(v) => v
        None => 0.02
      }
      let samples = match json_num(sd, "samples") {
        Some(v) => v.to_int()
        None => 2000
      }
      let chk = try {
        if ref_kind == "external" {
          if !present {
            mk_check(true, "external file absent", skipped=true)
          } else if !have_occt {
            mk_check(true, "OCCT not available", skipped=true)
          } else {
            match external_path {
              Some(ep) => {
                let dmax = surface_deviation_max(part_path, ep, defl, samples)
                mk_check(
                  dmax <= sd_tol,
                  "max deviation \{fmt_fixed(dmax, 4)} mm (tol \{sd_tol})",
                )
              }
              None => mk_check(true, "external file absent", skipped=true)
            }
          }
        } else if ref_kind == "contrast" {
          let gen = match fixture.get("generation") {
            Some(Object(m)) => m
            _ => Map([])
          }
          let contrast_gen : Map[String, Json] = Map([
            (
              "tool",
              match gen.get("tool") {
                Some(t) => t
                None => Json::string("")
              },
            ),
            (
              "args",
              match sd.get("args") {
                Some(a) => a
                None => Json::array([])
              },
            ),
            (
              "output",
              Json::string(
                match json_str(sd, "output") {
                  Some(o) => o
                  None => "deviation-reference.step"
                },
              ),
            ),
          ])
          let cf : Map[String, Json] = Map([
            ("generation", Json::object(contrast_gen)),
          ])
          let ref_path = generate_part(cf, out_dir, root)
          let dmax = surface_deviation_max(part_path, ref_path, defl, samples)
          mk_check(
            dmax <= sd_tol,
            "max deviation \{fmt_fixed(dmax, 4)} mm (tol \{sd_tol})",
          )
        } else {
          mk_check(false, "unknown surface-deviation reference '\{ref_kind}'")
        }
      } catch {
        err => mk_check(false, err.to_string())
      }
      checks.push(("surface_deviation", chk))
    }
    _ => ()
  }

  // 7. Feature expectations.
  let feat_specs = json_arr(spec, "features")
  if feat_specs.length() > 0 {
    match features {
      None =>
        checks.push(
          ("features", mk_check(false, "feature inventory unavailable")),
        )
      Some(feats) => {
        let failures : Array[String] = []
        for f_json in feat_specs {
          let r = check_feature_spec(json_obj(f_json), feats, tol)
          if r.status == "FAIL" {
            failures.push(r.detail)
          }
        }
        checks.push(
          (
            "features",
            mk_check(
              failures.length() == 0,
              if failures.length() == 0 {
                "all feature checks match"
              } else {
                failures.join("; ")
              },
            ),
          ),
        )
      }
    }
  }

  // 8. Optional contrast.
  match (spec.get("contrast"), features) {
    (Some(Object(contrast)), Some(feats)) => {
      let chk = try {
        let gen = match fixture.get("generation") {
          Some(Object(m)) => m
          _ => Map([])
        }
        let contrast_gen : Map[String, Json] = Map([
          (
            "tool",
            match gen.get("tool") {
              Some(t) => t
              None => Json::string("")
            },
          ),
          (
            "args",
            match contrast.get("args") {
              Some(a) => a
              None => Json::array([])
            },
          ),
          (
            "output",
            Json::string(
              match json_str(contrast, "output") {
                Some(o) => o
                None => "contrast.step"
              },
            ),
          ),
        ])
        let cf : Map[String, Json] = Map([
          ("generation", Json::object(contrast_gen)),
        ])
        let contrast_path = generate_part(cf, out_dir, root)
        let contrast_feats = measure_features(contrast_path, root)
        let f_faces = match json_num(feats, "advanced_faces") {
          Some(v) => v.to_int()
          None => 0
        }
        let c_faces = match json_num(contrast_feats, "advanced_faces") {
          Some(v) => v.to_int()
          None => 0
        }
        let extra = f_faces - c_faces
        let expect_more = match
          json_num(contrast, "expect_more_advanced_faces") {
          Some(v) => v.to_int()
          None => 1
        }
        mk_check(
          extra >= expect_more,
          "detailed build has \{extra} more advanced faces",
        )
      } catch {
        err => mk_check(false, err.to_string())
      }
      checks.push(("feature_contrast", chk))
    }
    _ => ()
  }

  { fixture_id, checks, verdict: compute_verdict(checks), notes, }
}

///|
fn fixture_result_to_json(r : FixtureResult) -> Json {
  let checks_map : Map[String, Json] = Map([])
  for pair in r.checks {
    let (k, c) = pair
    checks_map[k] = Json::object(
      Map([
        ("status", Json::string(c.status)),
        ("detail", Json::string(c.detail)),
      ]),
    )
  }
  Json::object(
    Map([
      ("fixture_id", Json::string(r.fixture_id)),
      ("checks", Json::object(checks_map)),
      ("verdict", Json::string(r.verdict)),
      ("notes", Json::array(r.notes.map(Json::string))),
    ]),
  )
}

///|
fn print_result(r : FixtureResult) -> Unit {
  println("fixture: \{r.fixture_id}")
  for pair in r.checks {
    let (name, c) = pair
    println("  [\{pad_right(c.status, 4)}] \{name}: \{c.detail}")
  }
  for note in r.notes {
    println("  note: \{note}")
  }
  println("  => \{r.verdict}")
}

///|
fn check_status(r : FixtureResult, name : String) -> String {
  for pair in r.checks {
    if pair.0 == name {
      return pair.1.status
    }
  }
  "MISSING"
}

///|
fn clone_json_obj(m : Map[String, Json]) -> Map[String, Json] {
  let text = Json::object(m).stringify()
  let parsed = @json.parse(text) catch { _ => Json::object(Map([])) }
  json_obj(parsed)
}

///|
async fn run_self_tests(
  root : String,
  manifest_path : String,
  tol : Tolerance,
  have_occt : Bool,
  have_moon : Bool,
) -> Int32 {
  if !(have_occt && have_moon) {
    println("golden harness self-test: SKIP (OCCT and moon are required)")
    return 0
  }
  let manifest_data = @fs.read_file(manifest_path) catch {
    err => {
      println("golden harness self-test: FAIL (cannot read manifest: \{err})")
      return 1
    }
  }
  let manifest_text = manifest_data.text() catch { _ => "" }
  let manifest = json_obj(
    @json.parse(manifest_text) catch {
      _ => Json::null()
    },
  )
  let mut base : Map[String, Json]? = None
  for f_json in json_arr(manifest, "external_references") {
    let f = json_obj(f_json)
    if json_str(f, "fixture_id") == Some("fasteners/iso4762-m3x10") {
      base = Some(f)
      break
    }
  }
  let base_fix = match base {
    Some(b) => b
    None => {
      println("golden harness self-test: FAIL (base fixture missing)")
      return 1
    }
  }
  let mut failures = 0
  fn report(name : String, ok : Bool, detail : String) -> Unit {
    if !ok {
      failures = failures + 1
    }
    println("  [\{if ok { "PASS" } else { "FAIL" }}] \{name}: \{detail}")
  }

  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/golden-selftest-XXXXXX",
  ]) catch {
    _ => (1, @json.parse("\"\"").stringify())
  }
  if mk_code != 0 {
    println("golden harness self-test: FAIL (mktemp failed)")
    return 1
  }
  let td = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let external = "\{td}/external"
  let _ = @process.run("mkdir", ["-p", external]) catch { _ => 0 }
  let oracle = "\{external}/self-test-oracle.step"

  try {
    let gen = generate_part(base_fix, td, root)
    let _ = @process.run("cp", [gen, oracle]) catch { _ => 0 }
    let measured = measure_occt(oracle, root)
    let (oracle_sha, oracle_size) = sha256_and_size(oracle)
    let ext = bbox_extents(
      match measured.get("bbox") {
        Some(j) => json_doubles(j)
        None => [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
      },
    )
    let recorded : Map[String, Json] = Map([
      (
        "bbox_mm",
        Json::array([
          Json::number(ext[0]),
          Json::number(ext[1]),
          Json::number(ext[2]),
        ]),
      ),
      (
        "volume_mm3",
        match measured.get("volume") {
          Some(v) => v
          None => Json::null()
        },
      ),
      (
        "solids",
        match measured.get("solids") {
          Some(v) => v
          None => Json::number(0.0)
        },
      ),
    ])

    fn make_synthetic() -> Map[String, Json] {
      let f = clone_json_obj(base_fix)
      f["fixture_id"] = Json::string("self-test/fixture")
      f["local_filename"] = Json::string("external/self-test-oracle.step")
      f["license_status"] = Json::string("open-source")
      f["sha256"] = Json::string(oracle_sha)
      f["byte_size"] = Json::number(oracle_size.to_double())
      f["measured_dimensions"] = Json::object(recorded)
      f
    }

    let a = compare_fixture(
      make_synthetic(),
      root,
      external,
      td,
      tol,
      have_occt,
      have_moon,
    )
    report(
      "matching fixture",
      a.verdict == "PASS" && check_status(a, "external_geometry") == "PASS",
      "verdict \{a.verdict}, external \{check_status(a, "external_geometry")}",
    )

    let bfix = make_synthetic()
    match bfix.get("comparison") {
      Some(Object(comp)) =>
        match comp.get("bbox_axes") {
          Some(Array(axes)) if axes.length() > 0 =>
            match axes[0] {
              Object(ax0) =>
                match json_num(ax0, "expected_mm") {
                  Some(v) => ax0["expected_mm"] = Json::number(v + 1.0)
                  None => ()
                }
              _ => ()
            }
          _ => ()
        }
      _ => ()
    }
    let b = compare_fixture(bfix, root, external, td, tol, have_occt, have_moon)
    report(
      "mismatched expected dimension",
      b.verdict == "FAIL",
      "verdict \{b.verdict}",
    )

    let cfix = make_synthetic()
    cfix["local_filename"] = Json::string("external/missing-oracle.step")
    let c = compare_fixture(cfix, root, external, td, tol, have_occt, have_moon)
    report(
      "missing golden file",
      c.verdict == "PASS" && check_status(c, "external_geometry") == "SKIP",
      "verdict \{c.verdict}, external \{check_status(c, "external_geometry")}",
    )

    let dfix = make_synthetic()
    dfix["sha256"] = Json::string(
      "0000000000000000000000000000000000000000000000000000000000000000",
    )
    let d = compare_fixture(dfix, root, external, td, tol, have_occt, have_moon)
    report(
      "checksum mismatch",
      d.verdict == "FAIL" && check_status(d, "checksum") == "FAIL",
      "verdict \{d.verdict}, checksum \{check_status(d, "checksum")}",
    )

    let bbox = [0.0, 26.0 / 25.4, 0.0, 8.0 / 25.4, 0.0, 26.0 / 25.4]
    let norm = normalize_extents(
      bbox,
      Some(
        Map([("units", Json::string("inch")), ("up_axis", Json::string("y"))]),
      ),
    )
    let norm_ok = (norm[0] - 26.0).abs() < 1.0e-6 &&
      (norm[1] - 26.0).abs() < 1.0e-6 &&
      (norm[2] - 8.0).abs() < 1.0e-6
    let norm_s = norm.map(fn(v) { round_to(v, 6).to_string() }).join(", ")
    report("units/frame normalization", norm_ok, "[\{norm_s}] -> mm Z-up")

    let rejected = try {
      let _ = normalize_extents(
        bbox,
        Some(Map([("units", Json::string("furlong"))])),
      )
      false
    } catch {
      _ => true
    }
    report(
      "unknown units rejected",
      rejected,
      if rejected {
        "Failure"
      } else {
        "no exception"
      },
    )

    let features : Map[String, Json] = Map([
      ("surface_counts", Json::object(Map([("plane", Json::number(3.0))]))),
      (
        "cones",
        Json::array([
          Json::object(Map([("semi_angle_deg", Json::number(45.0))])),
        ]),
      ),
      (
        "vertex_radius_clusters",
        Json::array([
          Json::object(
            Map([
              ("radius_mm", Json::number(37.5)),
              ("count", Json::number(40.0)),
            ]),
          ),
        ]),
      ),
    ])
    report(
      "feature kind PASS",
      check_feature_spec(
        Map([
          ("kind", Json::string("vertex_radius_present_mm")),
          ("expected", Json::number(37.5)),
        ]),
        features,
        tol,
      ).status ==
      "PASS",
      "radius present",
    )
    report(
      "feature kind FAIL",
      check_feature_spec(
        Map([
          ("kind", Json::string("vertex_radius_present_mm")),
          ("expected", Json::number(12.0)),
        ]),
        features,
        tol,
      ).status ==
      "FAIL",
      "radius absent",
    )
  } catch {
    err => report("self-test harness", false, err.to_string())
  }

  let _ = @process.run("rm", ["-rf", td]) catch { _ => 0 }
  println(
    "golden harness self-test: \{if failures == 0 { "PASS" } else { "FAIL" }} (\{failures} failures)",
  )
  if failures == 0 {
    0
  } else {
    1
  }
}

///|
fn parse_args(argv : Array[String]) -> Result[CliArgs, String] {
  let mut manifest : String? = None
  let mut external_dir : String? = None
  let mut root : String? = None
  let fixtures : Array[String] = []
  let mut out : String? = None
  let mut json_mode = false
  let mut self_test = false
  let mut help = false
  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      help = true
    } else if arg == "--manifest" && i < argv.length() {
      manifest = Some(argv[i])
      i = i + 1
    } else if arg == "--external-dir" && i < argv.length() {
      external_dir = Some(argv[i])
      i = i + 1
    } else if arg == "--root" && i < argv.length() {
      root = Some(argv[i])
      i = i + 1
    } else if arg == "--fixture" && i < argv.length() {
      fixtures.push(argv[i])
      i = i + 1
    } else if arg == "--out" && i < argv.length() {
      out = Some(argv[i])
      i = i + 1
    } else if arg == "--json" {
      json_mode = true
    } else if arg == "--self-test" {
      self_test = true
    } else {
      return Err("unknown argument: \{arg}")
    }
  }
  Ok({
    manifest,
    external_dir,
    root,
    fixtures,
    out,
    json_mode,
    self_test,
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
  let manifest_path = match args.manifest {
    Some(m) => m
    None => "\{root}/components/testdata/golden/manifest.json"
  }
  let external_dir = match args.external_dir {
    Some(e) => e
    None => "\{root}/components/testdata/golden/external"
  }
  let manifest_data = @fs.read_file(manifest_path) catch {
    err => {
      eprintln("error: cannot read manifest \{manifest_path}: \{err}")
      @env.exit(1)
      return
    }
  }
  let manifest = json_obj(
    @json.parse(manifest_data.text() catch { _ => "" }) catch {
      err => {
        eprintln("error: invalid manifest JSON: \{err}")
        @env.exit(1)
        return
      }
    },
  )
  let def_tol = default_tolerance()
  let tol_obj = match manifest.get("tolerance") {
    Some(Object(m)) => m
    _ => Map([])
  }
  let tol : Tolerance = {
    linear_mm: match json_num(tol_obj, "linear_mm") {
      Some(v) => v
      None => def_tol.linear_mm
    },
    volume_relative: match json_num(tol_obj, "volume_relative") {
      Some(v) => v
      None => def_tol.volume_relative
    },
    contact_mm: match json_num(tol_obj, "contact_mm") {
      Some(v) => v
      None => def_tol.contact_mm
    },
    surface_deviation_mm: match json_num(tol_obj, "surface_deviation_mm") {
      Some(v) => v
      None => def_tol.surface_deviation_mm
    },
  }
  let have_occt = find_draw() is Some(_)
  let have_moon = which_cmd("moon") is Some(_)

  if args.self_test {
    let code = run_self_tests(root, manifest_path, tol, have_occt, have_moon)
    @env.exit(code)
    return
  }

  let mut fixtures = json_arr(manifest, "external_references").map(json_obj)
  if args.fixtures.length() > 0 {
    let wanted : Map[String, Bool] = Map([])
    for f in args.fixtures {
      wanted[f] = true
    }
    fixtures = fixtures.filter(fn(f) {
      match json_str(f, "fixture_id") {
        Some(id) => wanted.contains(id)
        None => false
      }
    })
    let found : Map[String, Bool] = Map([])
    for f in fixtures {
      match json_str(f, "fixture_id") {
        Some(id) => found[id] = true
        None => ()
      }
    }
    let missing : Array[String] = []
    for f in args.fixtures {
      if !found.contains(f) {
        missing.push(f)
      }
    }
    if missing.length() > 0 {
      missing.sort()
      eprintln("unknown fixture(s): \{missing.join(", ")}")
      @env.exit(2)
      return
    }
  }

  let mut tmp_dir : String? = None
  let out_dir = match args.out {
    Some(o) => {
      let _ = @process.run("mkdir", ["-p", o]) catch { _ => 0 }
      o
    }
    None => {
      let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
        "-d", "/tmp/golden-compare-XXXXXX",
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

  let results : Array[FixtureResult] = []
  for fixture in fixtures {
    if !fixture.contains("generation") && args.fixtures.length() == 0 {
      continue
    }
    results.push(
      compare_fixture(
        fixture, root, external_dir, out_dir, tol, have_occt, have_moon,
      ),
    )
  }
  match tmp_dir {
    Some(d) => {
      let _ = @process.run("rm", ["-rf", d]) catch { _ => 0 }
    }
    None => ()
  }

  if args.json_mode {
    println(
      Json::array(results.map(fixture_result_to_json)).stringify(indent=2),
    )
  } else {
    for r in results {
      print_result(r)
    }
  }
  for r in results {
    if r.verdict == "FAIL" {
      @env.exit(1)
      return
    }
  }
}
