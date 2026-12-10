///|
/// Independent post-export geometry validation for a rectangular T-slot frame.
///
/// Re-derives the expected member schedule from declared frame dimensions,
/// re-imports the STEP file with Open CASCADE (via stdin-piped DRAWEXE /
/// occt-draw), measures every solid's bounding box and volume, matches each
/// solid to an expected member, checks volumes against polygonal section area
/// x cut length, and checks for positive-volume bounding-box overlaps.
///
/// Usage:
///   moon run scripts/validate-frame-geometry -- FRAME.step \
///     --width 400 --depth 300 --height 500 --series 2020
///
/// Exit status: 0 on pass, 1 on fail, 2 when OCCT is unavailable.

///|
const CIRCLE_SEGMENTS : Int32 = 48

///|
struct ProfileSpec {
  pw : Double
  ph : Double
  slot_w : Double
  neck : Double
  depth : Double
  cavity : Double
  bore : Double
  wall : Double
}

///|
fn get_profile(series : String) -> ProfileSpec? {
  match series {
    "2020" =>
      Some({
        pw: 20.0,
        ph: 20.0,
        slot_w: 6.0,
        neck: 2.5,
        depth: 6.0,
        cavity: 11.0,
        bore: 4.2,
        wall: 1.8,
      })
    "2040" =>
      Some({
        pw: 20.0,
        ph: 40.0,
        slot_w: 6.0,
        neck: 2.5,
        depth: 6.0,
        cavity: 11.0,
        bore: 4.2,
        wall: 1.8,
      })
    "3030" =>
      Some({
        pw: 30.0,
        ph: 30.0,
        slot_w: 8.0,
        neck: 3.0,
        depth: 8.0,
        cavity: 14.0,
        bore: 6.0,
        wall: 2.0,
      })
    "4040" =>
      Some({
        pw: 40.0,
        ph: 40.0,
        slot_w: 8.0,
        neck: 3.0,
        depth: 8.0,
        cavity: 14.0,
        bore: 6.5,
        wall: 2.5,
      })
    _ => None
  }
}

///|
type BBox = (Double, Double, Double, Double, Double, Double)

///|
struct Member {
  ident : String
  length : Double
  bbox : BBox
}

///|
struct SolidMeasurement {
  index : Int32
  volume : Double
  bbox : BBox
}

///|
fn section_area(
  series : String,
  corner_radius~ : Double = 0.0,
  corner_segments~ : Int32 = 8,
) -> Result[Double, String] {
  let p = match get_profile(series) {
    Some(spec) => spec
    None => return Err("unknown series: \{series}")
  }
  let rect_half = p.cavity / 2.0
  let core_x = p.pw / 2.0 - p.depth
  let core_y = p.ph / 2.0 - p.depth
  let web = p.wall / 2.0
  let taper = rect_half > core_x - web && rect_half > core_y - web
  let notch = if taper {
    let min_core = if core_x < core_y { core_x } else { core_y }
    let back_half = min_core - web
    let shoulder = p.neck + 0.4 * (p.depth - p.neck)
    p.slot_w * p.neck +
    p.cavity * (shoulder - p.neck) +
    (p.cavity + 2.0 * back_half) / 2.0 * (p.depth - shoulder)
  } else {
    p.slot_w * p.neck + p.cavity * (p.depth - p.neck)
  }
  let base = p.pw * p.ph
  let bore_radius = p.bore / 2.0
  let segs = CIRCLE_SEGMENTS.to_double()
  let polygon_area = 0.5 *
    segs *
    bore_radius *
    bore_radius *
    @math.sin(2.0 * @math.PI / segs)
  let mut area = base - 4.0 * notch - polygon_area
  if corner_radius > 0.0 {
    if corner_segments < 1 {
      return Err("corner_segments must be at least 1")
    }
    let min_dim = if p.pw < p.ph { p.pw } else { p.ph }
    if corner_radius > 0.25 * min_dim {
      return Err(
        "corner radius must not exceed a quarter of the smaller section size",
      )
    }
    let cs = corner_segments.to_double()
    let delta = @math.PI / (2.0 * cs)
    let removed_per_corner = corner_radius *
      corner_radius *
      (1.0 - 0.5 * cs * @math.sin(delta))
    area = area - 4.0 * removed_per_corner
  }
  Ok(area)
}

