///|
/// Pure-MoonBit `motions.json` (`gmlewis/step/motions@1`) + optional
/// `explode.json` loader, node matcher, and pose evaluator.

///|
priv struct MotionTrack {
  target : String
  match_mode : String
  pivot_mode : String
  pivot_mm : Vec3
  translation_mm : Array[Vec3]
  rotation_quat : Array[Quat]
}

///|
priv struct MotionClip {
  name : String
  label : String
  duration_s : Double
  supports_exploded : Bool
  tracks : Array[MotionTrack]
}

///|
priv struct MotionsDoc {
  motions : Array[MotionClip]
}

///|
priv struct ExplodeSpec {
  offset_mm : Vec3
  t0 : Double
  t1 : Double
  center_mm : Vec3?
}

///|
priv struct ExplodeDoc {
  parts : Map[String, Array[ExplodeSpec]]
}

///|
priv struct BoundPartMotion {
  explode : ExplodeSpec?
  track_idx : Int32
}

///|
priv struct PartTransform {
  explode_mm : Vec3
  pivot_mm : Vec3
  rot : Quat
  trans_mm : Vec3
  has_motion : Bool
}

///|
fn parse_vec3_json(arr : Array[@json.Json]) -> Vec3 {
  let nums = json_num_array(arr)
  if nums.length() >= 3 {
    Vec3::new(nums[0], nums[1], nums[2])
  } else {
    Vec3::zero()
  }
}

///|
fn parse_quat_json(arr : Array[@json.Json]) -> Quat {
  let nums = json_num_array(arr)
  if nums.length() >= 4 {
    Quat::new(nums[0], nums[1], nums[2], nums[3]).normalize()
  } else {
    Quat::identity()
  }
}

///|
fn parse_motions_json(text : String) -> Result[MotionsDoc, String] {
  let root = @json.parse(text) catch {
    e => return Err("failed to parse motions.json: \{e.to_string()}")
  }
  let schema = json_str(root, "schema", "")
  if schema != "" && schema != "gmlewis/step/motions@1" {
    return Err("unsupported motions schema: \{schema}")
  }
  let motions : Array[MotionClip] = []

  //
  for m_json in json_array(root, "motions") {
    let tracks : Array[MotionTrack] = []
    for t_json in json_array(m_json, "tracks") {
      let pivot_mm = parse_vec3_json(json_array(t_json, "pivot_mm"))
      let trans : Array[Vec3] = []
      for tv in json_array(t_json, "translation_mm") {
        match tv {
          @json.Json::Array(a) => trans.push(parse_vec3_json(a))
          _ => ()
        }
      }
      let rots : Array[Quat] = []
      for rv in json_array(t_json, "rotation_quat") {
        match rv {
          @json.Json::Array(a) => rots.push(parse_quat_json(a))
          _ => ()
        }
      }
      tracks.push({
        target: json_str(t_json, "target", ""),
        match_mode: json_str(t_json, "match_mode", "exact").to_lower(),
        pivot_mode: json_str(t_json, "pivot_mode", "local").to_lower(),
        pivot_mm,
        translation_mm: trans,
        rotation_quat: rots,
      })
    }

    //
    let dur = json_num(m_json, "duration_s", 2.0)
    let duration_s = if dur > 0.0 { dur } else { 2.0 }
    let name = json_str(m_json, "name", "motion")
    let label = json_str(m_json, "label", name)
    motions.push({
      name,
      label,
      duration_s,
      supports_exploded: json_bool(m_json, "supports_exploded", false),
      tracks,
    })
  }
  Ok({ motions, })
}

///|
fn load_motions_file(path : String) -> Result[MotionsDoc, String] {
  let bytes = @fs.read_file_to_bytes(path) catch {
    _ => return Err("cannot read motions file: \{path}")
  }
  let text = @utf8.decode(bytes) catch {
    _ => return Err("motions file is not valid UTF-8: \{path}")
  }
  parse_motions_json(text)
}

