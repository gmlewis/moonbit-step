///|
/// MotionMatchMode controls how a `MotionPartTransform` target string matches
/// scene node or body names in a viewer or exporter.
#derive(Debug, Eq)
pub(all) enum MotionMatchMode {
  /// Target string must equal the body name exactly.
  Exact
  /// Target string must appear anywhere inside the body name.
  Contains
  /// Target string must be a prefix of the body name.
  Prefix
}

///|
pub extend MotionMatchMode with @debug.Debug::{to_repr}

///|
pub extend MotionMatchMode with Eq::{not_equal, equal}

///|
/// MotionMatchMode::to_string returns the lowercase schema token (`"exact"`,
/// `"contains"`, or `"prefix"`).
pub fn MotionMatchMode::to_string(self : MotionMatchMode) -> String {
  match self {
    Exact => "exact"
    Contains => "contains"
    Prefix => "prefix"
  }
}

///|
/// MotionPivotMode specifies the coordinate frame in which `pivot_mm` is
/// expressed.
#derive(Debug, Eq)
pub(all) enum MotionPivotMode {
  /// Pivot is expressed in the component/assembly local millimeter frame.
  Local
  /// Pivot is expressed in the world millimeter frame.
  World
}

///|
pub extend MotionPivotMode with @debug.Debug::{to_repr}

///|
pub extend MotionPivotMode with Eq::{not_equal, equal}

///|
/// MotionPivotMode::to_string returns the lowercase schema token (`"local"` or
/// `"world"`).
pub fn MotionPivotMode::to_string(self : MotionPivotMode) -> String {
  match self {
    Local => "local"
    World => "world"
  }
}

///|
/// Quat is a unit quaternion `(x, y, z, w)` representing a 3D rotation, where
/// `(x, y, z)` is the vector part and `w` is the scalar part.
#derive(Debug, Eq)
pub(all) struct Quat {
  /// X component of the imaginary vector part.
  x : Double
  /// Y component of the imaginary vector part.
  y : Double
  /// Z component of the imaginary vector part.
  z : Double
  /// Real scalar part (`1.0` for the identity rotation).
  w : Double
}

///|
pub extend Quat with @debug.Debug::{to_repr}

///|
pub extend Quat with Eq::{not_equal, equal}

///|
/// Quat::identity returns the no-op identity rotation `(0, 0, 0, 1)`.
pub fn Quat::identity() -> Quat {
  { x: 0.0, y: 0.0, z: 0.0, w: 1.0, }
}

///|
/// Quat::normalize returns a unit-length quaternion, or `Quat::identity()`
/// when the input norm is near zero.
pub fn Quat::normalize(self : Quat) -> Quat {
  let norm = (self.x * self.x +
  self.y * self.y +
  self.z * self.z +
  self.w * self.w).sqrt()
  if norm < @step.TOL_1E15 {
    return Quat::identity()
  }

  //
  { x: self.x / norm, y: self.y / norm, z: self.z / norm, w: self.w / norm, }
}

///|
/// Quat::conjugate returns the inverse of a unit quaternion `(-x, -y, -z, w)`.
pub fn Quat::conjugate(self : Quat) -> Quat {
  { x: -self.x, y: -self.y, z: -self.z, w: self.w, }
}

///|
/// Quat::from_axis_angle constructs a unit quaternion rotating by `angle_rad`
/// radians around `axis` (right-hand rule). A zero-length axis returns
/// `Quat::identity()`.
pub fn Quat::from_axis_angle(axis : @cad.Vec3, angle_rad : Double) -> Quat {
  let (ax, ay, az) = axis
  let len = (ax * ax + ay * ay + az * az).sqrt()
  if len < @step.TOL_1E15 {
    return Quat::identity()
  }

  //
  let half = angle_rad * 0.5
  let s = @math.sin(half) / len
  let c = @math.cos(half)

  //
  Quat::{ x: ax * s, y: ay * s, z: az * s, w: c, }.normalize()
}

