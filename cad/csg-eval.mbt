///|
// SolidCore-backed evaluated export of nominal booleans.
//
// `to_csg_step` emits a boolean tree (`CSG_SOLID` wrapping `BOOLEAN_RESULT`
// nodes). The local SolidCore FFI package (`gmlewis/step/solidcore`) evaluates
// the leaves and boolean/edge-feature tree in-process and returns flat, trimmed
// AP242 STEP text; no external CAD tool is invoked. Nominal STEP paths are
// unchanged.

///|
/// CsgEvalError reports why an evaluated CSG export could not be produced.
pub suberror CsgEvalError {
  CsgEvalError(String)
}

///|
pub impl Show for CsgEvalError with fn output(self, logger) {
  let CsgEvalError(msg) = self

  //
  logger.write_string("CsgEvalError(" + msg.escape(quote=true) + ")")
}

///|
/// Render the error as `CsgEvalError(<message>)` for logs and CLI output.
pub fn CsgEvalError::to_string(self : CsgEvalError) -> String {
  Show::to_string(self)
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
/// boolean or edge feature that uses the local SolidCore kernel evaluation.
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
/// Design::to_step_evaluated evaluates the design's boolean tree locally with
/// the linked SolidCore kernel and returns the resulting flat, trimmed B-Rep
/// STEP document.
///
/// Designs without booleans or edge features return `to_step_file()` directly
/// without invoking the kernel. Otherwise the design is compiled with
/// `to_csg_step()`, evaluated through the native SolidCore FFI bridge
/// (`eval_csg_step_native`), and the flat STEP text is returned. `layers_json`
/// optionally supplies per-layer name, color, and bounding-box records so the
/// evaluator can restore per-solid presentation colors; when omitted, it is
/// derived from the design's top-level nodes. Raises `CsgEvalError` when the
/// kernel refuses the CSG tree. `root` is accepted for API compatibility and
/// ignored.
pub fn Design::to_step_evaluated(
  self : Design,
  root~ : String? = None,
  layers_json? : String,
  checked~ : Bool = false,
) -> String raise CsgEvalError {
  let _ = root
  if checked {
    self.abort_if_errors()
  }
  if !self.needs_csg_eval() {
    return self.to_step_file()
  }
  let effective_layers = match layers_json {
    Some(records) => Some(records)
    None => self.auto_layers_json()
  }
  match
    @solidcore.eval_csg_step_native(
      self.to_csg_step(),
      layers_json?=effective_layers,
    ) {
    Ok(text) => text
    Err(msg) => raise CsgEvalError(msg)
  }
}

///|
/// Design::write_step_evaluated writes the SolidCore-evaluated STEP document to
/// `out_path` (or stdout). Aborts with the evaluator's message on failure.
pub async fn Design::write_step_evaluated(
  self : Design,
  out_path : String?,
  root~ : String? = None,
  checked~ : Bool = false,
) -> Unit {
  let text = self.to_step_evaluated(root~, checked~) catch {
    CsgEvalError(msg) => abort(msg)
  }
  write_text_file(text, out_path)
}