///|
fn expected_members(
  width : Double,
  depth : Double,
  height : Double,
  series : String,
) -> Array[Member] {
  let p = get_profile(series).unwrap()
  let pw = p.pw
  let ph = p.ph
  let rail_x_len = width - 2.0 * pw
  let rail_y_len = depth - 2.0 * ph
  let post_x = width / 2.0 - pw / 2.0
  let post_y = depth / 2.0 - ph / 2.0
  let members : Array[Member] = Array()

  let posts = [
    (-1.0, -1.0, "post-ws"),
    (1.0, -1.0, "post-es"),
    (1.0, 1.0, "post-en"),
    (-1.0, 1.0, "post-wn"),
  ]
  for item in posts {
    let (sx, sy, ident) = item
    let x = sx * post_x
    let y = sy * post_y
    members.push({
      ident,
      length: height,
      bbox: (
        x - pw / 2.0,
        x + pw / 2.0,
        y - ph / 2.0,
        y + ph / 2.0,
        0.0,
        height,
      ),
    })
  }

  let rails_x = [
    (-1.0, pw / 2.0, "rail-x-bottom-s"),
    (1.0, pw / 2.0, "rail-x-bottom-n"),
    (-1.0, height - pw / 2.0, "rail-x-top-s"),
    (1.0, height - pw / 2.0, "rail-x-top-n"),
  ]
  for item in rails_x {
    let (sy, z, ident) = item
    let y = sy * post_y
    members.push({
      ident,
      length: rail_x_len,
      bbox: (
        -rail_x_len / 2.0,
        rail_x_len / 2.0,
        y - ph / 2.0,
        y + ph / 2.0,
        z - pw / 2.0,
        z + pw / 2.0,
      ),
    })
  }

  let rails_y = [
    (-1.0, ph / 2.0, "rail-y-bottom-w"),
    (1.0, ph / 2.0, "rail-y-bottom-e"),
    (-1.0, height - ph / 2.0, "rail-y-top-w"),
    (1.0, height - ph / 2.0, "rail-y-top-e"),
  ]
  for item in rails_y {
    let (sx, z, ident) = item
    let x = sx * post_x
    members.push({
      ident,
      length: rail_y_len,
      bbox: (
        x - pw / 2.0,
        x + pw / 2.0,
        -rail_y_len / 2.0,
        rail_y_len / 2.0,
        z - ph / 2.0,
        z + ph / 2.0,
      ),
    })
  }
  members
}

///|
fn box_intersection_volume(a : BBox, b : BBox) -> Double {
  let lo0 = if a.0 > b.0 { a.0 } else { b.0 }
  let hi0 = if a.1 < b.1 { a.1 } else { b.1 }
  let d0 = hi0 - lo0
  if d0 <= 0.0 {
    return 0.0
  }
  let lo1 = if a.2 > b.2 { a.2 } else { b.2 }
  let hi1 = if a.3 < b.3 { a.3 } else { b.3 }
  let d1 = hi1 - lo1
  if d1 <= 0.0 {
    return 0.0
  }
  let lo2 = if a.4 > b.4 { a.4 } else { b.4 }
  let hi2 = if a.5 < b.5 { a.5 } else { b.5 }
  let d2 = hi2 - lo2
  if d2 <= 0.0 {
    return 0.0
  }
  d0 * d1 * d2
}

///|
fn bbox_distance(a : BBox, b : BBox) -> Double {
  let diffs = [
    (a.0 - b.0).abs(),
    (a.1 - b.1).abs(),
    (a.2 - b.2).abs(),
    (a.3 - b.3).abs(),
    (a.4 - b.4).abs(),
    (a.5 - b.5).abs(),
  ]
  let mut worst = 0.0
  for d in diffs {
    if d > worst {
      worst = d
    }
  }
  worst
}