///|
fn parse_explode_json(text : String) -> Result[ExplodeDoc, String] {
  let root = @json.parse(text) catch {
    e => return Err("failed to parse explode.json: \{e.to_string()}")
  }
  let parts : Map[String, Array[ExplodeSpec]] = Map([])
  match json_get(root, "parts") {
    Some(@json.Json::Object(map)) =>
      for k, v in map {
        let specs : Array[ExplodeSpec] = []
        let items = match v {
          @json.Json::Array(arr) => arr
          @json.Json::Object(_) => [v]
          _ => []
        }
        for item in items {
          let offset_m = parse_vec3_json(json_array(item, "offset"))
          let offset_mm = offset_m.scale(1000.0)
          let win = json_num_array(json_array(item, "window"))
          let t0 = if win.length() >= 2 {
            win[0]
          } else {
            json_num(item, "t0", 0.0)
          }
          let t1 = if win.length() >= 2 {
            win[1]
          } else {
            json_num(item, "t1", 1.0)
          }
          let center_arr = json_num_array(json_array(item, "center"))
          let center_mm = if center_arr.length() >= 3 {
            Some(
              Vec3::new(center_arr[0], center_arr[1], center_arr[2]).scale(
                1000.0,
              ),
            )
          } else {
            None
          }
          specs.push({ offset_mm, t0, t1, center_mm, })
        }
        parts.set(k, specs)
      }
    _ => ()
  }
  Ok({ parts, })
}

///|
fn load_explode_file(path : String) -> Result[ExplodeDoc, String] {
  let bytes = @fs.read_file_to_bytes(path) catch {
    _ => return Err("cannot read explode file: \{path}")
  }
  let text = @utf8.decode(bytes) catch {
    _ => return Err("explode file is not valid UTF-8: \{path}")
  }
  parse_explode_json(text)
}