///|
/// Quat::from_matrix converts a 3x3 orthogonal rotation matrix into a unit
/// quaternion using Shepperd's method for numerical stability across all
/// orientations.
pub fn Quat::from_matrix(m : @cad.Matrix3x3) -> Quat {
  let trace = m.m00 + m.m11 + m.m22
  if trace > 0.0 {
    let s = (trace + 1.0).sqrt() * 2.0
    return Quat::{
      x: (m.m21 - m.m12) / s,
      y: (m.m02 - m.m20) / s,
      z: (m.m10 - m.m01) / s,
      w: 0.25 * s,
    }.normalize()
  }

  //
  if m.m00 > m.m11 && m.m00 > m.m22 {
    let s = (1.0 + m.m00 - m.m11 - m.m22).sqrt() * 2.0
    Quat::{
      x: 0.25 * s,
      y: (m.m01 + m.m10) / s,
      z: (m.m02 + m.m20) / s,
      w: (m.m21 - m.m12) / s,
    }.normalize()
  } else if m.m11 > m.m22 {
    let s = (1.0 + m.m11 - m.m00 - m.m22).sqrt() * 2.0
    Quat::{
      x: (m.m01 + m.m10) / s,
      y: 0.25 * s,
      z: (m.m12 + m.m21) / s,
      w: (m.m02 - m.m20) / s,
    }.normalize()
  } else {
    let s = (1.0 + m.m22 - m.m00 - m.m11).sqrt() * 2.0
    Quat::{
      x: (m.m02 + m.m20) / s,
      y: (m.m12 + m.m21) / s,
      z: 0.25 * s,
      w: (m.m10 - m.m01) / s,
    }.normalize()
  }
}

///|
/// Quat::multiply returns the Hamilton product `a * b`, representing rotation
/// `b` applied first followed by rotation `a`.
pub fn Quat::multiply(a : Quat, b : Quat) -> Quat {
  Quat::{
    x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
    y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
    z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
    w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
  }
}

///|
/// Quat::rotate_vec rotates 3D vector `v` by unit quaternion `self`.
pub fn Quat::rotate_vec(self : Quat, v : @cad.Vec3) -> @cad.Vec3 {
  let (vx, vy, vz) = v
  let tx = 2.0 * (self.y * vz - self.z * vy)
  let ty = 2.0 * (self.z * vx - self.x * vz)
  let tz = 2.0 * (self.x * vy - self.y * vx)

  //
  (
    vx + self.w * tx + (self.y * tz - self.z * ty),
    vy + self.w * ty + (self.z * tx - self.x * tz),
    vz + self.w * tz + (self.x * ty - self.y * tx),
  )
}

///|
/// Quat::slerp performs spherical linear interpolation between `a` (at `t = 0`)
/// and `b` (at `t = 1`) along the shortest arc on the unit hypersphere.
pub fn Quat::slerp(a : Quat, b : Quat, t : Double) -> Quat {
  let qa = a.normalize()
  let qb0 = b.normalize()
  let mut dot = qa.x * qb0.x + qa.y * qb0.y + qa.z * qb0.z + qa.w * qb0.w
  let qb = if dot < 0.0 {
    dot = -dot
    Quat::{ x: -qb0.x, y: -qb0.y, z: -qb0.z, w: -qb0.w, }
  } else {
    qb0
  }

  // Fall back to normalized linear interpolation when orientations are nearly identical.
  if dot > 0.999995 {
    let s0 = 1.0 - t
    return Quat::{
      x: qa.x * s0 + qb.x * t,
      y: qa.y * s0 + qb.y * t,
      z: qa.z * s0 + qb.z * t,
      w: qa.w * s0 + qb.w * t,
    }.normalize()
  }

  //
  let clamped_dot = if dot > 1.0 { 1.0 } else { dot }
  let theta_0 = @math.acos(clamped_dot)
  let sin_theta_0 = @math.sin(theta_0)
  let theta = theta_0 * t
  let s1 = @math.sin(theta) / sin_theta_0
  let s0 = @math.cos(theta) - clamped_dot * s1

  //
  Quat::{
    x: qa.x * s0 + qb.x * s1,
    y: qa.y * s0 + qb.y * s1,
    z: qa.z * s0 + qb.z * s1,
    w: qa.w * s0 + qb.w * s1,
  }.normalize()
}

///|
/// MotionPartTransform describes a rigid delta transform applied to a matched
/// part at one instant in time.
///
/// A point `p` on the part moves from its rest pose to
/// `pivot_mm + translation_mm + rotation.rotate_vec(p - pivot_mm)`.
#derive(Debug, Eq)
pub(all) struct MotionPartTransform {
  /// Pattern identifying the target part or body name.
  target : String
  /// How `target` is matched against scene body names.
  match_mode : MotionMatchMode
  /// Rotation pivot point in millimeters.
  pivot_mm : @cad.Vec3
  /// Coordinate frame of `pivot_mm` (`Local` or `World`).
  pivot_mode : MotionPivotMode
  /// Rigid translation delta from rest pose in millimeters.
  translation_mm : @cad.Vec3
  /// Rigid rotation delta from rest pose as a unit quaternion.
  rotation : Quat
}