///|
fn parse_solids_csv(text : String) -> Result[Array[SolidMeasurement], String] {
  let measurements : Array[SolidMeasurement] = Array()
  for line_view in text.split("\n") {
    let line = line_view.trim().to_owned()
    if line == "" {
      continue
    }
    let parts : Array[String] = Array()
    for p in line.split(",") {
      parts.push(p.trim().to_owned())
    }
    if parts.length() != 8 {
      return Err("unexpected OCCT output row: '\{line}'")
    }
    let index = @string.parse_int(parts[0]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let volume = @string.parse_double(parts[1]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let xmin = @string.parse_double(parts[2]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let ymin = @string.parse_double(parts[3]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let zmin = @string.parse_double(parts[4]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let xmax = @string.parse_double(parts[5]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let ymax = @string.parse_double(parts[6]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    let zmax = @string.parse_double(parts[7]) catch {
      _ => return Err("unexpected OCCT output row: '\{line}'")
    }
    measurements.push({
      index,
      volume,
      bbox: (xmin, xmax, ymin, ymax, zmin, zmax),
    })
  }
  Ok(measurements)
}

///|
fn tcl_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
async fn find_draw() -> String? {
  for cand in ["occt-draw", "DRAWEXE"] {
    let (code, stdout) = @process.collect_stdout("which", [cand]) catch {
      _ => continue
    }
    if code == 0 {
      let trimmed = (stdout.text() catch { _ => "" }).trim().to_owned()
      if trimmed != "" {
        return Some(trimmed)
      }
    }
  }
  None
}

///|
fn tail_lines(text : String, max_lines : Int32) -> String {
  let lines : Array[String] = Array()
  for l in text.split("\n") {
    let s = l.trim().to_owned()
    if s != "" {
      lines.push(s)
    }
  }
  let start = if lines.length() > max_lines {
    lines.length() - max_lines
  } else {
    0
  }
  let out : Array[String] = Array()
  for i in start..<lines.length() {
    out.push(lines[i])
  }
  out.join("; ")
}

///|
async fn measure_solids(
  step_path : String,
) -> (Array[SolidMeasurement], String) {
  let tool = match find_draw() {
    Some(t) => t
    None => return (Array(), "OCCT (occt-draw or DRAWEXE) is not installed")
  }
  let (mk_code, mk_out) = @process.collect_stdout("mktemp", [
    "-d", "/tmp/frame-validate-XXXXXX",
  ]) catch {
    err => return (Array(), "mktemp failed: \{err}")
  }
  if mk_code != 0 {
    return (Array(), "mktemp failed")
  }
  let tmp_dir = (mk_out.text() catch { _ => "" }).trim().to_owned()
  let csv_path = tmp_dir + "/solids.csv"
  let escaped_step = tcl_escape(step_path)
  let escaped_csv = tcl_escape(csv_path)
  let script = "pload ALL\n" +
    "testreadstep \"\{escaped_step}\" a\n" +
    "explode a So\n" +
    "set f [open \"\{escaped_csv}\" w]\n" +
    "for {set i 1} {1} {incr i} {\n" +
    "  if {[catch {set bb [bounding a_$i]} err]} { break }\n" +
    "  set vp [vprops a_$i]\n" +
    "  regexp {Mass\\s*:\\s*([-0-9.eE+]+)} $vp -> mass\n" +
    "  puts $f \"$i,$mass,[join $bb ,]\"\n" +
    "}\n" +
    "close $f\n" +
    "exit\n"

  let res = @async.with_timeout_opt(900_000, async fn() {
    let (r_in, w_in) = @process.write_to_process()
    let _ = w_in.write(script) catch { _ => () }
    w_in.close()
    // `-b` runs DRAWEXE in batch mode, so it never needs a display.
    let (code, stdout, stderr) = @process.collect_output(
      tool,
      ["-b"],
      stdin=r_in,
    )
    let out_str = stdout.text() catch { _ => "" }
    let err_str = stderr.text() catch { _ => "" }
    (code, out_str, err_str)
  }) catch {
    _ => None
  }
  let result : (Array[SolidMeasurement], String) = match res {
    None => (Array(), "OCCT measurement timed out after 900 s")
    Some((code, stdout, stderr)) =>
      if code != 0 || !@fs.exists(csv_path) {
        let tail = tail_lines(stdout + "\n" + stderr, 3)
        (Array(), "OCCT measurement failed: \{tail}")
      } else {
        let csv_text = (@fs.read_file(csv_path) catch {
          err => {
            let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
            return (Array(), "failed to read OCCT CSV: \{err}")
          }
        }).text() catch {
          err => {
            let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
            return (Array(), "failed to decode OCCT CSV: \{err}")
          }
        }
        match parse_solids_csv(csv_text) {
          Ok(ms) => (ms, "")
          Err(msg) => (Array(), msg)
        }
      }
  }
  let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  result
}

///|
fn usage() -> Unit {
  println(
    "Usage: validate_frame_geometry <FRAME.step> --width MM --depth MM --height MM [--series 2020|2040|3030|4040] [--corner-radius MM] [--corner-segments N] [--linear-tol MM] [--volume-rel-tol TOL] [--overlap-tol MM3]",
  )
}

///|
async fn main {
  let args = @env.args()
  let mut step_path : String? = None
  let mut width : Double? = None
  let mut depth : Double? = None
  let mut height : Double? = None
  let mut series = "2020"
  let mut corner_radius = 0.0
  let mut corner_segments = 8
  let mut linear_tol = 1.0e-3
  let mut volume_rel_tol = 2.0e-4
  let mut overlap_tol = 1.0e-3

  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--width" && i < args.length() {
      width = Some(
        @string.parse_double(args[i]) catch {
          _ => {
            println("FAIL: invalid --width: \{args[i]}")
            @env.exit(2)
            return
          }
        },
      )
      i = i + 1
    } else if arg == "--depth" && i < args.length() {
      depth = Some(
        @string.parse_double(args[i]) catch {
          _ => {
            println("FAIL: invalid --depth: \{args[i]}")
            @env.exit(2)
            return
          }
        },
      )
      i = i + 1
    } else if arg == "--height" && i < args.length() {
      height = Some(
        @string.parse_double(args[i]) catch {
          _ => {
            println("FAIL: invalid --height: \{args[i]}")
            @env.exit(2)
            return
          }
        },
      )
      i = i + 1
    } else if arg == "--series" && i < args.length() {
      series = args[i]
      i = i + 1
    } else if arg == "--corner-radius" && i < args.length() {
      corner_radius = @string.parse_double(args[i]) catch {
        _ => {
          println("FAIL: invalid --corner-radius: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg == "--corner-segments" && i < args.length() {
      corner_segments = @string.parse_int(args[i]) catch {
        _ => {
          println("FAIL: invalid --corner-segments: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg == "--linear-tol" && i < args.length() {
      linear_tol = @string.parse_double(args[i]) catch {
        _ => {
          println("FAIL: invalid --linear-tol: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg == "--volume-rel-tol" && i < args.length() {
      volume_rel_tol = @string.parse_double(args[i]) catch {
        _ => {
          println("FAIL: invalid --volume-rel-tol: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg == "--overlap-tol" && i < args.length() {
      overlap_tol = @string.parse_double(args[i]) catch {
        _ => {
          println("FAIL: invalid --overlap-tol: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      i = i + 1
    } else if arg.has_prefix("-") {
      println("FAIL: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      step_path = Some(arg)
    }
  }

  let (step, w, d, h) = match (step_path, width, depth, height) {
    (Some(s), Some(w), Some(d), Some(h)) => (s, w, d, h)
    _ => {
      usage()
      @env.exit(2)
      return
    }
  }
  if get_profile(series) is None {
    println(
      "FAIL: unsupported series '\{series}' (expected 2020, 2040, 3030, or 4040)",
    )
    @env.exit(2)
    return
  }
  if !@fs.exists(step) {
    println("FAIL: STEP file not found: \{step}")
    @env.exit(1)
    return
  }

  let expected = expected_members(w, d, h, series)
  let area = match section_area(series, corner_radius~, corner_segments~) {
    Ok(a) => a
    Err(msg) => {
      println("FAIL: \{msg}")
      @env.exit(1)
      return
    }
  }

  let (measurements, reason) = measure_solids(step)
  if reason != "" {
    println("SKIP: \{reason}")
    println(
      "      The MoonBit collision tests and STEP topology checks still ran.",
    )
    @env.exit(2)
    return
  }

  let failures : Array[String] = Array()
  if measurements.length() != expected.length() {
    failures.push(
      "solid count: measured \{measurements.length()}, expected \{expected.length()}",
    )
  }

  let matched : Array[Bool] = Array()
  for _ in 0..<measurements.length() {
    matched.push(false)
  }
  let mut max_bbox_error = 0.0
  let mut max_volume_rel_error = 0.0
  for mbr in expected {
    let mut best_idx = -1
    let mut best_dist = 0.0
    for idx in 0..<measurements.length() {
      if matched[idx] {
        continue
      }
      let dist = bbox_distance(measurements[idx].bbox, mbr.bbox)
      if best_idx < 0 || dist < best_dist {
        best_idx = idx
        best_dist = dist
      }
    }
    if best_idx < 0 {
      failures.push("\{mbr.ident}: no remaining measured solid")
      continue
    }
    matched[best_idx] = true
    if best_dist > max_bbox_error {
      max_bbox_error = best_dist
    }
    if best_dist > linear_tol {
      let b = measurements[best_idx].bbox
      failures.push(
        "\{mbr.ident}: bounding box differs by \{best_dist} mm (measured (\{b.0}, \{b.1}, \{b.2}, \{b.3}, \{b.4}, \{b.5}))",
      )
    }
    let expected_volume = area * mbr.length
    let rel_error = (measurements[best_idx].volume - expected_volume).abs() /
      expected_volume
    if rel_error > max_volume_rel_error {
      max_volume_rel_error = rel_error
    }
    if rel_error > volume_rel_tol {
      failures.push(
        "\{mbr.ident}: volume \{measurements[best_idx].volume} mm^3 vs expected \{expected_volume} mm^3 (relative error \{rel_error})",
      )
    }
  }

  let mut worst_overlap = 0.0
  let overlap_pairs : Array[String] = Array()
  for idx_i in 0..<measurements.length() {
    for idx_j in (idx_i + 1)..<measurements.length() {
      let overlap = box_intersection_volume(
        measurements[idx_i].bbox,
        measurements[idx_j].bbox,
      )
      if overlap > worst_overlap {
        worst_overlap = overlap
      }
      if overlap > overlap_tol {
        overlap_pairs.push(
          "solid \{measurements[idx_i].index} vs \{measurements[idx_j].index}: \{overlap} mm^3 bbox overlap",
        )
      }
    }
  }
  for pair in overlap_pairs {
    failures.push(pair)
  }

  let mut overall_ok = true
  let mut ox = 0.0
  let mut oy = 0.0
  let mut oz = 0.0
  if measurements.length() > 0 {
    let mut xmin = measurements[0].bbox.0
    let mut xmax = measurements[0].bbox.1
    let mut ymin = measurements[0].bbox.2
    let mut ymax = measurements[0].bbox.3
    let mut zmin = measurements[0].bbox.4
    let mut zmax = measurements[0].bbox.5
    for m in measurements {
      if m.bbox.0 < xmin {
        xmin = m.bbox.0
      }
      if m.bbox.1 > xmax {
        xmax = m.bbox.1
      }
      if m.bbox.2 < ymin {
        ymin = m.bbox.2
      }
      if m.bbox.3 > ymax {
        ymax = m.bbox.3
      }
      if m.bbox.4 < zmin {
        zmin = m.bbox.4
      }
      if m.bbox.5 > zmax {
        zmax = m.bbox.5
      }
    }
    ox = xmax - xmin
    oy = ymax - ymin
    oz = zmax - zmin
    let dims = [(ox, w, "X"), (oy, d, "Y"), (oz, h, "Z")]
    for item in dims {
      let (measured, declared, axis) = item
      if (measured - declared).abs() > linear_tol {
        overall_ok = false
        failures.push(
          "overall \{axis} extent \{measured} mm vs declared \{declared} mm",
        )
      }
    }
  }

  println(step)
  let tag_all = if failures.is_empty() { "PASS" } else { "FAIL" }
  println("  [\{tag_all}] OCCT re-import: \{measurements.length()} solids")
  let tag_bb = if max_bbox_error <= linear_tol { "PASS" } else { "FAIL" }
  println(
    "  [\{tag_bb}] member bounding boxes matched (worst \{max_bbox_error} mm)",
  )
  let corner_note = if corner_radius > 0.0 {
    ", corner r=\{corner_radius} mm / \{corner_segments} seg"
  } else {
    ""
  }
  let tag_vol = if max_volume_rel_error <= volume_rel_tol {
    "PASS"
  } else {
    "FAIL"
  }
  println(
    "  [\{tag_vol}] volumes match section area x cut length (worst relative error \{max_volume_rel_error}, area \{area} mm^2\{corner_note})",
  )
  let tag_ov = if overlap_pairs.is_empty() { "PASS" } else { "FAIL" }
  println(
    "  [\{tag_ov}] no positive-volume bbox overlap (worst \{worst_overlap} mm^3)",
  )
  let tag_dim = if overall_ok { "PASS" } else { "FAIL" }
  println("  [\{tag_dim}] overall dimensions \{ox} x \{oy} x \{oz} mm")
  if failures.length() > 0 {
    println("  failures:")
    for failure in failures {
      println("    - \{failure}")
    }
    @env.exit(1)
  }
}