///|
/// Mirrors `viewer.js` `sanitizeKey`: strips `/`, `[`, `]`, `.`, `:`, and whitespace.
fn sanitize_key(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    let c = ch.to_int()
    if ch == '/' ||
      ch == '[' ||
      ch == ']' ||
      ch == '.' ||
      ch == ':' ||
      c == 32 ||
      c == 9 ||
      c == 10 ||
      c == 13 {
      continue
    }
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
/// Mirrors `viewer.js` `canonicalKey`: lowercase ASCII alphanumeric only.
fn canonical_key(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    let c = ch.to_int()
    if c >= 65 && c <= 90 {
      buf.write_char((c + 32).unsafe_to_char())
    } else if (c >= 97 && c <= 122) || (c >= 48 && c <= 57) {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Strips trailing `_\d+` (e.g. `sun_gear_1` -> `sun_gear`), matching `viewer.js`.
fn strip_numeric_suffix(s : String) -> String {
  let chars = s.to_array()
  let n = chars.length()
  let mut i = n - 1
  let mut digits = 0
  while i >= 0 {
    let c = chars[i].to_int()
    if c >= 48 && c <= 57 {
      digits += 1
      i -= 1
    } else {
      break
    }
  }
  if digits > 0 && i >= 0 && chars[i] == '_' {
    let buf = StringBuilder()
    for j in 0..<i {
      buf.write_char(chars[j])
    }
    buf.to_string()
  } else {
    s
  }
}

///|
fn match_motion_target(
  node_name : String,
  target : String,
  match_mode : String,
) -> Bool {
  if node_name == "" || target == "" {
    return false
  }
  let mode = if match_mode == "" { "exact" } else { match_mode.to_lower() }
  let s_node = sanitize_key(node_name)
  let s_target = sanitize_key(target)
  let c_node = canonical_key(node_name)
  let c_target = canonical_key(target)
  let stripped_raw = strip_numeric_suffix(node_name)
  let stripped_san = strip_numeric_suffix(s_node)

  //
  if mode == "contains" {
    let lo_node = node_name.to_lower()
    let lo_target = target.to_lower()
    if find_substring(lo_node, lo_target) >= 0 {
      return true
    }
    if s_target != "" &&
      find_substring(s_node.to_lower(), s_target.to_lower()) >= 0 {
      return true
    }
    if c_target != "" && find_substring(c_node, c_target) >= 0 {
      return true
    }
    return false
  }

  //
  if mode == "prefix" {
    let lo_node = node_name.to_lower()
    let lo_target = target.to_lower()
    if lo_node.has_prefix(lo_target) {
      return true
    }
    if s_target != "" && s_node.to_lower().has_prefix(s_target.to_lower()) {
      return true
    }
    if c_target != "" && c_node.has_prefix(c_target) {
      return true
    }
    return false
  }

  //
  if node_name == target || stripped_raw == target {
    return true
  }
  if s_target != "" && (s_node == s_target || stripped_san == s_target) {
    return true
  }
  if c_target != "" &&
    (c_node == c_target || canonical_key(stripped_san) == c_target) {
    return true
  }
  false
}

///|
fn leaf_segment(name : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in name {
    if ch == '/' {
      last_slash = i
    }
    i += 1
  }
  if last_slash >= 0 && last_slash + 1 < name.length() {
    name[last_slash + 1:].to_owned()
  } else {
    name
  }
}

///|
fn motion_match_score(
  node_name : String,
  target : String,
  match_mode : String,
) -> Int32 {
  let leaf = leaf_segment(node_name)
  if match_motion_target(leaf, target, "exact") {
    return 4
  }
  if match_motion_target(leaf, target, match_mode) {
    return 3
  }
  if match_motion_target(node_name, target, "exact") {
    return 2
  }
  if match_motion_target(node_name, target, match_mode) {
    return 1
  }
  0
}

///|
fn bind_scene_motions(
  scene : Scene,
  clip : MotionClip,
  explode_doc : ExplodeDoc?,
) -> (Array[BoundPartMotion], Bool) {
  // Build sanitized lookup table for explode specs.
  let sanitized_map : Map[String, (String, Array[ExplodeSpec])] = Map([])
  match explode_doc {
    Some(doc) =>
      for k, list in doc.parts {
        sanitized_map.set(k, (k, list))
        let sk = sanitize_key(k)
        if !sanitized_map.contains(sk) {
          sanitized_map.set(sk, (sk, list))
        }
      }
    None => ()
  }
  let used_specs : Map[String, Array[Bool]] = Map([])

  //
  let bound : Array[BoundPartMotion] = []
  let mut has_explode = false
  for part in scene.parts {
    // 1. Bind explode spec if present.
    let mut exp_spec : ExplodeSpec? = None
    let lookup = match sanitized_map.get(part.name) {
      Some(v) => Some(v)
      None => {
        let sk = sanitize_key(part.name)
        match sanitized_map.get(sk) {
          Some(v) => Some(v)
          None => {
            let stripped = strip_numeric_suffix(sk)
            if stripped != sk {
              sanitized_map.get(stripped)
            } else {
              None
            }
          }
        }
      }
    }
    match lookup {
      Some((key, list)) =>
        if list.length() > 0 {
          let used = match used_specs.get(key) {
            Some(u) => u
            None => {
              let u = Array::make(list.length(), false)
              used_specs.set(key, u)
              u
            }
          }
          let mut spec_idx = -1
          if list.length() > 1 && !part.bbox.empty {
            let obj_c = part.bbox.center()
            let mut best_d = 1.0e30
            for i in 0..<list.length() {
              if used[i] {
                continue
              }
              match list[i].center_mm {
                Some(c) => {
                  let d = obj_c.sub(c).length_sq()
                  if d < best_d {
                    best_d = d
                    spec_idx = i
                  }
                }
                None => ()
              }
            }
          }
          if spec_idx < 0 {
            for i in 0..<list.length() {
              if !used[i] {
                spec_idx = i
                break
              }
            }
            if spec_idx < 0 {
              spec_idx = list.length() - 1
            }
          }
          used[spec_idx] = true
          let sp = list[spec_idx]
          if sp.offset_mm.length_sq() > 1.0e-6 {
            has_explode = true
          }
          exp_spec = Some(sp)
        }
      None => ()
    }

    //
    // 2. Bind motion track using highest specificity (leaf exact > leaf match >
    //    full exact > full match), avoiding false substring hits like "ring" in
    //    "herringbone-planetary-m3-z12/sun".
    let mut matched_track = -1
    let mut best_score = 0
    for ti in 0..<clip.tracks.length() {
      let tr = clip.tracks[ti]
      let score = motion_match_score(part.name, tr.target, tr.match_mode)
      if score > best_score {
        best_score = score
        matched_track = ti
      }
    }
    bound.push({ explode: exp_spec, track_idx: matched_track, })
  }
  (bound, has_explode)
}

///|
/// Smooth demo explode schedule across loop progress `u` in `[0, 1]`:
/// - `0.00–0.25`: assembled (`0`)
/// - `0.25–0.45`: smooth cubic ease `0 -> 1`
/// - `0.45–0.75`: exploded (`1`)
/// - `0.75–0.92`: smooth cubic ease `1 -> 0`
/// - `0.92–1.00`: assembled (`0`)
fn demo_explode_t(u_in : Double) -> Double {
  let u = clamp_d(u_in, 0.0, 1.0)
  if u < 0.25 {
    0.0
  } else if u < 0.45 {
    ease_in_out_cubic((u - 0.25) / 0.20)
  } else if u < 0.75 {
    1.0
  } else if u < 0.92 {
    1.0 - ease_in_out_cubic((u - 0.75) / 0.17)
  } else {
    0.0
  }
}

///|
fn sample_track(
  track : MotionTrack,
  motion_t : Double,
  duration_s : Double,
) -> (Vec3, Quat) {
  let n_trans = track.translation_mm.length()
  let n_rot = track.rotation_quat.length()
  let n_samples = max_i(n_trans, n_rot)
  let mut i0 = 0
  let mut i1 = 0
  let mut alpha = 0.0
  if n_samples > 1 && duration_s > 0.0 {
    let t_clamped = clamp_d(motion_t, 0.0, duration_s)
    let u = clamp_d(
      t_clamped / duration_s * (n_samples - 1).to_double(),
      0.0,
      (n_samples - 1).to_double(),
    )
    i0 = u.floor().to_int()
    i1 = min_i(n_samples - 1, i0 + 1)
    alpha = u - i0.to_double()
  }

  //
  let trans = if n_trans > 0 {
    let a = track.translation_mm[min_i(i0, n_trans - 1)]
    let b = track.translation_mm[min_i(i1, n_trans - 1)]
    a.lerp(b, alpha)
  } else {
    Vec3::zero()
  }

  //
  let rot = if n_rot > 0 {
    let a = track.rotation_quat[min_i(i0, n_rot - 1)]
    let b = track.rotation_quat[min_i(i1, n_rot - 1)]
    Quat::slerp(a, b, alpha)
  } else {
    Quat::identity()
  }
  (trans, rot)
}

///|
fn evaluate_frame_transforms(
  bound : Array[BoundPartMotion],
  clip : MotionClip,
  motion_t : Double,
  explode_t : Double,
) -> Array[PartTransform] {
  // Pre-sample each track once per frame.
  let sampled_trans : Array[Vec3] = []
  let sampled_rot : Array[Quat] = []
  for tr in clip.tracks {
    let (tv, rq) = sample_track(tr, motion_t, clip.duration_s)
    sampled_trans.push(tv)
    sampled_rot.push(rq)
  }

  //
  let out : Array[PartTransform] = []
  for b in bound {
    let explode_mm = match b.explode {
      Some(sp) => {
        let local_t = if sp.t1 > sp.t0 {
          clamp_d((explode_t - sp.t0) / (sp.t1 - sp.t0), 0.0, 1.0)
        } else {
          clamp_d(explode_t, 0.0, 1.0)
        }
        sp.offset_mm.scale(ease_in_out_cubic(local_t))
      }
      None => Vec3::zero()
    }

    //
    if b.track_idx >= 0 && b.track_idx < clip.tracks.length() {
      let tr = clip.tracks[b.track_idx]
      let pivot_mm = if tr.pivot_mode == "world" {
        Vec3::new(tr.pivot_mm.x, tr.pivot_mm.y, tr.pivot_mm.z + explode_mm.z)
      } else {
        tr.pivot_mm.add(explode_mm)
      }
      out.push({
        explode_mm,
        pivot_mm,
        rot: sampled_rot[b.track_idx],
        trans_mm: sampled_trans[b.track_idx],
        has_motion: true,
      })
    } else {
      out.push({
        explode_mm,
        pivot_mm: Vec3::zero(),
        rot: Quat::identity(),
        trans_mm: Vec3::zero(),
        has_motion: false,
      })
    }
  }
  out
}

///|
fn transform_vertex(p : Vec3, tf : PartTransform) -> Vec3 {
  let p_exp = p.add(tf.explode_mm)
  if !tf.has_motion {
    p_exp
  } else {
    tf.pivot_mm.add(tf.rot.rotate_vec3(p_exp.sub(tf.pivot_mm))).add(tf.trans_mm)
  }
}

///|
fn transform_normal(n : Vec3, tf : PartTransform) -> Vec3 {
  if !tf.has_motion {
    n
  } else {
    tf.rot.rotate_vec3(n)
  }
}
