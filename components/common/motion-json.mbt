///|
/// json_quote wraps `s` in escaped JSON double quotes.
fn json_quote(s : String) -> String {
  "\"" + json_escape(s) + "\""
}

///|
/// fmt_motion_num formats a finite floating-point number rounded to 6 decimal
/// places, eliminating `-0.0` and replacing non-finite values with `0.0`.
fn fmt_motion_num(v : Double) -> String {
  if !is_finite(v) {
    return "0.0"
  }
  let scaled = (v * 1000000.0).round()
  if scaled == 0.0 {
    return "0.0"
  }
  let rounded = scaled / 1000000.0
  let s = rounded.to_string()
  if s == "-0" || s == "-0.0" {
    return "0.0"
  }

  // Ensure integers still serialize cleanly with a fractional digit or valid JSON number.
  let mut has_dot_or_exp = false
  for ch in s {
    if ch == '.' || ch == 'e' || ch == 'E' {
      has_dot_or_exp = true
      break
    }
  }
  if has_dot_or_exp {
    s
  } else {
    s + ".0"
  }
}

///|
/// fmt_vec3_json formats a 3-vector as `[x, y, z]`.
fn fmt_vec3_json(v : @cad.Vec3) -> String {
  "[" +
  fmt_motion_num(v.0) +
  ", " +
  fmt_motion_num(v.1) +
  ", " +
  fmt_motion_num(v.2) +
  "]"
}

///|
/// fmt_quat_json formats a quaternion as `[x, y, z, w]`.
fn fmt_quat_json(q : Quat) -> String {
  "[" +
  fmt_motion_num(q.x) +
  ", " +
  fmt_motion_num(q.y) +
  ", " +
  fmt_motion_num(q.z) +
  ", " +
  fmt_motion_num(q.w) +
  "]"
}

///|
priv struct TrackAccumulator {
  target : String
  match_mode : MotionMatchMode
  pivot_mode : MotionPivotMode
  pivot_mm : @cad.Vec3
  translations : Array[@cad.Vec3]
  rotations : Array[Quat]
}

