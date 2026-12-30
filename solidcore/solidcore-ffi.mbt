///|
// Local SolidCore FFI bridge for evaluating CSG STEP documents (booleans and edge features)
// without calling Python/OCCT/SolidCraft. The native static library is
// native/solidcore_bridge/target/release/libsolidcore_bridge.a, linked through
// tools/mooncc-solidcore.sh.

///|
extern "C" fn solidcore_abi_version_ffi() -> Int32 = "solidcore_abi_version"

///|
#borrow(input, layers)
extern "C" fn solidcore_eval_csg_step_ffi(
  input : Bytes,
  layers : Bytes,
) -> Bytes = "solidcore_eval_csg_step"

///|
/// ABI revision of the linked SolidCore bridge (currently 1).
pub fn solidcore_abi_version() -> Int32 {
  solidcore_abi_version_ffi()
}

///|
/// Evaluates a CSG STEP document (leaves, `BOOLEAN_RESULT` trees, `CSG_SOLID` roots and
/// `MOONBIT_EDGE_FEATURE` nodes) with the locally linked SolidCore kernel and returns flat,
/// trimmed AP242 STEP text. `layers_json` optionally supplies layer names/colors/bounding
/// boxes. Returns `Err(message)` on a malformed document or kernel refusal.
pub fn eval_csg_step_native(
  input : String,
  layers_json? : String,
) -> Result[String, String] {
  let layers = match layers_json {
    Some(text) => @encoding/utf8.encode(text)
    None => Bytes::from_array([])
  }
  let raw = solidcore_eval_csg_step_ffi(@encoding/utf8.encode(input), layers)
  let text = @encoding/utf8.decode_lossy(raw)
  if text.length() == 0 {
    return Err("SolidCore CSG evaluator returned no data")
  }
  let status = match text.get_char(0) {
    Some(c) => Char::to_int(c)
    None => 1
  }
  let payload = if text.length() > 1 {
    String::unsafe_substring(text, start=1, end=text.length())
  } else {
    ""
  }
  if status == 0 {
    Ok(payload)
  } else {
    Err(payload)
  }
}
