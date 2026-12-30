//! Local evaluation of the CSG STEP documents written by moonbit-17-step's
//! `Design::to_csg_step()`.
//!
//! The input is an ISO 10303-21 file containing leaf `MANIFOLD_SOLID_BREP` /
//! `BREP_WITH_VOIDS` solids, `BOOLEAN_RESULT` nodes, `CSG_SOLID` roots and raw
//! `MOONBIT_EDGE_FEATURE` nodes. The evaluator folds each root with the
//! SolidCore kernel and writes a flat, trimmed AP242 STEP document with one
//! body per root (plus any standalone flat solids).
//!
//! Two entry points exist:
//!
//! - [`evaluate_csg_step`] / [`evaluate_csg_step_bytes`]: plain Rust API.
//! - [`solidcore_eval_csg_step`]: C ABI for MoonBit `Bytes` (see the ABI notes
//!   on each function).
//!
//! Edge selectors are resolved against the solid's record geometry:
//!
//! - `all`: every edge.
//! - `direction` / `perpendicular`: the edge's geometric bounding-box diagonal
//!   (from sampled curve points plus vertices) tested against `dir` within
//!   `tol_deg` degrees (default 1.0).
//! - `near_point`: bounding-box distance to `point` <= `radius`.
//! - `radii`: every sampled point lies within `tol` (default 1e-3 mm) of one
//!   of `radii` measured from the Z axis, and within `tol` of `z` when `z` is
//!   not null.
//! - `plane_z`: every sampled point has `|z - z_plane| <= tol` (default
//!   `z = 0`, `tol = 0.05`).
//! - `indices`: 1-based edge indices in the solid's STEP file edge order. The
//!   reader's `Solid::edge_origin` records the `EDGE_CURVE` entity id of each
//!   record edge; sorting by that id reconstructs the file order, and selected
//!   original edges are matched geometrically to the record returned by
//!   `Body::to_record()` before blending. When `edge_origin` is unavailable,
//!   record order is assumed to equal file order.

use std::collections::{HashMap, HashSet};
use std::ptr;

use serde_json::{json, Value as Json};
use solidcore_ops::blend::{blend_ordered, Blend, BlendOptions, Corners};
use solidcore_ops::boolean::{boolean, BooleanOp};
use solidcore_ops::pcurve::KernelTrims;
use solidcore_ops::Body;
use solidcore_record::brep::{Brep, Curve as RCurve, Edge as REdge};
use solidcore_step::p21::{Exchange, Param};
use solidcore_step::topology::{self, Solid};
use solidcore_step::write::product::{self, Colour, ExportBody, Header};

const SOLID_TYPES: [&str; 2] = ["MANIFOLD_SOLID_BREP", "BREP_WITH_VOIDS"];
const BOOLEAN_RESULT: &str = "BOOLEAN_RESULT";
const CSG_SOLID: &str = "CSG_SOLID";
const EDGE_FEATURE: &str = "MOONBIT_EDGE_FEATURE";
const CSG_SHAPE_REP: &str = "CSG_SHAPE_REPRESENTATION";
const BREP_SHAPE_REP: &str = "ADVANCED_BREP_SHAPE_REPRESENTATION";

fn is_solid_type(name: &str) -> bool {
    SOLID_TYPES.contains(&name)
}

// ---------------------------------------------------------------------------------------------
// Public Rust API

/// Evaluates a moonbit-17-step CSG STEP document into flat, trimmed AP242 STEP text.
///
/// `layers_json` is the optional JSON array of `{name, color, bbox}` layer
/// records produced by `Design::auto_layers_json()` / `csg_eval.py --layers`.
/// Malformed or partial layer data never fails evaluation; colors are applied
/// best-effort (by bounding box when every body matches, else by exact name).
///
/// A document without any `CSG_SOLID` root is already flat; it is returned
/// unchanged (with a trailing newline).
pub fn evaluate_csg_step(input_step: &str, layers_json: Option<&str>) -> Result<String, String> {
    if input_step.trim().is_empty() {
        return Err("empty STEP input".to_string());
    }
    let ex = solidcore_step::p21::parse(input_step).map_err(|e| format!("STEP parse: {e}"))?;

    let csg_rep_names = representation_names(&ex, CSG_SHAPE_REP);
    let brep_rep_names = representation_names(&ex, BREP_SHAPE_REP);
    let roots = parse_csg_roots(&ex, &csg_rep_names)?;

    if roots.is_empty() {
        let mut text = input_step.trim_end().to_string();
        text.push('\n');
        return Ok(text);
    }

    // Read every solid in the file once. `read_solids_with` with `KernelTrims`
    // is the most capable reader: it also makes pcurves for missing trims on
    // non-analytic faces.
    let solids = topology::read_solids_with(&ex, &KernelTrims);
    let mut leaves: HashMap<u64, Solid> = HashMap::new();
    for solid in solids.solids {
        leaves.insert(solid.item, solid);
    }
    let mut leaf_failures: HashMap<u64, String> = HashMap::new();
    for failure in solids.failures {
        leaf_failures.insert(failure.item, failure.message);
    }

    let used_in_csg = collect_used_entities(&ex, &roots)?;
    let standalone = standalone_solids(&ex, &used_in_csg, &brep_rep_names);

    let uses = reference_uses(&ex);
    let mut ctx = EvalCtx {
        ex: &ex,
        leaves: &leaves,
        failures: &leaf_failures,
        uses: &uses,
        cache: HashMap::new(),
    };

    let mut outputs: Vec<OutputBody> = Vec::new();

    for (index, root) in roots.iter().enumerate() {
        let body = ctx
            .eval_ref(root.root)
            .map_err(|e| format!("CSG_SOLID '{}' (#{}): {e}", root.name, root.csg_id))?;
        let bounds = body.bounds().ok();
        let (record, _order) = body
            .to_record()
            .map_err(|e| format!("CSG_SOLID '{}' (#{}): record: {e}", root.name, root.csg_id))?;
        let name = root_display_name(root, &ex, &leaves, &csg_rep_names, index);
        outputs.push(OutputBody {
            name,
            record,
            color: None,
            bounds: bounds.or_else(|| record_bounds(&[])),
        });
    }

    for (index, item) in standalone.iter().enumerate() {
        let solid = match leaves.get(&item.item) {
            Some(solid) => solid,
            None => {
                let reason = leaf_failures
                    .get(&item.item)
                    .cloned()
                    .unwrap_or_else(|| "solid not found".to_string());
                return Err(format!("standalone solid #{}: {reason}", item.item));
            }
        };
        let bounds = Body::from_record(&solid.brep, false)
            .ok()
            .and_then(|(body, _order)| body.bounds().ok())
            .or_else(|| record_bounds(&solid.brep.vertices.iter().map(|v| v.point).collect::<Vec<_>>()));
        let name = standalone_display_name(&item, &ex, index + roots.len());
        outputs.push(OutputBody {
            name,
            record: solid.brep.clone(),
            color: None,
            bounds,
        });
    }

    if outputs.is_empty() {
        return Err("no bodies evaluated".to_string());
    }

    // Best-effort color/name restoration: layers first, then source COLOUR_RGB.
    let layers = parse_layers(layers_json);
    apply_layers(&mut outputs, &layers);
    let source_colors = parse_source_colors(&ex);
    apply_source_colors(&mut outputs, &source_colors);

    let export_bodies: Vec<ExportBody<'_>> = outputs
        .iter()
        .map(|body| ExportBody {
            name: body.name.clone(),
            record: &body.record,
            color: body.color.map(|(rgb, opacity)| Colour {
                rgb,
                opacity,
                name: String::new(),
            }),
            faces: Vec::new(),
            layer: String::new(),
            material: None,
        })
        .collect();

    let mut header = Header::default();
    header.file_name = if ex.header.file_name.trim().is_empty() {
        "model.step".to_string()
    } else {
        ex.header.file_name.clone()
    };
    header.time_stamp = ex.header.time_stamp.clone();
    header.description = "moonbit-17-step evaluated CSG".to_string();
    header.originating_system = "solidcore_bridge".to_string();
    header.preprocessor_version = "solidcore_bridge".to_string();

    let mut text = product::bodies(export_bodies, &header)
        .map_err(|e| format!("STEP write: {e}"))?;
    if !text.ends_with('\n') {
        text.push('\n');
    }
    Ok(text)
}

