///|
fn append_f32_le(buf : Array[Byte], v : Double) -> Unit {
  let bits = Float::from_double(v).reinterpret_as_uint()
  buf.push((bits & 0xffU).to_byte())
  buf.push(((bits >> 8) & 0xffU).to_byte())
  buf.push(((bits >> 16) & 0xffU).to_byte())
  buf.push(((bits >> 24) & 0xffU).to_byte())
}

///|
fn append_u16_le(buf : Array[Byte], v : Int32) -> Unit {
  buf.push((v & 0xff).to_byte())
  buf.push(((v >> 8) & 0xff).to_byte())
}

///|
fn encode_base64_test(data : Bytes) -> String {
  let table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".to_array()
  let sb = StringBuilder()
  let n = data.length()
  let mut i = 0
  while i < n {
    let b0 = data[i].to_int()
    let b1 = if i + 1 < n { data[i + 1].to_int() } else { 0 }
    let b2 = if i + 2 < n { data[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(table[(triple >> 18) & 63])
    sb.write_char(table[(triple >> 12) & 63])
    sb.write_char(if i + 1 < n { table[(triple >> 6) & 63] } else { '=' })
    sb.write_char(if i + 2 < n { table[triple & 63] } else { '=' })
    i += 3
  }
  sb.to_string()
}

///|
fn make_test_tetra_gltf() -> Bytes {
  // 4 vertices of a 40mm tetrahedron + 12 uint16 indices (4 triangles).
  let bin : Array[Byte] = []
  let verts : Array[(Double, Double, Double)] = [
    (0.0, 0.0, 40.0),
    (40.0, 0.0, 0.0),
    (-20.0, 35.0, 0.0),
    (-20.0, -35.0, 0.0),
  ]
  for v in verts {
    let (x, y, z) = v
    append_f32_le(bin, x)
    append_f32_le(bin, y)
    append_f32_le(bin, z)
  }
  let idx_offset = bin.length()
  let tris = [0, 1, 2, 0, 2, 3, 0, 3, 1, 1, 3, 2]
  for idx in tris {
    append_u16_le(bin, idx)
  }
  let bin_bytes = Bytes::from_array(bin)
  let b64 = encode_base64_test(bin_bytes)
  let byte_len = bin_bytes.length()
  let json =
    $|{
    $|  "asset": { "version": "2.0" },
    $|  "scene": 0,
    $|  "scenes": [{ "nodes": [0] }],
    $|  "nodes": [{ "name": "sun_gear_1", "mesh": 0 }],
    $|  "materials": [{ "pbrMetallicRoughness": { "baseColorFactor": [0.2, 0.5, 0.9, 1.0] } }],
    $|  "meshes": [{
    $|    "name": "sun_gear_mesh",
    $|    "primitives": [{
    $|      "attributes": { "POSITION": 0 },
    $|      "indices": 1,
    $|      "material": 0
    $|    }]
    $|  }],
    $|  "buffers": [{ "uri": "data:application/octet-stream;base64,\{b64}", "byteLength": \{byte_len} }],
    $|  "bufferViews": [
    $|    { "buffer": 0, "byteOffset": 0, "byteLength": 48 },
    $|    { "buffer": 0, "byteOffset": \{idx_offset}, "byteLength": 24 }
    $|  ],
    $|  "accessors": [
    $|    { "bufferView": 0, "componentType": 5126, "count": 4, "type": "VEC3" },
    $|    { "bufferView": 1, "componentType": 5123, "count": 12, "type": "SCALAR" }
    $|  ]
    $|}
  @utf8.encode(json)
}

///|
test "base64 decode roundtrip" {
  let raw = @utf8.encode("Hello, MoonBit glTF 2.0!")
  let encoded = encode_base64_test(raw)
  match decode_base64(encoded) {
    Ok(decoded) => assert_eq(decoded, raw)
    Err(e) => fail("decode_base64 failed: \{e}")
  }
}

///|
test "quaternion rotation and slerp" {
  let s45 = @math.sin(@math.PI * 0.25)
  let c45 = @math.cos(@math.PI * 0.25)
  let q90 = Quat::new(0.0, 0.0, s45, c45)
  let rotated = q90.rotate_vec3(Vec3::new(1.0, 0.0, 0.0))
  assert_true((rotated.x - 0.0).abs() < 1.0e-6)
  assert_true((rotated.y - 1.0).abs() < 1.0e-6)
  assert_true((rotated.z - 0.0).abs() < 1.0e-6)

  //
  let mid = Quat::slerp(Quat::identity(), q90, 0.5)
  let r45 = mid.rotate_vec3(Vec3::new(1.0, 0.0, 0.0))
  let s = 0.5.sqrt()
  assert_true((r45.x - s).abs() < 1.0e-6)
  assert_true((r45.y - s).abs() < 1.0e-6)
}

///|
test "motion target matching rules" {
  assert_true(match_motion_target("sun_gear_1", "sun_gear", "exact"))
  assert_true(match_motion_target("sun/gear._2", "sungear", "exact"))
  assert_true(match_motion_target("bldc/sun.gear:2", "sungear", "contains"))
  assert_true(match_motion_target("planet_gear_0", "planet", "prefix"))
  assert_true(match_motion_target("stage1_carrier_arm", "carrier", "contains"))
  assert_false(match_motion_target("ring_gear", "sun_gear", "contains"))

  //
  // Leaf-specificity: "herringbone-planetary-m3-z12/sun" must prefer "sun" over
  // substring "ring" in "herRINGbone".
  let s_sun = motion_match_score(
    "herringbone-planetary-m3-z12/sun", "sun", "contains",
  )
  let s_ring = motion_match_score(
    "herringbone-planetary-m3-z12/sun", "ring", "contains",
  )
  assert_true(s_sun > s_ring)
}

///|
test "gltf parse, rasterize, and encode valid GIF89a" {
  let gltf_bytes = make_test_tetra_gltf()
  let scene = match parse_gltf_bytes(gltf_bytes, ".") {
    Ok(s) => s
    Err(e) => fail("parse_gltf_bytes failed: \{e}")
  }
  assert_eq(scene.parts.length(), 1)
  assert_eq(scene.parts[0].name, "sun_gear_1")

  //
  let motions_text =
    #|{
    #|  "schema": "gmlewis/step/motions@1",
    #|  "component": "test_tetra",
    #|  "motions": [{
    #|    "name": "spin",
    #|    "label": "Spin",
    #|    "duration_s": 1.0,
    #|    "fps": 10,
    #|    "loop": true,
    #|    "reversible": true,
    #|    "supports_exploded": false,
    #|    "tracks": [{
    #|      "target": "sun_gear",
    #|      "match_mode": "contains",
    #|      "pivot_mode": "local",
    #|      "pivot_mm": [0.0, 0.0, 0.0],
    #|      "translation_mm": [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0]],
    #|      "rotation_quat": [[0.0, 0.0, 0.0, 1.0], [0.0, 0.0, 0.70710678, 0.70710678]]
    #|    }]
    #|  }]
    #|}
  let doc = match parse_motions_json(motions_text) {
    Ok(d) => d
    Err(e) => fail("parse_motions_json failed: \{e}")
  }
  let clip = doc.motions[0]
  let (bound, _) = bind_scene_motions(scene, clip, None)
  assert_eq(bound[0].track_idx, 0)

  //
  // Verify geometry actually rasterized into the Z-buffer (not just backdrop).
  let union = compute_union_bbox(scene, bound, clip, false)
  let cam = Camera::fit_bbox(union, 120, 90)
  let fb = FrameBuffer::new(120, 90)
  let tfs = evaluate_frame_transforms(bound, clip, 0.0, 0.0)
  rasterize_scene_frame(fb, cam, scene, tfs)
  let mut hit_pixels = 0
  for z in fb.zbuf {
    if z < 1.0e20 {
      hit_pixels += 1
    }
  }
  assert_true(hit_pixels > 500)

  //
  let cfg : RenderConfig = {
    width: 120,
    height: 90,
    frames: 6,
    delay_cs: 5,
    target_min_mb: 0.0,
    target_max_mb: 5.0,
    use_explode: false,
    show_hud: true,
    auto_upscale: false,
  }
  let res = match render_and_encode_tuned(scene, bound, clip, cfg) {
    Ok(r) => r
    Err(e) => fail("render_and_encode_tuned failed: \{e}")
  }

  //
  // Verify valid GIF89a header and roundtrip decode.
  assert_true(res.bytes.length() > 100)
  assert_eq(res.bytes[0], b'G')
  assert_eq(res.bytes[1], b'I')
  assert_eq(res.bytes[2], b'F')
  assert_eq(res.bytes[3], b'8')
  assert_eq(res.bytes[4], b'9')
  assert_eq(res.bytes[5], b'a')
  let decoded = match @gif.decode_all(@io.Buffer::from_bytes(res.bytes)) {
    (g, None) => g
    (_, Some(e)) => fail("GIF decode_all failed: \{e.to_string()}")
  }
  assert_eq(decoded.image.length(), 6)
  assert_eq(decoded.config.width, 120)
  assert_eq(decoded.config.height, 90)
}
