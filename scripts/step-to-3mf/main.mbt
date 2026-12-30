///|
/// Native MoonBit STEP-to-3MF converter using OCCT (`occt-draw` / `DRAWEXE`)
/// for parallel B-Rep tessellation and native MoonBit for binary-STL vertex
/// deduplication, Union-Find shell separation, and 3MF XML/ZIP packaging.
///
/// Usage:
///   moon run --release scripts/step-to-3mf -- [options] <file.step> [out.3mf]
///
/// Options:
///   --deflection MM   OCCT tessellation chord deflection in mm (default: 0.05)
///   --command TEXT    Command line recorded in 3MF provenance metadata
///   --repo-dir DIR    MoonBit repository root whose module name and version
///                     (`moon.mod` / `version.mbt`) are recorded in the 3MF
///   -h, --help        Show help

///|
const MODEL_NS : String = "http://schemas.microsoft.com/3dmanufacturing/core/2015/02"

///|
const RELS_NS : String = "http://schemas.openxmlformats.org/package/2006/relationships"

///|
const TYPES_NS : String = "http://schemas.openxmlformats.org/package/2006/content-types"

///|
fn usage() -> Unit {
  println(
    "Usage: step-to-3mf [--deflection MM] [--command TEXT] [--repo-dir DIR] <file.step> [out.3mf]",
  )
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
fn quantize_5(v : Double) -> Int64 {
  let scaled = v * 100000.0
  let rounded = if scaled >= 0.0 {
    (scaled + 0.5).to_int64()
  } else {
    (scaled - 0.5).to_int64()
  }
  // Normalize -0 to 0
  if rounded == 0L {
    0L
  } else {
    rounded
  }
}

///|
fn fmt_quantized(q : Int64) -> String {
  if q == 0L {
    return "0"
  }
  let neg = q < 0L
  let abs_q = if neg { -q } else { q }
  let int_part = abs_q / 100000L
  let mut frac = (abs_q % 100000L).to_int()
  let prefix = if neg { "-" } else { "" }
  if frac == 0 {
    return "\{prefix}\{int_part}"
  }
  // Format 5-digit fractional part and strip trailing zeros
  let mut digits = 5
  while frac % 10 == 0 && digits > 0 {
    frac = frac / 10
    digits = digits - 1
  }
  let frac_str = frac.to_string()
  let sb = StringBuilder()
  sb.write_string(prefix)
  sb.write_string(int_part.to_string())
  sb.write_char('.')
  for _ in 0..<(digits - frac_str.length()) {
    sb.write_char('0')
  }
  sb.write_string(frac_str)
  sb.to_string()
}

///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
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
fn path_stem(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  let base = if last_slash >= 0 {
    path.unsafe_substring(start=last_slash + 1, end=path.length())
  } else {
    path
  }
  let mut last_dot = -1
  let mut j = 0
  for ch in base {
    if ch == '.' {
      last_dot = j
    }
    j = j + 1
  }
  if last_dot > 0 {
    base.unsafe_substring(start=0, end=last_dot)
  } else {
    base
  }
}

///|
fn with_3mf_suffix(path : String) -> String {
  let mut last_dot = -1
  let mut i = 0
  for ch in path {
    if ch == '.' {
      last_dot = i
    }
    i = i + 1
  }
  if last_dot > 0 {
    path.unsafe_substring(start=0, end=last_dot) + ".3mf"
  } else {
    path + ".3mf"
  }
}

///|
fn uf_find(parent : Array[Int32], start : Int32) -> Int32 {
  let mut x = start
  while parent[x] != x {
    parent[x] = parent[parent[x]]
    x = parent[x]
  }
  x
}

///|
/// Extract the quoted value of a `key = "value"` line, as used by `moon.mod`
/// (`version = "..."`) and `version.mbt` (`let version = "..."`).
fn extract_quoted_field(line : String, key : String) -> String? {
  let trimmed = line.trim().to_owned()
  if !trimmed.has_prefix(key) {
    return None
  }
  let rest = trimmed
    .unsafe_substring(start=key.length(), end=trimmed.length())
    .trim_start()
    .to_owned()
  if !rest.has_prefix("=") {
    return None
  }
  let val = rest
    .unsafe_substring(start=1, end=rest.length())
    .trim_start()
    .to_owned()
  if !val.has_prefix("\"") {
    return None
  }
  let inner = val.unsafe_substring(start=1, end=val.length())
  match inner.find("\"") {
    Some(idx) => Some(inner.unsafe_substring(start=0, end=idx))
    None => None
  }
}

///|
async fn read_text_file(path : String) -> String? {
  let data = @fs.read_file(path) catch { _ => return None }
  let text = data.text() catch { _ => return None }
  Some(text)
}

///|
/// Resolve the MoonBit module name and library version of `repo_dir`.
/// `moon.mod` supplies both, and `version.mbt` (when present) supplies the
/// version that `get_version()` returns. Missing or unreadable files leave the
/// corresponding value empty, so the caller can fall back to unversioned
/// metadata.
async fn read_repo_identity(repo_dir : String) -> (String, String) {
  let mut name = ""
  let mut version = ""
  match read_text_file(repo_dir + "/moon.mod") {
    Some(text) =>
      for line in text.split("\n") {
        let owned = line.to_owned()
        match extract_quoted_field(owned, "name") {
          Some(v) => name = v
          None => ()
        }
        match extract_quoted_field(owned, "version") {
          Some(v) => version = v
          None => ()
        }
      }
    None => ()
  }
  match read_text_file(repo_dir + "/version.mbt") {
    Some(text) =>
      for line in text.split("\n") {
        match extract_quoted_field(line.to_owned(), "let version") {
          Some(v) => version = v
          None => ()
        }
      }
    None => ()
  }
  (name, version)
}

///|
fn stl_bytes_to_3mf_xml(
  raw : Bytes,
  model_name : String,
  deflection : String,
  command_str : String,
  library_name : String,
  library_version : String,
) -> (String, Int32) raise Failure {
  if raw.length() < 84 {
    fail("STL file too short (\{raw.length()} bytes)")
  }
  let tri_count = read_u32_le(raw, 80).reinterpret_as_int()
  let expected = 84 + tri_count * 50
  if raw.length() < expected {
    fail(
      "Truncated binary STL: expected \{expected} bytes, got \{raw.length()}",
    )
  }

  let vert_index : Map[(Int64, Int64, Int64), Int32] = Map(
    [],
    capacity=tri_count / 2 + 16,
  )
  let verts_x : Array[Int64] = Array(capacity=tri_count / 2 + 16)
  let verts_y : Array[Int64] = Array(capacity=tri_count / 2 + 16)
  let verts_z : Array[Int64] = Array(capacity=tri_count / 2 + 16)
  let tri_v1 : Array[Int32] = Array(capacity=tri_count)
  let tri_v2 : Array[Int32] = Array(capacity=tri_count)
  let tri_v3 : Array[Int32] = Array(capacity=tri_count)

  let mut off = 84
  for _ in 0..<tri_count {
    let v_off = off + 12
    off = off + 50
    let qx0 = quantize_5(read_f32_le(raw, v_off))
    let qy0 = quantize_5(read_f32_le(raw, v_off + 4))
    let qz0 = quantize_5(read_f32_le(raw, v_off + 8))
    let k0 = (qx0, qy0, qz0)
    let i0 = match vert_index.get(k0) {
      Some(idx) => idx
      None => {
        let idx = verts_x.length()
        vert_index.set(k0, idx)
        verts_x.push(qx0)
        verts_y.push(qy0)
        verts_z.push(qz0)
        idx
      }
    }
    let qx1 = quantize_5(read_f32_le(raw, v_off + 12))
    let qy1 = quantize_5(read_f32_le(raw, v_off + 16))
    let qz1 = quantize_5(read_f32_le(raw, v_off + 20))
    let k1 = (qx1, qy1, qz1)
    let i1 = match vert_index.get(k1) {
      Some(idx) => idx
      None => {
        let idx = verts_x.length()
        vert_index.set(k1, idx)
        verts_x.push(qx1)
        verts_y.push(qy1)
        verts_z.push(qz1)
        idx
      }
    }
    let qx2 = quantize_5(read_f32_le(raw, v_off + 24))
    let qy2 = quantize_5(read_f32_le(raw, v_off + 28))
    let qz2 = quantize_5(read_f32_le(raw, v_off + 32))
    let k2 = (qx2, qy2, qz2)
    let i2 = match vert_index.get(k2) {
      Some(idx) => idx
      None => {
        let idx = verts_x.length()
        vert_index.set(k2, idx)
        verts_x.push(qx2)
        verts_y.push(qy2)
        verts_z.push(qz2)
        idx
      }
    }
    if i0 != i1 && i1 != i2 && i2 != i0 {
      tri_v1.push(i0)
      tri_v2.push(i1)
      tri_v3.push(i2)
    }
  }

  let n_verts = verts_x.length()
  let n_tris = tri_v1.length()

  // Union-Find to separate disconnected shells (e.g. sun/planets/ring)
  let parent : Array[Int32] = Array::makei(n_verts, fn(i) { i })
  for t in 0..<n_tris {
    let r1 = uf_find(parent, tri_v1[t])
    let r2 = uf_find(parent, tri_v2[t])
    let r3 = uf_find(parent, tri_v3[t])
    if r1 != r2 {
      parent[r2] = r1
    }
    if r1 != r3 {
      parent[r3] = r1
    }
  }

  let shells_map : Map[Int32, Array[Int32]] = Map([])
  for t in 0..<n_tris {
    let r = uf_find(parent, tri_v1[t])
    match shells_map.get(r) {
      Some(arr) => arr.push(t)
      None => shells_map.set(r, [t])
    }
  }
  let raw_shells : Array[Array[Int32]] = []
  shells_map.each(fn(_, arr) { raw_shells.push(arr) })
  // Merge enclosed negative-volume void shells (e.g. `BREP_WITH_VOIDS` internal
  // FDM micro-fissure channels) back into their enclosing positive-volume solid
  // shell. If emitted as separate `<object>` elements, slicers treat them as
  // positive solids and erase the internal voids!
  let pos_shells : Array[Array[Int32]] = []
  let pos_vols : Array[Double] = []
  let pos_bb : Array[(Int64, Int64, Int64, Int64, Int64, Int64)] = []
  let neg_shells : Array[Array[Int32]] = []
  let neg_bb : Array[(Int64, Int64, Int64, Int64, Int64, Int64)] = []
  for arr in raw_shells {
    let mut vol6 = 0.0
    let mut x0 : Int64 = 9223372036854775807L
    let mut x1 : Int64 = -9223372036854775807L
    let mut y0 : Int64 = 9223372036854775807L
    let mut y1 : Int64 = -9223372036854775807L
    let mut z0 : Int64 = 9223372036854775807L
    let mut z1 : Int64 = -9223372036854775807L
    for t in arr {
      let a = tri_v1[t]
      let b = tri_v2[t]
      let c = tri_v3[t]
      let ax = verts_x[a].to_double()
      let ay = verts_y[a].to_double()
      let az = verts_z[a].to_double()
      let bx = verts_x[b].to_double()
      let by = verts_y[b].to_double()
      let bz = verts_z[b].to_double()
      let cx = verts_x[c].to_double()
      let cy = verts_y[c].to_double()
      let cz = verts_z[c].to_double()
      vol6 = vol6 +
        ax * (by * cz - bz * cy) +
        ay * (bz * cx - bx * cz) +
        az * (bx * cy - by * cx)
      for v in [a, b, c] {
        if verts_x[v] < x0 {
          x0 = verts_x[v]
        }
        if verts_x[v] > x1 {
          x1 = verts_x[v]
        }
        if verts_y[v] < y0 {
          y0 = verts_y[v]
        }
        if verts_y[v] > y1 {
          y1 = verts_y[v]
        }
        if verts_z[v] < z0 {
          z0 = verts_z[v]
        }
        if verts_z[v] > z1 {
          z1 = verts_z[v]
        }
      }
    }
    if vol6 < 0.0 {
      neg_shells.push(arr)
      neg_bb.push((x0, x1, y0, y1, z0, z1))
    } else {
      pos_shells.push(arr)
      pos_vols.push(vol6)
      pos_bb.push((x0, x1, y0, y1, z0, z1))
    }
  }
  let shells : Array[Array[Int32]] = if pos_shells.is_empty() {
    raw_shells
  } else {
    for ni in 0..<neg_shells.length() {
      let (nx0, nx1, ny0, ny1, nz0, nz1) = neg_bb[ni]
      let mut best = -1
      let mut best_vol = 1.0e300
      for pi in 0..<pos_shells.length() {
        let (px0, px1, py0, py1, pz0, pz1) = pos_bb[pi]
        if nx0 >= px0 - 2L &&
          nx1 <= px1 + 2L &&
          ny0 >= py0 - 2L &&
          ny1 <= py1 + 2L &&
          nz0 >= pz0 - 2L &&
          nz1 <= pz1 + 2L &&
          pos_vols[pi] < best_vol {
          best = pi
          best_vol = pos_vols[pi]
        }
      }
      if best < 0 {
        // Fallback: attach to largest positive shell
        let mut max_v = -1.0
        for pi in 0..<pos_shells.length() {
          if pos_vols[pi] > max_v {
            max_v = pos_vols[pi]
            best = pi
          }
        }
      }
      if best >= 0 {
        for t in neg_shells[ni] {
          pos_shells[best].push(t)
        }
      }
    }
    pos_shells
  }
  shells.sort_by(fn(a, b) { b.length().compare(a.length()) })

  let sb = StringBuilder(capacity=n_tris * 64 + n_verts * 56)
  sb.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
  sb.write_string(
    "<model unit=\"millimeter\" xml:lang=\"en-US\" xmlns=\"\{MODEL_NS}\">\n",
  )
  sb.write_string(
    "  <metadata name=\"Title\">\{xml_escape(model_name)}</metadata>\n",
  )
  let library_label = if library_name != "" && library_version != "" {
    "\{library_name} \{library_version} / step-to-3mf"
  } else {
    "gmlewis/cad step-to-3mf"
  }
  sb.write_string(
    "  <metadata name=\"Application\">\{xml_escape(library_label)} (MoonBit + OCCT deflection=\{deflection}mm)</metadata>\n",
  )
  if library_version != "" {
    sb.write_string(
      "  <metadata name=\"MoonBit:Version\">\{xml_escape(library_version)}</metadata>\n",
    )
  }
  if command_str != "" {
    sb.write_string(
      "  <metadata name=\"Description\">\{xml_escape(command_str)}</metadata>\n",
    )
  }
  sb.write_string("  <resources>\n")

  if shells.length() <= 1 {
    sb.write_string(
      "    <object id=\"1\" type=\"model\" name=\"\{xml_escape(model_name)}\">\n",
    )
    sb.write_string("      <mesh>\n        <vertices>\n")
    for v in 0..<n_verts {
      sb.write_string("          <vertex x=\"")
      sb.write_string(fmt_quantized(verts_x[v]))
      sb.write_string("\" y=\"")
      sb.write_string(fmt_quantized(verts_y[v]))
      sb.write_string("\" z=\"")
      sb.write_string(fmt_quantized(verts_z[v]))
      sb.write_string("\"/>\n")
    }
    sb.write_string("        </vertices>\n        <triangles>\n")
    for t in 0..<n_tris {
      sb.write_string("          <triangle v1=\"")
      sb.write_string(tri_v1[t].to_string())
      sb.write_string("\" v2=\"")
      sb.write_string(tri_v2[t].to_string())
      sb.write_string("\" v3=\"")
      sb.write_string(tri_v3[t].to_string())
      sb.write_string("\"/>\n")
    }
    sb.write_string(
      "        </triangles>\n      </mesh>\n    </object>\n  </resources>\n  <build>\n    <item objectid=\"1\"/>\n  </build>\n</model>\n",
    )
  } else {
    // Reusable global->local vertex map stamped by shell id (O(1), zero Map overhead!)
    let local_id : Array[Int32] = Array::make(n_verts, -1)
    let stamp : Array[Int32] = Array::make(n_verts, -1)
    for s_idx in 0..<shells.length() {
      let oid = s_idx + 1
      let shell_tris = shells[s_idx]
      let local_verts : Array[Int32] = Array(
        capacity=shell_tris.length() / 2 + 8,
      )
      let lt1 : Array[Int32] = Array(capacity=shell_tris.length())
      let lt2 : Array[Int32] = Array(capacity=shell_tris.length())
      let lt3 : Array[Int32] = Array(capacity=shell_tris.length())
      for t in shell_tris {
        let a = tri_v1[t]
        let la = if stamp[a] == s_idx {
          local_id[a]
        } else {
          let id = local_verts.length()
          stamp[a] = s_idx
          local_id[a] = id
          local_verts.push(a)
          id
        }
        let b = tri_v2[t]
        let lb = if stamp[b] == s_idx {
          local_id[b]
        } else {
          let id = local_verts.length()
          stamp[b] = s_idx
          local_id[b] = id
          local_verts.push(b)
          id
        }
        let c = tri_v3[t]
        let lc = if stamp[c] == s_idx {
          local_id[c]
        } else {
          let id = local_verts.length()
          stamp[c] = s_idx
          local_id[c] = id
          local_verts.push(c)
          id
        }
        lt1.push(la)
        lt2.push(lb)
        lt3.push(lc)
      }
      sb.write_string(
        "    <object id=\"\{oid}\" type=\"model\" name=\"\{xml_escape(model_name)}_part_\{oid}\">\n",
      )
      sb.write_string("      <mesh>\n        <vertices>\n")
      for gv in local_verts {
        sb.write_string("          <vertex x=\"")
        sb.write_string(fmt_quantized(verts_x[gv]))
        sb.write_string("\" y=\"")
        sb.write_string(fmt_quantized(verts_y[gv]))
        sb.write_string("\" z=\"")
        sb.write_string(fmt_quantized(verts_z[gv]))
        sb.write_string("\"/>\n")
      }
      sb.write_string("        </vertices>\n        <triangles>\n")
      for k in 0..<lt1.length() {
        sb.write_string("          <triangle v1=\"")
        sb.write_string(lt1[k].to_string())
        sb.write_string("\" v2=\"")
        sb.write_string(lt2[k].to_string())
        sb.write_string("\" v3=\"")
        sb.write_string(lt3[k].to_string())
        sb.write_string("\"/>\n")
      }
      sb.write_string("        </triangles>\n      </mesh>\n    </object>\n")
    }
    let asm_id = shells.length() + 1
    sb.write_string(
      "    <object id=\"\{asm_id}\" type=\"model\" name=\"\{xml_escape(model_name)}\">\n",
    )
    sb.write_string("      <components>\n")
    for s_idx in 0..<shells.length() {
      let oid = s_idx + 1
      sb.write_string("        <component objectid=\"\{oid}\"/>\n")
    }
    sb.write_string(
      "      </components>\n    </object>\n  </resources>\n  <build>\n    <item objectid=\"\{asm_id}\"/>\n  </build>\n</model>\n",
    )
  }

  (sb.to_string(), n_tris)
}

///|
async fn find_occt() -> String? {
  for cand in ["occt-draw", "DRAWEXE"] {
    let (code, stdout) = @process.collect_stdout("which", [cand]) catch {
      _ => continue
    }
    if code == 0 {
      let text = stdout.text() catch { _ => "" }
      let trimmed = text.trim().to_owned()
      if trimmed != "" {
        return Some(trimmed)
      }
    }
  }
  None
}

///|
async fn resolve_abs_path(p : String) -> String {
  if p.has_prefix("/") {
    return p
  }
  let (code, stdout) = @process.collect_stdout("pwd", []) catch {
    _ => return p
  }
  if code == 0 {
    let cwd = (stdout.text() catch { _ => "" }).trim().to_owned()
    if cwd != "" {
      return cwd + "/" + p
    }
  }
  p
}

///|
async fn main {
  let args = @env.args()
  let mut deflection = "0.05"
  let mut command_str = ""
  let mut repo_dir = ""
  let positional : Array[String] = []
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--deflection" && i < args.length() {
      deflection = args[i]
      i = i + 1
    } else if arg == "--command" && i < args.length() {
      command_str = args[i]
      i = i + 1
    } else if arg == "--repo-dir" && i < args.length() {
      repo_dir = args[i]
      i = i + 1
    } else if arg.has_prefix("-") {
      println("error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      positional.push(arg)
    }
  }
  if positional.length() < 1 || positional.length() > 2 {
    usage()
    @env.exit(2)
    return
  }

  let step_path = resolve_abs_path(positional[0])
  let out_path = if positional.length() == 2 {
    resolve_abs_path(positional[1])
  } else {
    with_3mf_suffix(step_path)
  }
  let model_name = path_stem(out_path)

  let occt = match find_occt() {
    Some(bin) => bin
    None => {
      println("error: neither occt-draw nor DRAWEXE found on PATH")
      @env.exit(1)
      return
    }
  }

  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/mbt-step-to-3mf-XXXXXX",
  ]) catch {
    err => {
      println("error: mktemp failed: \{err}")
      @env.exit(1)
      return
    }
  }
  if mk_code != 0 {
    println("error: mktemp failed")
    @env.exit(1)
    return
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let stl_path = tmp_dir + "/mesh.stl"
  let stage_dir = tmp_dir + "/pkg"

  // 0. If the input STEP contains CSG BOOLEAN_RESULT nodes, evaluate them
  //    locally with the linked SolidCore kernel into a flat B-Rep STEP before
  //    OCCT tessellation (OCCT's testreadstep ignores CSG_SOLID /
  //    BOOLEAN_RESULT trees directly).
  let step_text = @fs.read_file(step_path).text() catch { _ => "" }
  let mesh_step_path = if step_text.contains("BOOLEAN_RESULT(") {
    let eval_path = tmp_dir + "/evaluated.step"
    match @solidcore.eval_csg_step_native(step_text) {
      Ok(flat) =>
        @fs.write_file(
          eval_path,
          @encoding/utf8.encode(flat),
          permission=0o644,
          create_mode=@fs.CreateMode::CreateOrTruncate,
        ) catch {
          err => {
            println("error: cannot write evaluated STEP: \{err}")
            @env.exit(1)
            return
          }
        }
      Err(msg) => {
        println("error: SolidCore CSG evaluation failed: \{msg}")
        @env.exit(1)
        return
      }
    }
    eval_path
  } else {
    step_path
  }

  // 1. Tessellate STEP -> binary STL via OCCT DRAWEXE (piped on stdin!)
  let tcl = "pload ALL\ntestreadstep \"\{mesh_step_path}\" a\nincmesh a \{deflection} -parallel\nwritestl a \"\{stl_path}\"\nexit\n"
  let (r_in, w_in) = @process.write_to_process() catch {
    err => {
      println("error: pipe failed: \{err}")
      @env.exit(1)
      return
    }
  }
  let _ = w_in.write(tcl) catch { _ => () }
  w_in.close()
  let occt_code = @process.run(
    occt,
    ["-b"],
    extra_env=Map([("TK_SILENCE_DEPRECATION", "1")]),
    stdin=r_in,
  ) catch {
    err => {
      println("error: OCCT failed: \{err}")
      @env.exit(1)
      return
    }
  }
  if occt_code != 0 || !@fs.exists(stl_path) {
    println("error: OCCT tessellation failed (exit \{occt_code})")
    @env.exit(1)
    return
  }

  // 2. Native MoonBit binary STL -> 3D/3dmodel.model XML
  let stl_data = @fs.read_file(stl_path) catch {
    err => {
      println("error: cannot read STL: \{err}")
      @env.exit(1)
      return
    }
  }
  let (library_name, library_version) = if repo_dir != "" {
    read_repo_identity(resolve_abs_path(repo_dir))
  } else {
    ("", "")
  }
  let (model_xml, _n_tris) = stl_bytes_to_3mf_xml(
    stl_data.binary(),
    model_name,
    deflection,
    command_str,
    library_name,
    library_version,
  ) catch {
    err => {
      println("error: STL conversion failed: \{err}")
      @env.exit(1)
      return
    }
  }

  // 3. Stage 3MF archive files and compress with zip -1
  let _ = @process.run("mkdir", [
    "-p",
    stage_dir + "/_rels",
    stage_dir + "/3D",
    stage_dir + "/Metadata",
  ]) catch {
    _ => 1
  }
  let content_types = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Types xmlns=\"\{TYPES_NS}\">\n  <Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>\n  <Default Extension=\"model\" ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/>\n  <Default Extension=\"json\" ContentType=\"application/json\"/>\n</Types>\n"
  let rels = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Relationships xmlns=\"\{RELS_NS}\">\n  <Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>\n</Relationships>\n"
  let prov_version = if library_version != "" {
    library_version
  } else {
    "unknown"
  }
  let prov_json = "{\n  \"schema_version\": 1,\n  \"source_step\": \"\{json_escape(step_path)}\",\n  \"version\": \"\{json_escape(prov_version)}\",\n  \"command\": \"\{json_escape(command_str)}\",\n  \"mesh_export\": {\n    \"tool\": \"moonbit+occt (deflection=\{deflection}mm)\",\n    \"quality\": \"deflection=\{deflection}mm\",\n    \"lay_on_print_faces\": false\n  }\n}\n"

  @fs.write_file(stage_dir + "/[Content_Types].xml", content_types) catch {
    _ => ()
  }
  @fs.write_file(stage_dir + "/_rels/.rels", rels) catch {
    _ => ()
  }
  @fs.write_file(stage_dir + "/3D/3dmodel.model", model_xml) catch {
    _ => ()
  }
  @fs.write_file(stage_dir + "/Metadata/provenance.json", prov_json) catch {
    _ => ()
  }

  let _ = @process.run("rm", ["-f", out_path]) catch { _ => 0 }
  let zip_code = @process.run(
    "zip",
    ["-1", "-q", "-r", out_path, "."],
    cwd=stage_dir,
  ) catch {
    err => {
      println("error: zip failed: \{err}")
      @env.exit(1)
      return
    }
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  if zip_code != 0 {
    println("error: zip exited with \{zip_code}")
    @env.exit(1)
    return
  }
}
