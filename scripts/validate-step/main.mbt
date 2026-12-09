///|
/// Validate a STEP file the way a strict importer or fabricator will.
///
/// Checks (optional parts are skipped when their tool is unavailable):
///
///   * ISO 10303-21 envelope and real-number syntax. Reals need an upper-case
///     `E` and a mandatory decimal point; lower-case `e` is non-conforming.
///   * every `#id` reference resolves.
///   * per-shell topology: every edge is used exactly twice, by two different
///     faces, with opposite senses.
///   * every `ADVANCED_FACE` belongs to exactly one `CLOSED_SHELL` and every
///     shell to a solid.
///   * every face on a `PLANE` has a planar boundary (default 0.01 mm; a
///     warning is reported above 1e-6 mm).
///   * OCCT `checkshape` (via stdin-piped `occt-draw` / `DRAWEXE`).
///   * OCCT tessellation to STL: every mesh edge is shared by exactly two
///     triangles (open edges fail; >2 is reported as a warning).
///   * optional gmsh tessellation with the same STL check.
///
/// Usage:
///   moon run scripts/validate-step -- [options] <file.step> [...]

///|
struct Check {
  name : String
  ok : Bool
  detail : String
  skipped : Bool
}

///|
fn Check::make(
  name : String,
  ok : Bool,
  detail~ : String = "",
  skipped~ : Bool = false,
) -> Check {
  { name, ok, detail, skipped, }
}

///|
struct ValidationResult {
  path : String
  checks : Array[Check]
}

