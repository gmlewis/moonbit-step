///|
/// Standard output destinations shared by every example.
///
/// Every example registers `--out`/`--blend`/`--bpy`/`--gltf`/`--eval` (and
/// optionally `--nostep`) through this package, then dispatches in one call:
///
/// - Numbered examples wrap their spec with `with_output_args` and call
///   `write_output_for` (or `write_output_evaluated_for` when the STEP output
///   must be SolidCore-evaluated).
/// - Component builders call `add_output_args` on their existing spec and
///   `write_alternate_output` before their own STEP writer. The early return
///   leaves `Component::write_step` / `Assembly::write_step` in charge of the
///   default case, which preserves connector sidecars and checked diagnostics.
///
/// Flag definitions, selection, and dispatch all stay here. A new example needs
/// only the registration call and one dispatch call.
pub struct OutputPaths {
  step : String?
  blend : String?
  bpy : String?
  gltf : String?
  /// Write a SolidCore-evaluated STEP file (real trimmed booleans) instead of the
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
  out~ : Bool = true,
  motions~ : Bool = false,
  out_help~ : String = "Write output to a file (default: stdout)",
  nostep_help~ : String = "Do not write STEP output (neither stdout nor file); useful for pure export/report runs",
  eval_help~ : String = "Evaluate booleans locally with SolidCore and write a trimmed STEP file",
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
  if out {
    spec.set("out", @cli.opt_string(short='o', help=out_help))
  }
  if nostep {
    spec.set("nostep", @cli.flag(help=nostep_help))
  }
  if motions {
    add_motion_args(spec)
  }

  //
  spec
}

