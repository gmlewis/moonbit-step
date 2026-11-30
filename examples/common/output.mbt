///|
/// Standard output destinations shared by every example.
///
/// An example builds its own geometry options, then calls `with_output_args`
/// to add `--out`/`--blend`/`--bpy`/`--gltf`/`--eval` (and optionally
/// `--nostep`). After parsing, `write_output_for` collects the values and
/// dispatches to the matching exporter in one call. Examples whose STEP output
/// must be OCCT-evaluated use `write_output_evaluated_for` instead. New examples
/// need only these two calls; flag definitions and dispatch stay here.
pub struct OutputPaths {
  step : String?
  blend : String?
  bpy : String?
  gltf : String?
  /// Write an OCCT-evaluated STEP file (real trimmed booleans) instead of the
  /// nominal STEP output.
  eval : String?
  nostep : Bool
}

///|
/// The exporter selected by an `OutputPaths` value.
pub enum OutputTarget {
  WriteStep
  WriteBlend
  WriteBpy
  WriteGltf
  WriteStepEvaluated
  WriteNothing
}

///|
/// Adds the standard output options to an example's argument spec.
///
/// `blend`/`bpy`/`gltf` can be disabled for examples that do not support
/// them; `nostep` adds the `--nostep` flag.
pub fn with_output_args(
  spec : Map[String, @cli.Arg],
  blend~ : Bool = true,
  bpy~ : Bool = true,
  gltf~ : Bool = true,
  eval~ : Bool = true,
  nostep~ : Bool = false,
  out_help~ : String = "Write output to a file (default: stdout)",
  nostep_help~ : String = "Do not write STEP output (neither stdout nor file); useful for pure export/report runs",
  eval_help~ : String = "Evaluate booleans with OCCT and write a trimmed STEP file (requires occt-draw or DRAWEXE)",
) -> Map[String, @cli.Arg] {
  if blend {
    spec.set(
      "blend",
      @cli.opt_string(help="Create Blender 5.0 file (instead of STEP)"),
    )
  }
  if bpy {
    spec.set(
      "bpy",
      @cli.opt_string(
        help="Write Blender 5.0 Python3 script to a file (instead of STEP)",
      ),
    )
  }
  if gltf {
    spec.set(
      "gltf",
      @cli.opt_string(
        help="Write a glTF 2.0 (.gltf) preview file (instead of STEP)",
      ),
    )
  }
  if eval {
    spec.set("eval", @cli.opt_string(help=eval_help))
  }
  spec.set("out", @cli.opt_string(short='o', help=out_help))
  if nostep {
    spec.set("nostep", @cli.flag(help=nostep_help))
  }
  spec
}

///|
/// Collects the standard output values from parsed arguments.
pub fn output_paths(args : @cli.Args, nostep~ : Bool = false) -> OutputPaths {
  OutputPaths::{
    step: args.string_opt("out"),
    blend: args.string_opt("blend"),
    bpy: args.string_opt("bpy"),
    gltf: args.string_opt("gltf"),
    eval: args.string_opt("eval"),
    nostep: nostep || args.bool_opt("nostep"),
  }
}

///|
/// Selects the exporter. Priority: nostep, then blend > bpy > gltf > eval >
/// step.
pub fn select_output(paths : OutputPaths) -> OutputTarget {
  if paths.nostep {
    WriteNothing
  } else if paths.blend is Some(_) {
    WriteBlend
  } else if paths.bpy is Some(_) {
    WriteBpy
  } else if paths.gltf is Some(_) {
    WriteGltf
  } else if paths.eval is Some(_) {
    WriteStepEvaluated
  } else {
    WriteStep
  }
}

///|
/// write_output_for is the one-call form of the shared output layer: collect
/// the standard output values from `args` and write `design`. A new example
/// only needs `with_output_args` on its spec and this call; flag definitions,
/// selection, and dispatch all stay in this package.
pub async fn write_output_for(
  args : @cli.Args,
  design : @cad.Design,
  checked~ : Bool = false,
) -> Unit {
  write_output(design, output_paths(args), checked~)
}

///|
/// write_output_evaluated_for is `write_output_for` for examples whose STEP
/// output must be OCCT-evaluated (real trimmed booleans) instead of nominal.
/// Alternate formats use the ordinary writers. `default_step` is the path used
/// when neither `--out` nor `--eval` was given, so examples that always write a
/// file keep their existing behaviour.
pub async fn write_output_evaluated_for(
  args : @cli.Args,
  design : @cad.Design,
  default_step~ : String? = None,
  checked~ : Bool = false,
) -> Unit {
  let paths = output_paths(args)
  match select_output(paths) {
    WriteStep | WriteStepEvaluated => {
      let text = design.to_step_evaluated(checked~) catch {
        err => {
          @cli.eprintln("error: OCCT evaluation failed: " + err.to_string())
          abort("")
        }
      }
      let out = match paths.step {
        Some(path) => Some(path)
        None =>
          match paths.eval {
            Some(path) => Some(path)
            None => default_step
          }
      }
      @cad.write_text_file(text, out)
    }
    _ => write_output(design, paths, checked~)
  }
}

///|
/// Writes `design` to the destination selected by `paths`.
///
/// `blender_segments` and `blender_keep_modifiers` are forwarded to the
/// Blender writers; `checked` is forwarded to the STEP writer.
pub async fn write_output(
  design : @cad.Design,
  paths : OutputPaths,
  blender_segments~ : Int32 = 0,
  blender_keep_modifiers? : Bool,
  checked~ : Bool = false,
) -> Unit {
  match select_output(paths) {
    WriteStep => design.write_step(paths.step, checked~)
    WriteBlend =>
      match paths.blend {
        Some(path) =>
          design.create_blender_file(
            path,
            segments=blender_segments,
            keep_modifiers?=blender_keep_modifiers,
          )
        None => ()
      }
    WriteBpy =>
      design.write_blender_python(
        paths.bpy,
        segments=blender_segments,
        keep_modifiers?=blender_keep_modifiers,
      )
    WriteGltf => design.to_gltf_file(paths.gltf)
    WriteStepEvaluated =>
      match paths.eval {
        Some(path) => design.write_step_evaluated(Some(path))
        None => ()
      }
    WriteNothing => ()
  }
}