///|
pub extend MotionPartTransform with @debug.Debug::{to_repr}

///|
pub extend MotionPartTransform with Eq::{not_equal, equal}

///|
/// MotionPartTransform::new builds a `MotionPartTransform` with sensible
/// defaults (`Contains`, `Local`, zero pivot/translation, identity rotation).
pub fn MotionPartTransform::new(
  target : String,
  match_mode~ : MotionMatchMode = Contains,
  pivot_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  pivot_mode~ : MotionPivotMode = Local,
  translation_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  rotation~ : Quat = Quat::identity(),
) -> MotionPartTransform {
  { target, match_mode, pivot_mm, pivot_mode, translation_mm, rotation, }
}

///|
/// MotionPartTransform::rotation_about constructs a pure rotation of
/// `angle_rad` radians about `axis` through `pivot_mm`.
pub fn MotionPartTransform::rotation_about(
  target : String,
  pivot_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  axis~ : @cad.Vec3 = (0.0, 0.0, 1.0),
  angle_rad~ : Double = 0.0,
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
) -> MotionPartTransform {
  {
    target,
    match_mode,
    pivot_mm,
    pivot_mode,
    translation_mm: (0.0, 0.0, 0.0),
    rotation: Quat::from_axis_angle(axis, angle_rad),
  }
}

///|
/// MotionPartTransform::translation constructs a pure translation by `delta_mm`
/// millimeters.
pub fn MotionPartTransform::translation(
  target : String,
  delta_mm~ : @cad.Vec3 = (0.0, 0.0, 0.0),
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
) -> MotionPartTransform {
  {
    target,
    match_mode,
    pivot_mm: (0.0, 0.0, 0.0),
    pivot_mode,
    translation_mm: delta_mm,
    rotation: Quat::identity(),
  }
}

///|
/// MotionPartTransform::from_mate derives a screw/revolute/prismatic part
/// transform from a `MateConnector`: rotation by `angle_rad` radians and
/// translation by `slide_mm` millimeters along `mate.axis`, pivoted at
/// `mate.placement.trans`.
pub fn MotionPartTransform::from_mate(
  target : String,
  mate : MateConnector,
  angle_rad~ : Double = 0.0,
  slide_mm~ : Double = 0.0,
  match_mode~ : MotionMatchMode = Contains,
  pivot_mode~ : MotionPivotMode = Local,
) -> MotionPartTransform {
  let u = normalize_dir(mate.axis)

  //
  {
    target,
    match_mode,
    pivot_mm: mate.placement.trans,
    pivot_mode,
    translation_mm: (u.0 * slide_mm, u.1 * slide_mm, u.2 * slide_mm),
    rotation: Quat::from_axis_angle(u, angle_rad),
  }
}

///|
/// MotionSample holds the evaluated part transforms and named scalar joint
/// values at one instant in time.
pub(all) struct MotionSample {
  /// Rigid delta transforms for animated parts at this instant.
  parts : Array[MotionPartTransform]
  /// Named scalar joint coordinates (radians for revolute, millimeters for prismatic).
  joints : Map[String, Double]
}

///|
/// MotionSample::empty returns a sample with no part transforms and no joints.
pub fn MotionSample::empty() -> MotionSample {
  { parts: [], joints: Map([]), }
}

///|
/// MotionSample::with_part returns a copy with `part` appended.
pub fn MotionSample::with_part(
  self : MotionSample,
  part : MotionPartTransform,
) -> MotionSample {
  let parts = self.parts.copy()
  parts.push(part)

  //
  { parts, joints: self.joints.copy(), }
}

///|
/// MotionSample::with_joint returns a copy with joint `name` set to `value`.
pub fn MotionSample::with_joint(
  self : MotionSample,
  name : String,
  value : Double,
) -> MotionSample {
  let joints = self.joints.copy()
  joints.set(name, value)

  //
  { parts: self.parts.copy(), joints, }
}