///|
/// motions_to_json serializes `clips` for `component_name` into deterministic
/// JSON conforming to schema `gmlewis/step/motions@1`.
pub fn motions_to_json(
  component_name : String,
  clips : Array[MotionClip],
) -> String {
  let out = StringBuilder()
  out.write_string("{\n")
  out.write_string("  \"schema\": \"gmlewis/step/motions@1\",\n")
  out.write_string("  \"component\": " + json_quote(component_name) + ",\n")
  out.write_string("  \"motions\": [")
  if !clips.is_empty() {
    out.write_string("\n")
  }
  for ci in 0..<clips.length() {
    let clip = clips[ci]
    let sample_count = clip.sample_count()
    let dur = clip.duration_s()

    // Sample the clip evenly from 0.0 to duration_s inclusive.
    let samples : Array[MotionSample] = []
    for si in 0..<sample_count {
      let t = if sample_count <= 1 {
        0.0
      } else {
        dur * si.to_double() / (sample_count - 1).to_double()
      }
      samples.push(clip.evaluate(t))
    }

    // Collect tracks in deterministic first-seen order.
    let tracks : Array[TrackAccumulator] = []
    let track_index : Map[String, Int32] = Map([])
    let joint_names_set : Map[String, Bool] = Map([])
    for si in 0..<sample_count {
      let sample = samples[si]
      for part in sample.parts {
        let key = part.target +
          "\u0000" +
          part.match_mode.to_string() +
          "\u0000" +
          part.pivot_mode.to_string()
        let tidx = match track_index.get(key) {
          Some(idx) => idx
          None => {
            let idx = tracks.length()
            track_index.set(key, idx)
            tracks.push({
              target: part.target,
              match_mode: part.match_mode,
              pivot_mode: part.pivot_mode,
              pivot_mm: part.pivot_mm,
              translations: Array::make(sample_count, (0.0, 0.0, 0.0)),
              rotations: Array::make(sample_count, Quat::identity()),
            })
            idx
          }
        }
        tracks[tidx].translations[si] = part.translation_mm
        tracks[tidx].rotations[si] = part.rotation
      }
      for jname, _ in sample.joints {
        joint_names_set.set(jname, true)
      }
    }

    // Sort joint names lexicographically for deterministic output.
    let joint_names : Array[String] = []
    for jname, _ in joint_names_set {
      joint_names.push(jname)
    }
    joint_names.sort()

    // Emit clip JSON object.
    out.write_string("    {\n")
    out.write_string("      \"name\": " + json_quote(clip.name()) + ",\n")
    out.write_string("      \"label\": " + json_quote(clip.label()) + ",\n")
    out.write_string(
      "      \"description\": " + json_quote(clip.description()) + ",\n",
    )
    out.write_string("      \"duration_s\": " + fmt_motion_num(dur) + ",\n")
    out.write_string("      \"fps\": " + clip.fps().to_string() + ",\n")
    out.write_string(
      "      \"sample_count\": " + sample_count.to_string() + ",\n",
    )
    out.write_string(
      "      \"loop\": " +
      (if clip.default_loop() { "true" } else { "false" }) +
      ",\n",
    )
    out.write_string(
      "      \"reversible\": " +
      (if clip.reversible() { "true" } else { "false" }) +
      ",\n",
    )
    out.write_string(
      "      \"supports_exploded\": " +
      (if clip.supports_exploded() { "true" } else { "false" }) +
      ",\n",
    )
    let tags = clip.tags()
    let tag_strs = tags.map(fn(t) { json_quote(t) }).join(", ")
    out.write_string("      \"tags\": [" + tag_strs + "],\n")

    // Emit part tracks.
    out.write_string("      \"tracks\": [")
    if !tracks.is_empty() {
      out.write_string("\n")
    }
    for ti in 0..<tracks.length() {
      let tr = tracks[ti]
      out.write_string("        {\n")
      out.write_string("          \"target\": " + json_quote(tr.target) + ",\n")
      out.write_string(
        "          \"match_mode\": " +
        json_quote(tr.match_mode.to_string()) +
        ",\n",
      )
      out.write_string(
        "          \"pivot_mode\": " +
        json_quote(tr.pivot_mode.to_string()) +
        ",\n",
      )
      out.write_string(
        "          \"pivot_mm\": " + fmt_vec3_json(tr.pivot_mm) + ",\n",
      )
      let trans_json = tr.translations.map(fmt_vec3_json).join(", ")
      out.write_string("          \"translation_mm\": [" + trans_json + "],\n")
      let rot_json = tr.rotations.map(fmt_quat_json).join(", ")
      out.write_string("          \"rotation_quat\": [" + rot_json + "]\n")
      out.write_string("        }")
      if ti < tracks.length() - 1 {
        out.write_string(",")
      }
      out.write_string("\n")
    }
    if tracks.is_empty() {
      out.write_string("],\n")
    } else {
      out.write_string("      ],\n")
    }

    // Emit joint tracks.
    out.write_string("      \"joint_tracks\": {")
    if !joint_names.is_empty() {
      out.write_string("\n")
    }
    for ji in 0..<joint_names.length() {
      let jname = joint_names[ji]
      let vals : Array[String] = []
      for si in 0..<sample_count {
        let v = match samples[si].joints.get(jname) {
          Some(x) => x
          None => 0.0
        }
        vals.push(fmt_motion_num(v))
      }
      out.write_string(
        "        " + json_quote(jname) + ": [" + vals.join(", ") + "]",
      )
      if ji < joint_names.length() - 1 {
        out.write_string(",")
      }
      out.write_string("\n")
    }
    if joint_names.is_empty() {
      out.write_string("}\n")
    } else {
      out.write_string("      }\n")
    }
    out.write_string("    }")
    if ci < clips.length() - 1 {
      out.write_string(",")
    }
    out.write_string("\n")
  }
  if clips.is_empty() {
    out.write_string("]\n")
  } else {
    out.write_string("  ]\n")
  }
  out.write_string("}\n")

  //
  out.to_string()
}
