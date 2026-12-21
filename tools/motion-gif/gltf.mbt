///|
/// Pure-MoonBit glTF 2.0 (`.gltf` + uncompressed `.glb`) loader.

///|
priv struct MaterialInfo {
  r : Double
  g : Double
  b : Double
  roughness : Double
  metalness : Double
}

///|
priv struct ScenePart {
  name : String
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  indices : FixedArray[Int32]
  color_r : Double
  color_g : Double
  color_b : Double
  roughness : Double
  metalness : Double
  bbox : BBox3
}

///|
priv struct Scene {
  parts : Array[ScenePart]
}

///|
fn json_get(obj : @json.Json, key : String) -> @json.Json? {
  match obj {
    @json.Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn json_str(obj : @json.Json, key : String, fallback : String) -> String {
  match json_get(obj, key) {
    Some(@json.Json::String(s)) => s
    _ => fallback
  }
}

///|
fn json_num(obj : @json.Json, key : String, fallback : Double) -> Double {
  match json_get(obj, key) {
    Some(@json.Json::Number(v, ..)) => v
    _ => fallback
  }
}

///|
fn json_int(obj : @json.Json, key : String, fallback : Int32) -> Int32 {
  match json_get(obj, key) {
    Some(@json.Json::Number(v, ..)) => v.to_int()
    _ => fallback
  }
}

///|
fn json_bool(obj : @json.Json, key : String, fallback : Bool) -> Bool {
  match json_get(obj, key) {
    Some(@json.Json::True) => true
    Some(@json.Json::False) => false
    _ => fallback
  }
}

///|
fn json_array(obj : @json.Json, key : String) -> Array[@json.Json] {
  match json_get(obj, key) {
    Some(@json.Json::Array(arr)) => arr
    _ => []
  }
}

///|
fn json_num_array(arr : Array[@json.Json]) -> Array[Double] {
  let out : Array[Double] = []
  for item in arr {
    match item {
      @json.Json::Number(v, ..) => out.push(v)
      _ => ()
    }
  }
  out
}

///|
fn b64_val(code : Int32) -> Int32 {
  if code >= 65 && code <= 90 {
    code - 65
  } else if code >= 97 && code <= 122 {
    code - 97 + 26
  } else if code >= 48 && code <= 57 {
    code - 48 + 52
  } else if code == 43 {
    62
  } else if code == 47 {
    63
  } else {
    -1
  }
}

///|
fn decode_base64(input : String) -> Result[Bytes, String] {
  let out : Array[Byte] = []
  let buf : FixedArray[Int32] = FixedArray::make(4, 0)
  let mut count = 0
  let mut pad = 0

  //
  for ch in input {
    let code = ch.to_int()
    if code == 32 || code == 9 || code == 10 || code == 13 {
      continue
    }
    if code == 61 {
      buf[count] = 0
      count += 1
      pad += 1
    } else {
      let v = b64_val(code)
      if v < 0 {
        return Err("invalid base64 character code \{code}")
      }
      buf[count] = v
      count += 1
    }
    if count == 4 {
      let triple = (buf[0] << 18) | (buf[1] << 12) | (buf[2] << 6) | buf[3]
      out.push(((triple >> 16) & 0xff).to_byte())
      if pad < 2 {
        out.push(((triple >> 8) & 0xff).to_byte())
      }
      if pad < 1 {
        out.push((triple & 0xff).to_byte())
      }
      count = 0
      pad = 0
    }
  }

  //
  if count == 2 {
    let triple = (buf[0] << 18) | (buf[1] << 12)
    out.push(((triple >> 16) & 0xff).to_byte())
  } else if count == 3 {
    let triple = (buf[0] << 18) | (buf[1] << 12) | (buf[2] << 6)
    out.push(((triple >> 16) & 0xff).to_byte())
    out.push(((triple >> 8) & 0xff).to_byte())
  } else if count != 0 {
    return Err("truncated base64 payload")
  }
  Ok(Bytes::from_array(out))
}

///|
fn read_u16_le(bytes : Bytes, offset : Int32) -> Int32 {
  let b0 = bytes[offset].to_int()
  let b1 = bytes[offset + 1].to_int()
  b0 | (b1 << 8)
}

///|
fn read_u32_le(bytes : Bytes, offset : Int32) -> UInt32 {
  let b0 = bytes[offset].to_uint()
  let b1 = bytes[offset + 1].to_uint()
  let b2 = bytes[offset + 2].to_uint()
  let b3 = bytes[offset + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_f32_le(bytes : Bytes, offset : Int32) -> Double {
  Float::reinterpret_from_uint(read_u32_le(bytes, offset)).to_double()
}

///|
fn rgb_to_hsl(r : Double, g : Double, b : Double) -> (Double, Double, Double) {
  let mx = max_d(r, max_d(g, b))
  let mn = min_d(r, min_d(g, b))
  let l = (mx + mn) * 0.5
  let d = mx - mn
  if d <= 1.0e-10 {
    return (0.0, 0.0, l)
  }
  let s = if l > 0.5 { d / (2.0 - mx - mn) } else { d / (mx + mn) }
  let mut h = if mx == r {
    (g - b) / d + (if g < b { 6.0 } else { 0.0 })
  } else if mx == g {
    (b - r) / d + 2.0
  } else {
    (r - g) / d + 4.0
  }
  h = h / 6.0
  (h, s, l)
}

///|
fn hue_to_rgb(p : Double, q : Double, t_in : Double) -> Double {
  let mut t = t_in
  if t < 0.0 {
    t += 1.0
  }
  if t > 1.0 {
    t -= 1.0
  }
  if t < 1.0 / 6.0 {
    return p + (q - p) * 6.0 * t
  }
  if t < 0.5 {
    return q
  }
  if t < 2.0 / 3.0 {
    return p + (q - p) * (2.0 / 3.0 - t) * 6.0
  }
  p
}

///|
fn hsl_to_rgb(h : Double, s : Double, l : Double) -> (Double, Double, Double) {
  if s <= 1.0e-10 {
    return (l, l, l)
  }
  let q = if l < 0.5 { l * (1.0 + s) } else { l + s - l * s }
  let p = 2.0 * l - q
  (
    hue_to_rgb(p, q, h + 1.0 / 3.0),
    hue_to_rgb(p, q, h),
    hue_to_rgb(p, q, h - 1.0 / 3.0),
  )
}

///|
/// Lift pitch-black plastic/CF-nylon materials slightly so contours read clearly
/// (matching `viewer.js`).
fn enhance_material(
  r_in : Double,
  g_in : Double,
  b_in : Double,
  roughness_in : Double,
  metalness_in : Double,
) -> MaterialInfo {
  let (h, s, l) = rgb_to_hsl(
    clamp_d(r_in, 0.0, 1.0),
    clamp_d(g_in, 0.0, 1.0),
    clamp_d(b_in, 0.0, 1.0),
  )
  let (r, g, b) = if l < 0.08 {
    hsl_to_rgb(h, min_d(s, 0.15), 0.14)
  } else {
    (clamp_d(r_in, 0.0, 1.0), clamp_d(g_in, 0.0, 1.0), clamp_d(b_in, 0.0, 1.0))
  }
  let roughness = if roughness_in > 0.7 { 0.52 } else { roughness_in }
  let metalness = if metalness_in == 0.0 { 0.12 } else { metalness_in }
  { r, g, b, roughness, metalness, }
}

///|
fn default_material() -> MaterialInfo {
  enhance_material(0.72, 0.76, 0.82, 0.5, 0.15)
}

///|
fn path_dirname(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i += 1
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    path[:last_slash].to_owned()
  }
}

///|
fn path_join(dir : String, rel : String) -> String {
  if rel.has_prefix("/") {
    rel
  } else if dir == "" || dir == "." {
    rel
  } else if dir.has_suffix("/") {
    dir + rel
  } else {
    dir + "/" + rel
  }
}

///|
fn find_substring(haystack : String, needle : String) -> Int32 {
  let h_chars = haystack.to_array()
  let n_chars = needle.to_array()
  let h_len = h_chars.length()
  let n_len = n_chars.length()
  if n_len == 0 {
    return 0
  }
  if n_len > h_len {
    return -1
  }
  for i in 0..<(h_len - n_len + 1) {
    let mut matched = true
    for j in 0..<n_len {
      if h_chars[i + j] != n_chars[j] {
        matched = false
        break
      }
    }
    if matched {
      return i
    }
  }
  -1
}

///|
fn check_draco_extension(root : @json.Json) -> String? {
  let draco = "KHR_draco_mesh_compression"
  for key in ["extensionsRequired", "extensionsUsed"] {
    for item in json_array(root, key) {
      match item {
        @json.Json::String(s) =>
          if s == draco {
            return Some(
              "glTF uses KHR_draco_mesh_compression which is not supported; pass an uncompressed glTF with --gltf <uncompressed.gltf>",
            )
          }
        _ => ()
      }
    }
  }
  for mesh in json_array(root, "meshes") {
    for prim in json_array(mesh, "primitives") {
      match json_get(prim, "extensions") {
        Some(ext) =>
          match json_get(ext, draco) {
            Some(_) =>
              return Some(
                "glTF primitive uses KHR_draco_mesh_compression which is not supported; pass an uncompressed glTF with --gltf <uncompressed.gltf>",
              )
            None => ()
          }
        None => ()
      }
    }
  }
  None
}

///|
fn parse_gltf_materials(root : @json.Json) -> Array[MaterialInfo] {
  let mats : Array[MaterialInfo] = []
  for mat in json_array(root, "materials") {
    let mut r = 0.72
    let mut g = 0.76
    let mut b = 0.82
    let mut rough = 0.5
    let mut metal = 0.15
    match json_get(mat, "pbrMetallicRoughness") {
      Some(pbr) => {
        let bcf = json_num_array(json_array(pbr, "baseColorFactor"))
        if bcf.length() >= 3 {
          r = bcf[0]
          g = bcf[1]
          b = bcf[2]
        }
        rough = json_num(pbr, "roughnessFactor", rough)
        metal = json_num(pbr, "metallicFactor", metal)
      }
      None => ()
    }
    mats.push(enhance_material(r, g, b, rough, metal))
  }
  mats
}

///|
priv struct BufferViewInfo {
  buffer : Int32
  byte_offset : Int32
  byte_stride : Int32
}

///|
priv struct AccessorInfo {
  buffer_view : Int32
  byte_offset : Int32
  component_type : Int32
  count : Int32
}

///|
fn parse_buffer_views(root : @json.Json) -> Array[BufferViewInfo] {
  let out : Array[BufferViewInfo] = []
  for bv in json_array(root, "bufferViews") {
    out.push({
      buffer: json_int(bv, "buffer", 0),
      byte_offset: json_int(bv, "byteOffset", 0),
      byte_stride: json_int(bv, "byteStride", 0),
    })
  }
  out
}

///|
fn parse_accessors(root : @json.Json) -> Array[AccessorInfo] {
  let out : Array[AccessorInfo] = []
  for acc in json_array(root, "accessors") {
    out.push({
      buffer_view: json_int(acc, "bufferView", -1),
      byte_offset: json_int(acc, "byteOffset", 0),
      component_type: json_int(acc, "componentType", 5126),
      count: json_int(acc, "count", 0),
    })
  }
  out
}

///|
fn read_vec3_accessor(
  acc_idx : Int32,
  accessors : Array[AccessorInfo],
  views : Array[BufferViewInfo],
  buffers : Array[Bytes],
) -> Result[FixedArray[Double], String] {
  if acc_idx < 0 || acc_idx >= accessors.length() {
    return Err("accessor index \{acc_idx} out of range")
  }
  let acc = accessors[acc_idx]
  if acc.buffer_view < 0 || acc.buffer_view >= views.length() {
    return Err("bufferView index \{acc.buffer_view} out of range")
  }
  let bv = views[acc.buffer_view]
  if bv.buffer < 0 || bv.buffer >= buffers.length() {
    return Err("buffer index \{bv.buffer} out of range")
  }
  if acc.component_type != 5126 {
    return Err(
      "unsupported VEC3 componentType \{acc.component_type} (expected float32 5126)",
    )
  }

  //
  let buf = buffers[bv.buffer]
  let stride = if bv.byte_stride > 0 { bv.byte_stride } else { 12 }
  let base = bv.byte_offset + acc.byte_offset
  let out : FixedArray[Double] = FixedArray::make(acc.count * 3, 0.0)
  for i in 0..<acc.count {
    let off = base + i * stride
    if off + 12 > buf.length() {
      return Err("VEC3 accessor read past buffer end")
    }
    out[i * 3] = read_f32_le(buf, off)
    out[i * 3 + 1] = read_f32_le(buf, off + 4)
    out[i * 3 + 2] = read_f32_le(buf, off + 8)
  }
  Ok(out)
}

///|
fn read_index_accessor(
  acc_idx : Int32,
  accessors : Array[AccessorInfo],
  views : Array[BufferViewInfo],
  buffers : Array[Bytes],
) -> Result[FixedArray[Int32], String] {
  if acc_idx < 0 || acc_idx >= accessors.length() {
    return Err("index accessor \{acc_idx} out of range")
  }
  let acc = accessors[acc_idx]
  if acc.buffer_view < 0 || acc.buffer_view >= views.length() {
    return Err("index bufferView \{acc.buffer_view} out of range")
  }
  let bv = views[acc.buffer_view]
  if bv.buffer < 0 || bv.buffer >= buffers.length() {
    return Err("index buffer \{bv.buffer} out of range")
  }

  //
  let buf = buffers[bv.buffer]
  let elem_size = match acc.component_type {
    5121 => 1
    5123 => 2
    5125 => 4
    _ => return Err("unsupported index componentType \{acc.component_type}")
  }
  let stride = if bv.byte_stride > 0 { bv.byte_stride } else { elem_size }
  let base = bv.byte_offset + acc.byte_offset
  let out : FixedArray[Int32] = FixedArray::make(acc.count, 0)
  for i in 0..<acc.count {
    let off = base + i * stride
    if off + elem_size > buf.length() {
      return Err("index accessor read past buffer end")
    }
    out[i] = match acc.component_type {
      5121 => buf[off].to_int()
      5123 => read_u16_le(buf, off)
      5125 => read_u32_le(buf, off).reinterpret_as_int()
      _ => 0
    }
  }
  Ok(out)
}

///|
fn node_local_matrix(node : @json.Json) -> Mat4 {
  let mat_vals = json_num_array(json_array(node, "matrix"))
  if mat_vals.length() >= 16 {
    let m : FixedArray[Double] = FixedArray::make(16, 0.0)
    for i in 0..<16 {
      m[i] = mat_vals[i]
    }
    return { m, }
  }

  //
  let tv = json_num_array(json_array(node, "translation"))
  let t = if tv.length() >= 3 {
    Vec3::new(tv[0], tv[1], tv[2])
  } else {
    Vec3::zero()
  }
  let rv = json_num_array(json_array(node, "rotation"))
  let q = if rv.length() >= 4 {
    Quat::new(rv[0], rv[1], rv[2], rv[3])
  } else {
    Quat::identity()
  }
  let sv = json_num_array(json_array(node, "scale"))
  let s = if sv.length() >= 3 {
    Vec3::new(sv[0], sv[1], sv[2])
  } else {
    Vec3::new(1.0, 1.0, 1.0)
  }
  Mat4::from_trs(t, q, s)
}

///|
fn build_part_from_primitive(
  part_name : String,
  prim : @json.Json,
  world_mat : Mat4,
  accessors : Array[AccessorInfo],
  views : Array[BufferViewInfo],
  buffers : Array[Bytes],
  materials : Array[MaterialInfo],
) -> Result[ScenePart?, String] {
  // Only triangles (mode 4, the glTF default) are rasterized.
  let mode = json_int(prim, "mode", 4)
  if mode != 4 {
    return Ok(None)
  }
  let attrs = match json_get(prim, "attributes") {
    Some(a) => a
    None => return Ok(None)
  }
  let pos_acc = json_int(attrs, "POSITION", -1)
  if pos_acc < 0 {
    return Ok(None)
  }
  let raw_pos = match read_vec3_accessor(pos_acc, accessors, views, buffers) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let num_verts = raw_pos.length() / 3
  if num_verts == 0 {
    return Ok(None)
  }

  //
  let raw_idx = match json_get(prim, "indices") {
    Some(@json.Json::Number(idx_f, ..)) =>
      match read_index_accessor(idx_f.to_int(), accessors, views, buffers) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    _ => {
      let seq : FixedArray[Int32] = FixedArray::make(num_verts, 0)
      for i in 0..<num_verts {
        seq[i] = i
      }
      seq
    }
  }
  let num_tris = raw_idx.length() / 3
  if num_tris == 0 {
    return Ok(None)
  }

  //
  let mat_idx = json_int(prim, "material", -1)
  let mat = if mat_idx >= 0 && mat_idx < materials.length() {
    materials[mat_idx]
  } else {
    default_material()
  }

  //
  let norm_acc = json_int(attrs, "NORMAL", -1)
  if norm_acc >= 0 {
    let raw_norm = match
      read_vec3_accessor(norm_acc, accessors, views, buffers) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let positions : FixedArray[Double] = FixedArray::make(num_verts * 3, 0.0)
    let normals : FixedArray[Double] = FixedArray::make(num_verts * 3, 0.0)
    let bbox = BBox3::empty()
    for i in 0..<num_verts {
      let p = world_mat.transform_point(
        Vec3::new(raw_pos[i * 3], raw_pos[i * 3 + 1], raw_pos[i * 3 + 2]),
      )
      positions[i * 3] = p.x
      positions[i * 3 + 1] = p.y
      positions[i * 3 + 2] = p.z
      bbox.expand(p)
      let n = world_mat.transform_normal(
        Vec3::new(raw_norm[i * 3], raw_norm[i * 3 + 1], raw_norm[i * 3 + 2]),
      )
      normals[i * 3] = n.x
      normals[i * 3 + 1] = n.y
      normals[i * 3 + 2] = n.z
    }
    return Ok(
      Some({
        name: part_name,
        positions,
        normals,
        indices: raw_idx,
        color_r: mat.r,
        color_g: mat.g,
        color_b: mat.b,
        roughness: mat.roughness,
        metalness: mat.metalness,
        bbox,
      }),
    )
  }

  //
  // No NORMAL attribute: compute crisp flat triangle normals.
  let out_verts = num_tris * 3
  let positions : FixedArray[Double] = FixedArray::make(out_verts * 3, 0.0)
  let normals : FixedArray[Double] = FixedArray::make(out_verts * 3, 0.0)
  let indices : FixedArray[Int32] = FixedArray::make(out_verts, 0)
  let bbox = BBox3::empty()
  for t in 0..<num_tris {
    let i0 = raw_idx[t * 3]
    let i1 = raw_idx[t * 3 + 1]
    let i2 = raw_idx[t * 3 + 2]
    if i0 < 0 ||
      i0 >= num_verts ||
      i1 < 0 ||
      i1 >= num_verts ||
      i2 < 0 ||
      i2 >= num_verts {
      continue
    }
    let p0 = world_mat.transform_point(
      Vec3::new(raw_pos[i0 * 3], raw_pos[i0 * 3 + 1], raw_pos[i0 * 3 + 2]),
    )
    let p1 = world_mat.transform_point(
      Vec3::new(raw_pos[i1 * 3], raw_pos[i1 * 3 + 1], raw_pos[i1 * 3 + 2]),
    )
    let p2 = world_mat.transform_point(
      Vec3::new(raw_pos[i2 * 3], raw_pos[i2 * 3 + 1], raw_pos[i2 * 3 + 2]),
    )
    let fn_vec = p1.sub(p0).cross(p2.sub(p0)).normalize()
    let base = t * 3
    let pts = [p0, p1, p2]
    for k in 0..<3 {
      let vi = base + k
      let p = pts[k]
      positions[vi * 3] = p.x
      positions[vi * 3 + 1] = p.y
      positions[vi * 3 + 2] = p.z
      normals[vi * 3] = fn_vec.x
      normals[vi * 3 + 1] = fn_vec.y
      normals[vi * 3 + 2] = fn_vec.z
      indices[vi] = vi
      bbox.expand(p)
    }
  }
  Ok(
    Some({
      name: part_name,
      positions,
      normals,
      indices,
      color_r: mat.r,
      color_g: mat.g,
      color_b: mat.b,
      roughness: mat.roughness,
      metalness: mat.metalness,
      bbox,
    }),
  )
}

///|
fn parse_gltf_bytes(data : Bytes, base_dir : String) -> Result[Scene, String] {
  let mut json_bytes = data
  let mut bin_chunk : Bytes? = None

  //
  // 1. Detect GLB container vs plain JSON `.gltf`.
  if data.length() >= 12 && read_u32_le(data, 0) == 0x46546C67U {
    let version = read_u32_le(data, 4)
    if version != 2U {
      return Err("unsupported GLB version \{version} (expected 2)")
    }
    let total_len = read_u32_le(data, 8).reinterpret_as_int()
    let limit = min_i(total_len, data.length())
    let mut off = 12
    let mut found_json = false
    while off + 8 <= limit {
      let chunk_len = read_u32_le(data, off).reinterpret_as_int()
      let chunk_type = read_u32_le(data, off + 4)
      off += 8
      if chunk_len < 0 || off + chunk_len > limit {
        return Err("corrupt GLB chunk length at offset \{off}")
      }
      let slice = data[off:off + chunk_len].to_owned()
      if chunk_type == 0x4E4F534AU {
        json_bytes = slice
        found_json = true
      } else if chunk_type == 0x004E4942U {
        bin_chunk = Some(slice)
      }
      off += chunk_len
    }
    if !found_json {
      return Err("GLB missing JSON chunk")
    }
  }

  //
  // 2. Parse glTF JSON and reject Draco-compressed inputs cleanly.
  let json_text = @utf8.decode(json_bytes) catch {
    _ => return Err("glTF JSON is not valid UTF-8")
  }
  let root = @json.parse(json_text) catch {
    e => return Err("failed to parse glTF JSON: \{e.to_string()}")
  }
  match check_draco_extension(root) {
    Some(msg) => return Err(msg)
    None => ()
  }

  //
  // 3. Resolve binary buffers (GLB BIN chunk, base64 data URI, or relative file).
  let buffers : Array[Bytes] = []
  let buf_defs = json_array(root, "buffers")
  for i in 0..<buf_defs.length() {
    let bdef = buf_defs[i]
    let uri = json_str(bdef, "uri", "")
    if uri == "" {
      match bin_chunk {
        Some(bin) => buffers.push(bin)
        None => return Err("glTF buffer \{i} has no uri and no GLB BIN chunk")
      }
    } else if uri.has_prefix("data:") {
      let marker = ";base64,"
      let pos = find_substring(uri, marker)
      if pos < 0 {
        return Err("glTF data URI buffer \{i} is not base64-encoded")
      }
      let payload = uri[pos + marker.length():].to_owned()
      match decode_base64(payload) {
        Ok(b) => buffers.push(b)
        Err(e) => return Err("buffer \{i} base64 decode failed: \{e}")
      }
    } else {
      let full_path = path_join(base_dir, uri)
      let file_bytes = @fs.read_file_to_bytes(full_path) catch {
        _ => return Err("cannot read external glTF buffer: \{full_path}")
      }
      buffers.push(file_bytes)
    }
  }

  //
  // 4. Parse materials, bufferViews, accessors, and traverse scene node hierarchy.
  let materials = parse_gltf_materials(root)
  let views = parse_buffer_views(root)
  let accessors = parse_accessors(root)
  let meshes = json_array(root, "meshes")
  let nodes = json_array(root, "nodes")
  let parts : Array[ScenePart] = []

  //
  fn visit_node(
    node_idx : Int32,
    parent_mat : Mat4,
    parent_name : String,
  ) -> Result[Unit, String] {
    if node_idx < 0 || node_idx >= nodes.length() {
      return Ok(())
    }
    let node = nodes[node_idx]
    let local_mat = node_local_matrix(node)
    let world_mat = parent_mat.mul(local_mat)
    let raw_name = json_str(node, "name", "")
    let effective_name = if raw_name != "" { raw_name } else { parent_name }

    //
    let mesh_idx = json_int(node, "mesh", -1)
    if mesh_idx >= 0 && mesh_idx < meshes.length() {
      let mesh = meshes[mesh_idx]
      let mesh_name = json_str(mesh, "name", "")
      let part_name = if effective_name != "" {
        effective_name
      } else if mesh_name != "" {
        mesh_name
      } else {
        "part_\{node_idx}"
      }
      for prim in json_array(mesh, "primitives") {
        match
          build_part_from_primitive(
            part_name, prim, world_mat, accessors, views, buffers, materials,
          ) {
          Ok(Some(part)) => parts.push(part)
          Ok(None) => ()
          Err(e) => return Err(e)
        }
      }
    }

    //
    for child_val in json_array(node, "children") {
      match child_val {
        @json.Json::Number(cf, ..) =>
          match visit_node(cf.to_int(), world_mat, effective_name) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        _ => ()
      }
    }
    Ok(())
  }

  //
  let scenes = json_array(root, "scenes")
  let scene_idx = json_int(root, "scene", 0)
  let root_nodes : Array[Int32] = []
  if scene_idx >= 0 && scene_idx < scenes.length() {
    for nval in json_array(scenes[scene_idx], "nodes") {
      match nval {
        @json.Json::Number(nf, ..) => root_nodes.push(nf.to_int())
        _ => ()
      }
    }
  } else {
    let is_child : FixedArray[Bool] = FixedArray::make(nodes.length(), false)
    for node in nodes {
      for cval in json_array(node, "children") {
        match cval {
          @json.Json::Number(cf, ..) => {
            let ci = cf.to_int()
            if ci >= 0 && ci < nodes.length() {
              is_child[ci] = true
            }
          }
          _ => ()
        }
      }
    }
    for i in 0..<nodes.length() {
      if !is_child[i] {
        root_nodes.push(i)
      }
    }
  }
  for rn in root_nodes {
    match visit_node(rn, Mat4::identity(), "") {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }

  //
  // 5. Auto-detect meters (OCCT GLB) vs mm (STEP Z-up glTF) and normalize to mm.
  let overall = BBox3::empty()
  for part in parts {
    if !part.bbox.empty {
      overall.expand(part.bbox.min)
      overall.expand(part.bbox.max)
    }
  }
  let extent = overall.max_extent()
  let is_meters = extent > 0.0 && extent <= 20.0
  if is_meters {
    for part in parts {
      let pos = part.positions
      for i in 0..<pos.length() {
        pos[i] = pos[i] * 1000.0
      }
      if !part.bbox.empty {
        part.bbox.min = part.bbox.min.scale(1000.0)
        part.bbox.max = part.bbox.max.scale(1000.0)
      }
    }
  }
  Ok({ parts, })
}

///|
fn load_gltf_file(path : String) -> Result[Scene, String] {
  let bytes = @fs.read_file_to_bytes(path) catch {
    _ => return Err("cannot read glTF file: \{path}")
  }
  parse_gltf_bytes(bytes, path_dirname(path))
}