/// Byte-oriented [`evaluate_csg_step`] returning the same wire format as the
/// MoonBit C ABI: one status byte (0 = ok, 1 = error) followed by UTF-8 bytes.
pub fn evaluate_csg_step_bytes(input: &[u8], layers: Option<&[u8]>) -> Vec<u8> {
    let input_text = String::from_utf8_lossy(input);
    let layers_text = layers.map(|b| String::from_utf8_lossy(b).into_owned());
    let result = evaluate_csg_step(&input_text, layers_text.as_deref());
    let (status, payload) = match result {
        Ok(text) => (0u8, text),
        Err(message) => (1u8, message),
    };
    let mut out = Vec::with_capacity(1 + payload.len());
    out.push(status);
    out.extend_from_slice(payload.as_bytes());
    out
}

// ---------------------------------------------------------------------------------------------
// C ABI for MoonBit Bytes

/// ABI revision of the exported symbols (currently 1).
#[no_mangle]
pub extern "C" fn solidcore_abi_version() -> i32 {
    1
}

extern "C" {
    #[allow(dead_code)]
    fn moonbit_make_bytes(len: i32, init: i32) -> *mut u8;
}

/// MoonBit object header: rc (i32), meta (i32), where meta holds the byte length.
unsafe fn mbt_bytes_slice<'a>(ptr: *const u8) -> &'a [u8] {
    if ptr.is_null() {
        return &[];
    }
    let len = *((ptr as *const i32).offset(-1));
    if len <= 0 {
        return &[];
    }
    std::slice::from_raw_parts(ptr, len as usize)
}

/// Evaluates a CSG STEP document from MoonBit `Bytes`.
///
/// `input` is a MoonBit `Bytes` object (not NUL-terminated; its length comes
/// from the object header at `ptr.offset(-1)`). `layers` may be NULL (0) or
/// another MoonBit `Bytes` object holding the layers JSON.
///
/// Returns a newly allocated MoonBit `Bytes` object (via `moonbit_make_bytes`)
/// whose first byte is 0 on success (followed by evaluated STEP UTF-8 text) or
/// 1 on failure (followed by a UTF-8 error message). Returns NULL only if
/// allocation fails or the payload exceeds `i32::MAX` bytes.
#[no_mangle]
pub unsafe extern "C" fn solidcore_eval_csg_step(input: *const u8, layers: *const u8) -> *mut u8 {
    let input_bytes = mbt_bytes_slice(input);
    let layers_bytes = if layers.is_null() {
        None
    } else {
        Some(mbt_bytes_slice(layers))
    };
    let payload = evaluate_csg_step_bytes(input_bytes, layers_bytes);
    make_mbt_bytes(&payload)
}

#[cfg(not(test))]
unsafe fn make_mbt_bytes(bytes: &[u8]) -> *mut u8 {
    if bytes.len() > i32::MAX as usize {
        return ptr::null_mut();
    }
    let out = moonbit_make_bytes(bytes.len() as i32, 0);
    if !out.is_null() && !bytes.is_empty() {
        ptr::copy_nonoverlapping(bytes.as_ptr(), out, bytes.len());
    }
    out
}

#[cfg(test)]
unsafe fn make_mbt_bytes(_bytes: &[u8]) -> *mut u8 {
    ptr::null_mut()
}

// ---------------------------------------------------------------------------------------------
// CSG document model

struct CsgRoot {
    csg_id: u64,
    name: String,
    root: u64,
}

struct EdgeFeature {
    name: String,
    base: u64,
    payload: Json,
}

struct StandaloneSolid {
    item: u64,
    rep_name: Option<String>,
}

struct OutputBody {
    name: String,
    record: Brep,
    color: Option<([f32; 3], f32)>,
    bounds: Option<([f64; 3], [f64; 3])>,
}

fn representation_names(ex: &Exchange, kind: &str) -> HashMap<u64, String> {
    let mut out = HashMap::new();
    for entity in ex.entities.values() {
        if entity.name() != kind {
            continue;
        }
        let params = entity.params();
        if params.is_empty() {
            continue;
        }
        let raw = params[0].as_str().unwrap_or("").trim();
        let name = raw.strip_suffix("-None").unwrap_or(raw).trim().to_string();
        if name.is_empty() {
            continue;
        }
        if let Some(items) = params.get(1).and_then(Param::as_list) {
            for item in items {
                if let Some(id) = item.as_ref_id() {
                    out.entry(id).or_insert_with(|| name.clone());
                }
            }
        }
    }
    out
}

fn parse_csg_roots(ex: &Exchange, rep_names: &HashMap<u64, String>) -> Result<Vec<CsgRoot>, String> {
    let mut roots = Vec::new();
    for (&id, entity) in &ex.entities {
        if entity.name() != CSG_SOLID {
            continue;
        }
        let params = entity.params();
        if params.len() != 2 {
            return Err(format!(
                "CSG_SOLID #{id} has {} arguments, expected 2",
                params.len()
            ));
        }
        let mut name = params[0].as_str().unwrap_or("").trim().to_string();
        if name.is_empty() {
            if let Some(rep) = rep_names.get(&id) {
                name = rep.clone();
            }
        }
        let root = params[1]
            .as_ref_id()
            .ok_or_else(|| format!("CSG_SOLID #{id}: expected an entity reference"))?;
        roots.push(CsgRoot {
            csg_id: id,
            name,
            root,
        });
    }
    Ok(roots)
}

fn boolean_info(ex: &Exchange, id: u64) -> Result<(BooleanOp, u64, u64), String> {
    let entity = ex
        .get(id)
        .ok_or_else(|| format!("missing entity #{id}"))?;
    if entity.name() != BOOLEAN_RESULT {
        return Err(format!(
            "entity #{id} is {}, expected {BOOLEAN_RESULT}",
            entity.name()
        ));
    }
    let params = entity.params();
    if params.len() != 4 {
        return Err(format!(
            "BOOLEAN_RESULT #{id} has {} arguments, expected 4",
            params.len()
        ));
    }
    let op_name = params[1]
        .as_enum()
        .or_else(|| params[1].as_str())
        .unwrap_or("");
    let op = match op_name {
        "UNION" | ".UNION." => BooleanOp::Union,
        "DIFFERENCE" | ".DIFFERENCE." => BooleanOp::Subtract,
        "INTERSECTION" | ".INTERSECTION." => BooleanOp::Intersect,
        other => {
            return Err(format!(
                "BOOLEAN_RESULT #{id} has unsupported operator {other:?}"
            ))
        }
    };
    let first = params[2]
        .as_ref_id()
        .ok_or_else(|| format!("BOOLEAN_RESULT #{id}: first operand is not a reference"))?;
    let second = params[3]
        .as_ref_id()
        .ok_or_else(|| format!("BOOLEAN_RESULT #{id}: second operand is not a reference"))?;
    Ok((op, first, second))
}

fn edge_feature_info(ex: &Exchange, id: u64) -> Result<EdgeFeature, String> {
    let entity = ex
        .get(id)
        .ok_or_else(|| format!("missing entity #{id}"))?;
    if entity.name() != EDGE_FEATURE {
        return Err(format!(
            "entity #{id} is {}, expected {EDGE_FEATURE}",
            entity.name()
        ));
    }
    let params = entity.params();
    if params.len() != 3 {
        return Err(format!(
            "MOONBIT_EDGE_FEATURE #{id} has {} arguments, expected 3",
            params.len()
        ));
    }
    let name = params[0].as_str().unwrap_or("").to_string();
    let base = params[1]
        .as_ref_id()
        .ok_or_else(|| format!("MOONBIT_EDGE_FEATURE #{id}: base is not a reference"))?;
    let payload_text = params[2]
        .as_str()
        .ok_or_else(|| format!("MOONBIT_EDGE_FEATURE #{id}: payload is not a string"))?;
    let payload: Json = serde_json::from_str(payload_text)
        .map_err(|e| format!("MOONBIT_EDGE_FEATURE #{id} has an invalid payload: {e}"))?;
    Ok(EdgeFeature { name, base, payload })
}