///|
/// MotionSample::merge combines `self` and `other` into a single sample.
///
/// When both samples contain a transform with the same `target` and
/// `match_mode`, their translations are summed and rotations are composed
/// (`other.rotation * self.rotation`). Joint entries from `other` override
/// matching keys in `self`.
pub fn MotionSample::merge(
  self : MotionSample,
  other : MotionSample,
) -> MotionSample {
  let parts = self.parts.copy()
  for incoming in other.parts {
    let mut merged = false
    for i in 0..<parts.length() {
      let existing = parts[i]
      if existing.target == incoming.target &&
        existing.match_mode == incoming.match_mode {
        parts[i] = {
          ..existing,
          translation_mm: (
            existing.translation_mm.0 + incoming.translation_mm.0,
            existing.translation_mm.1 + incoming.translation_mm.1,
            existing.translation_mm.2 + incoming.translation_mm.2,
          ),
          rotation: Quat::multiply(incoming.rotation, existing.rotation).normalize(),
        }
        merged = true
        break
      }
    }
    if !merged {
      parts.push(incoming)
    }
  }

  // Merge joint maps cleanly.
  let joints = self.joints.copy()
  for k, v in other.joints {
    joints.set(k, v)
  }

  //
  { parts, joints, }
}

///|
/// MotionEvalContext is passed to a `MotionClip` evaluator on each sample.
pub(all) struct MotionEvalContext {
  /// Effective evaluation time in seconds, after looping/clamping and reversal.
  time_s : Double
  /// Normalized progress in `[0.0, 1.0]` (`0.0` when `duration_s <= 0.0`).
  normalized_t : Double
  /// Total clip duration in seconds.
  duration_s : Double
  /// True when the clip is being evaluated in reverse.
  reversed : Bool
}

///|
/// MotionClip is an immutable, named kinematic animation clip that maps time
/// in seconds to a `MotionSample`.
pub struct MotionClip {
  priv name : String
  priv label : String
  priv description : String
  priv duration_s : Double
  priv fps : Int32
  priv default_loop : Bool
  priv reversible : Bool
  priv supports_exploded : Bool
  priv tags : Array[String]
  priv evaluator : (MotionEvalContext) -> MotionSample
}

///|
/// MotionClip::new constructs a `MotionClip` from metadata and an evaluator
/// function.
///
/// `duration_s` is clamped to `>= 0.0` and `fps` to `>= 1`. When `label` is
/// empty, `name` is used as the display label.
pub fn MotionClip::new(
  name~ : String,
  label~ : String = "",
  description~ : String = "",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  default_loop~ : Bool = true,
  reversible~ : Bool = true,
  supports_exploded~ : Bool = true,
  tags~ : Array[String] = [],
  evaluator : (MotionEvalContext) -> MotionSample,
) -> MotionClip {
  let clean_label = if label == "" { name } else { label }
  let clean_duration = if duration_s < 0.0 { 0.0 } else { duration_s }
  let clean_fps = if fps < 1 { 1 } else { fps }

  //
  {
    name,
    label: clean_label,
    description,
    duration_s: clean_duration,
    fps: clean_fps,
    default_loop,
    reversible,
    supports_exploded,
    tags: tags.copy(),
    evaluator,
  }
}

///|
/// MotionClip::from_callback constructs a `MotionClip` from a simple
/// `(time_s) -> MotionSample` callback.
pub fn MotionClip::from_callback(
  name~ : String,
  label~ : String = "",
  description~ : String = "",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  default_loop~ : Bool = true,
  reversible~ : Bool = true,
  supports_exploded~ : Bool = true,
  tags~ : Array[String] = [],
  callback : (Double) -> MotionSample,
) -> MotionClip {
  MotionClip::new(
    name~,
    label~,
    description~,
    duration_s~,
    fps~,
    default_loop~,
    reversible~,
    supports_exploded~,
    tags~,
    fn(ctx) { callback(ctx.time_s) },
  )
}

///|
/// MotionClip::from_joints constructs a `MotionClip` that emits only named
/// scalar joint values at each time step.
pub fn MotionClip::from_joints(
  name~ : String,
  label~ : String = "",
  description~ : String = "",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  default_loop~ : Bool = true,
  reversible~ : Bool = true,
  supports_exploded~ : Bool = true,
  tags~ : Array[String] = [],
  joint_callback : (Double) -> Map[String, Double],
) -> MotionClip {
  MotionClip::new(
    name~,
    label~,
    description~,
    duration_s~,
    fps~,
    default_loop~,
    reversible~,
    supports_exploded~,
    tags~,
    fn(ctx) { { parts: [], joints: joint_callback(ctx.time_s), } },
  )
}

