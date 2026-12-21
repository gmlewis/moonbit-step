///|
/// Background export jobs for Gearbox Studio.
///
/// GPUI's C ABI has no cross-thread callbacks and no background spawning, so
/// the heavy export work cannot run on a worker thread inside the GUI process.
/// Instead the GUI re-executes this same binary with `--run-export-job`, waits
/// without blocking, and polls for the child's result file. The animation
/// timer keeps running the whole time.

///|
const EXPORT_POLL_TIMER_ID : Int64 = 107L

///|
const EXPORT_REQUEST_PATH : String = "/tmp/gearbox-studio-export-job.json"

///|
const EXPORT_RESULT_PATH : String = "/tmp/gearbox-studio-export-job-result.json"

///|
const EXPORT_PID_PATH : String = "/tmp/gearbox-studio-export-job.pid"

///|
const EXPORT_LOG_PATH : String = "/tmp/gearbox-studio-export-job.log"

///|
/// One in-flight background export. The GUI owns at most one at a time.
priv struct ExportJob {
  label : String
}

///|
fn json_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    map.set(entry.0, entry.1)
  }

  //
  @json.Json::object(map)
}

///|
fn json_get(obj : @json.Json, key : String) -> @json.Json? {
  match obj {
    @json.Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn json_double(obj : @json.Json, key : String, fallback : Double) -> Double {
  match json_get(obj, key) {
    Some(@json.Json::Number(value, ..)) => value
    _ => fallback
  }
}

///|
fn json_int(obj : @json.Json, key : String, fallback : Int32) -> Int32 {
  match json_get(obj, key) {
    Some(@json.Json::Number(value, ..)) => value.to_int()
    _ => fallback
  }
}

///|
fn json_string(obj : @json.Json, key : String, fallback : String) -> String {
  match json_get(obj, key) {
    Some(@json.Json::String(value)) => value
    _ => fallback
  }
}

///|
fn gearbox_kind_from_slug(slug : String) -> GearboxKind {
  match slug {
    "stepped" => GearboxKind::SteppedPlanetary
    "wolfrom" => GearboxKind::Wolfrom
    "cycloidal" => GearboxKind::Cycloidal
    "harmonic" => GearboxKind::Harmonic
    "flat-harmonic" => GearboxKind::FlatHarmonic
    _ => GearboxKind::Planetary
  }
}

///|
/// Serializes every setting that affects an export, plus `repo_dir`, so a
/// re-executed child can reproduce the GUI's exact output.
fn StudioState::to_export_json(self : StudioState) -> @json.Json {
  json_object([
    ("kind", @json.Json::string(self.kind.slug())),
    ("num_elbows", @json.Json::number(self.num_elbows.to_double())),
    ("plan_module_mm", @json.Json::number(self.plan_module_mm)),
    ("plan_sun_teeth", @json.Json::number(self.plan_sun_teeth.to_double())),
    (
      "plan_planet_teeth",
      @json.Json::number(self.plan_planet_teeth.to_double()),
    ),
    (
      "plan_planet_count",
      @json.Json::number(self.plan_planet_count.to_double()),
    ),
    ("plan_gear_len_mm", @json.Json::number(self.plan_gear_len_mm)),
    ("step_module_mm", @json.Json::number(self.step_module_mm)),
    ("step_sun_teeth", @json.Json::number(self.step_sun_teeth.to_double())),
    ("step_p1_teeth", @json.Json::number(self.step_p1_teeth.to_double())),
    ("step_p2_teeth", @json.Json::number(self.step_p2_teeth.to_double())),
    (
      "step_planet_count",
      @json.Json::number(self.step_planet_count.to_double()),
    ),
    ("wolf_module_mm", @json.Json::number(self.wolf_module_mm)),
    ("wolf_sun_teeth", @json.Json::number(self.wolf_sun_teeth.to_double())),
    (
      "wolf_planet_teeth",
      @json.Json::number(self.wolf_planet_teeth.to_double()),
    ),
    ("wolf_ring_diff", @json.Json::number(self.wolf_ring_diff.to_double())),
    (
      "wolf_planet_count",
      @json.Json::number(self.wolf_planet_count.to_double()),
    ),
    ("cyc_lobes", @json.Json::number(self.cyc_lobes.to_double())),
    ("cyc_pin_circle_mm", @json.Json::number(self.cyc_pin_circle_mm)),
    ("cyc_ring_pin_mm", @json.Json::number(self.cyc_ring_pin_mm)),
    ("cyc_ecc_mm", @json.Json::number(self.cyc_ecc_mm)),
    ("cyc_disks", @json.Json::number(self.cyc_disks.to_double())),
    ("harm_module_mm", @json.Json::number(self.harm_module_mm)),
    ("harm_flex_teeth", @json.Json::number(self.harm_flex_teeth.to_double())),
    ("harm_tooth_diff", @json.Json::number(self.harm_tooth_diff.to_double())),
    ("harm_gear_len_mm", @json.Json::number(self.harm_gear_len_mm)),
    ("harm_wall_mm", @json.Json::number(self.harm_wall_mm)),
    ("fharm_module_mm", @json.Json::number(self.fharm_module_mm)),
    ("fharm_flex_teeth", @json.Json::number(self.fharm_flex_teeth.to_double())),
    ("fharm_tooth_diff", @json.Json::number(self.fharm_tooth_diff.to_double())),
    ("fharm_ring_len_mm", @json.Json::number(self.fharm_ring_len_mm)),
    ("fharm_wall_mm", @json.Json::number(self.fharm_wall_mm)),
    ("input_angle_rad", @json.Json::number(self.input_angle_rad)),
    ("repo_dir", @json.Json::string(self.repo_dir)),
  ])
}

///|
/// Rebuilds a state for a child export from `to_export_json()` output. Only
/// export-relevant fields are read; playback and status stay at their
/// defaults.
fn StudioState::from_export_json(doc : @json.Json) -> StudioState {
  let state = StudioState::new()
  state.kind = gearbox_kind_from_slug(json_string(doc, "kind", "planetary"))
  state.num_elbows = json_int(doc, "num_elbows", state.num_elbows)
  state.plan_module_mm = json_double(
    doc,
    "plan_module_mm",
    state.plan_module_mm,
  )
  state.plan_sun_teeth = json_int(doc, "plan_sun_teeth", state.plan_sun_teeth)
  state.plan_planet_teeth = json_int(
    doc,
    "plan_planet_teeth",
    state.plan_planet_teeth,
  )
  state.plan_planet_count = json_int(
    doc,
    "plan_planet_count",
    state.plan_planet_count,
  )
  state.plan_gear_len_mm = json_double(
    doc,
    "plan_gear_len_mm",
    state.plan_gear_len_mm,
  )
  state.step_module_mm = json_double(
    doc,
    "step_module_mm",
    state.step_module_mm,
  )
  state.step_sun_teeth = json_int(doc, "step_sun_teeth", state.step_sun_teeth)
  state.step_p1_teeth = json_int(doc, "step_p1_teeth", state.step_p1_teeth)
  state.step_p2_teeth = json_int(doc, "step_p2_teeth", state.step_p2_teeth)
  state.step_planet_count = json_int(
    doc,
    "step_planet_count",
    state.step_planet_count,
  )
  state.wolf_module_mm = json_double(
    doc,
    "wolf_module_mm",
    state.wolf_module_mm,
  )
  state.wolf_sun_teeth = json_int(doc, "wolf_sun_teeth", state.wolf_sun_teeth)
  state.wolf_planet_teeth = json_int(
    doc,
    "wolf_planet_teeth",
    state.wolf_planet_teeth,
  )
  state.wolf_ring_diff = json_int(doc, "wolf_ring_diff", state.wolf_ring_diff)
  state.wolf_planet_count = json_int(
    doc,
    "wolf_planet_count",
    state.wolf_planet_count,
  )
  state.cyc_lobes = json_int(doc, "cyc_lobes", state.cyc_lobes)
  state.cyc_pin_circle_mm = json_double(
    doc,
    "cyc_pin_circle_mm",
    state.cyc_pin_circle_mm,
  )
  state.cyc_ring_pin_mm = json_double(
    doc,
    "cyc_ring_pin_mm",
    state.cyc_ring_pin_mm,
  )
  state.cyc_ecc_mm = json_double(doc, "cyc_ecc_mm", state.cyc_ecc_mm)
  state.cyc_disks = json_int(doc, "cyc_disks", state.cyc_disks)
  state.harm_module_mm = json_double(
    doc,
    "harm_module_mm",
    state.harm_module_mm,
  )
  state.harm_flex_teeth = json_int(
    doc,
    "harm_flex_teeth",
    state.harm_flex_teeth,
  )
  state.harm_tooth_diff = json_int(
    doc,
    "harm_tooth_diff",
    state.harm_tooth_diff,
  )
  state.harm_gear_len_mm = json_double(
    doc,
    "harm_gear_len_mm",
    state.harm_gear_len_mm,
  )
  state.harm_wall_mm = json_double(doc, "harm_wall_mm", state.harm_wall_mm)
  state.fharm_module_mm = json_double(
    doc,
    "fharm_module_mm",
    state.fharm_module_mm,
  )
  state.fharm_flex_teeth = json_int(
    doc,
    "fharm_flex_teeth",
    state.fharm_flex_teeth,
  )
  state.fharm_tooth_diff = json_int(
    doc,
    "fharm_tooth_diff",
    state.fharm_tooth_diff,
  )
  state.fharm_ring_len_mm = json_double(
    doc,
    "fharm_ring_len_mm",
    state.fharm_ring_len_mm,
  )
  state.fharm_wall_mm = json_double(doc, "fharm_wall_mm", state.fharm_wall_mm)
  state.input_angle_rad = json_double(
    doc,
    "input_angle_rad",
    state.input_angle_rad,
  )
  state.repo_dir = json_string(doc, "repo_dir", state.repo_dir)

  //
  state
}

///|
/// Runs one export and returns the status line the GUI should show.
fn run_export_request(
  state : StudioState,
  export_kind : String,
  out_path : String,
) -> String {
  match export_kind {
    "mbtx" | "mbt" => {
      @fs.write_string_to_file(out_path, state.to_mbt_program()) catch {
        _ => return "Write failed for " + out_path
      }
      "Exported MBTX -> " + out_path
    }
    "step" =>
      match state.build_step() {
        Ok(step_text) => {
          @fs.write_string_to_file(out_path, step_text) catch {
            _ => return "Write failed for " + out_path
          }
          "Exported STEP -> " + out_path
        }
        Err(e) => "STEP export failed: " + e
      }
    "3mf" =>
      match state.export_3mf(out_path) {
        Ok(msg) => msg
        Err(e) => e
      }
    _ => "Export failed: unknown export kind " + export_kind
  }
}

///|
/// Child-process entry point: `--run-export-job <request> --result <result>`.
/// Reads the GUI state from the request, runs the export synchronously (in
/// this process only), and records the status for the polling GUI.
fn run_export_job(request_path : String, result_path : String) -> Unit {
  let status = read_export_request_status(request_path)
  let result = json_object([("status", @json.Json::string(status))])
  @fs.write_string_to_file(result_path, result.stringify()) catch {
    _ => ()
  }
}

///|
fn read_export_request_status(request_path : String) -> String {
  let text = @fs.read_file_to_string(request_path) catch {
    _ => return "Export failed: cannot read " + request_path
  }
  let doc = @json.parse(text) catch {
    _ => return "Export failed: cannot parse " + request_path
  }
  let export_kind = json_string(doc, "export", "")
  let out_path = json_string(doc, "output", "")
  let state_json = match json_get(doc, "state") {
    Some(value) => value
    None => json_object([])
  }
  let state = StudioState::from_export_json(state_json)

  //
  run_export_request(state, export_kind, out_path)
}

///|
/// Starts one export in a detached child process and returns immediately.
fn start_export_job(
  state : StudioState,
  exe_path : String,
  label : String,
  export_kind : String,
  out_path : String,
) -> Unit {
  state.remember_export_path(out_path)
  match state.export_job {
    Some(_) => {
      state.status = "An export is already running in the background"
      return
    }
    None => ()
  }
  let _ = @fs.remove_file(EXPORT_RESULT_PATH) catch { _ => () }
  let _ = @fs.remove_file(EXPORT_PID_PATH) catch { _ => () }
  let request = json_object([
    ("export", @json.Json::string(export_kind)),
    ("output", @json.Json::string(out_path)),
    ("state", state.to_export_json()),
  ])
  @fs.write_string_to_file(EXPORT_REQUEST_PATH, request.stringify()) catch {
    _ => {
      state.status = "Export failed: cannot write " + EXPORT_REQUEST_PATH
      return
    }
  }
  let command = shell_quote(exe_path) +
    " --run-export-job " +
    shell_quote(EXPORT_REQUEST_PATH) +
    " --result " +
    shell_quote(EXPORT_RESULT_PATH) +
    " >" +
    shell_quote(EXPORT_LOG_PATH) +
    " 2>&1 & echo $! > " +
    shell_quote(EXPORT_PID_PATH)
  if run_shell_command(command) != 0 {
    state.status = "Export failed: cannot start the background export"
    return
  }
  state.export_job = Some({ label, })
  state.status = "Exporting " + label + " in the background…"
  @gpui.after(250UL, EXPORT_POLL_TIMER_ID)
}

///|
fn export_job_is_alive() -> Bool {
  let pid = @fs.read_file_to_string(EXPORT_PID_PATH) catch { _ => "" }
  let pid = pid.trim().to_owned()
  if pid == "" {
    return false
  }

  //
  run_shell_command("kill -0 " + shell_quote(pid) + " 2>/dev/null") == 0
}

///|
fn read_export_result_status() -> String? {
  let text = @fs.read_file_to_string(EXPORT_RESULT_PATH) catch { _ => "" }
  if text == "" {
    return None
  }
  let doc = @json.parse(text) catch { _ => return None }

  //
  Some(json_string(doc, "status", "Export finished"))
}

///|
fn clear_export_job_files() -> Unit {
  let _ = @fs.remove_file(EXPORT_REQUEST_PATH) catch { _ => () }
  let _ = @fs.remove_file(EXPORT_RESULT_PATH) catch { _ => () }
  let _ = @fs.remove_file(EXPORT_PID_PATH) catch { _ => () }
}

///|
/// Polls the in-flight export. Called from the GUI's `EXPORT_POLL_TIMER_ID`
/// timer event; re-arms itself until the result file appears or the child
/// process exits.
fn poll_export_job(state : StudioState) -> Unit {
  match state.export_job {
    None => ()
    Some(job) =>
      if @fs.path_exists(EXPORT_RESULT_PATH) {
        match read_export_result_status() {
          Some(status) => {
            state.status = status
            clear_export_job_files()
            state.export_job = None
          }
          None =>
            if !export_job_is_alive() {
              state.status = job.label +
                " export failed: the background job exited without a result (see " +
                EXPORT_LOG_PATH +
                ")"
              clear_export_job_files()
              state.export_job = None
            } else {
              // The child may still be finishing its result write.
              @gpui.after(250UL, EXPORT_POLL_TIMER_ID)
            }
        }
      } else if !export_job_is_alive() {
        state.status = job.label +
          " export failed: the background job exited without a result (see " +
          EXPORT_LOG_PATH +
          ")"
        clear_export_job_files()
        state.export_job = None
      } else {
        @gpui.after(250UL, EXPORT_POLL_TIMER_ID)
      }
  }
}