fn collect_used_entities(ex: &Exchange, roots: &[CsgRoot]) -> Result<HashSet<u64>, String> {
    fn visit(
        ex: &Exchange,
        id: u64,
        used: &mut HashSet<u64>,
        stack: &mut HashSet<u64>,
    ) -> Result<(), String> {
        if used.contains(&id) {
            return Ok(());
        }
        if !stack.insert(id) {
            return Err(format!("cyclic CSG reference at #{id}"));
        }
        let entity = ex
            .get(id)
            .ok_or_else(|| format!("missing CSG operand #{id}"))?;
        match entity.name() {
            BOOLEAN_RESULT => {
                let (_, first, second) = boolean_info(ex, id)?;
                visit(ex, first, used, stack)?;
                visit(ex, second, used, stack)?;
            }
            EDGE_FEATURE => {
                let feature = edge_feature_info(ex, id)?;
                visit(ex, feature.base, used, stack)?;
            }
            _ => {}
        }
        stack.remove(&id);
        used.insert(id);
        Ok(())
    }

    let mut used = HashSet::new();
    let mut stack = HashSet::new();
    for root in roots {
        visit(ex, root.root, &mut used, &mut stack)?;
    }
    Ok(used)
}

fn standalone_solids(
    ex: &Exchange,
    used_in_csg: &HashSet<u64>,
    rep_names: &HashMap<u64, String>,
) -> Vec<StandaloneSolid> {
    let mut out = Vec::new();
    let mut seen = HashSet::new();
    for entity in ex.entities.values() {
        if entity.name() != BREP_SHAPE_REP {
            continue;
        }
        let params = entity.params();
        let Some(items) = params.get(1).and_then(Param::as_list) else {
            continue;
        };
        for item in items {
            let Some(id) = item.as_ref_id() else {
                continue;
            };
            let Some(target) = ex.get(id) else {
                continue;
            };
            if !is_solid_type(target.name()) || used_in_csg.contains(&id) || !seen.insert(id) {
                continue;
            }
            out.push(StandaloneSolid {
                item: id,
                rep_name: rep_names.get(&id).cloned(),
            });
        }
    }
    out
}

fn reference_uses(ex: &Exchange) -> HashMap<u64, usize> {
    fn bump(uses: &mut HashMap<u64, usize>, id: Option<u64>) {
        if let Some(id) = id {
            *uses.entry(id).or_insert(0) += 1;
        }
    }
    let mut uses = HashMap::new();
    for entity in ex.entities.values() {
        let params = entity.params();
        match entity.name() {
            BOOLEAN_RESULT if params.len() >= 4 => {
                bump(&mut uses, params[2].as_ref_id());
                bump(&mut uses, params[3].as_ref_id());
            }
            EDGE_FEATURE if params.len() >= 2 => {
                bump(&mut uses, params[1].as_ref_id());
            }
            CSG_SOLID if params.len() >= 2 => {
                bump(&mut uses, params[1].as_ref_id());
            }
            _ => {}
        }
    }
    uses
}

fn root_display_name(
    root: &CsgRoot,
    ex: &Exchange,
    leaves: &HashMap<u64, Solid>,
    _rep_names: &HashMap<u64, String>,
    index: usize,
) -> String {
    if !root.name.trim().is_empty() {
        return root.name.trim().to_string();
    }
    if let Some(solid) = leaves.get(&root.root) {
        if let Some(name) = entity_name(ex, root.root).or_else(|| Some(solid.name.clone())) {
            if !name.trim().is_empty() {
                return name.trim().to_string();
            }
        }
    }
    format!("Body{}", index + 1)
}

fn standalone_display_name(item: &StandaloneSolid, ex: &Exchange, index: usize) -> String {
    if let Some(name) = entity_name(ex, item.item) {
        if !name.trim().is_empty() {
            return name.trim().to_string();
        }
    }
    if let Some(name) = &item.rep_name {
        if !name.trim().is_empty() {
            return name.trim().to_string();
        }
    }
    format!("Body{}", index + 1)
}

fn entity_name(ex: &Exchange, id: u64) -> Option<String> {
    let entity = ex.get(id)?;
    entity
        .params()
        .first()
        .and_then(Param::as_str)
        .map(str::to_string)
}

// ---------------------------------------------------------------------------------------------
// Evaluation

struct EvalCtx<'a> {
    ex: &'a Exchange,
    leaves: &'a HashMap<u64, Solid>,
    failures: &'a HashMap<u64, String>,
    uses: &'a HashMap<u64, usize>,
    /// Copies of operands referenced more than once (the originals are consumed
    /// by booleans/blends).
    cache: HashMap<u64, Body>,
}

impl<'a> EvalCtx<'a> {
    fn eval_ref(&mut self, id: u64) -> Result<Body, String> {
        let shared = self.uses.get(&id).copied().unwrap_or(0) > 1;
        if shared {
            if let Some(cached) = self.cache.get(&id) {
                return cached
                    .copy()
                    .map_err(|e| format!("copy of operand #{id}: {e}"));
            }
        }
        let body = self.compute(id)?;
        if shared {
            let copy = body
                .copy()
                .map_err(|e| format!("copy of operand #{id}: {e}"))?;
            self.cache.insert(id, copy);
        }
        Ok(body)
    }

    fn compute(&mut self, id: u64) -> Result<Body, String> {
        let entity = self
            .ex
            .get(id)
            .ok_or_else(|| format!("missing operand #{id}"))?;
        match entity.name() {
            "MANIFOLD_SOLID_BREP" | "BREP_WITH_VOIDS" => self.leaf_body(id),
            BOOLEAN_RESULT => {
                let (op, first, second) = boolean_info(self.ex, id)?;
                let a = self.eval_ref(first)?;
                let b = self.eval_ref(second)?;
                match boolean(a, b, op) {
                    Ok(Some(body)) => Ok(body),
                    Ok(None) => Err(format!("BOOLEAN_RESULT #{id} produced an empty body")),
                    Err(e) => Err(format!("BOOLEAN_RESULT #{id}: {e}")),
                }
            }
            EDGE_FEATURE => {
                let feature = edge_feature_info(self.ex, id)?;
                let base_entity = self
                    .ex
                    .get(feature.base)
                    .ok_or_else(|| format!("missing operand #{}", feature.base))?;
                if !is_solid_type(base_entity.name()) {
                    return Err(format!(
                        "edge feature '{}' base must be a single solid, not a {}",
                        feature.name,
                        base_entity.name()
                    ));
                }
                let original = self.leaves.get(&feature.base).cloned();
                let body = self.eval_ref(feature.base)?;
                apply_edge_feature(body, original.as_ref(), &feature)
            }
            other => Err(format!("unsupported CSG operand #{id} ({other})")),
        }
    }

    fn leaf_body(&self, id: u64) -> Result<Body, String> {
        let Some(solid) = self.leaves.get(&id) else {
            if let Some(message) = self.failures.get(&id) {
                return Err(format!("could not read solid #{id}: {message}"));
            }
            return Err(format!("solid #{id} not found"));
        };
        let (body, _order) = Body::from_record(&solid.brep, false)
            .map_err(|e| format!("solid #{id} convert: {e}"))?;
        Ok(body)
    }
}