///|
fn ValidationResult::is_ok(self : ValidationResult) -> Bool {
  for c in self.checks {
    if !c.skipped && !c.ok {
      return false
    }
  }
  true
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn ValidationResult::to_json_pretty(self : ValidationResult) -> String {
  let sb = StringBuilder()
  sb.write_string("  {\n")
  sb.write_string("    \"path\": \"\{json_escape(self.path)}\",\n")
  let ok_str = if self.is_ok() { "true" } else { "false" }
  sb.write_string("    \"ok\": \{ok_str},\n")
  sb.write_string("    \"checks\": [\n")
  for i in 0..<self.checks.length() {
    let c = self.checks[i]
    let c_ok = if c.ok { "true" } else { "false" }
    let c_skip = if c.skipped { "true" } else { "false" }
    sb.write_string("      {\n")
    sb.write_string("        \"name\": \"\{json_escape(c.name)}\",\n")
    sb.write_string("        \"ok\": \{c_ok},\n")
    sb.write_string("        \"skipped\": \{c_skip},\n")
    sb.write_string("        \"detail\": \"\{json_escape(c.detail)}\"\n")
    if i + 1 < self.checks.length() {
      sb.write_string("      },\n")
    } else {
      sb.write_string("      }\n")
    }
  }
  sb.write_string("    ]\n")
  sb.write_string("  }")
  sb.to_string()
}

///|
fn results_to_json(results : Array[ValidationResult]) -> String {
  let sb = StringBuilder()
  sb.write_string("[\n")
  for i in 0..<results.length() {
    sb.write_string(results[i].to_json_pretty())
    if i + 1 < results.length() {
      sb.write_string(",\n")
    } else {
      sb.write_string("\n")
    }
  }
  sb.write_string("]")
  sb.to_string()
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_ascii_alnum(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') ||
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z')
}

///|
fn is_ws(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

///|
fn split_statements(text : String) -> Array[String] {
  let chars = text.to_array()
  let n = chars.length()
  let statements : Array[String] = Array()
  let mut start = 0
  let mut i = 0
  while i < n {
    let c = chars[i]
    if c == '\'' {
      i = i + 1
      while i < n {
        if chars[i] == '\'' {
          if i + 1 < n && chars[i + 1] == '\'' {
            i = i + 2
            continue
          }
          i = i + 1
          break
        }
        i = i + 1
      }
    } else if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      i = i + 2
      while i < n {
        if chars[i] == '*' && i + 1 < n && chars[i + 1] == '/' {
          i = i + 2
          break
        }
        i = i + 1
      }
    } else if c == ';' {
      let sb = StringBuilder()
      for k in start..<i {
        sb.write_char(chars[k])
      }
      statements.push(sb.to_string())
      i = i + 1
      start = i
    } else {
      i = i + 1
    }
  }
  let sb = StringBuilder()
  for k in start..<n {
    sb.write_char(chars[k])
  }
  let tail = sb.to_string()
  if tail.trim().to_owned() != "" {
    statements.push(tail)
  }
  statements
}

///|
fn mask_strings_and_comments(text : String) -> String {
  let chars = text.to_array()
  let n = chars.length()
  let out = chars.copy()
  let mut i = 0
  while i < n {
    let c = chars[i]
    if c == '\'' {
      if chars[i] != '\n' {
        out[i] = ' '
      }
      i = i + 1
      while i < n {
        if chars[i] == '\'' {
          if i + 1 < n && chars[i + 1] == '\'' {
            if chars[i] != '\n' {
              out[i] = ' '
            }
            if chars[i + 1] != '\n' {
              out[i + 1] = ' '
            }
            i = i + 2
            continue
          }
          if chars[i] != '\n' {
            out[i] = ' '
          }
          i = i + 1
          break
        }
        if chars[i] != '\n' {
          out[i] = ' '
        }
        i = i + 1
      }
    } else if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      if chars[i] != '\n' {
        out[i] = ' '
      }
      if chars[i + 1] != '\n' {
        out[i + 1] = ' '
      }
      i = i + 2
      while i < n {
        if chars[i] == '*' && i + 1 < n && chars[i + 1] == '/' {
          if chars[i] != '\n' {
            out[i] = ' '
          }
          if chars[i + 1] != '\n' {
            out[i + 1] = ' '
          }
          i = i + 2
          break
        }
        if chars[i] != '\n' {
          out[i] = ' '
        }
        i = i + 1
      }
    } else {
      i = i + 1
    }
  }
  let sb = StringBuilder()
  for ch in out {
    sb.write_char(ch)
  }
  sb.to_string()
}

///|
fn check_envelope(text : String) -> Check {
  let chars = text.to_array()
  let mut start = 0
  while start < chars.length() {
    let ch = chars[start]
    if ch == '\u{feff}' || is_ws(ch) {
      start = start + 1
    } else {
      break
    }
  }
  let sb = StringBuilder()
  for k in start..<chars.length() {
    sb.write_char(chars[k])
  }
  let body = sb.to_string()
  if !body.has_prefix("ISO-10303-21;") {
    return Check::make(
      "syntax envelope",
      false,
      detail="does not start with ISO-10303-21;",
    )
  }
  let stripped = text.trim_end().to_owned()
  if !stripped.has_suffix("END-ISO-10303-21;") {
    return Check::make(
      "syntax envelope",
      false,
      detail="does not end with END-ISO-10303-21;",
    )
  }
  for token in ["HEADER;", "DATA;", "ENDSEC;"] {
    if !text.contains(token) {
      return Check::make("syntax envelope", false, detail="missing \{token}")
    }
  }
  Check::make(
    "syntax envelope",
    true,
    detail="ISO-10303-21 with HEADER and DATA",
  )
}

///|
fn is_valid_exp_real(s : String) -> Bool {
  // Matches [+-]?\d+\.\d*E[+-]?\d+
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let d1 = i
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  if i == d1 {
    return false
  }
  if i >= n || cs[i] != '.' {
    return false
  }
  i = i + 1
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  if i >= n || cs[i] != 'E' {
    return false
  }
  i = i + 1
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let d2 = i
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  i > d2 && i == n
}

///|
fn is_valid_dot_real(s : String) -> Bool {
  // Matches [+-]?\d+\.\d*
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let d1 = i
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  if i == d1 {
    return false
  }
  if i >= n || cs[i] != '.' {
    return false
  }
  i = i + 1
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  i == n
}

///|
fn is_valid_int_lit(s : String) -> Bool {
  // Matches [+-]?\d+
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let d1 = i
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  i > d1 && i == n
}

///|
fn match_number_at(cs : Array[Char], pos : Int32) -> Int32? {
  // Matches [+-]?(?:\d+\.\d*|\.\d+|\d+)(?:[eE][+-]?\d+)?
  let n = cs.length()
  let mut i = pos
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let body_start = i
  if i < n && is_ascii_digit(cs[i]) {
    while i < n && is_ascii_digit(cs[i]) {
      i = i + 1
    }
    if i < n && cs[i] == '.' {
      i = i + 1
      while i < n && is_ascii_digit(cs[i]) {
        i = i + 1
      }
    }
  } else if i < n && cs[i] == '.' && i + 1 < n && is_ascii_digit(cs[i + 1]) {
    i = i + 1
    while i < n && is_ascii_digit(cs[i]) {
      i = i + 1
    }
  } else {
    return None
  }
  if i == body_start {
    return None
  }
  // Optional exponent
  if i < n && (cs[i] == 'e' || cs[i] == 'E') {
    let mut j = i + 1
    if j < n && (cs[j] == '+' || cs[j] == '-') {
      j = j + 1
    }
    let exp_start = j
    while j < n && is_ascii_digit(cs[j]) {
      j = j + 1
    }
    if j > exp_start {
      i = j
    }
  }
  Some(i)
}

///|
fn check_reals(text : String) -> Check {
  let masked = mask_strings_and_comments(text)
  let cs = masked.to_array()
  let n = cs.length()
  let errors : Array[String] = Array()
  let mut checked = 0
  let mut i = 0
  let mut line = 1
  while i < n {
    if cs[i] == '\n' {
      line = line + 1
      i = i + 1
      continue
    }
    match match_number_at(cs, i) {
      Some(end) => {
        let prev_ok = if i == 0 {
          true
        } else {
          let p = cs[i - 1]
          p != '#' && !is_ascii_alnum(p) && p != '_'
        }
        let next_ok = if end >= n {
          true
        } else {
          let nx = cs[end]
          !is_ascii_alnum(nx) && nx != '_'
        }
        if prev_ok && next_ok {
          let sb = StringBuilder()
          for k in i..<end {
            sb.write_char(cs[k])
          }
          let token = sb.to_string()
          checked = checked + 1
          let reason = if token.contains("e") {
            "lower-case exponent (STEP requires E)"
          } else if token.contains("E") {
            if !is_valid_exp_real(token) {
              "exponent needs a decimal point in the mantissa"
            } else {
              ""
            }
          } else if token.contains(".") {
            if !is_valid_dot_real(token) {
              "real needs digits before the decimal point"
            } else {
              ""
            }
          } else if !is_valid_int_lit(token) {
            "malformed integer"
          } else {
            ""
          }
          if reason != "" {
            errors.push("line \{line}: '\{token}': \{reason}")
            if errors.length() >= 10 {
              break
            }
          }
        }
        i = end
      }
      None => i = i + 1
    }
  }
  if errors.length() > 0 {
    let head : Array[String] = Array()
    let limit = if errors.length() < 5 { errors.length() } else { 5 }
    for k in 0..<limit {
      head.push(errors[k])
    }
    let detail = "\{errors.length()}+ non-conforming numeric literals: " +
      head.join("; ")
    return Check::make("reals", false, detail~)
  }
  Check::make(
    "reals",
    true,
    detail="\{checked} numeric literals are ISO 10303-21 conforming",
  )
}

///|
struct Model {
  entities : Map[Int32, String]
  points : Map[Int32, (Double, Double, Double)]
  directions : Map[Int32, (Double, Double, Double)]
  vertex_points : Map[Int32, Int32]
  edge_curves : Map[Int32, (Int32, Int32)]
  oriented_edges : Map[Int32, (Int32, Bool)]
  edge_loops : Map[Int32, Array[Int32]]
  face_bounds : Map[Int32, Int32]
  face_bound_orientation : Map[Int32, Bool]
  advanced_faces : Map[Int32, (Array[Int32], Int32)]
  planes : Map[Int32, Int32]
  axis2 : Map[Int32, (Int32, Int32, Int32)]
  closed_shells : Map[Int32, Array[Int32]]
  solids : Map[Int32, Int32]
}

///|
fn Model::new() -> Model {
  {
    entities: Map([]),
    points: Map([]),
    directions: Map([]),
    vertex_points: Map([]),
    edge_curves: Map([]),
    oriented_edges: Map([]),
    edge_loops: Map([]),
    face_bounds: Map([]),
    face_bound_orientation: Map([]),
    advanced_faces: Map([]),
    planes: Map([]),
    axis2: Map([]),
    closed_shells: Map([]),
    solids: Map([]),
  }
}

///|
fn parse_entity_stmt(s : String) -> (Int32, String)? {
  let cs = s.to_array()
  let n = cs.length()
  if n == 0 || cs[0] != '#' {
    return None
  }
  let mut i = 1
  let d_start = i
  while i < n && is_ascii_digit(cs[i]) {
    i = i + 1
  }
  if i == d_start {
    return None
  }
  let id_sb = StringBuilder()
  for k in d_start..<i {
    id_sb.write_char(cs[k])
  }
  let eid = @string.parse_int(id_sb.to_string()) catch { _ => return None }
  while i < n && is_ws(cs[i]) {
    i = i + 1
  }
  if i >= n || cs[i] != '=' {
    return None
  }
  i = i + 1
  let body_sb = StringBuilder()
  for k in i..<n {
    if !is_ws(cs[k]) {
      body_sb.write_char(cs[k])
    }
  }
  Some((eid, body_sb.to_string()))
}

///|
/// Split a STEP entity call `NAME(arg1,arg2,...)` into `(NAME, args)` where
/// `args` are split on top-level commas respecting `(...)` and `'...'`.
fn parse_call(body : String) -> (String, Array[String])? {
  let cs = body.to_array()
  let n = cs.length()
  let mut lp = -1
  for i in 0..<n {
    if cs[i] == '(' {
      lp = i
      break
    }
  }
  if lp <= 0 || cs[n - 1] != ')' {
    return None
  }
  let name_sb = StringBuilder()
  for k in 0..<lp {
    name_sb.write_char(cs[k])
  }
  let args : Array[String] = Array()
  let mut cur = StringBuilder()
  let mut depth = 0
  let mut in_str = false
  let mut i = lp + 1
  let end = n - 1
  while i < end {
    let ch = cs[i]
    if in_str {
      cur.write_char(ch)
      if ch == '\'' {
        if i + 1 < end && cs[i + 1] == '\'' {
          cur.write_char(cs[i + 1])
          i = i + 2
          continue
        }
        in_str = false
      }
    } else if ch == '\'' {
      in_str = true
      cur.write_char(ch)
    } else if ch == '(' {
      depth = depth + 1
      cur.write_char(ch)
    } else if ch == ')' {
      depth = depth - 1
      cur.write_char(ch)
    } else if ch == ',' && depth == 0 {
      args.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(ch)
    }
    i = i + 1
  }
  let last = cur.to_string()
  if last != "" || args.length() > 0 {
    args.push(last)
  }
  Some((name_sb.to_string(), args))
}

///|
fn parse_ref(s : String) -> Int32? {
  let t = s.trim().to_owned()
  if !t.has_prefix("#") {
    return None
  }
  let rest = t.unsafe_substring(start=1, end=t.length())
  let v = @string.parse_int(rest) catch { _ => return None }
  Some(v)
}

///|
fn parse_bool_flag(s : String) -> Bool? {
  if s == ".T." {
    Some(true)
  } else if s == ".F." {
    Some(false)
  } else {
    None
  }
}

///|
fn parse_refs_list(s : String) -> Array[Int32] {
  let out : Array[Int32] = Array()
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  while i < n {
    if cs[i] == '#' {
      i = i + 1
      let d_start = i
      while i < n && is_ascii_digit(cs[i]) {
        i = i + 1
      }
      if i > d_start {
        let sb = StringBuilder()
        for k in d_start..<i {
          sb.write_char(cs[k])
        }
        let v = @string.parse_int(sb.to_string()) catch { _ => -1 }
        if v >= 0 {
          out.push(v)
        }
      }
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn strip_parens(s : String) -> String? {
  if s.length() >= 2 && s.has_prefix("(") && s.has_suffix(")") {
    Some(s.unsafe_substring(start=1, end=s.length() - 1))
  } else {
    None
  }
}

///|
fn parse_nums_tuple(s : String) -> Array[Double] raise Failure {
  let inner = match strip_parens(s) {
    Some(x) => x
    None => return Array()
  }
  let out : Array[Double] = Array()
  for part in inner.split(",") {
    let p = part.trim().to_owned()
    if p == "" {
      continue
    }
    let v = @string.parse_double(p) catch {
      err => fail("invalid float '\{p}': \{err}")
    }
    out.push(v)
  }
  out
}

///|
fn parse_entities(text : String) -> Model {
  let model = Model::new()
  for stmt in split_statements(text) {
    let s = stmt.trim().to_owned()
    if s == "" {
      continue
    }
    match parse_entity_stmt(s) {
      Some((eid, body)) => model.entities.set(eid, body)
      None => ()
    }
  }
  model.entities.each(fn(eid, body) {
    // Handle MANIFOLD_SOLID_BREP / BREP_WITH_VOIDS prefix matching even with extra args
    match parse_call(body) {
      None => ()
      Some((name, args)) =>
        if name == "CARTESIAN_POINT" && args.length() == 2 {
          let vals = parse_nums_tuple(args[1]) catch { _ => Array() }
          if vals.length() == 3 {
            model.points.set(eid, (vals[0], vals[1], vals[2]))
          }
        } else if name == "DIRECTION" && args.length() == 2 {
          let vals = parse_nums_tuple(args[1]) catch { _ => Array() }
          if vals.length() == 3 {
            model.directions.set(eid, (vals[0], vals[1], vals[2]))
          }
        } else if name == "VERTEX_POINT" && args.length() == 2 {
          match parse_ref(args[1]) {
            Some(r) => model.vertex_points.set(eid, r)
            None => ()
          }
        } else if name == "EDGE_CURVE" && args.length() == 5 {
          match (parse_ref(args[1]), parse_ref(args[2])) {
            (Some(v1), Some(v2)) => model.edge_curves.set(eid, (v1, v2))
            _ => ()
          }
        } else if name == "ORIENTED_EDGE" &&
          args.length() == 5 &&
          args[1] == "*" &&
          args[2] == "*" {
          match (parse_ref(args[3]), parse_bool_flag(args[4])) {
            (Some(e), Some(sense)) => model.oriented_edges.set(eid, (e, sense))
            _ => ()
          }
        } else if name == "EDGE_LOOP" && args.length() == 2 {
          match strip_parens(args[1]) {
            Some(inner) => model.edge_loops.set(eid, parse_refs_list(inner))
            None => ()
          }
        } else if (name == "FACE_BOUND" || name == "FACE_OUTER_BOUND") &&
          args.length() == 3 {
          match (parse_ref(args[1]), parse_bool_flag(args[2])) {
            (Some(loop_id), Some(ori)) => {
              model.face_bounds.set(eid, loop_id)
              model.face_bound_orientation.set(eid, ori)
            }
            _ => ()
          }
        } else if name == "ADVANCED_FACE" && args.length() == 4 {
          match
            (
              strip_parens(args[1]),
              parse_ref(args[2]),
              parse_bool_flag(args[3]),
            ) {
            (Some(inner), Some(surf), Some(_)) =>
              model.advanced_faces.set(eid, (parse_refs_list(inner), surf))
            _ => ()
          }
        } else if name == "PLANE" && args.length() == 2 {
          match parse_ref(args[1]) {
            Some(ax) => model.planes.set(eid, ax)
            None => ()
          }
        } else if name == "AXIS2_PLACEMENT_3D" && args.length() == 4 {
          match (parse_ref(args[1]), parse_ref(args[2]), parse_ref(args[3])) {
            (Some(loc), Some(axis), Some(ref_dir)) =>
              model.axis2.set(eid, (loc, axis, ref_dir))
            _ => ()
          }
        } else if name == "CLOSED_SHELL" && args.length() == 2 {
          match strip_parens(args[1]) {
            Some(inner) => model.closed_shells.set(eid, parse_refs_list(inner))
            None => ()
          }
        } else if (name == "MANIFOLD_SOLID_BREP" || name == "BREP_WITH_VOIDS") &&
          args.length() >= 2 {
          match parse_ref(args[1]) {
            Some(sh) => model.solids.set(eid, sh)
            None => ()
          }
        }
    }
  })
  model
}

///|
fn unit_vec(v : (Double, Double, Double)) -> (Double, Double, Double) {
  let len = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).sqrt()
  if len == 0.0 {
    (0.0, 0.0, 1.0)
  } else {
    (v.0 / len, v.1 / len, v.2 / len)
  }
}

///|
fn check_references(model : Model) -> Check {
  let missing : Array[String] = Array()
  for entry in model.entities {
    let (eid, body) = entry
    for r in parse_refs_list(body) {
      if !model.entities.contains(r) {
        missing.push("#\{eid} -> #\{r}")
        if missing.length() >= 10 {
          break
        }
      }
    }
    if missing.length() >= 10 {
      break
    }
  }
  if missing.length() > 0 {
    return Check::make(
      "references",
      false,
      detail="missing entity references: " + missing.join("; "),
    )
  }
  Check::make(
    "references",
    true,
    detail="\{model.entities.length()} entities, all references resolve",
  )
}

///|
fn check_topology(model : Model) -> Array[Check] {
  let checks : Array[Check] = Array()
  let face_shell : Map[Int32, Int32] = Map([])
  let shell_faces : Map[Int32, Array[Int32]] = Map([])
  for entry in model.closed_shells {
    let (shell_id, face_ids) = entry
    for face_id in face_ids {
      match face_shell.get(face_id) {
        Some(prev_shell) => {
          checks.push(
            Check::make(
              "shells",
              false,
              detail="face #\{face_id} is in shells #\{prev_shell} and #\{shell_id}",
            ),
          )
          return checks
        }
        None => {
          face_shell.set(face_id, shell_id)
          match shell_faces.get(shell_id) {
            Some(arr) => arr.push(face_id)
            None => shell_faces.set(shell_id, [face_id])
          }
        }
      }
    }
  }
  let mut orphan_faces = 0
  for entry in model.advanced_faces {
    if !face_shell.contains(entry.0) {
      orphan_faces = orphan_faces + 1
    }
  }
  let solid_shells : Map[Int32, Bool] = Map([])
  for entry in model.solids {
    solid_shells.set(entry.1, true)
  }
  let mut orphan_shells = 0
  for entry in model.closed_shells {
    if !solid_shells.contains(entry.0) {
      orphan_shells = orphan_shells + 1
    }
  }
  if orphan_faces > 0 {
    checks.push(
      Check::make(
        "shells",
        false,
        detail="\{orphan_faces} faces are not in a CLOSED_SHELL",
      ),
    )
    return checks
  }
  if orphan_shells > 0 {
    checks.push(
      Check::make(
        "shells",
        false,
        detail="\{orphan_shells} CLOSED_SHELLs are not in a solid",
      ),
    )
    return checks
  }
  checks.push(
    Check::make(
      "shells",
      true,
      detail="\{model.solids.length()} solids, \{model.closed_shells.length()} closed shells, \{model.advanced_faces.length()} faces",
    ),
  )

  let face_edges : Map[Int32, Array[(Int32, Bool)]] = Map([])
  for entry in model.advanced_faces {
    let (face_id, (bound_ids, _surface)) = entry
    let uses : Array[(Int32, Bool)] = Array()
    let mut ok = true
    for bound_id in bound_ids {
      match model.face_bounds.get(bound_id) {
        None => {
          ok = false
          break
        }
        Some(loop_id) =>
          match model.edge_loops.get(loop_id) {
            None => {
              ok = false
              break
            }
            Some(oe_ids) => {
              let ori = model.face_bound_orientation
                .get(bound_id)
                .unwrap_or(true)
              let reversed_bound = !ori
              for oe_id in oe_ids {
                match model.oriented_edges.get(oe_id) {
                  None => {
                    ok = false
                    break
                  }
                  Some((edge_id, sense)) =>
                    uses.push((edge_id, sense != reversed_bound))
                }
              }
              if !ok {
                break
              }
            }
          }
      }
    }
    if !ok {
      checks.push(
        Check::make(
          "topology",
          false,
          detail="face #\{face_id} has an unparsable bound",
        ),
      )
      return checks
    }
    face_edges.set(face_id, uses)
  }

  let bad_edges : Array[String] = Array()
  let same_edges : Array[String] = Array()
  let mut total_edges = 0
  for entry in shell_faces {
    let (_shell_id, face_ids) = entry
    let edge_uses : Map[Int32, Array[(Int32, Bool)]] = Map([])
    for face_id in face_ids {
      match face_edges.get(face_id) {
        Some(uses) =>
          for u in uses {
            let (edge_id, sense) = u
            match edge_uses.get(edge_id) {
              Some(arr) => arr.push((face_id, sense))
              None => edge_uses.set(edge_id, [(face_id, sense)])
            }
          }
        None => ()
      }
    }
    for e_entry in edge_uses {
      let (edge_id, uses) = e_entry
      total_edges = total_edges + 1
      if uses.length() != 2 {
        if bad_edges.length() < 5 {
          bad_edges.push("#\{edge_id} used \{uses.length()}x")
        }
        continue
      }
      let (first_face, first_sense) = uses[0]
      let (second_face, second_sense) = uses[1]
      if first_face == second_face {
        if first_sense == second_sense {
          if same_edges.length() < 5 {
            same_edges.push("#\{edge_id}")
          }
        }
      } else if first_sense == second_sense {
        if same_edges.length() < 5 {
          same_edges.push("#\{edge_id}")
        }
      }
    }
  }
  if bad_edges.length() > 0 {
    checks.push(
      Check::make(
        "topology",
        false,
        detail="\{bad_edges.length()}+ edges are not used by exactly two faces: " +
          bad_edges.join(", "),
      ),
    )
  } else {
    checks.push(
      Check::make(
        "topology",
        true,
        detail="\{total_edges} edges, each used by exactly two faces",
      ),
    )
  }
  if same_edges.length() > 0 {
    checks.push(
      Check::make(
        "orientation",
        false,
        detail="\{same_edges.length()}+ edges are traversed in the same direction by both faces: " +
          same_edges.join(", "),
      ),
    )
  } else {
    checks.push(
      Check::make(
        "orientation",
        true,
        detail="every shared edge is traversed in opposite directions",
      ),
    )
  }
  checks
}

///|
fn check_planarity(model : Model, tol : Double) -> Check {
  let mut worst = 0.0
  let mut worst_face : Int32? = None
  let mut non_planar = 0
  let mut checked = 0
  for entry in model.advanced_faces {
    let (face_id, (bound_ids, surface_id)) = entry
    let plane_id = match model.planes.get(surface_id) {
      Some(id) => id
      None => continue
    }
    let axis2 = match model.axis2.get(plane_id) {
      Some(a) => a
      None =>
        return Check::make(
          "planarity",
          false,
          detail="face #\{face_id} has an unparsable PLANE",
        )
    }
    let (loc_id, axis_id, _ref_id) = axis2
    let loc = match model.points.get(loc_id) {
      Some(p) => p
      None =>
        return Check::make(
          "planarity",
          false,
          detail="face #\{face_id} has an unparsable plane frame",
        )
    }
    let dir = match model.directions.get(axis_id) {
      Some(d) => d
      None =>
        return Check::make(
          "planarity",
          false,
          detail="face #\{face_id} has an unparsable plane frame",
        )
    }
    let normal = unit_vec(dir)
    let vertex_ids : Map[Int32, Bool] = Map([])
    for bound_id in bound_ids {
      let loop_id = match model.face_bounds.get(bound_id) {
        Some(id) => id
        None => continue
      }
      let oe_ids = match model.edge_loops.get(loop_id) {
        Some(ids) => ids
        None => continue
      }
      for oe_id in oe_ids {
        match model.oriented_edges.get(oe_id) {
          Some((edge_id, _)) =>
            match model.edge_curves.get(edge_id) {
              Some((v1, v2)) => {
                vertex_ids.set(v1, true)
                vertex_ids.set(v2, true)
              }
              None => ()
            }
          None => ()
        }
      }
    }
    let mut face_worst = 0.0
    for v_entry in vertex_ids {
      let vertex_id = v_entry.0
      let cp_id = match model.vertex_points.get(vertex_id) {
        Some(id) => id
        None =>
          return Check::make(
            "planarity",
            false,
            detail="face #\{face_id} has an unparsable vertex",
          )
      }
      let p = match model.points.get(cp_id) {
        Some(pt) => pt
        None =>
          return Check::make(
            "planarity",
            false,
            detail="face #\{face_id} has an unparsable vertex",
          )
      }
      let d = ((p.0 - loc.0) * normal.0 +
      (p.1 - loc.1) * normal.1 +
      (p.2 - loc.2) * normal.2).abs()
      if d > face_worst {
        face_worst = d
      }
    }
    checked = checked + 1
    if face_worst > worst {
      worst = face_worst
      worst_face = Some(face_id)
    }
    if face_worst > tol {
      non_planar = non_planar + 1
    }
  }
  if non_planar > 0 {
    let wf = match worst_face {
      Some(id) => "#\{id}"
      None => "#?"
    }
    return Check::make(
      "planarity",
      false,
      detail="\{non_planar} PLANE faces deviate more than \{tol} mm (worst \{worst} mm on face \{wf})",
    )
  }
  let warning = if worst > 1.0e-6 { " (warning: above 1e-6 mm)" } else { "" }
  Check::make(
    "planarity",
    true,
    detail="\{checked} PLANE faces, worst deviation \{worst} mm\{warning}",
  )
}

///|
fn is_assembly_document(text : String) -> Bool {
  for line_view in text.split("\n") {
    let s = line_view.trim().to_owned()
    if !s.has_prefix("#") {
      continue
    }
    let cs = s.to_array()
    let n = cs.length()
    let mut i = 1
    let d_start = i
    while i < n && is_ascii_digit(cs[i]) {
      i = i + 1
    }
    if i == d_start {
      continue
    }
    while i < n && is_ws(cs[i]) {
      i = i + 1
    }
    if i >= n || cs[i] != '=' {
      continue
    }
    i = i + 1
    while i < n && is_ws(cs[i]) {
      i = i + 1
    }
    let rest_sb = StringBuilder()
    for k in i..<n {
      rest_sb.write_char(cs[k])
    }
    let rest = rest_sb.to_string()
    if rest.has_prefix("NEXT_ASSEMBLY_USAGE_OCCURRENCE") {
      let after = rest
        .unsafe_substring(start=30, end=rest.length())
        .trim_start()
        .to_owned()
      if after.has_prefix("(") {
        return true
      }
    }
  }
  false
}

///|
fn tcl_escape(path : String) -> String {
  let sb = StringBuilder()
  for ch in path {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
async fn which_tool(name : String) -> String? {
  let (code, stdout) = @process.collect_stdout("which", [name]) catch {
    _ => return None
  }
  if code == 0 {
    let trimmed = (stdout.text() catch { _ => "" }).trim().to_owned()
    if trimmed != "" {
      return Some(trimmed)
    }
  }
  None
}

///|
async fn find_occt_tool() -> String? {
  match which_tool("occt-draw") {
    Some(p) => Some(p)
    None => which_tool("DRAWEXE")
  }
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
    let (code, stdout, stderr) = @process.collect_output(tool, [], stdin=r_in)
    let out_str = stdout.text() catch { _ => "" }
    let err_str = stderr.text() catch { _ => "" }
    (code, out_str, err_str)
  }) catch {
    _ => None
  }
}

///|
fn tail_lines(text : String, max_lines : Int32) -> String {
  let non_empty : Array[String] = Array()
  for line in text.split("\n") {
    let s = line.trim().to_owned()
    if s != "" {
      non_empty.push(s)
    }
  }
  let start = if non_empty.length() > max_lines {
    non_empty.length() - max_lines
  } else {
    0
  }
  let slice : Array[String] = Array()
  for i in start..<non_empty.length() {
    slice.push(non_empty[i])
  }
  slice.join("; ")
}

///|
fn check_nbshapes_zero(output : String) -> Bool {
  for line_view in output.split("\n") {
    let line = line_view.to_owned()
    if line.contains("NbShapes") {
      // Sum all integers on the NbShapes line
      let cs = line.to_array()
      let mut sum = 0
      let mut i = 0
      while i < cs.length() {
        if is_ascii_digit(cs[i]) {
          let mut v = 0
          while i < cs.length() && is_ascii_digit(cs[i]) {
            v = v * 10 + (cs[i].to_int() - '0'.to_int())
            i = i + 1
          }
          sum = sum + v
        } else {
          i = i + 1
        }
      }
      return sum == 0
    }
  }
  false
}

///|
async fn check_occt_checkshape(path : String, required : Bool) -> Check {
  let tool = match find_occt_tool() {
    Some(t) => t
    None =>
      if required {
        return Check::make(
          "occt checkshape",
          false,
          detail="neither occt-draw nor DRAWEXE is on PATH (use --no-mesh to skip OCCT)",
        )
      } else {
        return Check::make(
          "occt checkshape",
          true,
          detail="skipped: OCCT not installed",
          skipped=true,
        )
      }
  }
  let esc = tcl_escape(path)
  let tcl = "pload ALL\ntestreadstep \"\{esc}\" a\nnbshapes a\ncheckshape a\nexit\n"
  match run_draw_piped(tool, tcl, 900_000) {
    None =>
      Check::make("occt checkshape", false, detail="timed out after 900 s")
    Some((_code, stdout, stderr)) => {
      let combined = stdout + "\n" + stderr
      if check_nbshapes_zero(combined) {
        return Check::make(
          "occt checkshape",
          false,
          detail="Validation failed: OCCT reported zero topology (nbshapes=0).",
        )
      }
      if combined.contains("This shape seems to be valid") {
        Check::make(
          "occt checkshape",
          true,
          detail="This shape seems to be valid",
        )
      } else {
        let tail = tail_lines(combined, 3)
        Check::make(
          "occt checkshape",
          false,
          detail=if tail != "" { tail } else { "checkshape failed" },
        )
      }
    }
  }
}

///|
fn read_u32_le(b : Bytes, off : Int32) -> UInt32 {
  let b0 = b[off].to_uint()
  let b1 = b[off + 1].to_uint()
  let b2 = b[off + 2].to_uint()
  let b3 = b[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_f32_le(b : Bytes, off : Int32) -> Double {
  Float::reinterpret_from_uint(read_u32_le(b, off)).to_double()
}

///|
type Vec3 = (Double, Double, Double)

///|
type Tri = (Vec3, Vec3, Vec3)

///|
fn parse_stl_triangles(data : Bytes) -> Array[Tri] {
  if data.length() >= 84 {
    let count = read_u32_le(data, 80).reinterpret_as_int()
    if count > 0 && 84 + 50 * count <= data.length() {
      let tris : Array[Tri] = Array(capacity=count)
      let mut off = 84
      for _ in 0..<count {
        let v0 : Vec3 = (
          read_f32_le(data, off + 12),
          read_f32_le(data, off + 16),
          read_f32_le(data, off + 20),
        )
        let v1 : Vec3 = (
          read_f32_le(data, off + 24),
          read_f32_le(data, off + 28),
          read_f32_le(data, off + 32),
        )
        let v2 : Vec3 = (
          read_f32_le(data, off + 36),
          read_f32_le(data, off + 40),
          read_f32_le(data, off + 44),
        )
        tris.push((v0, v1, v2))
        off = off + 50
      }
      return tris
    }
  }
  // ASCII STL fallback
  let sb = StringBuilder()
  for i in 0..<data.length() {
    sb.write_char(Int32::unsafe_to_char(data[i].to_int()))
  }
  let text = sb.to_string()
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
    if parts.length() == 4 && parts[0] == "vertex" {
      let x = @string.parse_double(parts[1]) catch { _ => continue }
      let y = @string.parse_double(parts[2]) catch { _ => continue }
      let z = @string.parse_double(parts[3]) catch { _ => continue }
      cur.push((x, y, z))
    } else if parts.length() > 0 && parts[0] == "endfacet" {
      if cur.length() == 3 {
        tris.push((cur[0], cur[1], cur[2]))
      }
      cur.clear()
    }
  }
  tris
}

///|
fn quantize_5(v : Double) -> Int64 {
  let scaled = v * 100000.0
  let rounded = if scaled >= 0.0 {
    (scaled + 0.5).to_int64()
  } else {
    (scaled - 0.5).to_int64()
  }
  if rounded == 0L {
    0L
  } else {
    rounded
  }
}

///|
type QPt = (Int64, Int64, Int64)

///|
fn qpt_lt(a : QPt, b : QPt) -> Bool {
  if a.0 != b.0 {
    a.0 < b.0
  } else if a.1 != b.1 {
    a.1 < b.1
  } else {
    a.2 < b.2
  }
}

///|
fn stl_edges(triangles : Array[Tri]) -> (Int32, Int32, Int32, Int32, Int32) {
  let edges : Map[(QPt, QPt), Int32] = Map([])
  let mut degenerate = 0
  for tri in triangles {
    let p0 : QPt = (
      quantize_5(tri.0.0),
      quantize_5(tri.0.1),
      quantize_5(tri.0.2),
    )
    let p1 : QPt = (
      quantize_5(tri.1.0),
      quantize_5(tri.1.1),
      quantize_5(tri.1.2),
    )
    let p2 : QPt = (
      quantize_5(tri.2.0),
      quantize_5(tri.2.1),
      quantize_5(tri.2.2),
    )
    if p0 == p1 || p1 == p2 || p2 == p0 {
      degenerate = degenerate + 1
      continue
    }
    let pairs = [(p0, p1), (p1, p2), (p2, p0)]
    for pair in pairs {
      let (a, b) = pair
      let key = if qpt_lt(a, b) { (a, b) } else { (b, a) }
      edges.set(key, edges.get(key).unwrap_or(0) + 1)
    }
  }
  let mut open_edges = 0
  let mut nonmanifold = 0
  for entry in edges {
    if entry.1 == 1 {
      open_edges = open_edges + 1
    } else if entry.1 > 2 {
      nonmanifold = nonmanifold + 1
    }
  }
  let good = triangles.length() - degenerate
  (good, edges.length(), open_edges, nonmanifold, degenerate)
}

///|
async fn check_occt_mesh(
  path : String,
  deflection : Double,
  required : Bool,
) -> Check {
  let tool = match find_occt_tool() {
    Some(t) => t
    None =>
      if required {
        return Check::make(
          "occt mesh",
          false,
          detail="neither occt-draw nor DRAWEXE is on PATH (use --no-mesh to skip)",
        )
      } else {
        return Check::make(
          "occt mesh",
          true,
          detail="skipped: OCCT not installed",
          skipped=true,
        )
      }
  }
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/step-validate-XXXXXX",
  ]) catch {
    err =>
      return Check::make("occt mesh", false, detail="mktemp failed: \{err}")
  }
  if mk_code != 0 {
    return Check::make("occt mesh", false, detail="mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let stl_path = tmp_dir + "/mesh.stl"
  let esc_step = tcl_escape(path)
  let esc_stl = tcl_escape(stl_path)
  let tcl = "pload ALL\ntestreadstep \"\{esc_step}\" a\nincmesh a \{deflection}\nwritestl a \"\{esc_stl}\"\nexit\n"
  let res = run_draw_piped(tool, tcl, 1_200_000)
  let check = match res {
    None =>
      Check::make(
        "occt mesh",
        false,
        detail="tessellation timed out after 1200 s",
      )
    Some((_code, stdout, stderr)) =>
      if !@fs.exists(stl_path) {
        Check::make(
          "occt mesh",
          false,
          detail="no STL produced: " + tail_lines(stdout + "\n" + stderr, 3),
        )
      } else {
        let raw = (@fs.read_file(stl_path) catch {
          _ => {
            let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
            return Check::make(
              "mesh",
              false,
              detail="the STL could not be parsed",
            )
          }
        }).binary()
        if raw.length() == 0 {
          Check::make(
            "occt mesh",
            false,
            detail="no STL produced: " + tail_lines(stdout + "\n" + stderr, 3),
          )
        } else {
          let triangles = parse_stl_triangles(raw)
          if triangles.length() == 0 {
            Check::make("mesh", false, detail="the STL could not be parsed")
          } else {
            let (tris, edges, open_edges, nonmanifold, degenerate) = stl_edges(
              triangles,
            )
            if open_edges > 0 {
              Check::make(
                "occt mesh",
                false,
                detail="\{tris} triangles, \{edges} edges, \{open_edges} open edges",
              )
            } else {
              let warning = if nonmanifold > 0 {
                ", \{nonmanifold} non-manifold edges (separate bodies may touch)"
              } else {
                ""
              }
              let degen = if degenerate > 0 {
                ", \{degenerate} degenerate facets ignored at singular points"
              } else {
                ""
              }
              Check::make(
                "occt mesh",
                true,
                detail="\{tris} triangles, \{edges} edges, 0 open edges\{warning}\{degen}",
              )
            }
          }
        }
      }
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  check
}

///|
async fn check_gmsh_mesh(path : String, required : Bool) -> Check {
  let tool = match which_tool("gmsh") {
    Some(t) => t
    None =>
      if required {
        return Check::make("gmsh mesh", false, detail="gmsh is not on PATH")
      } else {
        return Check::make(
          "gmsh mesh",
          true,
          detail="skipped: gmsh not installed",
          skipped=true,
        )
      }
  }
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/step-validate-gmsh-XXXXXX",
  ]) catch {
    err =>
      return Check::make("gmsh mesh", false, detail="mktemp failed: \{err}")
  }
  if mk_code != 0 {
    return Check::make("gmsh mesh", false, detail="mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let stl_path = tmp_dir + "/mesh.stl"
  let res = @async.with_timeout_opt(1_800_000, async fn() {
    let (code, stdout, stderr) = @process.collect_output(tool, [
      path, "-2", "-format", "stl", "-o", stl_path, "-v", "1",
    ])
    let out_str = stdout.text() catch { _ => "" }
    let err_str = stderr.text() catch { _ => "" }
    (code, out_str, err_str)
  }) catch {
    _ => None
  }
  let check = match res {
    None =>
      Check::make(
        "gmsh mesh",
        false,
        detail="tessellation timed out after 1800 s",
      )
    Some((_code, stdout, stderr)) =>
      if !@fs.exists(stl_path) {
        Check::make(
          "gmsh mesh",
          false,
          detail="no STL produced: " + tail_lines(stdout + "\n" + stderr, 3),
        )
      } else {
        let raw = (@fs.read_file(stl_path) catch {
          _ => {
            let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
            return Check::make(
              "mesh",
              false,
              detail="the STL could not be parsed",
            )
          }
        }).binary()
        if raw.length() == 0 {
          Check::make(
            "gmsh mesh",
            false,
            detail="no STL produced: " + tail_lines(stdout + "\n" + stderr, 3),
          )
        } else {
          let triangles = parse_stl_triangles(raw)
          if triangles.length() == 0 {
            Check::make("mesh", false, detail="the STL could not be parsed")
          } else {
            let (tris, edges, open_edges, nonmanifold, _degenerate) = stl_edges(
              triangles,
            )
            if open_edges > 0 {
              Check::make(
                "gmsh mesh",
                false,
                detail="\{tris} triangles, \{edges} edges, \{open_edges} open edges",
              )
            } else {
              let warning = if nonmanifold > 0 {
                ", \{nonmanifold} non-manifold edges (separate bodies may touch)"
              } else {
                ""
              }
              Check::make(
                "gmsh mesh",
                true,
                detail="\{tris} triangles, \{edges} edges, 0 open edges\{warning}",
              )
            }
          }
        }
      }
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  check
}

///|
async fn validate_step_file(
  path : String,
  tessellate~ : Bool = true,
  gmsh~ : Bool = false,
  planarity_tol~ : Double = 0.01,
  deflection~ : Double = 0.05,
) -> ValidationResult {
  let checks : Array[Check] = Array()
  let text = (@fs.read_file(path) catch {
    err => {
      checks.push(Check::make("read", false, detail=err.to_string()))
      return { path, checks, }
    }
  }).text() catch {
    err => {
      checks.push(Check::make("read", false, detail=err.to_string()))
      return { path, checks, }
    }
  }
  checks.push(check_envelope(text))
  checks.push(check_reals(text))
  let model = parse_entities(text)
  checks.push(check_references(model))
  for c in check_topology(model) {
    checks.push(c)
  }
  checks.push(check_planarity(model, planarity_tol))
  let assembly = is_assembly_document(text)
  if assembly {
    let note = "skipped: STEP assembly product structure has no single topological shape; use a CAD assembly importer (the flat export can use the single-shape gate)"
    checks.push(Check::make("occt checkshape", true, detail=note, skipped=true))
    if tessellate {
      checks.push(Check::make("occt mesh", true, detail=note, skipped=true))
    }
    if gmsh {
      checks.push(Check::make("gmsh mesh", true, detail=note, skipped=true))
    }
  } else {
    checks.push(check_occt_checkshape(path, tessellate))
    if tessellate {
      checks.push(check_occt_mesh(path, deflection, true))
    }
    if gmsh {
      checks.push(check_gmsh_mesh(path, true))
    }
  }
  { path, checks, }
}

///|
fn print_result(result : ValidationResult, quiet : Bool) -> Unit {
  if quiet && result.is_ok() {
    println("\{result.path}: OK")
    return
  }
  println(result.path)
  for check in result.checks {
    let tag = if check.skipped {
      "SKIP"
    } else if check.ok {
      "PASS"
    } else {
      "FAIL"
    }
    println("  [\{tag}] \{check.name}: \{check.detail}")
  }
  println(if result.is_ok() { "  OK" } else { "  FAILED" })
}

///|
fn usage() -> Unit {
  println(
    "Usage: validate_step [--no-mesh] [--gmsh] [--deflection MM] [--planarity-tol MM] [--json] [--quiet] <file.step> [...]",
  )
}

///|
async fn main {
  let args = @env.args()
  let files : Array[String] = Array()
  let mut no_mesh = false
  let mut gmsh = false
  let mut deflection = 0.05
  let mut planarity_tol = 0.01
  let mut as_json = false
  let mut quiet = false
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--no-mesh" {
      no_mesh = true
    } else if arg == "--gmsh" {
      gmsh = true
    } else if arg == "--json" {
      as_json = true
    } else if arg == "--quiet" {
      quiet = true
    } else if arg == "--deflection" && i < args.length() {
      deflection = @string.parse_double(args[i]) catch {
        _ => {
          println("error: invalid --deflection: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg == "--planarity-tol" && i < args.length() {
      planarity_tol = @string.parse_double(args[i]) catch {
        _ => {
          println("error: invalid --planarity-tol: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg.has_prefix("-") {
      println("error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      files.push(arg)
    }
  }
  if files.is_empty() {
    usage()
    @env.exit(2)
    return
  }
  let results : Array[ValidationResult] = Array()
  let mut all_ok = true
  for f in files {
    let r = validate_step_file(
      f,
      tessellate=!no_mesh,
      gmsh~,
      planarity_tol~,
      deflection~,
    )
    if !r.is_ok() {
      all_ok = false
    }
    results.push(r)
  }
  if as_json {
    println(results_to_json(results))
  } else {
    for r in results {
      print_result(r, quiet)
    }
  }
  @env.exit(if all_ok { 0 } else { 1 })
}
