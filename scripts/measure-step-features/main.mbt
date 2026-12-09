///|
/// Report the analytic feature inventory of a STEP file.
///
/// Usage:
///   moon run scripts/measure-step-features -- part.step [more.step ...]
///   moon run scripts/measure-step-features -- --json part.step

///|
fn usage() -> Unit {
  println("Usage: measure_step_features [--json] <file.step> [more.step ...]")
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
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
fn to_ascii_upper(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'a' && ch <= 'z' {
      sb.write_char((ch.to_int() - 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn split_args(body : String) -> Array[String] {
  let out : Array[String] = []
  let mut depth = 0
  let cur = StringBuilder()
  let mut in_str = false
  for ch in body {
    if ch == '\'' {
      in_str = !in_str
      cur.write_char(ch)
    } else if in_str {
      cur.write_char(ch)
    } else if ch == '(' {
      depth = depth + 1
      cur.write_char(ch)
    } else if ch == ')' {
      depth = depth - 1
      cur.write_char(ch)
    } else if ch == ',' && depth == 0 {
      out.push(cur.to_string().trim().to_owned())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  let rem = cur.to_string()
  if rem != "" {
    out.push(rem.trim().to_owned())
  }
  out
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn parse_entities(text : String) -> Map[Int32, String] {
  let ents : Map[Int32, String] = Map([])
  let n = text.length()
  let mut i = 0
  while i < n {
    if text[i].to_int().unsafe_to_char() == '#' {
      let mut j = i + 1
      let id_start = j
      while j < n && is_digit(text[j].to_int().unsafe_to_char()) {
        j = j + 1
      }
      if j > id_start {
        let mut k = j
        while k < n && is_ws(text[k].to_int().unsafe_to_char()) {
          k = k + 1
        }
        if k < n && text[k].to_int().unsafe_to_char() == '=' {
          let body_start = k + 1
          let mut m = body_start
          let mut in_str = false
          while m < n {
            let ch = text[m].to_int().unsafe_to_char()
            if ch == '\'' {
              in_str = !in_str
            } else if !in_str && ch == ';' {
              break
            }
            m = m + 1
          }
          if m < n {
            let id_str = text.unsafe_substring(start=id_start, end=j)
            let eid : Int32? = Some(@string.parse_int(id_str)) catch {
              _ => None
            }
            match eid {
              Some(id) => {
                let body = text
                  .unsafe_substring(start=body_start, end=m)
                  .trim()
                  .to_owned()
                ents[id] = body
              }
              None => ()
            }
            i = m + 1
            continue
          }
        }
      }
    }
    i = i + 1
  }
  ents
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
fn is_num_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') ||
  c == '+' ||
  c == '-' ||
  c == '.' ||
  c == 'e' ||
  c == 'E'
}

///|
fn num_literal(arg : String) -> Double? {
  let n = arg.length()
  let mut i = 0
  while i < n {
    let c = arg[i].to_int().unsafe_to_char()
    if is_num_char(c) {
      let mut j = i
      while j < n && is_num_char(arg[j].to_int().unsafe_to_char()) {
        j = j + 1
      }
      let tok = arg.unsafe_substring(start=i, end=j)
      match parse_double_opt(tok) {
        Some(v) => return Some(v)
        None => i = j
      }
    } else {
      i = i + 1
    }
  }
  None
}

///|
fn find_first_char(s : String, target : Char) -> Int32? {
  for i in 0..<s.length() {
    if s[i].to_int().unsafe_to_char() == target {
      return Some(i)
    }
  }
  None
}

///|
fn find_last_char(s : String, target : Char) -> Int32? {
  let mut i = s.length() - 1
  while i >= 0 {
    if s[i].to_int().unsafe_to_char() == target {
      return Some(i)
    }
    i = i - 1
  }
  None
}

///|
fn extract_paren_body(body : String) -> String {
  match (find_first_char(body, '('), find_last_char(body, ')')) {
    (Some(l), Some(r)) if r > l => body.unsafe_substring(start=l + 1, end=r)
    _ => ""
  }
}

///|
fn extract_head(body : String) -> String {
  let raw = match find_first_char(body, '(') {
    Some(idx) => body.unsafe_substring(start=0, end=idx)
    None => body
  }
  to_ascii_upper(raw.trim().to_owned())
}

///|
fn extract_ref_id(arg : String) -> Int32? {
  let n = arg.length()
  for i in 0..<n {
    if arg[i].to_int().unsafe_to_char() == '#' {
      let mut j = i + 1
      while j < n && is_digit(arg[j].to_int().unsafe_to_char()) {
        j = j + 1
      }
      if j > i + 1 {
        let s = arg.unsafe_substring(start=i + 1, end=j)
        return Some(@string.parse_int(s)) catch { _ => None }
      }
    }
  }
  None
}

///|
fn parse_cartesian_point(body : String) -> (Double, Double, Double)? {
  // Matches CARTESIAN_POINT('...', (x, y, z))
  let head = extract_head(body)
  if head != "CARTESIAN_POINT" {
    return None
  }
  let args = split_args(extract_paren_body(body))
  if args.length() < 2 {
    return None
  }
  let coords_body = extract_paren_body(args[1])
  let coords = split_args(coords_body)
  if coords.length() < 3 {
    return None
  }
  match
    (
      parse_double_opt(coords[0]),
      parse_double_opt(coords[1]),
      parse_double_opt(coords[2]),
    ) {
    (Some(x), Some(y), Some(z)) => Some((x, y, z))
    _ => None
  }
}

///|
fn angle_unit_degrees(text : String) -> Bool {
  text.contains("CONVERSION_BASED_UNIT('DEGREE'")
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
fn opt_double_json(v : Double?) -> Json {
  match v {
    Some(x) => Json::number(x)
    None => Json::null()
  }
}

///|
fn fmt_fixed_4(v : Double) -> String {
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * 10000.0 + 0.5).to_int64()
  let int_part = scaled / 10000L
  let frac_part = (scaled % 10000L).to_int()
  let frac_s = frac_part.to_string()
  let sb = StringBuilder()
  if neg && scaled != 0L {
    sb.write_char('-')
  }
  sb.write_string(int_part.to_string())
  sb.write_char('.')
  for _ in 0..<(4 - frac_s.length()) {
    sb.write_char('0')
  }
  sb.write_string(frac_s)
  sb.to_string()
}

///|
struct ConeInfo {
  radius : Double?
  semi_angle : Double?
  semi_angle_deg : Double?
}

///|
struct TorusInfo {
  major_radius : Double?
  minor_radius : Double?
}

///|
struct FeatureReport {
  path : String
  solids : Int32
  advanced_faces : Int32
  surface_counts : Map[String, Int32]
  angle_unit : String
  cones : Array[ConeInfo]
  spheres : Array[Double?]
  tori : Array[TorusInfo]
  cylinders : Array[Double?]
  min_vertex_radius : Double?
  max_vertex_radius : Double?
  vertex_radius_clusters : Array[(Double, Int32)]
  vertex_count : Int32
  vertex_rings : Array[(Double, Double, Int32)]
}

///|
fn analyze_text(path : String, text : String) -> FeatureReport {
  let ents = parse_entities(text)
  let counts : Map[String, Int32] = Map([])
  let cones_raw : Array[(Double?, Double?)] = []
  let spheres : Array[Double?] = []
  let tori : Array[TorusInfo] = []
  let cylinders : Array[Double?] = []
  let mut faces = 0
  let mut solids = 0
  let radii : Array[Double] = []
  let ring_pairs : Array[(Double, Double)] = []

  for _eid, body in ents {
    let head = extract_head(body)
    if head == "ADVANCED_FACE" {
      faces = faces + 1
    } else if head == "MANIFOLD_SOLID_BREP" {
      solids = solids + 1
    } else if head == "CARTESIAN_POINT" {
      match parse_cartesian_point(body) {
        Some((x, y, _z)) => {
          let r = (x * x + y * y).sqrt()
          if r > 1.0e-9 {
            radii.push(r)
          }
        }
        None => ()
      }
    } else if head == "VERTEX_POINT" {
      let args = split_args(extract_paren_body(body))
      if args.length() >= 2 {
        match extract_ref_id(args[1]) {
          Some(ref_id) =>
            match ents.get(ref_id) {
              Some(point_body) =>
                match parse_cartesian_point(point_body) {
                  Some((x, y, z)) => {
                    let r = (x * x + y * y).sqrt()
                    ring_pairs.push((round_to(z, 4), round_to(r, 4)))
                  }
                  None => ()
                }
              None => ()
            }
          None => ()
        }
      }
    }
    match analytic_kind(head) {
      Some(kind) => {
        let prev = match counts.get(kind) {
          Some(v) => v
          None => 0
        }
        counts[kind] = prev + 1
        let args = split_args(extract_paren_body(body))
        if kind == "cone" && args.length() >= 4 {
          cones_raw.push((num_literal(args[2]), num_literal(args[3])))
        } else if kind == "sphere" && args.length() >= 3 {
          spheres.push(num_literal(args[2]))
        } else if kind == "torus" && args.length() >= 4 {
          tori.push({
            major_radius: num_literal(args[2]),
            minor_radius: num_literal(args[3]),
          })
        } else if kind == "cylinder" && args.length() >= 3 {
          cylinders.push(num_literal(args[2]))
        }
      }
      None => ()
    }
  }

  let deg = angle_unit_degrees(text)
  let rad_to_deg = 180.0 / @math.PI
  let cones : Array[ConeInfo] = cones_raw.map(fn(pair) {
    let (r, a) = pair
    let deg_val = match a {
      Some(v) => if deg { Some(v) } else { Some(v * rad_to_deg) }
      None => None
    }
    { radius: r, semi_angle: a, semi_angle_deg: deg_val, }
  })

  let ring_buckets : Map[(Double, Double), Int32] = Map([])
  for pair in ring_pairs {
    let prev = match ring_buckets.get(pair) {
      Some(v) => v
      None => 0
    }
    ring_buckets[pair] = prev + 1
  }
  let vertex_rings : Array[(Double, Double, Int32)] = []
  for pair, n in ring_buckets {
    vertex_rings.push((pair.0, pair.1, n))
  }
  vertex_rings.sort_by(fn(a, b) {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      a.1.compare(b.1)
    }
  })

  let buckets : Map[Double, Int32] = Map([])
  for r in radii {
    let key = round_to(r, 3)
    let prev = match buckets.get(key) {
      Some(v) => v
      None => 0
    }
    buckets[key] = prev + 1
  }
  let clusters : Array[(Double, Int32)] = []
  for key, n in buckets {
    if n >= 4 {
      clusters.push((key, n))
    }
  }
  clusters.sort_by(fn(a, b) { a.0.compare(b.0) })

  let min_r : Double? = if radii.length() > 0 {
    let mut m = radii[0]
    for r in radii {
      if r < m {
        m = r
      }
    }
    Some(m)
  } else {
    None
  }
  let max_r : Double? = if radii.length() > 0 {
    let mut m = radii[0]
    for r in radii {
      if r > m {
        m = r
      }
    }
    Some(m)
  } else {
    None
  }

  {
    path,
    solids,
    advanced_faces: faces,
    surface_counts: counts,
    angle_unit: if deg {
      "degree"
    } else {
      "radian"
    },
    cones,
    spheres,
    tori,
    cylinders,
    min_vertex_radius: min_r,
    max_vertex_radius: max_r,
    vertex_radius_clusters: clusters,
    vertex_count: ring_pairs.length(),
    vertex_rings,
  }
}

///|
fn report_to_json(r : FeatureReport) -> Json {
  let sc : Map[String, Json] = Map([])
  for k, v in r.surface_counts {
    sc[k] = Json::number(v.to_double())
  }
  let cones_json = r.cones.map(fn(c) {
    let m : Map[String, Json] = Map([
      ("radius", opt_double_json(c.radius)),
      ("semi_angle", opt_double_json(c.semi_angle)),
    ])
    match c.semi_angle_deg {
      Some(d) => m["semi_angle_deg"] = Json::number(d)
      None => ()
    }
    Json::object(m)
  })
  let spheres_json = r.spheres.map(fn(rad) {
    Json::object(Map([("radius", opt_double_json(rad))]))
  })
  let tori_json = r.tori.map(fn(t) {
    Json::object(
      Map([
        ("major_radius", opt_double_json(t.major_radius)),
        ("minor_radius", opt_double_json(t.minor_radius)),
      ]),
    )
  })
  let cylinders_json = r.cylinders.map(fn(rad) {
    Json::object(Map([("radius", opt_double_json(rad))]))
  })
  let clusters_json = r.vertex_radius_clusters.map(fn(c) {
    Json::object(
      Map([
        ("radius_mm", Json::number(c.0)),
        ("count", Json::number(c.1.to_double())),
      ]),
    )
  })
  let rings_json = r.vertex_rings.map(fn(rg) {
    Json::object(
      Map([
        ("z_mm", Json::number(rg.0)),
        ("radius_mm", Json::number(rg.1)),
        ("count", Json::number(rg.2.to_double())),
      ]),
    )
  })
  Json::object(
    Map([
      ("path", Json::string(r.path)),
      ("solids", Json::number(r.solids.to_double())),
      ("advanced_faces", Json::number(r.advanced_faces.to_double())),
      ("surface_counts", Json::object(sc)),
      ("angle_unit", Json::string(r.angle_unit)),
      ("cones", Json::array(cones_json)),
      ("spheres", Json::array(spheres_json)),
      ("tori", Json::array(tori_json)),
      ("cylinders", Json::array(cylinders_json)),
      ("min_vertex_radius", opt_double_json(r.min_vertex_radius)),
      ("max_vertex_radius", opt_double_json(r.max_vertex_radius)),
      ("vertex_radius_clusters", Json::array(clusters_json)),
      ("vertex_count", Json::number(r.vertex_count.to_double())),
      ("vertex_rings", Json::array(rings_json)),
    ]),
  )
}

///|
fn fmt_opt_double(v : Double?) -> String {
  match v {
    Some(x) => x.to_string()
    None => "None"
  }
}

///|
fn print_human(r : FeatureReport) -> Unit {
  println(r.path)
  println("  solids: \{r.solids}  advanced faces: \{r.advanced_faces}")
  println("  plane-angle unit: \{r.angle_unit}")
  println(
    "  vertex radius: min=\{fmt_opt_double(r.min_vertex_radius)} max=\{fmt_opt_double(r.max_vertex_radius)}",
  )
  let keys : Array[String] = []
  for k, _v in r.surface_counts {
    keys.push(k)
  }
  keys.sort()
  let parts = keys.map(fn(k) { "\{k}=\{r.surface_counts[k]}" })
  println("  surfaces: " + parts.join(", "))
  for cone in r.cones {
    match cone.semi_angle_deg {
      Some(d) =>
        println(
          "    cone: radius=\{fmt_opt_double(cone.radius)} semi_angle=\{fmt_fixed_4(d)} deg",
        )
      None => println("    cone: radius=\{fmt_opt_double(cone.radius)}")
    }
  }
  for s in r.spheres {
    println("    sphere: radius=\{fmt_opt_double(s)}")
  }
  for t in r.tori {
    println(
      "    torus: major=\{fmt_opt_double(t.major_radius)} minor=\{fmt_opt_double(t.minor_radius)}",
    )
  }
  println("")
}

///|
async fn main {
  let args = @env.args()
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
  let reports : Array[FeatureReport] = []
  for path in files {
    let data = @fs.read_file(path) catch {
      err => {
        eprintln("error: cannot read \{path}: \{err}")
        @env.exit(1)
        return
      }
    }
    let text = data.text() catch {
      err => {
        eprintln("error: cannot decode \{path}: \{err}")
        @env.exit(1)
        return
      }
    }
    reports.push(analyze_text(path, text))
  }
  if json_mode {
    let arr = reports.map(report_to_json)
    println(Json::array(arr).stringify(indent=2))
  } else {
    for r in reports {
      print_human(r)
    }
  }
}