fn apply_edge_feature(
    body: Body,
    original: Option<&Solid>,
    feature: &EdgeFeature,
) -> Result<Body, String> {
    let object = feature.payload.as_object().ok_or_else(|| {
        format!(
            "edge feature '{}': payload is not a JSON object",
            feature.name
        )
    })?;
    let op = object
        .get("op")
        .and_then(Json::as_str)
        .ok_or_else(|| format!("edge feature '{}': missing \"op\"", feature.name))?;
    let blend_kind = match op {
        "fillet" => Blend::Round,
        "chamfer" => Blend::Chamfer,
        other => {
            return Err(format!(
                "edge feature '{}': unsupported edge operation {other:?}",
                feature.name
            ))
        }
    };
    let size = object
        .get("size")
        .and_then(Json::as_f64)
        .ok_or_else(|| format!("edge feature '{}': missing \"size\"", feature.name))?;
    if !(size.is_finite() && size > 0.0) {
        return Err(format!(
            "edge feature '{}': size must be a positive number, got {size}",
            feature.name
        ));
    }
    if op == "chamfer" {
        if let Some(angle) = object.get("angle").and_then(Json::as_f64) {
            if (angle - 45.0).abs() > 1e-6 {
                return Err(format!(
                    "edge feature '{}': angled chamfer ({angle} deg) needs a reference face; \
                     only equal-distance (45 degree) chamfers are supported",
                    feature.name
                ));
            }
        }
    }
    let selector = object
        .get("selector")
        .cloned()
        .unwrap_or_else(|| json!({"kind": "all"}));

    let (record, order) = body
        .to_record()
        .map_err(|e| format!("edge feature '{}': record: {e}", feature.name))?;
    let edges = select_edges(&record, &selector, original)
        .map_err(|e| format!("edge feature '{}': {e}", feature.name))?;
    if edges.is_empty() {
        return Err(format!(
            "edge feature '{}': {op} selector matched no edges",
            feature.name
        ));
    }
    let sizes = vec![size; edges.len()];

    match blend_ordered(
        &body,
        &order,
        blend_kind,
        &edges,
        &sizes,
        &[],
        Corners::Filled,
        BlendOptions::default(),
    ) {
        Ok(_) => Ok(body),
        Err(e) => Err(format!(
            "edge feature '{}': {op} of {} edge(s) {:?} failed: {e}",
            feature.name,
            edges.len(),
            edges.iter().map(|i| i + 1).collect::<Vec<_>>()
        )),
    }
}

// ---------------------------------------------------------------------------------------------
// Edge selection

#[derive(Clone, Copy)]
struct EdgeSig {
    ends: [[f64; 3]; 2],
    mid: [f64; 3],
}

impl EdgeSig {
    fn of(record: &Brep, edge: &REdge) -> EdgeSig {
        let p0 = record
            .vertices
            .get(edge.vertices[0] as usize)
            .map(|v| v.point)
            .unwrap_or([0.0; 3]);
        let p1 = record
            .vertices
            .get(edge.vertices[1] as usize)
            .map(|v| v.point)
            .unwrap_or([0.0; 3]);
        let t_mid = 0.5 * (edge.interval[0] + edge.interval[1]);
        let mid = eval_curve_point(edge.parameters(), t_mid).unwrap_or(p0);
        let ends = if lex_less(p0, p1) { [p0, p1] } else { [p1, p0] };
        EdgeSig { ends, mid }
    }

    fn matches(&self, other: &EdgeSig, tol: f64) -> bool {
        dist3(self.ends[0], other.ends[0]) <= tol
            && dist3(self.ends[1], other.ends[1]) <= tol
            && dist3(self.mid, other.mid) <= tol
    }
}

fn select_edges(
    record: &Brep,
    selector: &Json,
    original: Option<&Solid>,
) -> Result<Vec<usize>, String> {
    let object = selector
        .as_object()
        .ok_or_else(|| "edge selector is not a JSON object".to_string())?;
    let kind = object
        .get("kind")
        .and_then(Json::as_str)
        .unwrap_or("all");
    match kind {
        "all" => Ok((0..record.edges.len()).collect()),
        "indices" => select_indices(record, object, original),
        "direction" | "perpendicular" => {
            let dir_raw = json_vec3(object, "dir", kind)?;
            let dir = normalize3(dir_raw);
            let tol_deg = object.get("tol_deg").and_then(Json::as_f64).unwrap_or(1.0);
            let tol_rad = tol_deg.to_radians();
            let cos_limit = tol_rad.cos();
            let sin_limit = tol_rad.sin();
            let mut out = Vec::new();
            for (index, edge) in record.edges.iter().enumerate() {
                let points = edge_sample_points(record, edge, 64);
                let Some((lo, hi)) = bbox_of(&points) else {
                    continue;
                };
                let diag = [hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]];
                let len = norm3(diag);
                if len < 1.0e-9 {
                    continue;
                }
                let diag_dir = [diag[0] / len, diag[1] / len, diag[2] / len];
                let d = dot3(diag_dir, dir).abs();
                let keep = if kind == "direction" {
                    d >= cos_limit
                } else {
                    d <= sin_limit
                };
                if keep {
                    out.push(index);
                }
            }
            Ok(out)
        }
        "near_point" => {
            let point = json_vec3(object, "point", kind)?;
            let radius = object
                .get("radius")
                .and_then(Json::as_f64)
                .ok_or_else(|| "near_point selector needs \"radius\"".to_string())?;
            let mut out = Vec::new();
            for (index, edge) in record.edges.iter().enumerate() {
                let points = edge_sample_points(record, edge, 64);
                let Some((lo, hi)) = bbox_of(&points) else {
                    continue;
                };
                if bbox_distance(point, lo, hi) <= radius {
                    out.push(index);
                }
            }
            Ok(out)
        }
        "radii" => {
            let raw_radii = object
                .get("radii")
                .and_then(Json::as_array)
                .ok_or_else(|| "radii selector needs \"radii\" array".to_string())?;
            let mut radii = Vec::with_capacity(raw_radii.len());
            for value in raw_radii {
                let r = value
                    .as_f64()
                    .ok_or_else(|| "radii selector has a non-numeric radius".to_string())?;
                radii.push(r);
            }
            let z_filter = object.get("z").and_then(Json::as_f64);
            let tol = object
                .get("tol")
                .and_then(Json::as_f64)
                .unwrap_or(1.0e-3);
            let mut out = Vec::new();
            for (index, edge) in record.edges.iter().enumerate() {
                let points = edge_sample_points(record, edge, 8);
                let keep = !points.is_empty()
                    && points.iter().all(|p| {
                        let radius = (p[0] * p[0] + p[1] * p[1]).sqrt();
                        radii.iter().any(|r| (radius - r).abs() <= tol)
                            && z_filter.map_or(true, |z| (p[2] - z).abs() <= tol)
                    });
                if keep {
                    out.push(index);
                }
            }
            Ok(out)
        }
        "plane_z" => {
            let z_target = object.get("z").and_then(Json::as_f64).unwrap_or(0.0);
            let tol = object
                .get("tol")
                .and_then(Json::as_f64)
                .unwrap_or(0.05);
            let mut out = Vec::new();
            for (index, edge) in record.edges.iter().enumerate() {
                let points = edge_sample_points(record, edge, 32);
                let keep = !points.is_empty()
                    && points.iter().all(|p| (p[2] - z_target).abs() <= tol);
                if keep {
                    out.push(index);
                }
            }
            Ok(out)
        }
        other => Err(format!("unsupported edge selector kind {other:?}")),
    }
}

fn select_indices(
    record: &Brep,
    object: &serde_json::Map<String, Json>,
    original: Option<&Solid>,
) -> Result<Vec<usize>, String> {
    let raw_indices = object
        .get("indices")
        .and_then(Json::as_array)
        .ok_or_else(|| "indices selector needs \"indices\" array".to_string())?;

    let original_count = original
        .map(|solid| solid.brep.edges.len())
        .unwrap_or(record.edges.len());
    let file_order: Vec<usize> = match original {
        Some(solid) => file_edge_order(solid),
        None => (0..original_count).collect(),
    };

    let mut selected = Vec::new();
    for value in raw_indices {
        let raw = value
            .as_i64()
            .or_else(|| value.as_f64().map(|f| f as i64))
            .ok_or_else(|| "edge index must be an integer".to_string())?;
        if raw < 1 || raw as usize > original_count {
            return Err(format!(
                "edge index {raw} is out of range 1..{original_count}"
            ));
        }
        let file_pos = (raw - 1) as usize;
        let orig_index = file_order.get(file_pos).copied().unwrap_or(file_pos);

        let current_index = match original {
            Some(solid) => map_original_edge_to_record(solid, orig_index, record)
                .unwrap_or(orig_index),
            None => orig_index,
        };
        if current_index < record.edges.len() {
            selected.push(current_index);
        }
    }
    selected.sort_unstable();
    selected.dedup();
    Ok(selected)
}

/// 1-based file edge order -> 0-based record edge indices. `Solid::edge_origin`
/// holds the original STEP edge entity id for each record edge; edges the
/// reader synthesized (origin `None`) come after the file edges in record order.
fn file_edge_order(solid: &Solid) -> Vec<usize> {
    let n = solid.brep.edges.len();
    if solid.edge_origin.len() != n || solid.edge_origin.iter().all(Option::is_none) {
        return (0..n).collect();
    }
    let mut order: Vec<usize> = (0..n).collect();
    order.sort_by_key(|&i| {
        let origin = solid.edge_origin[i];
        (origin.is_none(), origin.unwrap_or(0), i)
    });
    order
}