///|
/// MotionClip::evaluate evaluates the clip at `time_s` seconds.
///
/// Times within `[0.0, duration_s]` are preserved as-is; times outside are
/// wrapped modulo `duration_s` when `default_loop` is true or clamped
/// otherwise. When `reversed` is true and the clip is `reversible`, time is
/// mapped to `duration_s - t`.
pub fn MotionClip::evaluate(
  self : MotionClip,
  time_s : Double,
  reversed~ : Bool = false,
) -> MotionSample {
  let d = self.duration_s
  if d <= 0.0 {
    return (self.evaluator)({
      time_s: 0.0,
      normalized_t: 0.0,
      duration_s: 0.0,
      reversed: reversed && self.reversible,
    })
  }

  // Wrap or clamp time into [0.0, d].
  let t_base = if time_s >= 0.0 && time_s <= d {
    time_s
  } else if self.default_loop {
    let m = time_s - d * (time_s / d).floor()
    if m < 0.0 {
      m + d
    } else {
      m
    }
  } else if time_s < 0.0 {
    0.0
  } else {
    d
  }

  // Apply reverse time mapping when requested and supported.
  let is_rev = reversed && self.reversible
  let t_eff = if is_rev { d - t_base } else { t_base }
  let normalized_t = t_eff / d

  //
  (self.evaluator)({
    time_s: t_eff,
    normalized_t,
    duration_s: d,
    reversed: is_rev,
  })
}

///|
/// MotionClip::combine builds a clip that superposes `clips` in parallel.
///
/// The combined duration is the maximum duration of `clips` (`0.0` when empty)
/// and the fps is the maximum fps (`30` when empty). At each sample time, all
/// child clips are evaluated and merged in order via `MotionSample::merge`.
pub fn MotionClip::combine(
  name~ : String,
  label~ : String = "",
  description~ : String = "",
  clips : Array[MotionClip],
  default_loop~ : Bool = true,
  reversible~ : Bool = true,
  supports_exploded~ : Bool = true,
  tags~ : Array[String] = [],
) -> MotionClip {
  let items = clips.copy()
  let mut max_dur = 0.0
  let mut max_fps = 30
  if !items.is_empty() {
    max_fps = 1
    for c in items {
      if c.duration_s > max_dur {
        max_dur = c.duration_s
      }
      if c.fps > max_fps {
        max_fps = c.fps
      }
    }
  }

  //
  MotionClip::new(
    name~,
    label~,
    description~,
    duration_s=max_dur,
    fps=max_fps,
    default_loop~,
    reversible~,
    supports_exploded~,
    tags~,
    fn(ctx) {
      let mut out = MotionSample::empty()
      for c in items {
        out = out.merge(c.evaluate(ctx.time_s))
      }
      out
    },
  )
}

///|
/// MotionClip::sequence chains `clips` back-to-back into one clip whose total
/// duration is the sum of the child durations.
pub fn MotionClip::sequence(
  name~ : String,
  label~ : String = "",
  description~ : String = "",
  clips : Array[MotionClip],
  default_loop~ : Bool = true,
  reversible~ : Bool = true,
  supports_exploded~ : Bool = true,
  tags~ : Array[String] = [],
) -> MotionClip {
  let items = clips.copy()
  let mut total_dur = 0.0
  let mut max_fps = 30
  if !items.is_empty() {
    max_fps = 1
    for c in items {
      total_dur = total_dur + c.duration_s
      if c.fps > max_fps {
        max_fps = c.fps
      }
    }
  }

  //
  MotionClip::new(
    name~,
    label~,
    description~,
    duration_s=total_dur,
    fps=max_fps,
    default_loop~,
    reversible~,
    supports_exploded~,
    tags~,
    fn(ctx) {
      if items.is_empty() {
        return MotionSample::empty()
      }
      let mut elapsed = 0.0
      for i in 0..<items.length() {
        let c = items[i]
        let is_last = i == items.length() - 1
        if ctx.time_s <= elapsed + c.duration_s || is_last {
          return c.evaluate(ctx.time_s - elapsed)
        }
        elapsed = elapsed + c.duration_s
      }
      MotionSample::empty()
    },
  )
}

///|
/// MotionClip::reversed returns a new clip that plays `self` backward from
/// `duration_s` to `0.0`.
pub fn MotionClip::reversed(
  self : MotionClip,
  name~ : String = "",
  label~ : String = "",
) -> MotionClip {
  let out_name = if name == "" { self.name + "_reverse" } else { name }
  let out_label = if label == "" { self.label + " (Reverse)" } else { label }
  let d = self.duration_s

  //
  MotionClip::new(
    name=out_name,
    label=out_label,
    description=self.description,
    duration_s=d,
    fps=self.fps,
    default_loop=self.default_loop,
    reversible=self.reversible,
    supports_exploded=self.supports_exploded,
    tags=self.tags,
    fn(ctx) { self.evaluate(d - ctx.time_s) },
  )
}

