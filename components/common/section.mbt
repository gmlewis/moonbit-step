///|
/// LayerSection is one layer's polygonal cross-section in a horizontal plane.
///
/// `outer` and `holes` are world `(x, y)` millimetre coordinates of the cut at
/// `z_mm`; the layer's material in that plane is `outer` minus `holes`. Curved
/// boundaries are polygons that lie inside the true material.
pub(all) struct LayerSection {
  /// Name of the layer this section belongs to.
  name : String
  /// Height of the cutting plane, in mm.
  z_mm : Double
  /// Outside boundary.
  outer : Array[@cad.Vec2]
  /// Inner boundaries inside `outer`.
  holes : Array[Array[@cad.Vec2]]
}

///|
fn cs_dot(a : @cad.Vec3, b : @cad.Vec3) -> Double {
  a.0 * b.0 + a.1 * b.1 + a.2 * b.2
}

///|
/// Horizontal cross-section of every layer the plane `z_mm` cuts through.
///
/// A layer is reported when the plane is perpendicular to the shape's own
/// extrusion or sweep axis and lies within its length; layers that do not
/// reach `z_mm` are left out without an error. The result is empty when no
/// layer reaches that height. Errors: `InvalidParameter` when a layer the
/// plane cuts is tilted so that the section would not be perpendicular to its
/// axis, or is of a shape kind without a polygonal section.
///
/// ```mbt check
/// test {
///   let plate = @common.Component::new(
///     name="plate",
///     metadata=@common.Metadata::new(designation="plate"),
///   ).add_layer(
///     @cad.ExtrudedProfile::new(
///       [(0.0, 0.0), (20.0, 0.0), (20.0, 10.0), (0.0, 10.0)],
///       4.0,
///       holes=[[(4.0, 3.0), (6.0, 3.0), (6.0, 7.0), (4.0, 7.0)]],
///     ),
///     name="plate",
///     placement=@common.Placement::translation(0.0, 0.0, 2.0),
///   )
///   let sections = plate.xy_section(3.0).unwrap()
///   assert_eq(sections.length(), 1)
///   assert_eq(sections[0].outer.length(), 4)
///   assert_eq(sections[0].holes.length(), 1)
///   // The plate spans z = 2..6; above it there is nothing to cut.
///   assert_eq(plate.xy_section(9.0).unwrap().length(), 0)
/// }
/// ```
pub fn Component::xy_section(
  self : Component,
  z_mm : Double,
) -> Result[Array[LayerSection], SpecError] {
  let out : Array[LayerSection] = []
  for layer in self.layers {
    let (origin, axis, _) = match layer.shape.section_axis() {
      Ok(a) => a
      Err(_) =>
        return Err(
          InvalidParameter(
            "layer \{layer.name}: no polygonal section for this shape kind",
          ),
        )
    }
    let rot = layer.placement.rot
    // World +Z expressed in the layer's local frame.
    let local_up = (rot.m20, rot.m21, rot.m22)
    let along = cs_dot(local_up, axis)
    if (along.abs() - 1.0).abs() > 1.0e-6 {
      return Err(
        InvalidParameter(
          "layer \{layer.name}: the plane is not perpendicular to its axis",
        ),
      )
    }
    let d = z_mm - layer.placement.trans.2
    let height = (d - cs_dot(local_up, origin)) / along
    let loops = match layer.shape.section_loops(height) {
      Ok(l) => l
      Err(_) => continue
    }
    let to_world = fn(pts : Array[@cad.Vec2]) -> Array[@cad.Vec2] {
      pts.map(fn(p) {
        let w = layer.placement.apply_point(loops.point_at(p))
        (w.0, w.1)
      })
    }
    out.push({
      name: layer.name,
      z_mm,
      outer: to_world(loops.outer),
      holes: loops.holes.map(to_world),
    })
  }
  Ok(out)
}