fn map_original_edge_to_record(solid: &Solid, orig_index: usize, record: &Brep) -> Option<usize> {
    let orig_edge = solid.brep.edges.get(orig_index)?;
    let sig = EdgeSig::of(&solid.brep, orig_edge);
    let tol = 1.0e-4_f64.max(orig_edge.tolerance * 10.0);
    if let Some(edge) = record.edges.get(orig_index) {
        if EdgeSig::of(record, edge).matches(&sig, tol) {
            return Some(orig_index);
        }
    }
    let mut found = None;
    for (index, edge) in record.edges.iter().enumerate() {
        if EdgeSig::of(record, edge).matches(&sig, tol) {
            if found.is_some() {
                return found;
            }
            found = Some(index);
        }
    }
    found
}

fn json_vec3(object: &serde_json::Map<String, Json>, key: &str, kind: &str) -> Result<[f64; 3], String> {
    let value = object
        .get(key)
        .ok_or_else(|| format!("{kind} selector needs \"{key}\""))?;
    let array = value
        .as_array()
        .ok_or_else(|| format!("{kind} selector \"{key}\" must be [x, y, z]"))?;
    if array.len() < 3 {
        return Err(format!("{kind} selector \"{key}\" must have 3 numbers"));
    }
    let mut out = [0.0; 3];
    for (i, item) in array.iter().take(3).enumerate() {
        out[i] = item
            .as_f64()
            .ok_or_else(|| format!("{kind} selector \"{key}\" must have numbers"))?;
    }
    Ok(out)
}

fn edge_sample_points(record: &Brep, edge: &REdge, segments: usize) -> Vec<[f64; 3]> {
    let mut points = Vec::new();
    let curve = edge.parameters();
    let [t0, t1] = edge.interval;
    let n = segments.max(1);
    for i in 0..=n {
        let t = if i == 0 {
            t0
        } else if i == n {
            t1
        } else {
            t0 + (t1 - t0) * (i as f64) / (n as f64)
        };
        if let Some(p) = eval_curve_point(curve, t) {
            if p.iter().all(|v| v.is_finite()) {
                points.push(p);
            }
        }
    }
    for &vertex_index in &edge.vertices {
        if let Some(vertex) = record.vertices.get(vertex_index as usize) {
            if vertex.point.iter().all(|v| v.is_finite()) {
                points.push(vertex.point);
            }
        }
    }
    points
}

// ---------------------------------------------------------------------------------------------
// Curve evaluation (for edge geometry tests)

fn eval_curve_point(curve: &RCurve, t: f64) -> Option<[f64; 3]> {
    match curve {
        RCurve::Line { start, end } => Some([
            start[0] + t * (end[0] - start[0]),
            start[1] + t * (end[1] - start[1]),
            start[2] + t * (end[2] - start[2]),
        ]),
        RCurve::Circle { frame, radius } => {
            let c = t.cos();
            let s = t.sin();
            Some([
                frame.origin[0] + radius * (c * frame.x_axis[0] + s * frame.y_axis[0]),
                frame.origin[1] + radius * (c * frame.x_axis[1] + s * frame.y_axis[1]),
                frame.origin[2] + radius * (c * frame.x_axis[2] + s * frame.y_axis[2]),
            ])
        }
        RCurve::Ellipse { frame, radii } => {
            let c = t.cos();
            let s = t.sin();
            Some([
                frame.origin[0] + radii[0] * c * frame.x_axis[0] + radii[1] * s * frame.y_axis[0],
                frame.origin[1] + radii[0] * c * frame.x_axis[1] + radii[1] * s * frame.y_axis[1],
                frame.origin[2] + radii[0] * c * frame.x_axis[2] + radii[1] * s * frame.y_axis[2],
            ])
        }
        RCurve::Polyline { points } => {
            if points.is_empty() {
                return None;
            }
            if points.len() == 1 {
                return Some(points[0]);
            }
            let last = points.len() - 1;
            let tt = t.clamp(0.0, last as f64);
            let i = (tt.floor() as usize).min(last - 1);
            let frac = tt - i as f64;
            let a = points[i];
            let b = points[i + 1];
            Some([
                a[0] + frac * (b[0] - a[0]),
                a[1] + frac * (b[1] - a[1]),
                a[2] + frac * (b[2] - a[2]),
            ])
        }
        RCurve::Spline { knots, points } => eval_bspline3(knots, points, t),
        RCurve::RationalSpline { knots, homogeneous } => eval_bspline4(knots, homogeneous, t),
        RCurve::SurfaceIntersection { leader, .. } => eval_curve_point(leader, t),
    }
}

fn spline_span(knots: &[f64], count: usize, p: usize, t: f64) -> usize {
    let last = count - 1;
    let hi = knots[count];
    if t >= hi {
        return last;
    }
    let mut lo_i = p;
    let mut hi_i = last;
    while lo_i < hi_i {
        let mid = (lo_i + hi_i + 1) / 2;
        if knots[mid] <= t {
            lo_i = mid;
        } else {
            hi_i = mid - 1;
        }
    }
    lo_i.clamp(p, last)
}

fn eval_bspline3(knots: &[f64], points: &[[f64; 3]], t: f64) -> Option<[f64; 3]> {
    let count = points.len();
    if count == 0 {
        return None;
    }
    if count == 1 || knots.len() < count + 1 {
        return Some(points[0]);
    }
    let p = knots.len() - count - 1;
    if p == 0 {
        return Some(points[0]);
    }
    let lo = knots[p];
    let hi = knots[count];
    let t = if hi > lo { t.clamp(lo, hi) } else { lo };
    let k = spline_span(knots, count, p, t);
    let mut d: Vec<[f64; 3]> = (0..=p)
        .map(|j| points[(k - p + j).min(count - 1)])
        .collect();
    for r in 1..=p {
        for j in (r..=p).rev() {
            let denom = knots[k + 1 + j - r] - knots[k - p + j];
            let alpha = if denom.abs() < 1.0e-15 {
                0.0
            } else {
                (t - knots[k - p + j]) / denom
            };
            for c in 0..3 {
                d[j][c] = (1.0 - alpha) * d[j - 1][c] + alpha * d[j][c];
            }
        }
    }
    Some(d[p])
}

fn eval_bspline4(knots: &[f64], points: &[[f64; 4]], t: f64) -> Option<[f64; 3]> {
    let count = points.len();
    if count == 0 {
        return None;
    }
    if count == 1 || knots.len() < count + 1 {
        let w = points[0][3];
        if w.abs() < 1.0e-15 {
            return None;
        }
        return Some([points[0][0] / w, points[0][1] / w, points[0][2] / w]);
    }
    let p = knots.len() - count - 1;
    if p == 0 {
        let w = points[0][3];
        if w.abs() < 1.0e-15 {
            return None;
        }
        return Some([points[0][0] / w, points[0][1] / w, points[0][2] / w]);
    }
    let lo = knots[p];
    let hi = knots[count];
    let t = if hi > lo { t.clamp(lo, hi) } else { lo };
    let k = spline_span(knots, count, p, t);
    let mut d: Vec<[f64; 4]> = (0..=p)
        .map(|j| points[(k - p + j).min(count - 1)])
        .collect();
    for r in 1..=p {
        for j in (r..=p).rev() {
            let denom = knots[k + 1 + j - r] - knots[k - p + j];
            let alpha = if denom.abs() < 1.0e-15 {
                0.0
            } else {
                (t - knots[k - p + j]) / denom
            };
            for c in 0..4 {
                d[j][c] = (1.0 - alpha) * d[j - 1][c] + alpha * d[j][c];
            }
        }
    }
    let w = d[p][3];
    if w.abs() < 1.0e-15 {
        return None;
    }
    Some([d[p][0] / w, d[p][1] / w, d[p][2] / w])
}

// ---------------------------------------------------------------------------------------------
// Small vector helpers

fn dot3(a: [f64; 3], b: [f64; 3]) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn norm3(v: [f64; 3]) -> f64 {
    dot3(v, v).sqrt()
}

