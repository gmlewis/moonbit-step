///|
/// Measure a STEP file's tessellation for distance and section comparison.
///
/// Usage:
///   moon run scripts/measure-step-mesh -- file.step [--deflection 0.1] [--json]

///|
/// A 3D point or vector in millimetres.
pub(all) struct Vec3 {
  /// X coordinate in millimetres.
  x : Double
  /// Y coordinate in millimetres.
  y : Double
  /// Z coordinate in millimetres.
  z : Double
}

///|
/// A single triangle with three vertex positions in millimetres.
pub(all) struct Tri {
  /// First triangle vertex.
  a : Vec3
  /// Second triangle vertex.
  b : Vec3
  /// Third triangle vertex.
  c : Vec3
}

///|
/// Bidirectional surface-deviation summary between two tessellated meshes.
pub(all) struct DeviationResult {
  /// Triangle count in mesh A.
  triangles_a : Int32
  /// Triangle count in mesh B.
  triangles_b : Int32
  /// Maximum distance from sampled points on mesh A to mesh B, in millimetres.
  a_to_b_max_mm : Double
  /// Mean distance from sampled points on mesh A to mesh B, in millimetres.
  a_to_b_mean_mm : Double
  /// Maximum distance from sampled points on mesh B to mesh A, in millimetres.
  b_to_a_max_mm : Double
  /// Mean distance from sampled points on mesh B to mesh A, in millimetres.
  b_to_a_mean_mm : Double
  /// Overall symmetric maximum deviation, in millimetres.
  max_mm : Double
  /// Overall symmetric mean deviation, in millimetres.
  mean_mm : Double
}

///|
/// Cross-section measurement of a triangle mesh sliced at a constant Z plane.
pub(all) struct SectionResult {
  /// Slice plane Z coordinate in millimetres.
  z_mm : Double
  /// Number of intersection segments in the slice.
  segments : Int32
  /// Enclosed cross-section area in square millimetres.
  area_mm2 : Double
  /// Total perimeter length of the slice in millimetres.
  perimeter_mm : Double
  /// Total X span of the slice in millimetres.
  x_extent_mm : Double
  /// Total Y span of the slice in millimetres.
  y_extent_mm : Double
}