///|
/// MotionClip::time_scaled returns a new clip playing `factor` times as fast
/// (`factor > 1.0` speeds up and shortens duration; `0 < factor < 1.0` slows
/// down and lengthens duration). Non-positive factors are ignored (`1.0`).
pub fn MotionClip::time_scaled(
  self : MotionClip,
  factor : Double,
  name~ : String = "",
  label~ : String = "",
) -> MotionClip {
  let safe_factor = if factor > 0.0 { factor } else { 1.0 }
  let out_name = if name == "" { self.name } else { name }
  let out_label = if label == "" { self.label } else { label }

  //
  MotionClip::new(
    name=out_name,
    label=out_label,
    description=self.description,
    duration_s=self.duration_s / safe_factor,
    fps=self.fps,
    default_loop=self.default_loop,
    reversible=self.reversible,
    supports_exploded=self.supports_exploded,
    tags=self.tags,
    fn(ctx) { self.evaluate(ctx.time_s * safe_factor) },
  )
}

///|
/// MotionClip::with_loop returns a copy with `default_loop` set to `enabled`.
pub fn MotionClip::with_loop(self : MotionClip, enabled : Bool) -> MotionClip {
  { ..self, default_loop: enabled, }
}

///|
/// MotionClip::with_reversible returns a copy with `reversible` set to
/// `enabled`.
pub fn MotionClip::with_reversible(
  self : MotionClip,
  enabled : Bool,
) -> MotionClip {
  { ..self, reversible: enabled, }
}

///|
/// MotionClip::with_supports_exploded returns a copy with `supports_exploded`
/// set to `enabled`.
pub fn MotionClip::with_supports_exploded(
  self : MotionClip,
  enabled : Bool,
) -> MotionClip {
  { ..self, supports_exploded: enabled, }
}

///|
/// MotionClip::with_tags returns a copy with `tags` replaced by a copy of the
/// supplied array.
pub fn MotionClip::with_tags(
  self : MotionClip,
  tags : Array[String],
) -> MotionClip {
  { ..self, tags: tags.copy(), }
}

///|
/// MotionClip::with_fps returns a copy with `fps` set (clamped to `>= 1`).
pub fn MotionClip::with_fps(self : MotionClip, fps : Int32) -> MotionClip {
  let clean_fps = if fps < 1 { 1 } else { fps }

  //
  { ..self, fps: clean_fps, }
}

///|
/// MotionClip::name returns the canonical machine identifier of the clip.
pub fn MotionClip::name(self : MotionClip) -> String {
  self.name
}

///|
/// MotionClip::label returns the human-readable display label of the clip.
pub fn MotionClip::label(self : MotionClip) -> String {
  self.label
}

///|
/// MotionClip::description returns the clip description.
pub fn MotionClip::description(self : MotionClip) -> String {
  self.description
}

///|
/// MotionClip::duration_s returns the clip duration in seconds.
pub fn MotionClip::duration_s(self : MotionClip) -> Double {
  self.duration_s
}

///|
/// MotionClip::fps returns the sampling rate in frames per second.
pub fn MotionClip::fps(self : MotionClip) -> Int32 {
  self.fps
}

///|
/// MotionClip::default_loop returns whether the clip loops by default.
pub fn MotionClip::default_loop(self : MotionClip) -> Bool {
  self.default_loop
}

///|
/// MotionClip::reversible returns whether reverse playback is supported.
pub fn MotionClip::reversible(self : MotionClip) -> Bool {
  self.reversible
}

///|
/// MotionClip::supports_exploded returns whether the clip remains meaningful in
/// an exploded view.
pub fn MotionClip::supports_exploded(self : MotionClip) -> Bool {
  self.supports_exploded
}

///|
/// MotionClip::tags returns a copy of the clip's metadata tags.
pub fn MotionClip::tags(self : MotionClip) -> Array[String] {
  self.tags.copy()
}

///|
/// MotionClip::sample_count returns the inclusive number of keyframe samples
/// emitted at `fps` over `duration_s` (`round(duration_s * fps) + 1`, minimum
/// `1`).
pub fn MotionClip::sample_count(self : MotionClip) -> Int32 {
  if self.duration_s <= 0.0 {
    return 1
  }

  //
  let n = (self.duration_s * self.fps.to_double()).round().to_int() + 1
  if n < 1 {
    1
  } else {
    n
  }
}