fn normalize3(v: [f64; 3]) -> [f64; 3] {
    let len = norm3(v);
    if len < 1.0e-12 {
        [0.0; 3]
    } else {
        [v[0] / len, v[1] / len, v[2] / len]
    }
}

fn dist3(a: [f64; 3], b: [f64; 3]) -> f64 {
    norm3([a[0] - b[0], a[1] - b[1], a[2] - b[2]])
}

fn lex_less(a: [f64; 3], b: [f64; 3]) -> bool {
    (a[0], a[1], a[2]) < (b[0], b[1], b[2])
}

fn bbox_of(points: &[[f64; 3]]) -> Option<([f64; 3], [f64; 3])> {
    let first = *points.first()?;
    let mut lo = first;
    let mut hi = first;
    for p in points {
        for c in 0..3 {
            if p[c] < lo[c] {
                lo[c] = p[c];
            }
            if p[c] > hi[c] {
                hi[c] = p[c];
            }
        }
    }
    Some((lo, hi))
}

fn bbox_distance(point: [f64; 3], lo: [f64; 3], hi: [f64; 3]) -> f64 {
    let mut sum = 0.0;
    for c in 0..3 {
        let d = (lo[c] - point[c])
            .max(0.0)
            .max(point[c] - hi[c]);
        sum += d * d;
    }
    sum.sqrt()
}

fn record_bounds(points: &[[f64; 3]]) -> Option<([f64; 3], [f64; 3])> {
    bbox_of(points)
}

// ---------------------------------------------------------------------------------------------
// Colors and layers (best effort; never fails evaluation)

struct Layer {
    name: Option<String>,
    color: Option<[f32; 3]>,
    opacity: Option<f32>,
    bbox: Option<[f64; 6]>,
}

fn clamp01(v: f64) -> f32 {
    if v.is_finite() {
        v.clamp(0.0, 1.0) as f32
    } else {
        0.0
    }
}

fn parse_layers(layers_json: Option<&str>) -> Vec<Layer> {
    let Some(text) = layers_json else {
        return Vec::new();
    };
    let text = text.trim();
    if text.is_empty() {
        return Vec::new();
    }
    let value: Json = match serde_json::from_str(text) {
        Ok(v) => v,
        Err(_) => return Vec::new(),
    };
    let array = match &value {
        Json::Array(items) => items.as_slice(),
        Json::Object(object) => object
            .get("layers")
            .and_then(Json::as_array)
            .map(Vec::as_slice)
            .unwrap_or(&[]),
        _ => return Vec::new(),
    };
    let mut out = Vec::new();
    for item in array {
        let Some(object) = item.as_object() else {
            continue;
        };
        let name = object
            .get("name")
            .and_then(Json::as_str)
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty());
        let mut color = None;
        let mut opacity = object.get("opacity").and_then(Json::as_f64).map(clamp01);
        if let Some(values) = object.get("color").and_then(Json::as_array) {
            if values.len() >= 3 {
                let parsed: Option<Vec<f64>> = values.iter().map(Json::as_f64).collect();
                if let Some(parsed) = parsed {
                    color = Some([
                        clamp01(parsed[0]),
                        clamp01(parsed[1]),
                        clamp01(parsed[2]),
                    ]);
                    if values.len() >= 4 && opacity.is_none() {
                        opacity = Some(clamp01(parsed[3]));
                    }
                }
            }
        }
        let bbox = object
            .get("bbox")
            .and_then(Json::as_array)
            .and_then(|values| {
                if values.len() != 6 {
                    return None;
                }
                let mut out = [0.0; 6];
                for (i, value) in values.iter().enumerate() {
                    out[i] = value.as_f64()?;
                }
                Some(out)
            });
        out.push(Layer {
            name,
            color,
            opacity,
            bbox,
        });
    }
    out
}

fn apply_layers(outputs: &mut [OutputBody], layers: &[Layer]) {
    if layers.is_empty() || outputs.is_empty() {
        return;
    }

    // 1. Bounding-box matching (same tolerance and scoring as csg_eval.py).
    let all_have_bbox = layers.iter().all(|layer| layer.bbox.is_some());
    let all_have_bounds = outputs.iter().all(|body| body.bounds.is_some());
    if layers.len() == outputs.len() && all_have_bbox && all_have_bounds {
        let mut pairs: Vec<(f64, f64, usize, usize)> = Vec::new();
        for (target_index, body) in outputs.iter().enumerate() {
            let Some((lo, hi)) = body.bounds else {
                continue;
            };
            let cx = 0.5 * (lo[0] + hi[0]);
            let cy = 0.5 * (lo[1] + hi[1]);
            let cz = 0.5 * (lo[2] + hi[2]);
            let wx = hi[0] - lo[0];
            let wy = hi[1] - lo[1];
            for (layer_index, layer) in layers.iter().enumerate() {
                let Some(b) = layer.bbox else {
                    continue;
                };
                let lcx = 0.5 * (b[0] + b[1]);
                let lcy = 0.5 * (b[2] + b[3]);
                let lcz = 0.5 * (b[4] + b[5]);
                let center_dist = (cx - lcx)
                    .abs()
                    .max((cy - lcy).abs())
                    .max((cz - lcz).abs())
                    .max((lo[2] - b[4]).abs())
                    .max((hi[2] - b[5]).abs());
                let size_diff = (wx - (b[1] - b[0]))
                    .abs()
                    .max((wy - (b[3] - b[2])).abs());
                let score = center_dist + 0.05 * size_diff;
                pairs.push((score, center_dist, target_index, layer_index));
            }
        }
        pairs.sort_by(|a, b| {
            a.0.total_cmp(&b.0)
                .then(a.1.total_cmp(&b.1))
                .then(a.2.cmp(&b.2))
                .then(a.3.cmp(&b.3))
        });
        let mut matched_outputs = vec![false; outputs.len()];
        let mut matched_layers = vec![false; layers.len()];
        let mut chosen: Vec<Option<usize>> = vec![None; outputs.len()];
        let mut count = 0;
        for (_, center_dist, target_index, layer_index) in pairs {
            if matched_outputs[target_index] || matched_layers[layer_index] {
                continue;
            }
            if center_dist > 2.0 {
                continue;
            }
            matched_outputs[target_index] = true;
            matched_layers[layer_index] = true;
            chosen[target_index] = Some(layer_index);
            count += 1;
        }
        if count == outputs.len() {
            for (body, layer_index) in outputs.iter_mut().zip(chosen) {
                if let Some(layer_index) = layer_index {
                    let layer = &layers[layer_index];
                    if body.name.starts_with("Body") {
                        if let Some(name) = &layer.name {
                            body.name = name.clone();
                        }
                    }
                    if let Some(color) = layer.color {
                        body.color = Some((color, layer.opacity.unwrap_or(1.0)));
                    }
                }
            }
            return;
        }
    }

    // 2. Exact name matching when unambiguous.
    let mut any_named = false;
    for body in outputs.iter_mut() {
        let matches: Vec<&Layer> = layers
            .iter()
            .filter(|layer| {
                layer
                    .name
                    .as_deref()
                    .is_some_and(|name| name == body.name.as_str())
            })
            .collect();
        if matches.len() == 1 {
            let layer = matches[0];
            if let Some(color) = layer.color {
                body.color = Some((color, layer.opacity.unwrap_or(1.0)));
                any_named = true;
            }
        }
    }
    if any_named {
        return;
    }

    // 3. Positional matching when the layers are anonymous and counts agree.
    if layers.len() == outputs.len()
        && layers.iter().all(|layer| layer.name.is_none())
    {
        for (body, layer) in outputs.iter_mut().zip(layers) {
            if let Some(color) = layer.color {
                body.color = Some((color, layer.opacity.unwrap_or(1.0)));
            }
        }
    }
}

fn parse_source_colors(ex: &Exchange) -> HashMap<String, [f32; 3]> {
    let mut colors = HashMap::new();
    for entity in ex.entities.values() {
        if entity.name() != "COLOUR_RGB" {
            continue;
        }
        let params = entity.params();
        if params.len() < 4 {
            continue;
        }
        let name = params[0].as_str().unwrap_or("").trim();
        if name.is_empty() {
            continue;
        }
        if let (Some(r), Some(g), Some(b)) = (
            params[1].as_f64(),
            params[2].as_f64(),
            params[3].as_f64(),
        ) {
            colors.insert(name.to_string(), [clamp01(r), clamp01(g), clamp01(b)]);
        }
    }
    colors
}

