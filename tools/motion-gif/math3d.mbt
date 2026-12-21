///|
/// Pure-MoonBit 3D vector, quaternion, matrix, and bounding-box math utilities.

///|
priv struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
fn Vec3::new(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z, }
}

///|
fn Vec3::zero() -> Vec3 {
  { x: 0.0, y: 0.0, z: 0.0, }
}

///|
fn Vec3::add(self : Vec3, other : Vec3) -> Vec3 {
  { x: self.x + other.x, y: self.y + other.y, z: self.z + other.z, }
}

///|
fn Vec3::sub(self : Vec3, other : Vec3) -> Vec3 {
  { x: self.x - other.x, y: self.y - other.y, z: self.z - other.z, }
}

///|
fn Vec3::scale(self : Vec3, s : Double) -> Vec3 {
  { x: self.x * s, y: self.y * s, z: self.z * s, }
}

///|
fn Vec3::dot(self : Vec3, other : Vec3) -> Double {
  self.x * other.x + self.y * other.y + self.z * other.z
}

///|
fn Vec3::cross(self : Vec3, other : Vec3) -> Vec3 {
  {
    x: self.y * other.z - self.z * other.y,
    y: self.z * other.x - self.x * other.z,
    z: self.x * other.y - self.y * other.x,
  }
}

///|
fn Vec3::length_sq(self : Vec3) -> Double {
  self.x * self.x + self.y * self.y + self.z * self.z
}

///|
fn Vec3::length(self : Vec3) -> Double {
  self.length_sq().sqrt()
}

///|
fn Vec3::normalize(self : Vec3) -> Vec3 {
  let len = self.length()
  if len <= 1.0e-12 {
    { x: 0.0, y: 0.0, z: 1.0, }
  } else {
    { x: self.x / len, y: self.y / len, z: self.z / len, }
  }
}

///|
fn Vec3::lerp(self : Vec3, other : Vec3, t : Double) -> Vec3 {
  {
    x: self.x + (other.x - self.x) * t,
    y: self.y + (other.y - self.y) * t,
    z: self.z + (other.z - self.z) * t,
  }
}

///|
priv struct Quat {
  x : Double
  y : Double
  z : Double
  w : Double
}

///|
fn Quat::identity() -> Quat {
  { x: 0.0, y: 0.0, z: 0.0, w: 1.0, }
}

///|
fn Quat::new(x : Double, y : Double, z : Double, w : Double) -> Quat {
  { x, y, z, w, }
}

///|
fn Quat::normalize(self : Quat) -> Quat {
  let len = (self.x * self.x +
  self.y * self.y +
  self.z * self.z +
  self.w * self.w).sqrt()
  if len <= 1.0e-12 {
    Quat::identity()
  } else {
    { x: self.x / len, y: self.y / len, z: self.z / len, w: self.w / len, }
  }
}

///|
fn Quat::rotate_vec3(self : Quat, v : Vec3) -> Vec3 {
  // v' = v + 2 * cross(q.xyz, cross(q.xyz, v) + q.w * v)
  let qv = Vec3::new(self.x, self.y, self.z)
  let t = qv.cross(v).scale(2.0)
  v.add(t.scale(self.w)).add(qv.cross(t))
}

///|
fn Quat::slerp(a : Quat, b : Quat, t : Double) -> Quat {
  let qa = a.normalize()
  let mut qb = b.normalize()
  let mut dot = qa.x * qb.x + qa.y * qb.y + qa.z * qb.z + qa.w * qb.w

  //
  // Take the shortest arc on S^3.
  if dot < 0.0 {
    dot = -dot
    qb = { x: -qb.x, y: -qb.y, z: -qb.z, w: -qb.w, }
  }

  //
  // Fall back to normalized lerp when nearly identical.
  if dot > 0.9995 {
    let q = Quat::new(
      qa.x + (qb.x - qa.x) * t,
      qa.y + (qb.y - qa.y) * t,
      qa.z + (qb.z - qa.z) * t,
      qa.w + (qb.w - qa.w) * t,
    )
    return q.normalize()
  }

  //
  let clamped = if dot > 1.0 { 1.0 } else { dot }
  let theta0 = @math.acos(clamped)
  let sin_theta0 = @math.sin(theta0)
  let theta = theta0 * t
  let s0 = @math.sin(theta0 - theta) / sin_theta0
  let s1 = @math.sin(theta) / sin_theta0
  Quat::new(
    qa.x * s0 + qb.x * s1,
    qa.y * s0 + qb.y * s1,
    qa.z * s0 + qb.z * s1,
    qa.w * s0 + qb.w * s1,
  ).normalize()
}

///|
/// Column-major 4x4 transformation matrix (matching glTF `node.matrix` layout).
priv struct Mat4 {
  m : FixedArray[Double]
}

///|
fn Mat4::identity() -> Mat4 {
  let m : FixedArray[Double] = FixedArray::make(16, 0.0)
  m[0] = 1.0
  m[5] = 1.0
  m[10] = 1.0
  m[15] = 1.0
  { m, }
}

