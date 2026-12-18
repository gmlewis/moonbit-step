///|
// OCCT-backed evaluated export of nominal booleans.
//
// `to_csg_step` already emits a real boolean tree (`CSG_SOLID` wrapping
// `BOOLEAN_RESULT` nodes), but OCCT's STEP reader cannot consume that tree.
// `scripts/csg_eval.py` loads each leaf B-Rep, folds the tree with
// `bfuse`/`bcut`/`bcommon`, and writes a flat, trimmed B-Rep. This module
// wires that development-time tool into the async export flow.
//
// The library itself stays kernel-free: the Python script and OCCT are
// optional runtime tools. When either is missing the evaluated export fails
// with an explicit message; the nominal STEP paths are unchanged.

///|
/// CsgEvalError reports why an evaluated CSG export could not be produced.
pub suberror CsgEvalError {
  CsgEvalError(String)
}

///|
/// csg_eval_script_path joins a repository root with `scripts/csg_eval.py`.
///
/// A `None` root falls back to the current-directory relative path, matching
/// the Blender exporter's script resolution.
pub fn csg_eval_script_path(root : String?) -> String {
  match root {
    Some(r) =>
      if r.has_suffix("/") {
        r + "scripts/csg_eval.py"
      } else {
        r + "/scripts/csg_eval.py"
      }
    None => "./scripts/csg_eval.py"
  }
}

///|
/// find_csg_eval_script resolves `$MOONBIT_STEP_ROOT` (falling back to
/// `./scripts/csg_eval.py`) and returns the path only when it exists.
pub async fn find_csg_eval_script(root : String?) -> String? {
  let path = csg_eval_script_path(root)
  if @fs.exists(path) {
    Some(path)
  } else {
    None
  }
}

///|
fn csg_json_escape(s : String) -> String {
  s.replace(old="\\", new="\\\\").replace(old="\"", new="\\\"")
}

///|
fn Design::auto_layers_json(self : Design) -> String? {
  if self.nodes.is_empty() {
    return None
  }
  let entries = self.nodes.map(fn(node) {
    let (x0, x1, y0, y1, z0, z1) = node.bounding_box()
    let (r, g, b) = node.color.channels()
    "{\"name\":\"" +
    csg_json_escape(node.name) +
    "\",\"color\":[" +
    r.to_string() +
    "," +
    g.to_string() +
    "," +
    b.to_string() +
    "],\"bbox\":[" +
    x0.to_string() +
    "," +
    x1.to_string() +
    "," +
    y0.to_string() +
    "," +
    y1.to_string() +
    "," +
    z0.to_string() +
    "," +
    z1.to_string() +
    "]}"
  })
  Some("[" + entries.join(",") + "]")
}

///|
/// shape_needs_csg_eval reports whether a shape tree contains any non-trivial
/// boolean or edge feature that requires OCCT evaluation.
fn shape_needs_csg_eval(shape : Shape) -> Bool {
  match shape {
    Union(u) =>
      if u.nodes.length() > 1 {
        true
      } else if u.nodes.length() == 1 {
        shape_needs_csg_eval(u.nodes[0].shape)
      } else {
        false
      }
    Difference(d) =>
      if d.cutters.length() > 0 {
        true
      } else {
        shape_needs_csg_eval(d.base.shape)
      }
    Fillet(_) | Chamfer(_) => true
    _ => false
  }
}

///|
fn Design::needs_csg_eval(self : Design) -> Bool {
  self.nodes.any(fn(node) { shape_needs_csg_eval(node.shape) })
}

///|
/// Design::to_step_evaluated evaluates the design's boolean tree with OCCT and
/// returns the resulting flat, trimmed B-Rep STEP document.
///
/// Designs without booleans or edge features return `to_step_file()` directly
/// without invoking `scripts/csg_eval.py`. Otherwise it writes `to_csg_step()`
/// to a temporary file, runs `python3 scripts/csg_eval.py` with
/// `$MOONBIT_STEP_ROOT` (or `root`), and reads back the evaluated STEP.
/// `layers_json` optionally supplies per-layer name, color, and bounding-box
/// records so the evaluator can restore a per-solid presentation color when the
/// result is a disjoint compound; when omitted, it is automatically derived
/// from the design's top-level nodes. Raises `CsgEvalError` when the script is
/// missing or OCCT fails.
pub async fn Design::to_step_evaluated(
  self : Design,
  root~ : String? = None,
  layers_json? : String,
  checked~ : Bool = false,
) -> String {
  if checked {
    self.abort_if_errors()
  }
  if !self.needs_csg_eval() {
    return self.to_step_file()
  }
  let root = match root {
    Some(_) => root
    None => @env.get_env_var("MOONBIT_STEP_ROOT")
  }
  let script = match find_csg_eval_script(root) {
    Some(path) => path
    None =>
      raise CsgEvalError(
        "cannot evaluate CSG booleans: '\{csg_eval_script_path(root)}' not found. Set MOONBIT_STEP_ROOT to the repository root (or run from it). OCCT's occt-draw or DRAWEXE is also required.",
      )
  }
  let temp_dir = @fs.tmpdir(prefix="moonbit-csg-eval-")
  defer @fs.rmdir(temp_dir, recursive=true)
  let input_path = temp_dir + "/input.step"
  let output_path = temp_dir + "/evaluated.step"
  write_text_file(self.to_csg_step(), Some(input_path))
  let mut args = [script, input_path, "-o", output_path]
  let effective_layers = match layers_json {
    Some(records) => Some(records)
    None => self.auto_layers_json()
  }
  match effective_layers {
    Some(records) => {
      let layers_path = temp_dir + "/layers.json"
      write_text_file(records, Some(layers_path))
      args = [..args, "--layers", layers_path]
    }
    None => ()
  }
  // Capture the evaluator's output instead of inheriting stdout: callers may
  // be tests that talk a structured protocol on stdout.
  let (code, output) = @process.collect_output_merged("python3", args)
  if code != 0 {
    raise CsgEvalError(
      "CSG evaluation failed (scripts/csg_eval.py exited with status \{code}): \{output.text()}. Evaluating booleans requires Open CASCADE ('occt-draw' or 'DRAWEXE' on PATH) and a design with a boolean tree.",
    )
  }
  if !@fs.exists(output_path) {
    raise CsgEvalError(
      "CSG evaluation finished but wrote no output to '\{output_path}'.",
    )
  }
  @fs.read_file(output_path).text()
}

///|
/// Design::write_step_evaluated writes the OCCT-evaluated STEP document to
/// `out_path` (or stdout). Aborts with the evaluator's message on failure.
pub async fn Design::write_step_evaluated(
  self : Design,
  out_path : String?,
  root~ : String? = None,
  checked~ : Bool = false,
) -> Unit {
  let text = self.to_step_evaluated(root~, checked~) catch {
    CsgEvalError(msg) => abort(msg)
    err => abort("CSG evaluation failed: \{err}")
  }
  write_text_file(text, out_path)
}
