///|
/// Fetch a curated corpus of standardized STEP references for local comparison.
///
/// Usage:
///   moon run scripts/fetch-golden-references -- --out components/testdata/golden/external
///   moon run scripts/fetch-golden-references -- --scope core --list
///   moon run scripts/fetch-golden-references -- --list-selections

///|
const API : String = "https://api.step.parts/v1"

///|
const CATALOG_COMMIT : String = "c6113328a5695b976a010a203a90fe86191769bf"

///|
const LFS_ENDPOINT : String = "https://github.com/earthtojake/step.parts.git"

///|
const USER_AGENT : String = "moonbit-step-golden-fetch/1.0"

///|
fn is_protected_reference(filename : String) -> Bool {
  filename == "brushless-motor-360kv.step" ||
  filename == "tire.step" ||
  filename == "tire-mount.step"
}

///|
fn path_basename(path : String) -> String {
  let mut last = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last = i
    }
    i = i + 1
  }
  if last >= 0 {
    path.unsafe_substring(start=last + 1, end=path.length())
  } else {
    path
  }
}

///|
async fn safe_unlink(path : String) -> Unit raise Failure {
  let name = path_basename(path)
  if is_protected_reference(name) {
    fail("refusing to delete protected local reference: \{path}")
  }
  if (@fs.exists(path) catch { _ => false }) {
    let _ = @process.run("rm", ["-f", path]) catch { _ => 0 }
  }
}

///|
fn scope_sizes(scope : String) -> Array[String]? {
  match scope {
    "core" => Some(["M2", "M2.5", "M3", "M4", "M5"])
    "extended" => Some(["M2", "M2.5", "M3", "M4", "M5", "M6", "M8"])
    _ => None
  }
}

///|
fn scope_diameters(scope : String) -> Array[Double]? {
  match scope {
    "core" => Some([1.0, 1.5, 1.6, 2.0, 2.5, 3.0, 3.2, 4.0, 5.0])
    "extended" => Some([1.0, 1.5, 1.6, 2.0, 2.5, 3.0, 3.2, 4.0, 5.0, 6.0, 8.0])
    _ => None
  }
}

///|
fn preferred_lengths(size : String) -> Array[Double] {
  match size {
    "M2" => [3.0, 5.0, 8.0, 12.0]
    "M2.5" => [4.0, 6.0, 10.0, 16.0]
    "M3" => [5.0, 8.0, 12.0, 20.0]
    "M4" => [6.0, 10.0, 16.0, 25.0]
    "M5" => [8.0, 12.0, 20.0, 30.0]
    "M6" => [10.0, 16.0, 25.0, 40.0]
    "M8" => [12.0, 20.0, 30.0, 50.0]
    _ => []
  }
}

///|
let bearing_ids : Array[String] = [
  "bearing_623_open_simple", "bearing_624_open_simple", "bearing_625_open_simple",
  "bearing_626_open_simple", "bearing_688_open_simple", "bearing_608_open_simple",
  "bearing_608zz", "bearing_6000_open_simple", "bearing_6001_open_simple", "bearing_6002_open_simple",
  "bearing_6003_open_simple", "bearing_6200_open_simple", "bearing_6201_open_simple",
  "bearing_6202_open_simple",
]

///|
let nonstandard_ids : Array[String] = [
  "profile_2020_b_slot6_a_l50", "spur_gear_m2_0_20t_bore8", "spur_gear_m2_0_40t_bore10",
]

///|
let excluded_part_ids : Array[String] = [
  "iso4032_hex_nut_m4", "iso4032_hex_nut_m5", "iso4032_hex_nut_m8", "iso_1234_cotter_pin_d1_l020_simple",
  "iso_1234_cotter_pin_d1p6_l025_simple", "iso_1234_cotter_pin_d2_l032_simple", "iso_1234_cotter_pin_d2p5_l040_simple",
  "iso_1234_cotter_pin_d3p2_l050_simple", "iso_1234_cotter_pin_d4_l063_simple", "iso_1234_cotter_pin_d5_l080_simple",
  "iso_2338_dowel_pin_d002_l006", "iso_2338_dowel_pin_d002_l020", "iso_2338_dowel_pin_d002_l060",
  "iso_2338_dowel_pin_d003_l006", "iso_2338_dowel_pin_d003_l020", "iso_2338_dowel_pin_d003_l060",
  "iso_2338_dowel_pin_d004_l008", "iso_2338_dowel_pin_d004_l020", "iso_2338_dowel_pin_d004_l060",
  "iso_2338_dowel_pin_d005_l010", "iso_2338_dowel_pin_d005_l025", "iso_2338_dowel_pin_d005_l060",
  "iso_2338_dowel_pin_d006_l012", "iso_2338_dowel_pin_d006_l030", "iso_2338_dowel_pin_d006_l060",
  "iso_2338_dowel_pin_d008_l016", "iso_2338_dowel_pin_d008_l030", "iso_2338_dowel_pin_d008_l060",
]

///|
let excluded_part_prefixes : Array[String] = [
  "iso_2338_dowel_pin_", "iso_1234_cotter_pin_", "iso_8752_slotted_spring_pin_",
  "iso_metric_cap_acorn_nut_", "iso_metric_threaded_rod_", "socket_head_cap_screw_",
]

///|
fn is_excluded_part(part_id : String) -> Bool {
  for id in excluded_part_ids {
    if part_id == id {
      return true
    }
  }
  for prefix in excluded_part_prefixes {
    if part_id.has_prefix(prefix) {
      return true
    }
  }
  false
}

///|
struct Selection {
  key : String
  label : String
  standard : String?
  family : String?
  size_field : String?
  kind : String
  length_mode : String
  default_lengths : Int32
  id_prefix : String?
  include_in_core : Bool
  include_in_extended : Bool
}

///|
fn make_selection(
  key : String,
  label : String,
  standard : String?,
  family : String?,
  size_field : String?,
  kind : String,
  length_mode : String,
  default_lengths~ : Int32 = 3,
  id_prefix~ : String? = None,
  include_in_core~ : Bool = true,
  include_in_extended~ : Bool = true,
) -> Selection {
  {
    key,
    label,
    standard,
    family,
    size_field,
    kind,
    length_mode,
    default_lengths,
    id_prefix,
    include_in_core,
    include_in_extended,
  }
}

