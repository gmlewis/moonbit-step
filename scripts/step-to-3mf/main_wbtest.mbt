///|
fn push_u32_le(buf : Array[Byte], v : UInt32) -> Unit {
  buf.push((v & 0xffU).to_byte())
  buf.push(((v >> 8) & 0xffU).to_byte())
  buf.push(((v >> 16) & 0xffU).to_byte())
  buf.push(((v >> 24) & 0xffU).to_byte())
}

///|
fn push_f32_le(buf : Array[Byte], v : Double) -> Unit {
  push_u32_le(buf, Float::from_double(v).reinterpret_as_uint())
}

///|
fn make_test_stl(
  tris : Array[
    (
      (Double, Double, Double),
      (Double, Double, Double),
      (Double, Double, Double),
    ),
  ],
) -> Bytes {
  let buf : Array[Byte] = Array(capacity=84 + tris.length() * 50)
  for _ in 0..<80 {
    buf.push(b'\x00')
  }
  push_u32_le(buf, tris.length().reinterpret_as_uint())
  for tri in tris {
    let (a, b, c) = tri
    // normal (0, 0, 1)
    push_f32_le(buf, 0.0)
    push_f32_le(buf, 0.0)
    push_f32_le(buf, 1.0)
    // 3 vertices
    push_f32_le(buf, a.0)
    push_f32_le(buf, a.1)
    push_f32_le(buf, a.2)
    push_f32_le(buf, b.0)
    push_f32_le(buf, b.1)
    push_f32_le(buf, b.2)
    push_f32_le(buf, c.0)
    push_f32_le(buf, c.1)
    push_f32_le(buf, c.2)
    // attribute byte count
    buf.push(b'\x00')
    buf.push(b'\x00')
  }
  Bytes::from_array(buf)
}

///|
test "quantize and format coordinates cleanly" {
  assert_eq(fmt_quantized(quantize_5(0.0)), "0")
  assert_eq(fmt_quantized(quantize_5(-0.0)), "0")
  assert_eq(fmt_quantized(quantize_5(12.5)), "12.5")
  assert_eq(fmt_quantized(quantize_5(-3.00025)), "-3.00025")
  assert_eq(fmt_quantized(quantize_5(42.0)), "42")
}

///|
test "stl_bytes_to_3mf_xml separates disconnected shells into composite assembly" {
  let stl = make_test_stl([
    // Shell 1
    ((0.0, 0.0, 0.0), (1.0, 0.0, 0.0), (0.0, 1.0, 0.0)),
    // Shell 2 (disconnected)
    ((10.0, 0.0, 0.0), (11.0, 0.0, 0.0), (10.0, 1.0, 0.0)),
  ])
  let (xml, n_tris) = stl_bytes_to_3mf_xml(stl, "PGB-CARTRIDGE", "0.05", "")
  assert_eq(n_tris, 2)
  assert_true(xml.contains("name=\"PGB-CARTRIDGE_part_1\""))
  assert_true(xml.contains("name=\"PGB-CARTRIDGE_part_2\""))
  assert_true(xml.contains("<components>"))
  assert_true(xml.contains("<item objectid=\"3\"/>"))
}