fn apply_source_colors(outputs: &mut [OutputBody], colors: &HashMap<String, [f32; 3]>) {
    if colors.is_empty() {
        return;
    }
    for body in outputs.iter_mut() {
        if body.color.is_none() {
            if let Some(color) = colors.get(body.name.trim()) {
                body.color = Some((*color, 1.0));
            }
        }
    }
    if outputs.len() == 1 && outputs[0].color.is_none() && colors.len() == 1 {
        if let Some(color) = colors.values().next() {
            outputs[0].color = Some((*color, 1.0));
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Unit tests

#[cfg(test)]
mod tests {
    use super::*;
    use solidcore_ops::{make_box, make_cylinder};
    use solidcore_step::p21::parse;
    use solidcore_step::topology::read_solids_with;
    use solidcore_step::write::product::{solidcore_bodies, Header as WriteHeader};
    use std::f64::consts::PI;

    fn leaf_doc(bodies: &[(&str, &Body)], build: impl FnOnce(&HashMap<String, u64>, u64) -> Vec<String>) -> String {
        let header = WriteHeader {
            file_name: "test.step".to_string(),
            ..Default::default()
        };
        let text = solidcore_bodies(bodies, &header).expect("write leaf solids");
        let ex = parse(&text).expect("parse leaf solids");
        let mut by_name = HashMap::new();
        let mut max_id = 0u64;
        for (&id, entity) in &ex.entities {
            max_id = max_id.max(id);
            if is_solid_type(entity.name()) {
                if let Some(name) = entity.params().first().and_then(Param::as_str) {
                    by_name.insert(name.to_string(), id);
                }
            }
        }
        let lines = build(&by_name, max_id + 1);
        let insert_at = text.rfind("ENDSEC;").expect("ENDSEC");
        let mut out = String::new();
        out.push_str(&text[..insert_at]);
        for line in lines {
            out.push_str(&line);
            out.push('\n');
        }
        out.push_str(&text[insert_at..]);
        out
    }

    fn imported_bodies(text: &str) -> Vec<(String, Body)> {
        let ex = parse(text).expect("parse output");
        let solids = read_solids_with(&ex, &KernelTrims);
        assert!(
            solids.failures.is_empty(),
            "output failures: {:?}",
            solids.failures
        );
        solids
            .solids
            .into_iter()
            .map(|solid| {
                let name = solid.name.clone();
                let (body, _order) =
                    Body::from_record(&solid.brep, false).expect("convert output solid");
                (name, body)
            })
            .collect()
    }

    #[test]
    fn abi_version_is_one() {
        assert_eq!(solidcore_abi_version(), 1);
    }

    #[test]
    fn box_minus_cylinder_volume() {
        let bx = make_box([0.0; 3], [20.0, 20.0, 5.0]).unwrap();
        let cyl = make_cylinder([10.0, 10.0, -2.0], 4.0, 10.0).unwrap();
        let doc = leaf_doc(&[("base", &bx), ("hole", &cyl)], |ids, next| {
            let base = ids["base"];
            let hole = ids["hole"];
            vec![
                format!("#{next}=BOOLEAN_RESULT('cut',.DIFFERENCE.,#{base},#{hole});"),
                format!("#{}=CSG_SOLID('cut',#{next});", next + 1),
            ]
        });
        let out = evaluate_csg_step(&doc, None).expect("evaluate");
        assert!(out.contains("MANIFOLD_SOLID_BREP('cut'"), "{out}");
        assert!(!out.contains("BOOLEAN_RESULT"));
        assert!(!out.contains("CSG_SOLID"));
        let bodies = imported_bodies(&out);
        assert_eq!(bodies.len(), 1);
        let volume = bodies[0].1.volume(1.0e-5).expect("volume");
        let expected = 20.0 * 20.0 * 5.0 - PI * 4.0 * 4.0 * 5.0;
        assert!(
            (volume - expected).abs() < 0.1,
            "volume {volume}, expected {expected}"
        );
    }

    #[test]
    fn nested_union_and_difference() {
        let base = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let cutter = make_box([2.0, 2.0, -1.0], [2.0, 2.0, 12.0]).unwrap();
        let tab = make_box([8.0, 0.0, 0.0], [5.0, 5.0, 5.0]).unwrap();
        let doc = leaf_doc(
            &[("base", &base), ("cutter", &cutter), ("tab", &tab)],
            |ids, next| {
                let base = ids["base"];
                let cutter = ids["cutter"];
                let tab = ids["tab"];
                vec![
                    format!("#{next}=BOOLEAN_RESULT('base-cut',.DIFFERENCE.,#{base},#{cutter});"),
                    format!("#{}=BOOLEAN_RESULT('joined',.UNION.,#{next},#{tab});", next + 1),
                    format!("#{}=CSG_SOLID('joined',#{});", next + 2, next + 1),
                ]
            },
        );
        let out = evaluate_csg_step(&doc, None).expect("evaluate");
        let bodies = imported_bodies(&out);
        assert_eq!(bodies.len(), 1);
        let volume = bodies[0].1.volume(1.0e-5).expect("volume");
        let expected = 10.0 * 10.0 * 10.0 - 2.0 * 2.0 * 10.0 + 5.0 * 5.0 * 5.0 - 2.0 * 5.0 * 5.0;
        assert!(
            (volume - expected).abs() < 0.1,
            "volume {volume}, expected {expected}"
        );
    }

    #[test]
    fn multiple_roots_and_standalone_solid() {
        let bx = make_box([0.0; 3], [20.0, 20.0, 5.0]).unwrap();
        let cyl = make_cylinder([10.0, 10.0, -2.0], 4.0, 10.0).unwrap();
        let b2 = make_box([0.0; 3], [4.0, 4.0, 4.0]).unwrap();
        let b3 = make_box([3.0, 0.0, 0.0], [4.0, 4.0, 4.0]).unwrap();
        let stand = make_box([40.0, 0.0, 0.0], [3.0, 5.0, 7.0]).unwrap();
        let doc = leaf_doc(
            &[
                ("base", &bx),
                ("hole", &cyl),
                ("b2", &b2),
                ("b3", &b3),
                ("standalone", &stand),
            ],
            |ids, next| {
                let base = ids["base"];
                let hole = ids["hole"];
                let b2 = ids["b2"];
                let b3 = ids["b3"];
                vec![
                    format!("#{next}=BOOLEAN_RESULT('cut',.DIFFERENCE.,#{base},#{hole});"),
                    format!("#{}=CSG_SOLID('cut',#{next});", next + 1),
                    format!("#{}=BOOLEAN_RESULT('pair',.UNION.,#{b2},#{b3});", next + 2),
                    format!("#{}=CSG_SOLID('pair',#{});", next + 3, next + 2),
                ]
            },
        );
        let out = evaluate_csg_step(&doc, None).expect("evaluate");
        assert!(out.contains("MANIFOLD_SOLID_BREP('cut'"), "{out}");
        assert!(out.contains("MANIFOLD_SOLID_BREP('pair'"), "{out}");
        assert!(out.contains("MANIFOLD_SOLID_BREP('standalone'"), "{out}");
        let bodies = imported_bodies(&out);
        assert_eq!(bodies.len(), 3);
        let cut_vol = bodies[0].1.volume(1.0e-5).unwrap();
        let pair_vol = bodies[1].1.volume(1.0e-5).unwrap();
        let stand_vol = bodies[2].1.volume(1.0e-5).unwrap();
        let expected_cut = 20.0 * 20.0 * 5.0 - PI * 4.0 * 4.0 * 5.0;
        assert!((cut_vol - expected_cut).abs() < 0.1);
        assert!((pair_vol - (2.0 * 64.0 - 1.0 * 4.0 * 4.0)).abs() < 0.05);
        assert!((stand_vol - 105.0).abs() < 0.05);
    }

    fn edge_feature_doc(body: &Body, op: &str, size: f64, selector: &str) -> String {
        let payload = format!(
            "{{\"op\":\"{op}\",\"size\":{size},\"angle\":null,\"selector\":{selector}}}"
        );
        leaf_doc(&[("block", body)], |ids, next| {
            let block = ids["block"];
            vec![
                format!("#{next}=MOONBIT_EDGE_FEATURE('rounded',#{block},'{payload}');"),
                format!("#{}=CSG_SOLID('rounded',#{next});", next + 1),
            ]
        })
    }

    #[test]
    fn fillet_all_edges_of_box() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let doc = edge_feature_doc(&bx, "fillet", 2.0, "{\"kind\":\"all\"}");
        let out = evaluate_csg_step(&doc, None).expect("evaluate fillet");
        assert!(out.contains("MANIFOLD_SOLID_BREP('rounded'"), "{out}");
        let bodies = imported_bodies(&out);
        assert_eq!(bodies.len(), 1);
        let (name, body) = &bodies[0];
        assert_eq!(name, "rounded");
        let volume = body.volume(1.0e-5).expect("volume");
        let b = 10.0 - 4.0;
        let r = 2.0;
        let expected = b * b * b + 6.0 * b * b * r + 3.0 * PI * b * r * r + (4.0 / 3.0) * PI * r * r * r;
        assert!(
            (volume - expected).abs() < 1.0,
            "fillet volume {volume}, expected ~{expected}"
        );
        let (record, _order) = body.to_record().expect("record");
        assert!(record.faces.len() >= 20, "faces {}", record.faces.len());
    }

    #[test]
    fn chamfer_all_edges_of_box() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let doc = edge_feature_doc(&bx, "chamfer", 1.0, "{\"kind\":\"all\"}");
        let out = evaluate_csg_step(&doc, None).expect("evaluate chamfer");
        let bodies = imported_bodies(&out);
        assert_eq!(bodies.len(), 1);
        let (name, body) = &bodies[0];
        assert_eq!(name, "rounded");
        let volume = body.volume(1.0e-5).expect("volume");
        let expected = 1000.0 - 6.0 * 10.0 * 1.0 + 6.0 * 1.0;
        assert!(
            (volume - expected).abs() < 1.0,
            "chamfer volume {volume}, expected ~{expected}"
        );
        let (record, _order) = body.to_record().expect("record");
        assert!(record.faces.len() > 6, "faces {}", record.faces.len());
    }

    #[test]
    fn edge_indices_match_all_edges() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        // A box has 12 edges; index order is 1..=12 in the file's edge order.
        let indices: Vec<String> = (1..=12).map(|i| i.to_string()).collect();
        let selector = format!(
            "{{\"kind\":\"indices\",\"indices\":[{}]}}",
            indices.join(",")
        );
        let doc = edge_feature_doc(&bx, "chamfer", 1.0, &selector);
        let out = evaluate_csg_step(&doc, None).expect("evaluate indexed chamfer");
        let bodies = imported_bodies(&out);
        let volume = bodies[0].1.volume(1.0e-5).unwrap();
        let expected = 1000.0 - 6.0 * 10.0 + 6.0;
        assert!(
            (volume - expected).abs() < 1.0,
            "indexed chamfer volume {volume}, expected ~{expected}"
        );
    }

    #[test]
    fn edge_indices_selects_single_edge() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let doc = edge_feature_doc(&bx, "chamfer", 1.0, "{\"kind\":\"indices\",\"indices\":[3]}");
        let out = evaluate_csg_step(&doc, None).expect("evaluate single indexed chamfer");
        let bodies = imported_bodies(&out);
        let volume = bodies[0].1.volume(1.0e-5).unwrap();
        // One box edge chamfered by 1 mm removes a triangular prism of volume 5.
        let expected = 995.0;
        assert!(
            (volume - expected).abs() < 0.5,
            "single-edge chamfer volume {volume}, expected ~{expected}"
        );
        let (record, _order) = bodies[0].1.to_record().expect("record");
        assert_eq!(record.faces.len(), 7, "faces {}", record.faces.len());
    }

    #[test]
    fn direction_selector_chamfers_vertical_edges() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let selector = "{\"kind\":\"direction\",\"dir\":[0.0,0.0,1.0],\"tol_deg\":1.0}";
        let doc = edge_feature_doc(&bx, "chamfer", 1.0, selector);
        let out = evaluate_csg_step(&doc, None).expect("evaluate direction chamfer");
        let bodies = imported_bodies(&out);
        let volume = bodies[0].1.volume(1.0e-5).unwrap();
        // Four vertical edges, each a 10 mm prism of cross-section 0.5 mm^2.
        let expected = 980.0;
        assert!(
            (volume - expected).abs() < 0.5,
            "direction chamfer volume {volume}, expected ~{expected}"
        );
        let (record, _order) = bodies[0].1.to_record().expect("record");
        assert_eq!(record.faces.len(), 10, "faces {}", record.faces.len());
    }

    #[test]
    fn radii_selector_chamfers_cylinder_top() {
        let cyl = make_cylinder([0.0, 0.0, 0.0], 5.0, 10.0).unwrap();
        let selector = "{\"kind\":\"radii\",\"radii\":[5.0],\"z\":10.0,\"tol\":0.001}";
        let doc = edge_feature_doc(&cyl, "chamfer", 0.5, selector);
        let out = evaluate_csg_step(&doc, None).expect("evaluate radii chamfer");
        let bodies = imported_bodies(&out);
        let volume = bodies[0].1.volume(1.0e-5).unwrap();
        let sharp = PI * 25.0 * 10.0;
        assert!(
            volume < sharp && volume > sharp - 10.0,
            "radii chamfer volume {volume}, sharp {sharp}"
        );
        let (record, _order) = bodies[0].1.to_record().expect("record");
        assert!(record.faces.len() > 3, "faces {}", record.faces.len());
    }

    #[test]
    fn plane_z_selector_chamfers_bottom_edges() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let selector = "{\"kind\":\"plane_z\",\"z\":0.0,\"tol\":0.05}";
        let doc = edge_feature_doc(&bx, "chamfer", 1.0, selector);
        let out = evaluate_csg_step(&doc, None).expect("evaluate plane_z chamfer");
        let bodies = imported_bodies(&out);
        let volume = bodies[0].1.volume(1.0e-5).unwrap();
        assert!(
            volume < 1000.0 && volume > 930.0,
            "bottom chamfer volume {volume}"
        );
        let (record, _order) = bodies[0].1.to_record().expect("record");
        assert!(record.faces.len() > 6, "faces {}", record.faces.len());
    }

    #[test]
    fn no_csg_roots_passthrough() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let header = WriteHeader {
            file_name: "flat.step".to_string(),
            ..Default::default()
        };
        let flat = solidcore_bodies(&[("cube", &bx)], &header).unwrap();
        let out = evaluate_csg_step(&flat, None).expect("passthrough");
        assert_eq!(out.trim_end(), flat.trim_end());
    }

    #[test]
    fn bytes_wrapper_status_and_payload() {
        let out = evaluate_csg_step_bytes(b"not a step file", None);
        assert_eq!(out[0], 1);
        assert!(!out[1..].is_empty());

        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let header = WriteHeader {
            file_name: "flat.step".to_string(),
            ..Default::default()
        };
        let flat = solidcore_bodies(&[("cube", &bx)], &header).unwrap();
        let out = evaluate_csg_step_bytes(flat.as_bytes(), None);
        assert_eq!(out[0], 0);
        assert!(std::str::from_utf8(&out[1..]).unwrap().contains("MANIFOLD_SOLID_BREP"));
    }

    #[test]
    fn layers_json_color_by_name() {
        let bx = make_box([0.0; 3], [10.0, 10.0, 10.0]).unwrap();
        let cut = make_box([2.0, 2.0, -1.0], [2.0, 2.0, 12.0]).unwrap();
        let doc = leaf_doc(&[("base", &bx), ("cutter", &cut)], |ids, next| {
            let base = ids["base"];
            let cutter = ids["cutter"];
            vec![
                format!("#{next}=BOOLEAN_RESULT('cut',.DIFFERENCE.,#{base},#{cutter});"),
                format!("#{}=CSG_SOLID('cut',#{next});", next + 1),
            ]
        });
        let layers = r#"[{"name":"cut","color":[1.0,0.0,0.0]}]"#;
        let out = evaluate_csg_step(&doc, Some(layers)).expect("evaluate with layers");
        assert!(out.contains("COLOUR_RGB"), "{out}");
    }
}