///|
fn usage() -> Unit {
  println(
    "Usage: measure_step_mesh [--deflection 0.1] [--json] <file.step> [more.step ...]",
  )
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
async fn find_draw() -> String? noraise {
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
    if rem.has_suffix("\r") {
      out.push(rem.unsafe_substring(start=0, end=rem.length() - 1))
    } else {
      out.push(rem)
    }
  }
  out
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
fn parse_ascii_stl(text : String) -> Array[Tri] {
  let tris : Array[Tri] = []
  let cur : Array[Vec3] = []
  for line in split_lines(text) {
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
  let step_esc = tcl_escape(path)
  let out_esc = tcl_escape(stl_path)
  let tcl = "pload ALL\ntestreadstep \"\{step_esc}\" a\nincmesh a \{deflection}\nwritestl a \"\{out_esc}\" 0\nexit\n"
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
    fail(stdout + stderr)
  }
  parse_ascii_stl(stl_text)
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
  let q : Vec3 = {
    x: a.x + ab.x * v + ac.x * w,
    y: a.y + ab.y * v + ac.y * w,
    z: a.z + ab.z * v + ac.z * w,
  }
  vdist(p, q)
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
fn build_grid(
  tris : Array[Tri],
  cell : Double,
) -> Map[(Int32, Int32, Int32), Array[Tri]] {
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
  grid
}

///|
fn one_way(
  points : Array[Vec3],
  tris : Array[Tri],
  cell : Double,
) -> (Double, Double) {
  let grid = build_grid(tris, cell)
  let mut worst = 0.0
  let mut total = 0.0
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
    total = total + best
  }
  let mean = if points.length() > 0 {
    total / points.length().to_double()
  } else {
    0.0
  }
  (worst, mean)
}

///|
fn subsample_points(points : Array[Vec3], samples : Int32) -> Array[Vec3] {
  if points.length() <= samples {
    return points
  }
  let step = points.length().to_double() / samples.to_double()
  let out : Array[Vec3] = []
  for i in 0..<samples {
    let idx = (i.to_double() * step).to_int()
    out.push(points[idx])
  }
  out
}

///|
/// Computes bidirectional surface deviation between two triangle meshes using up
/// to `samples` vertex samples per mesh and spatial hashing scaled by `deflection`.
pub fn surface_deviation_from_triangles(
  a : Array[Tri],
  b : Array[Tri],
  deflection : Double,
  samples : Int32,
) -> DeviationResult raise Failure {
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
  let pa_s = subsample_points(pa, samples)
  let pb_s = subsample_points(pb, samples)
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
  let (a_to_b_max, a_to_b_mean) = one_way(pa_s, b, cell)
  let (b_to_a_max, b_to_a_mean) = one_way(pb_s, a, cell)
  {
    triangles_a: a.length(),
    triangles_b: b.length(),
    a_to_b_max_mm: a_to_b_max,
    a_to_b_mean_mm: a_to_b_mean,
    b_to_a_max_mm: b_to_a_max,
    b_to_a_mean_mm: b_to_a_mean,
    max_mm: if a_to_b_max > b_to_a_max {
      a_to_b_max
    } else {
      b_to_a_max
    },
    mean_mm: if a_to_b_mean > b_to_a_mean {
      a_to_b_mean
    } else {
      b_to_a_mean
    },
  }
}

///|
fn segment_z(tri : Tri, z : Double) -> ((Double, Double), (Double, Double))? {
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
    return None
  }
  let u = vsub(tri.b, tri.a)
  let v = vsub(tri.c, tri.a)
  let nx = u.y * v.z - u.z * v.y
  let ny = u.z * v.x - u.x * v.z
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
/// Slices `tris` at the horizontal plane `z` (in millimetres) and returns the
/// resulting cross-section area, perimeter, and XY extents.
pub fn section_at(tris : Array[Tri], z : Double) -> SectionResult {
  let segs : Array[((Double, Double), (Double, Double))] = []
  for t in tris {
    match segment_z(t, z) {
      Some(s) => segs.push(s)
      None => ()
    }
  }
  let mut area = 0.0
  let mut perimeter = 0.0
  let mut has_pts = false
  let mut xmin = 0.0
  let mut xmax = 0.0
  let mut ymin = 0.0
  let mut ymax = 0.0
  for seg in segs {
    let (p0, p1) = seg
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
      ymin = if y0 < y1 { y0 } else { y1 }
      ymax = if y0 > y1 { y0 } else { y1 }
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
      if y0 < ymin {
        ymin = y0
      }
      if y1 < ymin {
        ymin = y1
      }
      if y0 > ymax {
        ymax = y0
      }
      if y1 > ymax {
        ymax = y1
      }
    }
  }
  {
    z_mm: z,
    segments: segs.length(),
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
async fn main {
  let args = @env.args()
  let mut deflection = 0.1
  let mut json_mode = false
  let files : Array[String] = []
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--json" {
      json_mode = true
    } else if arg == "--deflection" && i < args.length() {
      match parse_double_opt(args[i]) {
        Some(v) => deflection = v
        None => {
          eprintln("error: invalid --deflection value: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg.has_prefix("-") {
      eprintln("error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      files.push(arg)
    }
  }
  if files.length() == 0 {
    usage()
    @env.exit(2)
    return
  }
  let results : Array[(String, Int32)] = []
  for p in files {
    let tris = mesh_triangles(p, deflection) catch {
      err => {
        eprintln("error: \{err}")
        @env.exit(1)
        return
      }
    }
    results.push((p, tris.length()))
  }
  if json_mode {
    let arr = results.map(fn(r) {
      Json::object(
        Map([
          ("path", Json::string(r.0)),
          ("triangles", Json::number(r.1.to_double())),
        ]),
      )
    })
    println(Json::array(arr).stringify(indent=2))
  } else {
    for r in results {
      println("\{r.0}: \{r.1} triangles")
    }
  }
}
