///|
/// build_motions constructs a reciprocating rack-and-pinion motion clip set.
/// The pinion rotates clockwise about +Z through `theta_max_rad` and the rack
/// translates by `rack_travel_per_rad_mm * theta` along +X, keeping the mesh
/// engaged.
fn build_motions(
  theta_max_rad : Double,
  rack_travel_per_rad_mm : Double,
  pinion_pivot_x_mm : Double,
  pinion_pivot_y_mm : Double,
) -> Array[@common.MotionClip] {
  let theta_fn = fn(t : Double) -> Double {
    -theta_max_rad * 0.5 * (1.0 - @math.cos(2.0 * @math.PI * t / 4.0))
  }
  let pinion_deg = (theta_max_rad * 180.0 / @math.PI * 10.0).round() / 10.0
  let rack_travel_mm = (theta_max_rad * rack_travel_per_rad_mm * 10.0).round() /
    10.0
  let theta_text = (theta_max_rad * 10.0).round() / 10.0
  let rig = @common.MotionRig::new()
    .add_revolute(
      name="pinion",
      target="pinion",
      axis=(0.0, 0.0, 1.0),
      pivot_mm=(pinion_pivot_x_mm, pinion_pivot_y_mm, 0.0),
      match_mode=@common.MotionMatchMode::Contains,
      joint_name="pinion_rad",
      theta_fn,
    )
    .add_prismatic(
      name="rack",
      target="rack",
      axis=(1.0, 0.0, 0.0),
      pivot_mm=(0.0, 0.0, 0.0),
      match_mode=@common.MotionMatchMode::Contains,
      joint_name="rack_mm",
      fn(t) { rack_travel_per_rad_mm * theta_fn(t) },
    )
  let stroke = rig.to_clip(
    name="stroke",
    label="Reciprocating Stroke",
    description="Reciprocating rack-and-pinion stroke: the pinion rotates \{theta_text} rad (\{pinion_deg} deg) and moves the rack \{rack_travel_mm} mm along X while the teeth stay engaged.",
    duration_s=4.0,
    fps=30,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["rack", "pinion"],
  )
  let stroke_slow = stroke.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let stroke_fast = stroke.time_scaled(
    2.5,
    name="high_speed",
    label="High Speed",
  )

  //
  [stroke, stroke_slow, stroke_fast]
}
