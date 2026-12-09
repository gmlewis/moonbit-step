///|
/// Connectivity checker for BFEM centerline / conductor-network JSON exports.
///
/// Usage:
///   moon run scripts/bfem_verify_connectivity -- <path/to/network.json> [--tol-mm 1e-3]

///|
#derive(Eq, Hash)
struct Key3 {
  x : Int64
  y : Int64
  z : Int64
}

///|
struct Options {
  json_path : String
  tol_mm : Double
}

///|
fn round_to_i64(v : Double) -> Int64 {
  v.round().to_int64()
}

///|
fn quantize_mm(p : (Double, Double, Double), tol_mm : Double) -> Key3 {
  let q = 1.0 / tol_mm
  {
    x: round_to_i64(p.0 * q),
    y: round_to_i64(p.1 * q),
    z: round_to_i64(p.2 * q),
  }
}

///|
fn json_as_double(j : Json) -> Double? {
  match j {
    Json::Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn json_as_point3(j : Json) -> (Double, Double, Double)? {
  match j {
    Json::Array(arr) if arr.length() == 3 =>
      match
        (json_as_double(arr[0]), json_as_double(arr[1]), json_as_double(arr[2])) {
        (Some(x), Some(y), Some(z)) => Some((x, y, z))
        _ => None
      }
    _ => None
  }
}

///|
fn parse_and_validate_root(
  text : String,
) -> (Map[String, Json], String) raise Failure {
  let parsed = @json.parse(text) catch {
    err => raise Failure::Failure("Invalid JSON: \{err}")
  }
  let obj = match parsed {
    Json::Object(m) => m
    _ => raise Failure::Failure("JSON root must be an object")
  }
  let schema = match obj.get("schema") {
    Some(Json::String(s)) => s
    _ => raise Failure::Failure("Unexpected schema: None")
  }
  if schema != "bfem:centerlines:v1" && schema != "bfem:conductor-network:v1" {
    raise Failure::Failure("Unexpected schema: \{schema}")
  }
  match obj.get("units") {
    Some(Json::String("mm")) => ()
    Some(other) =>
      raise Failure::Failure("Unexpected units: \{other.stringify()}")
    None => raise Failure::Failure("Unexpected units: None")
  }
  (obj, schema)
}

///|
fn extract_terminals(
  obj : Map[String, Json],
) -> Map[String, (Double, Double, Double)] {
  let out : Map[String, (Double, Double, Double)] = Map([])
  match obj.get("terminals") {
    Some(Json::Array(arr)) =>
      for item in arr {
        match item {
          Json::Object(t) =>
            match (t.get("label"), t.get("point")) {
              (Some(Json::String(label)), Some(pt_json)) =>
                match json_as_point3(pt_json) {
                  Some(pt) => out[label] = pt
                  None => ()
                }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn analyze_json(text : String, tol_mm : Double) -> Array[String] raise Failure {
  let (obj, schema) = parse_and_validate_root(text)
  let adj : Map[Key3, Array[Key3]] = Map([])
  let node_set : Map[Key3, Bool] = Map([])
  let nodes : Array[Key3] = Array()
  let mut edges = 0

  match obj.get("paths") {
    Some(Json::Array(paths)) =>
      for path_item in paths {
        match path_item {
          Json::Object(pobj) =>
            match pobj.get("points") {
              Some(Json::Array(pts)) if pts.length() >= 2 => {
                let mut prev_opt = json_as_point3(pts[0])
                for i in 1..<pts.length() {
                  let cur_opt = json_as_point3(pts[i])
                  match (prev_opt, cur_opt) {
                    (Some(a), Some(b)) => {
                      let ka = quantize_mm(a, tol_mm)
                      let kb = quantize_mm(b, tol_mm)
                      if !node_set.contains(ka) {
                        node_set[ka] = true
                        nodes.push(ka)
                      }
                      if !node_set.contains(kb) {
                        node_set[kb] = true
                        nodes.push(kb)
                      }
                      match adj.get(ka) {
                        Some(lst) => lst.push(kb)
                        None => adj[ka] = [kb]
                      }
                      match adj.get(kb) {
                        Some(lst) => lst.push(ka)
                        None => adj[kb] = [ka]
                      }
                      edges += 1
                    }
                    _ => ()
                  }
                  prev_opt = cur_opt
                }
              }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }

  let out : Array[String] = Array()
  if nodes.is_empty() {
    out.push("No paths found.")
    return out
  }

  // Connected components via BFS
  let seen : Map[Key3, Bool] = Map([])
  let mut comp_count = 0
  for n in nodes {
    if seen.contains(n) {
      continue
    }
    comp_count += 1
    let queue : Array[Key3] = [n]
    let mut head = 0
    seen[n] = true
    while head < queue.length() {
      let cur = queue[head]
      head += 1
      match adj.get(cur) {
        Some(neighbors) =>
          for nxt in neighbors {
            if !seen.contains(nxt) {
              seen[nxt] = true
              queue.push(nxt)
            }
          }
        None => ()
      }
    }
  }

  let deg_hist : Map[Int32, Int32] = Map([])
  let deg1 : Array[Key3] = Array()
  let deg_other : Array[Key3] = Array()
  for n in nodes {
    let d = match adj.get(n) {
      Some(lst) => lst.length()
      None => 0
    }
    let prev = match deg_hist.get(d) {
      Some(c) => c
      None => 0
    }
    deg_hist[d] = prev + 1
    if d == 1 {
      deg1.push(n)
    } else if d != 2 {
      deg_other.push(n)
    }
  }

  let deg_keys : Array[Int32] = Array()
  for k, _ in deg_hist {
    deg_keys.push(k)
  }
  deg_keys.sort()

  out.push("endpoints: \{nodes.length()}")
  out.push("paths (edges): \{edges}")
  out.push("components: \{comp_count}")
  out.push("degree histogram:")
  for d in deg_keys {
    let count = match deg_hist.get(d) {
      Some(c) => c
      None => 0
    }
    out.push("  deg \{d}: \{count}")
  }

  let terms = extract_terminals(obj)
  let mut term_ok = true
  if schema == "bfem:conductor-network:v1" {
    let missing : Array[String] = Array()
    if !terms.contains("IN") {
      missing.push("IN")
    }
    if !terms.contains("OUT") {
      missing.push("OUT")
    }
    if !missing.is_empty() {
      term_ok = false
      let sb = StringBuilder()
      sb.write_string("[")
      for idx in 0..<missing.length() {
        if idx > 0 {
          sb.write_string(", ")
        }
        sb.write_string("'\{missing[idx]}'")
      }
      sb.write_string("]")
      out.push("NOT OK: missing terminals in JSON: \{sb.to_string()}")
    } else {
      let kin = quantize_mm(terms["IN"], tol_mm)
      let kout = quantize_mm(terms["OUT"], tol_mm)
      if !node_set.contains(kin) || !node_set.contains(kout) {
        term_ok = false
        out.push("NOT OK: terminal points are not present on any path node")
      } else {
        let deg1_matches = deg1.length() == 2 &&
          (
            (deg1[0] == kin && deg1[1] == kout) ||
            (deg1[0] == kout && deg1[1] == kin)
          )
        if !deg1_matches {
          term_ok = false
          out.push("NOT OK: degree-1 nodes do not match IN/OUT terminals")
        }
      }
    }
  }

  if comp_count == 1 && deg1.length() == 2 && deg_other.is_empty() && term_ok {
    out.push(
      "OK: graph is a single path (IN/OUT are terminals; all internal nodes degree-2)",
    )
  } else {
    out.push("NOT a single series path yet (given current export)")
    if comp_count != 1 {
      out.push("  - reason: multiple connected components")
    }
    if deg1.length() != 2 {
      out.push(
        "  - reason: expected 2 degree-1 terminals, found \{deg1.length()}",
      )
    }
    if !deg_other.is_empty() {
      out.push(
        "  - reason: found \{deg_other.length()} nodes with degree not in {1,2}",
      )
    }
  }
  out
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
  "Usage: bfem_verify_connectivity <json> [--tol-mm 1e-3]"
}

///|
fn parse_args(args : Array[String]) -> Result[Options?, (Int32, String)] {
  let mut json_path : String? = None
  let mut tol_mm = 1.0e-3
  let mut i = 0
  while i < args.length() {
    let raw = args[i]
    if raw == "-h" || raw == "--help" {
      return Ok(None)
    }
    let (flag, eq_val) = split_flag_eq(raw)
    if flag == "--tol-mm" {
      let val_s = match eq_val {
        Some(v) => v
        None => {
          i += 1
          if i >= args.length() {
            return Err((2, "error: argument --tol-mm: expected one argument"))
          }
          args[i]
        }
      }
      tol_mm = @string.parse_double(val_s) catch {
        _ =>
          return Err(
            (2, "error: argument --tol-mm: invalid float value: '\{val_s}'"),
          )
      }
    } else if raw.has_prefix("-") {
      return Err((2, "error: unrecognized argument: \{raw}"))
    } else {
      match json_path {
        None => json_path = Some(raw)
        Some(_) => return Err((2, "error: unexpected extra argument: \{raw}"))
      }
    }
    i += 1
  }
  match json_path {
    Some(p) => Ok(Some({ json_path: p, tol_mm, }))
    None => Err((2, "error: the following arguments are required: json"))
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
    Ok(Some(opts)) => {
      let data = @fs.read_file(opts.json_path) catch {
        err => {
          @stdio.stderr.write("error: cannot read \{opts.json_path}: \{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let text = data.text() catch {
        err => {
          @stdio.stderr.write(
            "error: cannot decode \{opts.json_path}: \{err}\n",
          ) catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      let lines = analyze_json(text, opts.tol_mm) catch {
        err => {
          @stdio.stderr.write("\{err}\n") catch {
            _ => ()
          }
          @env.exit(1)
          return
        }
      }
      for line in lines {
        println(line)
      }
    }
  }
}