///|
/// add_output_args registers the standard output options on `spec` in place.
/// Call it immediately before `@cli.parse` so an example accepts every output
/// flag without redefining them.
pub fn add_output_args(
  spec : Map[String, @cli.Arg],
  out~ : Bool = true,
) -> Unit {
  let _ = with_output_args(spec, out~)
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
/// write_alternate_output handles every output format except an example's own
/// STEP writer. Insert it before the existing STEP write and return when it
/// reports true, so the example's own writer (and its connector sidecar,
/// checked diagnostics, and multi-file branches) stays untouched for the
/// default case. `design` is a thunk, so a Design is only built when an
/// alternate format was actually requested.
pub async fn write_alternate_output(
  args : @cli.Args,
  design : () -> @cad.Design,
  checked~ : Bool = false,
) -> Bool {
  let paths = output_paths(args)
  match select_output(paths) {
    WriteStep | WriteNothing => false
    WriteStepEvaluated => {
      design().write_step_evaluated(paths.eval)
      true
    }
    _ => {
      write_output(design(), paths, checked~)
      true
    }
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
/// output must be SolidCore-evaluated (real trimmed booleans) instead of nominal.
/// Alternate formats use the ordinary writers. `default_step` is the path used
/// when neither `--out` nor `--eval` was given, so examples that always write a
/// file keep their existing behavior. Pass `connectors` for examples that build
/// a Design directly; their frames are published beside the exact STEP path that
/// was written, when `STEP_CONNECTOR_SIDECAR` is set.
pub async fn write_output_evaluated_for(
  args : @cli.Args,
  design : @cad.Design,
  default_step~ : String? = None,
  checked~ : Bool = false,
  connectors? : Array[@step_common.MateConnector],
) -> Unit {
  let paths = output_paths(args)
  match select_output(paths) {
    WriteStep | WriteStepEvaluated => {
      let text = design.to_step_evaluated(checked~) catch {
        err => {
          @cli.eprintln(
            "error: SolidCore evaluation failed: " + err.to_string(),
          )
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
      match connectors {
        Some(frames) => write_connectors_sidecar(design.name, frames, out)
        None => ()
      }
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
    WriteGltf => {
      let text = design.to_gltf_checked() catch {
        err => {
          @cli.eprintln("error: glTF export failed: " + err.to_string())
          abort("")
        }
      }
      @cad.write_text_file(text, paths.gltf)
    }
    WriteStepEvaluated =>
      match paths.eval {
        Some(path) => design.write_step_evaluated(Some(path))
        None => ()
      }
    WriteNothing => ()
  }
}

///|
/// write_connector_sidecar writes `component`'s named mate frames next to the
/// STEP file the example is writing.
///
/// This is for examples that assemble `@cad.SceneNode` geometry themselves and
/// therefore do not go through `Component::write_step` or
/// `Assembly::write_step`. It is gated by `STEP_CONNECTOR_SIDECAR`, exactly like
/// those writers, and does nothing when STEP goes to stdout (`step_path` is
/// `None`). The sidecar is metadata only and never changes the STEP geometry.
pub async fn write_connector_sidecar(
  component : @step_common.Component,
  step_path : String?,
) -> Unit {
  if component.connectors().is_empty() {
    return
  }
  match (@env.get_env_var("STEP_CONNECTOR_SIDECAR"), step_path) {
    (Some(_), Some(path)) =>
      component.write_connector_sidecar(path + ".connectors.tsv")
    _ => ()
  }
}

///|
/// write_connectors_sidecar is `write_connector_sidecar` for an example that
/// has loose connector frames rather than a `Component` (for example, one part
/// of a two-piece print-in-place assembly).
pub async fn write_connectors_sidecar(
  name : String,
  connectors : Array[@step_common.MateConnector],
  step_path : String?,
) -> Unit {
  if connectors.is_empty() {
    return
  }
  match (@env.get_env_var("STEP_CONNECTOR_SIDECAR"), step_path) {
    (Some(_), Some(path)) => {
      let mut component = @step_common.Component::new(
        name~,
        metadata=@step_common.Metadata::new(designation=name),
      )
      for connector in connectors {
        component = component.with_connector_unchecked(connector)
      }
      component.write_connector_sidecar(path + ".connectors.tsv")
    }
    _ => ()
  }
}

///|
/// add_motion_args registers `--motions <path>` and `--list-motions` on `spec`
/// in place for examples that define kinematic motion clips.
pub fn add_motion_args(spec : Map[String, @cli.Arg]) -> Unit {
  spec.set(
    "motions",
    @cli.opt_string(
      help="Write kinematic motion clips as gmlewis/step/motions@1 JSON to a file (or '-' for stdout)",
    ),
  )
  spec.set(
    "list-motions",
    @cli.flag(help="List available kinematic motion clips and exit"),
  )
}

///|
/// handle_motion_output processes `--list-motions` and `--motions <path>` when
/// requested on the command line.
///
/// Returns `true` when the caller should exit immediately without writing STEP
/// output (either `--list-motions` was set, or `--motions` was set without an
/// explicit `--out`/`--blend`/`--bpy`/`--gltf`/`--eval` destination).
pub async fn handle_motion_output(
  args : @cli.Args,
  component_name : String,
  clips : Array[@step_common.MotionClip],
) -> Bool {
  if args.bool_opt("list-motions") {
    for clip in clips {
      println(
        "\{clip.name()}\t\{clip.label()}\t\{clip.duration_s()}s\t\{clip.fps()}fps",
      )
    }
    return true
  }

  // Write motions JSON when requested.
  match args.string_opt("motions") {
    Some(path) => {
      let json_text = @step_common.motions_to_json(component_name, clips)
      let dest = if path == "-" { None } else { Some(path) }
      @cad.write_text_file(json_text, dest)
      let has_geom_out = args.string_opt("out") is Some(_) ||
        args.string_opt("blend") is Some(_) ||
        args.string_opt("bpy") is Some(_) ||
        args.string_opt("gltf") is Some(_) ||
        args.string_opt("eval") is Some(_)
      !has_geom_out
    }
    None => false
  }
}

///|
/// Reports whether the wrapper's `--verbose` flag was passed. Live streaming
/// progress and informational summaries are silent by default.
pub fn verbose_enabled() -> Bool {
  match @env.get_env_var("MOONBIT_STEP_VERBOSE") {
    Some(value) => value != "" && value != "0"
    None => false
  }
}
