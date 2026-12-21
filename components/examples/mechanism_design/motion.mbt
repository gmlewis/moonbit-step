///|
let two_pi : Double = 2.0 * @math.PI

///|
/// build_motions constructs zero-slip external spur-mesh motion clips for the
/// drive gear and pinion of `components/examples/mechanism_design`.
fn build_motions(
  drive_teeth : Int32,
  pinion_teeth : Int32,
  drive_x : Double,
  drive_y : Double,
  pinion_x : Double,
  pinion_y : Double,
) -> Array[@common.MotionClip] {
  let ratio = drive_teeth.to_double() / pinion_teeth.to_double()
  let omega_mag = two_pi / 4.0
  let build_rig = fn(sign : Double) -> @common.MotionRig {
    let omega = sign * omega_mag
    let mut rig = @common.MotionRig::new().add_revolute(
      name="drive_gear",
      target="drive-gear",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(drive_x, drive_y, 0.0),
      joint_name="drive_rad",
      fn(t) { omega * t },
    )
    rig = rig.add_revolute(
      name="pinion_gear",
      target="pinion-gear",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(pinion_x, pinion_y, 0.0),
      joint_name="pinion_rad",
      fn(t) { -ratio * omega * t },
    )

    //
    rig
  }

  //
  let description = "External spur-gear pair (Z=\{drive_teeth} meshing Z=\{pinion_teeth}) with zero-slip opposite rotations."
  let forward_rig = build_rig(1.0)
  let reverse_rig = build_rig(-1.0)
  let forward = forward_rig.to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["gears", "spur"],
  )
  let reverse = reverse_rig.to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse input)",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["gears", "spur"],
  )
  let slow = forward.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let fast = forward.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [forward, reverse, slow, fast]
}
