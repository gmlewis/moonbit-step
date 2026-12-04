///|
// Represents a STEP Part 21 complex entity instance: #<id>=( <part1> <part2> ... );
//
// We parse the wrapper into a sequence of parts, each like `NAME(<args>)`, and
// serialize back to the parenthesized multi-line form.

///|
/// One part of a STEP Part 21 complex instance (e.g. `GEOMETRIC_REPRESENTATION_CONTEXT(3)`); each variant carries the parsed payload for one entity type, and `Raw` preserves an unparsed `name(args)` text verbatim.
pub(all) enum ComplexPart {
  GeomRepCtx(GeometricRepresentationContext)
  RepCtx(RepresentationContext)
  GlobUncCtx(GlobalUncertaintyAssignedContext)
  GlobUnitCtx(GlobalUnitAssignedContext)
  ConversionBasedUnit(@units.ConversionBasedUnit)
  NamedUnit(@units.NamedUnit)
  SiUnit(@units.SiUnit)
  LengthUnit(@units.LengthUnit)
  MassUnit(@units.MassUnit)
  PlaneAngleUnit(@units.PlaneAngleUnit)
  SolidAngleUnit(@units.SolidAngleUnit)
  RepRel(@product.RepresentationRelationship)
  RepRelWT(@product.RepresentationRelationshipWithTransformation)
  ShapeRepRel
  RepresentationItem(String)
  GeometricRepresentationItem
  Surface
  BoundedSurface
  RatBSpline(@geometry.RationalBSplineCurve)
  BSplineSurf(@geometry.BSplineSurface)
  BSplineSurfKnots(@geometry.BSplineSurfaceWithKnots)
  RatBSplineSurf(@geometry.RationalBSplineSurface)
  Raw(String, String)
}

///|
/// A STEP Part 21 complex instance (`#id=( PART(...) PART(...) );`) parsed into ordered parts; serialization joins the parts with newlines inside the parentheses, preserving part order.
pub struct ComplexInstance {
  parts : Array[ComplexPart]
}

///|
/// Creates a complex instance from its ordered parts; the order is preserved in the emitted output, which matters because some readers expect the simple-form parts in a specific order.
pub fn ComplexInstance::new(parts : Array[ComplexPart]) -> ComplexInstance {
  ComplexInstance::{ parts, }
}

///|
/// Emits a non-rational B-spline surface with knots in the compact simple
/// 13-argument form instead of the parenthesized complex form.
///
/// `B_SPLINE_SURFACE_WITH_KNOTS` is a subtype, so both forms are legal, but
/// some readers (OCCT among them) reject the expanded complex form unless it
/// also carries a `RATIONAL_B_SPLINE_SURFACE` weights part. OCCT's own writer
/// and the upstream KRC actuator STEP use the simple form, so round-tripping
/// through it keeps imported cycloidal-disk and fan faces intact.
fn complex_bspline_surface_simple_form(parts : Array[ComplexPart]) -> String? {
  let mut surf : @geometry.BSplineSurface? = None
  let mut knots : @geometry.BSplineSurfaceWithKnots? = None
  let mut name : String? = None
  let mut has_bounded = false
  let mut has_surface = false
  let mut has_geom_item = false
  let mut extra = false
  for part in parts {
    match part {
      BoundedSurface => has_bounded = true
      Surface => has_surface = true
      GeometricRepresentationItem => has_geom_item = true
      BSplineSurf(s) => surf = Some(s)
      BSplineSurfKnots(k) => knots = Some(k)
      RepresentationItem(n) => name = Some(n)
      _ => extra = true
    }
  }

  //
  match (surf, knots, name) {
    (Some(s), Some(k), Some(n)) =>
      if has_bounded && has_surface && has_geom_item && !extra {
        let strip = fn(text : String, prefix : String) -> String {
          let start = prefix.length() + 1
          let end = text.length() - 1
          text[start:end].to_owned()
        }
        let args = strip(@step.Entity::to_step(s), "B_SPLINE_SURFACE")
        let knot_args = strip(
          @step.Entity::to_step(k),
          "B_SPLINE_SURFACE_WITH_KNOTS",
        )
        Some("B_SPLINE_SURFACE_WITH_KNOTS(\{n},\{args},\{knot_args})")
      } else {
        None
      }
    _ => None
  }
}

///|
pub impl @step.Entity for ComplexInstance with fn to_step(self) {
  match complex_bspline_surface_simple_form(self.parts) {
    Some(text) => text
    None => {
      let lines = self.parts
        .map(fn(p) {
          match p {
            GeomRepCtx(e) => @step.Entity::to_step(e)
            RepCtx(e) => @step.Entity::to_step(e)
            GlobUncCtx(e) => @step.Entity::to_step(e)
            GlobUnitCtx(e) => @step.Entity::to_step(e)
            ConversionBasedUnit(e) => @step.Entity::to_step(e)
            NamedUnit(e) => @step.Entity::to_step(e)
            SiUnit(e) => @step.Entity::to_step(e)
            LengthUnit(e) => @step.Entity::to_step(e)
            MassUnit(e) => @step.Entity::to_step(e)
            PlaneAngleUnit(e) => @step.Entity::to_step(e)
            SolidAngleUnit(e) => @step.Entity::to_step(e)
            RepRel(e) => @step.Entity::to_step(e)
            RepRelWT(e) => @step.Entity::to_step(e)
            ShapeRepRel => "SHAPE_REPRESENTATION_RELATIONSHIP()"
            RepresentationItem(arg) => "REPRESENTATION_ITEM(\{arg})"
            GeometricRepresentationItem => "GEOMETRIC_REPRESENTATION_ITEM()"
            Surface => "SURFACE()"
            BoundedSurface => "BOUNDED_SURFACE()"
            RatBSpline(e) => @step.Entity::to_step(e)
            BSplineSurf(e) => @step.Entity::to_step(e)
            BSplineSurfKnots(e) => @step.Entity::to_step(e)
            RatBSplineSurf(e) => @step.Entity::to_step(e)
            Raw(name, args) => "\{name}\{args}"
          }
        })
        .join("\n")
      "(\n\{lines}\n)"
    }
  }
}