///|
fn all_selections() -> Array[Selection] {
  [
    make_selection(
      "iso4762",
      "ISO 4762 socket head cap screws",
      Some("ISO 4762"),
      Some("socket-head-cap-screw"),
      Some("thread"),
      "screw",
      "anchors",
      default_lengths=4,
      id_prefix=Some("iso4762_"),
    ),
    make_selection(
      "iso7380",
      "ISO 7380 button head screws",
      Some("ISO 7380"),
      Some("button-head-screw"),
      Some("thread"),
      "screw",
      "anchors",
      default_lengths=3,
    ),
    make_selection(
      "iso10642",
      "ISO 10642 countersunk screws",
      Some("ISO 10642"),
      Some("countersunk-screw"),
      Some("thread"),
      "screw",
      "anchors",
      default_lengths=3,
      id_prefix=Some("iso10642_"),
    ),
    make_selection(
      "iso4017",
      "ISO 4017 hex head screws",
      Some("ISO 4017"),
      Some("hex-head-cap-screw"),
      Some("thread"),
      "screw",
      "anchors",
      default_lengths=3,
    ),
    make_selection(
      "din913",
      "DIN 913 socket set screws",
      Some("DIN 913"),
      Some("set-screw"),
      Some("thread"),
      "screw",
      "anchors",
      default_lengths=3,
      id_prefix=Some("din913_"),
    ),
    make_selection(
      "iso4032",
      "ISO 4032 hexagon regular nuts",
      Some("ISO 4032"),
      Some("hex-nut"),
      Some("thread"),
      "nut",
      "none",
    ),
    make_selection(
      "iso4035",
      "ISO 4035 thin hexagon nuts",
      Some("ISO 4035"),
      Some("thin-jam-nut"),
      Some("thread"),
      "nut",
      "none",
    ),
    make_selection(
      "din1587",
      "DIN 1587 cap nuts",
      Some("DIN 1587"),
      Some("cap-nut"),
      Some("thread"),
      "nut",
      "none",
    ),
    make_selection(
      "din557",
      "DIN 557 square nuts",
      Some("DIN 557"),
      Some("square-nut"),
      Some("thread"),
      "nut",
      "none",
    ),
    make_selection(
      "iso7091",
      "ISO 7091 plain washers (C)",
      Some("ISO 7091"),
      Some("flat-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "iso7092",
      "ISO 7092 small plain washers",
      Some("ISO 7092"),
      Some("flat-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "iso7093",
      "ISO 7093 large plain washers",
      Some("ISO 7093"),
      Some("large-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "iso7090",
      "ISO 7090 chamfered washers",
      Some("ISO 7090"),
      Some("flat-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "din125",
      "DIN 125 plain washers",
      Some("DIN 125"),
      Some("flat-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "din127",
      "DIN 127 spring washers",
      Some("DIN 127"),
      Some("spring-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "din7349",
      "DIN 7349 thick washers",
      Some("DIN 7349"),
      Some("flat-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "din93",
      "DIN 93 tab washers",
      Some("DIN 93"),
      Some("tab-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "din440",
      "DIN 440 large washers",
      Some("DIN 440"),
      Some("large-washer"),
      Some("thread"),
      "washer",
      "none",
    ),
    make_selection(
      "din471",
      "DIN 471 external retaining rings",
      Some("DIN 471"),
      Some("retaining-ring"),
      Some("thread"),
      "ring",
      "none",
      include_in_core=false,
      include_in_extended=false,
    ),
    make_selection(
      "iso2338",
      "ISO 2338 dowel pins",
      Some("ISO 2338"),
      Some("dowel-pin"),
      Some("diameter"),
      "pin",
      "spread",
      default_lengths=3,
    ),
    make_selection(
      "iso8752",
      "ISO 8752 slotted spring pins",
      Some("ISO 8752"),
      Some("slotted-spring-pin"),
      Some("diameter"),
      "pin",
      "spread",
      default_lengths=3,
    ),
    make_selection(
      "iso1234",
      "ISO 1234 cotter pins",
      Some("ISO 1234"),
      Some("cotter-pin"),
      Some("diameter"),
      "pin",
      "none",
    ),
    make_selection(
      "rods",
      "Metric threaded rods (DIN 976-compatible)",
      None,
      Some("metric-threaded-rod"),
      Some("thread"),
      "rod",
      "anchors",
      default_lengths=2,
    ),
  ]
}

///|
struct PlannedItem {
  selection : String
  selection_label : String
  record : Map[String, Json]
  size : String
  length_mm : Json
}

///|
struct CliArgs {
  out : String?
  scope : String
  lengths_per_size : Int32?
  selections : Array[String]
  parts : Array[String]
  include_rods : Bool
  include_bearings : Bool
  include_nonstandard : Bool
  retries : Int32
  delay : Double
  force : Bool
  max_files : Int32
  allow_large : Bool
  strict : Bool
  list : Bool
  list_selections : Bool
  help : Bool
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
fn usage() -> Unit {
  println(
    "Usage: fetch_golden_references [--out DIR] [--scope core|extended|all] [--lengths-per-size N] [--selection KEY]... [--part ID]... [--[no-]include-rods] [--[no-]include-bearings] [--[no-]include-nonstandard] [--retries N] [--delay SEC] [--force] [--max-files N] [--allow-large] [--strict] [--list] [--list-selections]",
  )
}

///|
fn to_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn pad_right(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let sb = StringBuilder()
  sb.write_string(s)
  for _ in 0..<(width - s.length()) {
    sb.write_char(' ')
  }
  sb.to_string()
}

///|
fn pad_left(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let sb = StringBuilder()
  for _ in 0..<(width - s.length()) {
    sb.write_char(' ')
  }
  sb.write_string(s)
  sb.to_string()
}

///|
fn json_obj(j : Json) -> Map[String, Json] {
  match j {
    Object(m) => m
    _ => Map([])
  }
}

///|
fn json_str(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_num(m : Map[String, Json], key : String) -> Double? {
  match m.get(key) {
    Some(Number(v, ..)) => Some(v)
    _ => None
  }
}

///|
fn json_bool(m : Map[String, Json], key : String) -> Bool {
  match m.get(key) {
    Some(True) => true
    _ => false
  }
}

///|
fn json_arr(m : Map[String, Json], key : String) -> Array[Json] {
  match m.get(key) {
    Some(Array(a)) => a
    _ => []
  }
}

///|
fn json_get_or_null(m : Map[String, Json], key : String) -> Json {
  match m.get(key) {
    Some(v) => v
    None => Json::null()
  }
}

///|
fn url_encode_component(s : String) -> String {
  let sb = StringBuilder()
  let hex = "0123456789ABCDEF"
  for ch in s {
    let code = ch.to_int()
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' ||
      ch == '.' ||
      ch == '~' {
      sb.write_char(ch)
    } else if ch == ' ' {
      sb.write_char('+')
    } else {
      let hi = (code >> 4) & 0xF
      let lo = code & 0xF
      sb.write_char('%')
      sb.write_char(hex[hi].to_int().unsafe_to_char())
      sb.write_char(hex[lo].to_int().unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn normalize_size(text : String) -> String {
  let sb = StringBuilder()
  for ch in text.trim().to_owned() {
    if ch == 'p' || ch == 'P' {
      sb.write_char('.')
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn match_prefixed_number(raw : String, prefix_lower : Char) -> String? {
  let s = raw.trim().to_owned()
  if s.length() == 0 {
    return None
  }
  let c0 = to_ascii_lower(s.unsafe_substring(start=0, end=1))
  if c0[0].to_int().unsafe_to_char() != prefix_lower {
    return None
  }
  let mut i = 1
  while i < s.length() &&
        (
          s[i].to_int().unsafe_to_char() == ' ' ||
          s[i].to_int().unsafe_to_char() == '\t'
        ) {
    i = i + 1
  }
  let start = i
  let mut seen_dot = false
  while i < s.length() {
    let ch = s[i].to_int().unsafe_to_char()
    if is_digit(ch) {
      i = i + 1
    } else if ch == '.' && !seen_dot && i > start {
      seen_dot = true
      i = i + 1
    } else {
      break
    }
  }
  if i == start {
    return None
  }
  let num = s.unsafe_substring(start~, end=i)
  if num.has_suffix(".") {
    return Some(num.unsafe_substring(start=0, end=num.length() - 1))
  }
  Some(num)
}

///|
fn parse_size(record : Map[String, Json], field : String) -> String? {
  let attrs = match record.get("attributes") {
    Some(Object(m)) => m
    _ => Map([])
  }
  if field == "thread" {
    let raw = match json_str(attrs, "thread") {
      Some(s) if s != "" => s
      _ =>
        match json_str(attrs, "nominalSize") {
          Some(s) => s
          None => ""
        }
    }
    match match_prefixed_number(raw, 'm') {
      Some(num) => Some("M" + normalize_size(num))
      None => None
    }
  } else if field == "diameter" {
    match attrs.get("diameterMm") {
      Some(Number(v, ..)) => Some("D" + fmt_general(v))
      Some(String(s)) if s != "" => Some("D" + normalize_size(s))
      _ => {
        let nom = match json_str(attrs, "nominalSize") {
          Some(s) => s
          None => ""
        }
        match match_prefixed_number(nom, 'd') {
          Some(num) => Some("D" + normalize_size(num))
          None => None
        }
      }
    }
  } else {
    None
  }
}

///|
fn fmt_general(v : Double) -> String {
  let iv = v.to_int()
  if (v - iv.to_double()).abs() < 1.0e-9 {
    iv.to_string()
  } else {
    v.to_string()
  }
}

///|
fn numeric_size(size : String) -> Double? {
  if size.length() < 2 {
    return None
  }
  let c0 = size[0].to_int().unsafe_to_char()
  if c0 != 'M' && c0 != 'D' {
    return None
  }
  let rest = size.unsafe_substring(start=1, end=size.length()).trim().to_owned()
  Some(@string.parse_double(rest)) catch {
    _ => None
  }
}

///|
fn size_in_scope(size : String, field : String, scope : String) -> Bool {
  if scope == "all" {
    return true
  }
  if field == "thread" {
    match scope_sizes(scope) {
      Some(list) => list.contains(size)
      None => true
    }
  } else {
    let val = match numeric_size(size) {
      Some(v) => v
      None => return false
    }
    match scope_diameters(scope) {
      Some(list) => {
        for d in list {
          if (d - val).abs() < 1.0e-9 {
            return true
          }
        }
        false
      }
      None => true
    }
  }
}

///|
fn standard_status(record : Map[String, Json], selection : Selection) -> String {
  if selection.key == "bearings" {
    return "no catalog standard designation; ISO 15 boundary dimensions verified against the library table"
  }
  if selection.key == "nonstandard" {
    return "nonstandardized catalog oracle; not a normative reference"
  }
  if selection.key == "explicit" {
    return "explicit catalog record; verify standard/provenance before use"
  }
  match selection.standard {
    None =>
      "no catalog standard designation; metric coarse thread per ISO 261/ISO 68-1 (DIN 976-compatible)"
    Some(_) => {
      let attrs = match record.get("attributes") {
        Some(Object(m)) => m
        _ => Map([])
      }
      let repr = match json_str(attrs, "threadRepresentation") {
        Some(s) if s != "" => Some(s)
        _ =>
          match json_str(attrs, "geometryRepresentation") {
            Some(s) if s != "" => Some(s)
            _ => None
          }
      }
      match repr {
        Some(r) => "catalog standard exact; geometry note: \{r}"
        None => "catalog standard exact"
      }
    }
  }
}

///|
fn round_int(v : Double) -> Int32 {
  @math.floor(v + 0.5).to_int()
}

///|
fn representative_lengths(
  records : Array[Map[String, Json]],
  selection : Selection,
  lengths_per_size : Int32,
  scope : String,
) -> Array[Map[String, Json]] {
  let by_length : Map[Double, Map[String, Json]] = Map([])
  for record in records {
    let attrs = match record.get("attributes") {
      Some(Object(m)) => m
      _ => Map([])
    }
    match json_num(attrs, "lengthMm") {
      Some(len) =>
        match by_length.get(len) {
          Some(_) => ()
          None => by_length[len] = record
        }
      None => ()
    }
  }
  let lengths : Array[Double] = []
  for k, _v in by_length {
    lengths.push(k)
  }
  lengths.sort()

  if selection.length_mode == "none" {
    if lengths.length() == 0 {
      return if records.length() > 0 { [records[0]] } else { [] }
    }
    return [by_length[lengths[0]]]
  }
  if lengths.length() == 0 {
    return []
  }
  if scope == "all" || selection.length_mode == "all" {
    return lengths.map(fn(l) { by_length[l] })
  }
  let count = if lengths_per_size > 1 { lengths_per_size } else { 1 }
  if selection.length_mode == "spread" {
    let selected : Array[Double] = if lengths.length() <= count {
      lengths
    } else if count == 1 {
      [lengths[lengths.length() / 2]]
    } else {
      let seen : Map[Int32, Bool] = Map([])
      let idxs : Array[Int32] = []
      for i in 0..<count {
        let idx = round_int(
          i.to_double() *
          (lengths.length() - 1).to_double() /
          (count - 1).to_double(),
        )
        match seen.get(idx) {
          Some(_) => ()
          None => {
            seen[idx] = true
            idxs.push(idx)
          }
        }
      }
      idxs.sort()
      idxs.map(fn(i) { lengths[i] })
    }
    return selected.map(fn(l) { by_length[l] })
  }
  // anchor mode
  let field = match selection.size_field {
    Some(f) => f
    None => "thread"
  }
  let size = match parse_size(records[0], field) {
    Some(s) => s
    None => ""
  }
  let anchors = preferred_lengths(size)
  let chosen : Array[Double] = []
  let anchor_limit = if anchors.length() < count {
    anchors.length()
  } else {
    count
  }
  for i in 0..<anchor_limit {
    let anchor = anchors[i]
    let mut best = lengths[0]
    let mut best_diff = (best - anchor).abs()
    for l in lengths {
      let diff = (l - anchor).abs()
      if diff < best_diff || (diff == best_diff && l < best) {
        best = l
        best_diff = diff
      }
    }
    if !chosen.contains(best) {
      chosen.push(best)
    }
  }
  if chosen.length() < count {
    let remaining = lengths.filter(fn(l) { !chosen.contains(l) })
    let need = count - chosen.length()
    if remaining.length() > 0 {
      if remaining.length() <= need {
        for l in remaining {
          chosen.push(l)
        }
      } else if need == 1 {
        chosen.push(remaining[remaining.length() / 2])
      } else {
        let seen : Map[Int32, Bool] = Map([])
        let idxs : Array[Int32] = []
        for i in 0..<need {
          let idx = round_int(
            i.to_double() *
            (remaining.length() - 1).to_double() /
            (need - 1).to_double(),
          )
          match seen.get(idx) {
            Some(_) => ()
            None => {
              seen[idx] = true
              idxs.push(idx)
            }
          }
        }
        idxs.sort()
        for idx in idxs {
          chosen.push(remaining[idx])
        }
      }
    }
  }
  let unique : Array[Double] = []
  for l in chosen {
    if !unique.contains(l) {
      unique.push(l)
    }
  }
  unique.sort()
  unique.map(fn(l) { by_length[l] })
}

///|
async fn fetch_json(url : String, retries~ : Int32 = 3) -> Json raise Failure {
  let mut last_err = "unknown error"
  for attempt in 0..<retries {
    let (code, stdout_data, stderr_data) = @process.collect_output("curl", [
      "-sSL",
      "--fail",
      "-A",
      USER_AGENT,
      url,
    ]) catch {
      err => {
        last_err = err.to_string()
        if attempt + 1 < retries {
          @async.sleep((attempt + 1) * 1000)
        }
        continue
      }
    }
    if code == 0 {
      let text = stdout_data.text() catch { _ => "" }
      let parsed = @json.parse(text) catch {
        err => {
          last_err = "json parse error: \{err}"
          if attempt + 1 < retries {
            @async.sleep((attempt + 1) * 1000)
          }
          continue
        }
      }
      return parsed
    } else {
      let err_text = stderr_data.text() catch { _ => "" }
      last_err = "curl exited \{code}: \{err_text.trim()}"
      if attempt + 1 < retries {
        @async.sleep((attempt + 1) * 1000)
      }
    }
  }
  fail("catalog request failed: \{last_err}")
}

///|
async fn fetch_items(
  params : Array[(String, String)],
) -> Array[Map[String, Json]] raise Failure {
  let items : Array[Map[String, Json]] = []
  let mut page = 1
  while true {
    let qs = StringBuilder()
    for i, kv in params {
      if i > 0 {
        qs.write_char('&')
      }
      qs.write_string(url_encode_component(kv.0))
      qs.write_char('=')
      qs.write_string(url_encode_component(kv.1))
    }
    if params.length() > 0 {
      qs.write_char('&')
    }
    qs.write_string("pageSize=500&page=\{page}")
    let url = "\{API}/parts?\{qs.to_string()}"
    let data = json_obj(fetch_json(url))
    for item in json_arr(data, "items") {
      items.push(json_obj(item))
    }
    if !json_bool(data, "hasNextPage") {
      break
    }
    page = page + 1
  }
  items
}

///|
async fn fetch_record(part_id : String) -> Map[String, Json] raise Failure {
  json_obj(fetch_json("\{API}/parts/\{part_id}"))
}

///|
async fn build_standard_plan(
  selection : Selection,
  scope : String,
  lengths_per_size : Int32,
) -> (Array[PlannedItem], Array[String]) raise Failure {
  let params : Array[(String, String)] = []
  match selection.standard {
    Some(st) => params.push(("standard", st))
    None => ()
  }
  match selection.family {
    Some(fam) => params.push(("family", fam))
    None => ()
  }
  let all_records = fetch_items(params)
  let excluded : Array[Map[String, Json]] = []
  let records : Array[Map[String, Json]] = []
  for r in all_records {
    let pid = match json_str(r, "id") {
      Some(s) => s
      None => ""
    }
    if is_excluded_part(pid) {
      excluded.push(r)
    } else {
      records.push(r)
    }
  }
  let wanted_standard = match selection.standard {
    Some(s) => to_ascii_lower(s.trim().to_owned())
    None => ""
  }
  let field = match selection.size_field {
    Some(f) => f
    None => "thread"
  }
  let filtered : Array[Map[String, Json]] = []
  for record in records {
    match selection.standard {
      Some(_) => {
        let std_obj = match record.get("standard") {
          Some(Object(m)) => m
          _ => Map([])
        }
        let actual = match json_str(std_obj, "designation") {
          Some(s) => to_ascii_lower(s.trim().to_owned())
          None => ""
        }
        if actual != wanted_standard {
          continue
        }
      }
      None => ()
    }
    match selection.family {
      Some(fam) =>
        match json_str(record, "family") {
          Some(f) if f == fam => ()
          _ => continue
        }
      None => ()
    }
    match parse_size(record, field) {
      Some(sz) if size_in_scope(sz, field, scope) => filtered.push(record)
      _ => continue
    }
  }
  match selection.id_prefix {
    Some(prefix) =>
      filtered.sort_by(fn(a, b) {
        let ida = match json_str(a, "id") {
          Some(s) => s
          None => ""
        }
        let idb = match json_str(b, "id") {
          Some(s) => s
          None => ""
        }
        let pa = if ida.has_prefix(prefix) { 0 } else { 1 }
        let pb = if idb.has_prefix(prefix) { 0 } else { 1 }
        if pa != pb {
          pa.compare(pb)
        } else {
          ida.compare(idb)
        }
      })
    None => ()
  }
  let by_size : Map[String, Array[Map[String, Json]]] = Map([])
  for record in filtered {
    match parse_size(record, field) {
      Some(sz) =>
        match by_size.get(sz) {
          Some(arr) => arr.push(record)
          None => by_size[sz] = [record]
        }
      None => ()
    }
  }
  let sizes_sorted : Array[String] = []
  for sz, _ in by_size {
    sizes_sorted.push(sz)
  }
  sizes_sorted.sort_by(fn(a, b) {
    let na = match numeric_size(a) {
      Some(v) => v
      None => 0.0
    }
    let nb = match numeric_size(b) {
      Some(v) => v
      None => 0.0
    }
    na.compare(nb)
  })

  let planned : Array[PlannedItem] = []
  let missing : Array[String] = []
  for sz in sizes_sorted {
    let group = by_size[sz]
    let chosen = representative_lengths(
      group, selection, lengths_per_size, scope,
    )
    if chosen.length() == 0 {
      missing.push("\{selection.key}: \{sz} has no usable length")
      continue
    }
    for record in chosen {
      let attrs = match record.get("attributes") {
        Some(Object(m)) => m
        _ => Map([])
      }
      planned.push({
        selection: selection.key,
        selection_label: selection.label,
        record,
        size: sz,
        length_mm: json_get_or_null(attrs, "lengthMm"),
      })
    }
  }
  let excluded_sizes : Map[String, Bool] = Map([])
  for r in excluded {
    match parse_size(r, field) {
      Some(sz) => excluded_sizes[sz] = true
      None => ()
    }
  }
  let target_sizes : Array[String]? = if scope == "all" {
    None
  } else if field == "diameter" {
    match scope_diameters(scope) {
      Some(ds) => Some(ds.map(fn(v) { "D" + fmt_general(v) }))
      None => None
    }
  } else {
    scope_sizes(scope)
  }
  match target_sizes {
    Some(ts) =>
      for sz in ts {
        if !by_size.contains(sz) && !excluded_sizes.contains(sz) {
          missing.push("\{selection.key}: no catalog record for \{sz}")
        }
      }
    None => ()
  }
  for r in excluded {
    let pid = match json_str(r, "id") {
      Some(s) => s
      None => ""
    }
    missing.push(
      "\{selection.key}: excluded by policy (violates its declared standard): \{pid}",
    )
  }
  (planned, missing)
}

///|
async fn build_bearing_plan() -> (Array[PlannedItem], Array[String]) noraise {
  let planned : Array[PlannedItem] = []
  let missing : Array[String] = []
  for part_id in bearing_ids {
    let record = fetch_record(part_id) catch {
      err => {
        missing.push("bearings: \{part_id} (\{err})")
        continue
      }
    }
    let attrs = match record.get("attributes") {
      Some(Object(m)) => m
      _ => Map([])
    }
    let sz = match json_str(attrs, "bearingCode") {
      Some(s) if s != "" => s
      _ => part_id
    }
    planned.push({
      selection: "bearings",
      selection_label: "Standard radial ball bearings (ISO 15 boundary)",
      record,
      size: sz,
      length_mm: json_get_or_null(attrs, "widthMm"),
    })
  }
  (planned, missing)
}

///|
async fn build_nonstandard_plan() -> (Array[PlannedItem], Array[String]) noraise {
  let planned : Array[PlannedItem] = []
  let missing : Array[String] = []
  for part_id in nonstandard_ids {
    let record = fetch_record(part_id) catch {
      err => {
        missing.push("nonstandard: \{part_id} (\{err})")
        continue
      }
    }
    planned.push({
      selection: "nonstandard",
      selection_label: "Non-standardized gear/profile oracles",
      record,
      size: part_id,
      length_mm: Json::null(),
    })
  }
  (planned, missing)
}

///|
fn selection_matches(selection : Selection, wanted : Array[String]) -> Bool {
  if wanted.length() == 0 {
    return true
  }
  let std_low = match selection.standard {
    Some(s) => to_ascii_lower(s.trim().to_owned())
    None => ""
  }
  let key_low = to_ascii_lower(selection.key)
  let lbl_low = to_ascii_lower(selection.label)
  for w in wanted {
    let needle = to_ascii_lower(w.trim().to_owned())
    if needle == key_low || needle == lbl_low || needle == std_low {
      return true
    }
  }
  false
}

///|
async fn plan_for_args(
  args : CliArgs,
) -> (Array[PlannedItem], Array[String]) raise Failure {
  if args.parts.length() > 0 {
    let planned : Array[PlannedItem] = []
    let missing : Array[String] = []
    for part_id in args.parts {
      let record = fetch_record(part_id) catch {
        err => {
          missing.push("explicit: \{part_id} (\{err})")
          continue
        }
      }
      let attrs = match record.get("attributes") {
        Some(Object(m)) => m
        _ => Map([])
      }
      let sz = match json_str(attrs, "nominalSize") {
        Some(s) if s != "" => s
        _ => part_id
      }
      planned.push({
        selection: "explicit",
        selection_label: "Explicit --part requests",
        record,
        size: sz,
        length_mm: json_get_or_null(attrs, "lengthMm"),
      })
    }
    return (planned, missing)
  }
  let planned : Array[PlannedItem] = []
  let missing : Array[String] = []
  let explicitly_wanted = args.selections.length() > 0
  for selection in all_selections() {
    if !selection_matches(selection, args.selections) {
      continue
    }
    if !explicitly_wanted {
      if args.scope == "core" && !selection.include_in_core {
        continue
      }
      if args.scope == "extended" && !selection.include_in_extended {
        continue
      }
    }
    if selection.key == "rods" && !args.include_rods {
      continue
    }
    let lengths = match args.lengths_per_size {
      Some(n) => n
      None => selection.default_lengths
    }
    let (sp, sm) = build_standard_plan(selection, args.scope, lengths)
    for item in sp {
      planned.push(item)
    }
    for m in sm {
      missing.push(m)
    }
  }
  let bearing_sel = make_selection(
    "bearings",
    "Standard radial ball bearings",
    None,
    None,
    None,
    "bearing",
    "none",
  )
  if args.include_bearings && selection_matches(bearing_sel, args.selections) {
    let (bp, bm) = build_bearing_plan()
    for item in bp {
      planned.push(item)
    }
    for m in bm {
      missing.push(m)
    }
  }
  let nonstd_sel = make_selection(
    "nonstandard",
    "Non-standardized gear/profile oracles",
    None,
    None,
    None,
    "mixed",
    "none",
  )
  if args.include_nonstandard && selection_matches(nonstd_sel, args.selections) {
    let (np, nm) = build_nonstandard_plan()
    for item in np {
      planned.push(item)
    }
    for m in nm {
      missing.push(m)
    }
  }
  let deduped : Array[PlannedItem] = []
  let seen : Map[String, Bool] = Map([])
  for item in planned {
    let pid = match json_str(item.record, "id") {
      Some(s) => s
      None => ""
    }
    if seen.contains(pid) {
      continue
    }
    seen[pid] = true
    deduped.push(item)
  }
  (deduped, missing)
}

///|
async fn lfs_download_once(
  oid : String,
  size : Int32,
  destination : String,
) -> Unit raise Failure {
  let payload = Json::object(
    Map([
      ("operation", Json::string("download")),
      ("transfers", Json::array([Json::string("basic")])),
      (
        "objects",
        Json::array([
          Json::object(
            Map([
              ("oid", Json::string(oid)),
              ("size", Json::number(size.to_double())),
            ]),
          ),
        ]),
      ),
    ]),
  ).stringify()
  let (r_in, w_in) = @process.write_to_process() catch {
    err => fail("pipe failed: \{err}")
  }
  let _ = w_in.write(payload) catch { _ => () }
  w_in.close()
  let (code, stdout_data, stderr_data) = @process.collect_output(
    "curl",
    [
      "-sSL",
      "--fail",
      "-H",
      "Accept: application/vnd.git-lfs+json",
      "-H",
      "Content-Type: application/vnd.git-lfs+json",
      "-X",
      "POST",
      "--data-binary",
      "@-",
      "\{LFS_ENDPOINT}/info/lfs/objects/batch",
    ],
    stdin=r_in,
  ) catch {
    err => fail("LFS batch curl failed: \{err}")
  }
  if code != 0 {
    let err_s = stderr_data.text() catch { _ => "" }
    fail("LFS batch HTTP error (exit \{code}): \{err_s}")
  }
  let batch_text = stdout_data.text() catch { _ => "" }
  let batch = json_obj(
    @json.parse(batch_text) catch {
      err => fail("LFS batch JSON parse error: \{err}")
    },
  )
  let objects = json_arr(batch, "objects")
  if objects.length() == 0 {
    fail("LFS batch response has no download action")
  }
  let obj0 = json_obj(objects[0])
  let actions = match obj0.get("actions") {
    Some(Object(m)) => m
    _ => fail("LFS batch response has no download action")
  }
  let dl = match actions.get("download") {
    Some(Object(m)) => m
    _ => fail("LFS batch response has no download action")
  }
  let href = match json_str(dl, "href") {
    Some(h) => h
    None => fail("LFS batch response has no href")
  }
  let dl_code = @process.run("curl", [
    "-sSL",
    "--fail",
    "-A",
    USER_AGENT,
    href,
    "-o",
    destination,
  ]) catch {
    err => fail("LFS object download failed: \{err}")
  }
  if dl_code != 0 {
    fail("LFS object curl exited \{dl_code}")
  }
}

///|
async fn lfs_download(
  oid : String,
  size : Int32,
  destination : String,
  retries : Int32,
) -> Unit raise Failure {
  let mut last_err = "unknown error"
  for attempt in 0..<retries {
    let ok = try {
      lfs_download_once(oid, size, destination)
      true
    } catch {
      err => {
        last_err = err.to_string()
        safe_unlink(destination) catch {
          _ => ()
        }
        false
      }
    }
    if ok {
      return
    }
    if attempt + 1 < retries {
      @async.sleep((attempt + 1) * 1000)
    }
  }
  fail("LFS download failed after \{retries} attempts: \{last_err}")
}

///|
async fn download(
  url : String,
  destination : String,
  oid : String,
  size : Int32,
  retries : Int32,
) -> Unit raise Failure {
  let lfs_err : String? = try {
    lfs_download(oid, size, destination, retries)
    None
  } catch {
    err => Some(err.to_string())
  }
  if lfs_err is None {
    return
  }
  let mut last_err = "unknown error"
  for attempt in 0..<retries {
    let code = @process.run("curl", [
      "-sSL",
      "--fail",
      "-A",
      USER_AGENT,
      url,
      "-o",
      destination,
    ]) catch {
      err => {
        last_err = err.to_string()
        safe_unlink(destination) catch {
          _ => ()
        }
        if attempt + 1 < retries {
          @async.sleep((attempt + 1) * 1000)
        }
        continue
      }
    }
    if code == 0 {
      return
    }
    last_err = "curl exited \{code}"
    safe_unlink(destination) catch {
      _ => ()
    }
    if attempt + 1 < retries {
      @async.sleep((attempt + 1) * 1000)
    }
  }
  let lfs_msg = match lfs_err {
    Some(s) => s
    None => ""
  }
  fail("download failed; LFS: \{lfs_msg}; direct URL: \{last_err}")
}

///|
fn bytes_to_hex(digest : FixedArray[Byte]) -> String {
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for b in digest {
    let v = b.to_int()
    sb.write_char(hex[(v >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[v & 0xF].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
async fn file_sha256(path : String) -> (String, Int32) raise Failure {
  let data = @fs.read_file(path) catch {
    err => fail("cannot read \{path}: \{err}")
  }
  let bytes = data.binary()
  let digest = @crypto.sha256(bytes)
  (bytes_to_hex(digest), bytes.length())
}

///|
async fn write_sidecars(
  destination : String,
  sha256 : String,
  size : Int32,
) -> Unit {
  @fs.write_file(destination + ".sha256", sha256 + "\n") catch {
    _ => ()
  }
  @fs.write_file(destination + ".bytes", "\{size}\n") catch {
    _ => ()
  }
}

///|
fn print_selection_table() -> Unit {
  println(
    "\{pad_right("key", 14)} \{pad_right("sizes", 8)} \{pad_right("kind", 8)} selection",
  )
  let sb = StringBuilder()
  for _ in 0..<100 {
    sb.write_char('-')
  }
  println(sb.to_string())
  for selection in all_selections() {
    let sizes = match selection.size_field {
      Some("thread") => "M2-M5"
      Some("diameter") => "D1-D5"
      _ => "n/a"
    }
    println(
      "\{pad_right(selection.key, 14)} \{pad_right(sizes, 8)} \{pad_right(selection.kind, 8)} \{selection.label}",
    )
  }
  println(
    "\{pad_right("bearings", 14)} \{pad_right("n/a", 8)} \{pad_right("bearing", 8)} Common radial ball bearings",
  )
  println(
    "\{pad_right("nonstandard", 14)} \{pad_right("n/a", 8)} \{pad_right("mixed", 8)} Optional gear/profile oracles",
  )
}

///|
fn parse_args(argv : Array[String]) -> Result[CliArgs, String] {
  let mut out : String? = None
  let mut scope = "core"
  let mut lengths_per_size : Int32? = None
  let selections : Array[String] = []
  let parts : Array[String] = []
  let mut include_rods = true
  let mut include_bearings = true
  let mut include_nonstandard = true
  let mut retries = 3
  let mut delay = 0.2
  let mut force = false
  let mut max_files = 600
  let mut allow_large = false
  let mut strict = false
  let mut list = false
  let mut list_selections = false
  let mut help = false

  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      help = true
    } else if arg == "--out" && i < argv.length() {
      out = Some(argv[i])
      i = i + 1
    } else if arg == "--scope" && i < argv.length() {
      let s = argv[i]
      i = i + 1
      if s != "core" && s != "extended" && s != "all" {
        return Err("invalid --scope: \{s} (expected core, extended, or all)")
      }
      scope = s
    } else if arg == "--lengths-per-size" && i < argv.length() {
      let parsed : Int32? = Some(@string.parse_int(argv[i])) catch { _ => None }
      match parsed {
        Some(n) => lengths_per_size = Some(n)
        None => return Err("invalid --lengths-per-size: \{argv[i]}")
      }
      i = i + 1
    } else if arg == "--selection" && i < argv.length() {
      selections.push(argv[i])
      i = i + 1
    } else if arg == "--part" && i < argv.length() {
      parts.push(argv[i])
      i = i + 1
    } else if arg == "--include-rods" {
      include_rods = true
    } else if arg == "--no-include-rods" {
      include_rods = false
    } else if arg == "--include-bearings" {
      include_bearings = true
    } else if arg == "--no-include-bearings" {
      include_bearings = false
    } else if arg == "--include-nonstandard" {
      include_nonstandard = true
    } else if arg == "--no-include-nonstandard" {
      include_nonstandard = false
    } else if arg == "--retries" && i < argv.length() {
      let parsed : Int32? = Some(@string.parse_int(argv[i])) catch { _ => None }
      match parsed {
        Some(n) => retries = n
        None => return Err("invalid --retries: \{argv[i]}")
      }
      i = i + 1
    } else if arg == "--delay" && i < argv.length() {
      let parsed : Double? = Some(@string.parse_double(argv[i])) catch {
        _ => None
      }
      match parsed {
        Some(d) => delay = d
        None => return Err("invalid --delay: \{argv[i]}")
      }
      i = i + 1
    } else if arg == "--force" {
      force = true
    } else if arg == "--max-files" && i < argv.length() {
      let parsed : Int32? = Some(@string.parse_int(argv[i])) catch { _ => None }
      match parsed {
        Some(n) => max_files = n
        None => return Err("invalid --max-files: \{argv[i]}")
      }
      i = i + 1
    } else if arg == "--allow-large" {
      allow_large = true
    } else if arg == "--strict" {
      strict = true
    } else if arg == "--list" {
      list = true
    } else if arg == "--list-selections" {
      list_selections = true
    } else {
      return Err("unknown argument: \{arg}")
    }
  }
  Ok({
    out,
    scope,
    lengths_per_size,
    selections,
    parts,
    include_rods,
    include_bearings,
    include_nonstandard,
    retries,
    delay,
    force,
    max_files,
    allow_large,
    strict,
    list,
    list_selections,
    help,
  })
}

///|
fn find_selection_or_default(key : String, label : String) -> Selection {
  for s in all_selections() {
    if s.key == key {
      return s
    }
  }
  make_selection(key, label, None, None, None, "mixed", "none")
}

///|
async fn main {
  let raw_args = @env.args()[1:].to_owned()
  let args = match parse_args(raw_args) {
    Ok(a) => a
    Err(msg) => {
      eprintln("error: \{msg}")
      usage()
      @env.exit(2)
      return
    }
  }
  if args.help {
    usage()
    return
  }
  if args.list_selections {
    print_selection_table()
    return
  }
  let (planned, missing) = plan_for_args(args) catch {
    err => {
      eprintln("error: \{err}")
      @env.exit(1)
      return
    }
  }
  if planned.length() == 0 && missing.length() == 0 {
    eprintln("No items selected.")
    @env.exit(2)
    return
  }
  let count_by_sel : Map[String, Int32] = Map([])
  for item in planned {
    let prev = match count_by_sel.get(item.selection) {
      Some(v) => v
      None => 0
    }
    count_by_sel[item.selection] = prev + 1
  }
  let sel_keys : Array[String] = []
  for k, _ in count_by_sel {
    sel_keys.push(k)
  }
  sel_keys.sort()
  println("Scope: \{args.scope}")
  for k in sel_keys {
    println("  \{pad_right(k, 14)} \{pad_left(count_by_sel[k].to_string(), 4)}")
  }
  println(
    "  \{pad_right("TOTAL", 14)} \{pad_left(planned.length().to_string(), 4)}",
  )
  if missing.length() > 0 {
    println("  missing/warnings: \{missing.length()}")
    let show = if missing.length() < 12 { missing.length() } else { 12 }
    for i in 0..<show {
      println("    - \{missing[i]}")
    }
    if missing.length() > 12 {
      println("    - ... \{missing.length() - 12} more (see fetch-report.json)")
    }
  }
  if args.list {
    for item in planned {
      let pid = match json_str(item.record, "id") {
        Some(s) => s
        None => ""
      }
      println("\{pid}  [\{item.selection}]")
    }
    return
  }
  if args.max_files > 0 &&
    planned.length() > args.max_files &&
    !args.allow_large {
    eprintln(
      "Refusing to download \{planned.length()} files (cap \{args.max_files}). Use --allow-large or raise --max-files.",
    )
    @env.exit(3)
    return
  }
  let out_dir = match args.out {
    Some(o) if o != "" => o
    _ => {
      eprintln("--out is required unless --list is used.")
      @env.exit(2)
      return
    }
  }
  let _ = @process.run("mkdir", ["-p", out_dir]) catch { _ => 0 }

  let mut downloaded = 0
  let mut cached = 0
  let mut failed = 0
  let items_json : Array[Json] = []
  let failures_json : Array[Json] = []

  for idx, item in planned {
    let index = idx + 1
    let record = item.record
    let part_id = match json_str(record, "id") {
      Some(s) => s
      None => ""
    }
    let step_url = match json_str(record, "stepUrl") {
      Some(s) => s
      None => ""
    }
    let expected_sha = match json_str(record, "sha256") {
      Some(s) => s
      None => ""
    }
    let expected_size = match json_num(record, "byteSize") {
      Some(v) => v.to_int()
      None => 0
    }
    let filename = "\{part_id}.step"
    let destination = "\{out_dir}/\{filename}"
    if is_protected_reference(filename) {
      eprintln(
        "refusing to overwrite protected local reference: \{destination}",
      )
      @env.exit(1)
      return
    }
    let sel_obj = find_selection_or_default(
      item.selection,
      item.selection_label,
    )
    let entry : Map[String, Json] = Map([
      ("group", Json::string(item.selection)),
      ("selection", Json::string(item.selection_label)),
      ("id", Json::string(part_id)),
      ("name", json_get_or_null(record, "name")),
      ("standard", json_get_or_null(record, "standard")),
      ("standard_status", Json::string(standard_status(record, sel_obj))),
      ("family", json_get_or_null(record, "family")),
      ("size", Json::string(item.size)),
      ("length_mm", item.length_mm),
      ("attributes", json_get_or_null(record, "attributes")),
      ("source_page", json_get_or_null(record, "pageUrl")),
      ("download_url", Json::string(step_url)),
      ("filename", Json::string(filename)),
      ("sha256", Json::string(expected_sha)),
      ("byte_size", Json::number(expected_size.to_double())),
      ("source", Json::string("open-source step.parts corpus")),
    ])
    let temp = destination + ".part"
    try {
      let dest_exists = @fs.exists(destination) catch { _ => false }
      if dest_exists && !args.force {
        let (actual_sha, actual_size) = file_sha256(destination)
        if actual_sha == expected_sha && actual_size == expected_size {
          write_sidecars(destination, actual_sha, actual_size)
          entry["status"] = Json::string("cached")
          entry["checksum_verified"] = Json::boolean(true)
          cached = cached + 1
          items_json.push(Json::object(entry))
          println("[\{index}/\{planned.length()}] cached  \{filename}")
          continue
        }
      }
      safe_unlink(temp)
      download(step_url, temp, expected_sha, expected_size, args.retries)
      let (actual_sha, actual_size) = file_sha256(temp)
      if actual_sha != expected_sha {
        fail("sha256 mismatch: \{actual_sha} != \{expected_sha}")
      }
      if actual_size != expected_size {
        fail("byte size mismatch: \{actual_size} != \{expected_size}")
      }
      safe_unlink(destination)
      let mv_code = @process.run("mv", ["-f", temp, destination]) catch {
        err => fail("mv failed: \{err}")
      }
      if mv_code != 0 {
        fail("mv exited \{mv_code}")
      }
      write_sidecars(destination, actual_sha, actual_size)
      if args.delay > 0.0 {
        @async.sleep((args.delay * 1000.0).to_int())
      }
      entry["status"] = Json::string("downloaded")
      entry["checksum_verified"] = Json::boolean(true)
      downloaded = downloaded + 1
      items_json.push(Json::object(entry))
      println(
        "[\{index}/\{planned.length()}] OK      \{filename} \{actual_size} bytes sha256=\{actual_sha}",
      )
    } catch {
      err => {
        safe_unlink(temp) catch {
          _ => ()
        }
        entry["status"] = Json::string("failed")
        entry["checksum_verified"] = Json::boolean(false)
        entry["error"] = Json::string(err.to_string())
        failed = failed + 1
        failures_json.push(
          Json::object(
            Map([
              ("id", Json::string(part_id)),
              ("error", Json::string(err.to_string())),
            ]),
          ),
        )
        items_json.push(Json::object(entry))
        eprintln("[\{index}/\{planned.length()}] FAIL    \{part_id}: \{err}")
      }
    }
  }

  let report = Json::object(
    Map([
      ("catalog", Json::string("step.parts")),
      ("catalog_commit", Json::string(CATALOG_COMMIT)),
      ("api", Json::string(API)),
      ("scope", Json::string(args.scope)),
      ("source", Json::string("open-source step.parts corpus")),
      (
        "counts",
        Json::object(
          Map([
            ("planned", Json::number(planned.length().to_double())),
            ("downloaded", Json::number(downloaded.to_double())),
            ("cached", Json::number(cached.to_double())),
            ("failed", Json::number(failed.to_double())),
            ("missing", Json::number(missing.length().to_double())),
          ]),
        ),
      ),
      ("missing", Json::array(missing.map(Json::string))),
      ("items", Json::array(items_json)),
      ("failures", Json::array(failures_json)),
    ]),
  )
  let report_path = "\{out_dir}/fetch-report.json"
  @fs.write_file(report_path, report.stringify(indent=2) + "\n") catch {
    err => {
      eprintln("error: failed to write \{report_path}: \{err}")
      @env.exit(1)
      return
    }
  }
  println(
    "Summary: planned=\{planned.length()} downloaded=\{downloaded} cached=\{cached} failed=\{failed} missing=\{missing.length()}",
  )
  println("wrote \{report_path}")
  if failed > 0 {
    @env.exit(1)
    return
  }
  if args.strict && missing.length() > 0 {
    @env.exit(1)
    return
  }
}
