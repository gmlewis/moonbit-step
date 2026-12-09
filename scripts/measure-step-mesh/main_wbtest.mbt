///|
fn box_triangles(w : Double, d : Double, h : Double) -> Array[Tri] {
  let p000 : Vec3 = { x: 0.0, y: 0.0, z: 0.0, }
  let p100 : Vec3 = { x: w, y: 0.0, z: 0.0, }
  let p110 : Vec3 = { x: w, y: d, z: 0.0, }
  let p010 : Vec3 = { x: 0.0, y: d, z: 0.0, }
  let p001 : Vec3 = { x: 0.0, y: 0.0, z: h, }
  let p101 : Vec3 = { x: w, y: 0.0, z: h, }
  let p111 : Vec3 = { x: w, y: d, z: h, }
  let p011 : Vec3 = { x: 0.0, y: d, z: h, }
  [
    // bottom (z=0, outward -Z)
    { a: p000, b: p110, c: p100, },
    { a: p000, b: p010, c: p110, },
    // top (z=h, outward +Z)
    { a: p001, b: p101, c: p111, },
    { a: p001, b: p111, c: p011, },
    // front (y=0, outward -Y)
    { a: p000, b: p100, c: p101, },
    { a: p000, b: p101, c: p001, },
    // back (y=d, outward +Y)
    { a: p010, b: p111, c: p110, },
    { a: p010, b: p011, c: p111, },
    // left (x=0, outward -X)
    { a: p000, b: p001, c: p011, },
    { a: p000, b: p011, c: p010, },
    // right (x=w, outward +X)
    { a: p100, b: p110, c: p111, },
    { a: p100, b: p111, c: p101, },
  ]
}

///|
test "section_at computes exact box cross-section" {
  let tris = box_triangles(4.0, 3.0, 2.0)
  let sec = section_at(tris, 1.0)
  assert_true((sec.area_mm2 - 12.0).abs() < 1.0e-6)
  assert_true((sec.perimeter_mm - 14.0).abs() < 1.0e-6)
  assert_true((sec.x_extent_mm - 4.0).abs() < 1.0e-6)
  assert_true((sec.y_extent_mm - 3.0).abs() < 1.0e-6)
}

///|
test "surface_deviation_from_triangles is zero for identical meshes and positive for shifted" {
  let a = box_triangles(2.0, 2.0, 2.0)
  let same = surface_deviation_from_triangles(a, a, 0.1, 100)
  assert_true(same.max_mm < 1.0e-9)
  let b = box_triangles(3.0, 2.0, 2.0)
  let diff = surface_deviation_from_triangles(a, b, 0.1, 100)
  assert_true((diff.max_mm - 1.0).abs() < 1.0e-6)
}

///|
test "parse_ascii_stl parses vertices into triangles" {
  let stl =
    #|solid test
    #|  facet normal 0 0 1
    #|    outer loop
    #|      vertex 0 0 0
    #|      vertex 1 0 0
    #|      vertex 0 1 0
    #|    endloop
    #|  endfacet
    #|endsolid test
    #|
  let tris = parse_ascii_stl(stl)
  assert_eq(tris.length(), 1)
}