///|
fn Mat4::from_trs(t : Vec3, q : Quat, s : Vec3) -> Mat4 {
  let qn = q.normalize()
  let x = qn.x
  let y = qn.y
  let z = qn.z
  let w = qn.w
  let x2 = x + x
  let y2 = y + y
  let z2 = z + z
  let xx = x * x2
  let xy = x * y2
  let xz = x * z2
  let yy = y * y2
  let yz = y * z2
  let zz = z * z2
  let wx = w * x2
  let wy = w * y2
  let wz = w * z2

  //
  let m : FixedArray[Double] = FixedArray::make(16, 0.0)
  m[0] = (1.0 - (yy + zz)) * s.x
  m[1] = (xy + wz) * s.x
  m[2] = (xz - wy) * s.x
  m[3] = 0.0
  m[4] = (xy - wz) * s.y
  m[5] = (1.0 - (xx + zz)) * s.y
  m[6] = (yz + wx) * s.y
  m[7] = 0.0
  m[8] = (xz + wy) * s.z
  m[9] = (yz - wx) * s.z
  m[10] = (1.0 - (xx + yy)) * s.z
  m[11] = 0.0
  m[12] = t.x
  m[13] = t.y
  m[14] = t.z
  m[15] = 1.0
  { m, }
}

///|
fn Mat4::mul(self : Mat4, other : Mat4) -> Mat4 {
  let a = self.m
  let b = other.m
  let out : FixedArray[Double] = FixedArray::make(16, 0.0)
  for col in 0..<4 {
    let c4 = col * 4
    let b0 = b[c4]
    let b1 = b[c4 + 1]
    let b2 = b[c4 + 2]
    let b3 = b[c4 + 3]
    for row in 0..<4 {
      out[c4 + row] = a[row] * b0 +
        a[4 + row] * b1 +
        a[8 + row] * b2 +
        a[12 + row] * b3
    }
  }
  { m: out, }
}

///|
fn Mat4::transform_point(self : Mat4, p : Vec3) -> Vec3 {
  let m = self.m
  {
    x: m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12],
    y: m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13],
    z: m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14],
  }
}

///|
fn Mat4::transform_normal(self : Mat4, n : Vec3) -> Vec3 {
  // Cofactor of upper-left 3x3 (handles non-uniform scale properly).
  let m = self.m
  let a00 = m[0]
  let a10 = m[1]
  let a20 = m[2]
  let a01 = m[4]
  let a11 = m[5]
  let a21 = m[6]
  let a02 = m[8]
  let a12 = m[9]
  let a22 = m[10]

  //
  let c00 = a11 * a22 - a12 * a21
  let c10 = -(a01 * a22 - a02 * a21)
  let c20 = a01 * a12 - a02 * a11
  let c01 = -(a10 * a22 - a12 * a20)
  let c11 = a00 * a22 - a02 * a20
  let c21 = -(a00 * a12 - a02 * a10)
  let c02 = a10 * a21 - a11 * a20
  let c12 = -(a00 * a21 - a01 * a20)
  let c22 = a00 * a11 - a01 * a10

  //
  let nx = c00 * n.x + c01 * n.y + c02 * n.z
  let ny = c10 * n.x + c11 * n.y + c12 * n.z
  let nz = c20 * n.x + c21 * n.y + c22 * n.z
  Vec3::new(nx, ny, nz).normalize()
}

///|
priv struct BBox3 {
  mut min : Vec3
  mut max : Vec3
  mut empty : Bool
}

///|
fn BBox3::empty() -> BBox3 {
  { min: Vec3::zero(), max: Vec3::zero(), empty: true, }
}

///|
fn BBox3::expand(self : BBox3, p : Vec3) -> Unit {
  if self.empty {
    self.min = p
    self.max = p
    self.empty = false
  } else {
    self.min = {
      x: min_d(self.min.x, p.x),
      y: min_d(self.min.y, p.y),
      z: min_d(self.min.z, p.z),
    }
    self.max = {
      x: max_d(self.max.x, p.x),
      y: max_d(self.max.y, p.y),
      z: max_d(self.max.z, p.z),
    }
  }
}

///|
fn BBox3::center(self : BBox3) -> Vec3 {
  self.min.add(self.max).scale(0.5)
}

///|
fn BBox3::size(self : BBox3) -> Vec3 {
  self.max.sub(self.min)
}

///|
fn BBox3::max_extent(self : BBox3) -> Double {
  if self.empty {
    return 0.0
  }
  let sz = self.size()
  max_d(sz.x, max_d(sz.y, sz.z))
}

///|
fn min_d(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_d(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn min_i(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_i(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn clamp_i(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn ease_in_out_cubic(x : Double) -> Double {
  let c = clamp_d(x, 0.0, 1.0)
  if c < 0.5 {
    4.0 * c * c * c
  } else {
    let t = -2.0 * c + 2.0
    1.0 - t * t * t * 0.5
  }
}
