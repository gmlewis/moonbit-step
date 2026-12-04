///|
/// Closed sum over every STEP entity type the repository can store; each variant carries the typed entity payload.
pub enum AnyEntity {
  RawEntity(@step.RawEntity)
  CartesianPoint(@geometry.CartesianPoint)
  Direction(@geometry.Direction)
  Axis1Placement(@geometry.Axis1Placement)
  Axis2Placement2D(@geometry.Axis2Placement2D)
  Axis2Placement3D(@geometry.Axis2Placement3D)
  Plane(@geometry.Plane)
  Vector(@geometry.Vector)
  Line(@geometry.Line)
  Circle(@geometry.Circle)
  Ellipse(@geometry.Ellipse)
  Parabola(@geometry.Parabola)
  Hyperbola(@geometry.Hyperbola)
  SurfaceCurve(@geometry.SurfaceCurve)
  PCurve(@geometry.PCurve)
  DefinitionalRepresentation(@geometry.DefinitionalRepresentation)
  CylindricalSurface(@geometry.CylindricalSurface)
  ConicalSurface(@geometry.ConicalSurface)
  SphericalSurface(@geometry.SphericalSurface)
  ToroidalSurface(@geometry.ToroidalSurface)
  BSplineCurve(@geometry.BSplineCurve)
  BSplineCurveWithKnots(@geometry.BSplineCurveWithKnots)
  CompositeCurve(@geometry.CompositeCurve)
  CompositeCurveSegment(@geometry.CompositeCurveSegment)
  BSplineSurface(@geometry.BSplineSurface)
  BSplineSurfaceWithKnots(@geometry.BSplineSurfaceWithKnots)
  RationalBSplineCurve(@geometry.RationalBSplineCurve)
  RationalBSplineSurface(@geometry.RationalBSplineSurface)
  TrimmedCurve(@geometry.TrimmedCurve)
  OffsetCurve3D(@geometry.OffsetCurve3D)
  OffsetSurface(@geometry.OffsetSurface)
  SurfaceOfLinearExtrusion(@geometry.SurfaceOfLinearExtrusion)
  SurfaceOfRevolution(@geometry.SurfaceOfRevolution)
  SweptSurface(@geometry.SweptSurface)
  RectangularTrimmedSurface(@geometry.RectangularTrimmedSurface)
  Polyline(@geometry.Polyline)
  BooleanResult(@geometry.BooleanResult)
  CsgSolid(@geometry.CsgSolid)
  Block(@geometry.Block)
  Sphere(@geometry.Sphere)
  RightCircularCylinder(@geometry.RightCircularCylinder)
  RightCircularCone(@geometry.RightCircularCone)
  Torus(@geometry.Torus)
  RectangularPyramid(@geometry.RectangularPyramid)
  RightAngularWedge(@geometry.RightAngularWedge)
  HalfSpaceSolid(@geometry.HalfSpaceSolid)
  RepresentationRelationship(@product.RepresentationRelationship)
  RepresentationRelationshipWithTransformation(
    @product.RepresentationRelationshipWithTransformation,
  )
  ShapeRepresentationRelationship(@product.ShapeRepresentationRelationship)
  AdvancedBrepShapeRepresentation(@product.AdvancedBrepShapeRepresentation)
  CsgShapeRepresentation(@product.CsgShapeRepresentation)
  ShapeRepresentation(@product.ShapeRepresentation)
  Representation(@product.Representation)
  ShapeDefinitionRepresentation(@product.ShapeDefinitionRepresentation)
  DescriptiveRepresentationItem(@product.DescriptiveRepresentationItem)
  MeasureRepresentationItem(@product.MeasureRepresentationItem)
  ContextDependentShapeRepresentation(
    @product.ContextDependentShapeRepresentation,
  )
  ItemDefinedTransformation(@product.ItemDefinedTransformation)
  NextAssemblyUsageOccurrence(@product.NextAssemblyUsageOccurrence)
  ProductDefinitionShape(@product.ProductDefinitionShape)
  ProductDefinition(@product.ProductDefinition)
  ProductDefinitionContext(@product.ProductDefinitionContext)
  ProductDefinitionFormation(@product.ProductDefinitionFormation)
  ProductDefinitionFormationWithSpecifiedSource(
    @product.ProductDefinitionFormationWithSpecifiedSource,
  )
  PropertyDefinition(@product.PropertyDefinition)
  PropertyDefinitionRepresentation(@product.PropertyDefinitionRepresentation)
  ProductRelatedProductCategory(@product.ProductRelatedProductCategory)
  Product(@product.Product)
  ProductContext(@product.ProductContext)
  ApplicationProtocolDefinition(@product.ApplicationProtocolDefinition)
  ApplicationContext(@product.ApplicationContext)
  Approval(@product.Approval)
  ApprovalStatus(@product.ApprovalStatus)
  ApprovalRole(@product.ApprovalRole)
  ApprovalPersonOrganization(@product.ApprovalPersonOrganization)
  Person(@product.Person)
  Organization(@product.Organization)
  PersonAndOrganization(@product.PersonAndOrganization)
  DateAndTime(@product.DateAndTime)
  LocalTime(@product.LocalTime)
  CalendarDate(@product.CalendarDate)
  CoordinatedUniversalTimeOffset(@product.CoordinatedUniversalTimeOffset)
  SecurityClassification(@product.SecurityClassification)
  SecurityClassificationLevel(@product.SecurityClassificationLevel)
  Certification(@product.Certification)
  CertificationType(@product.CertificationType)
  Document(@product.Document)
  DocumentType(@product.DocumentType)
  DocumentReference(@product.DocumentReference)
  KinematicLink(@kinematics.KinematicLink)
  KinematicJoint(@kinematics.KinematicJoint)
  KinematicPair(@kinematics.KinematicPair)
  GeometricTolerance(@tolerancing.GeometricTolerance)
  Datum(@tolerancing.Datum)
  DatumFeature(@tolerancing.DatumFeature)
  DimensionalSize(@tolerancing.DimensionalSize)
  ManifoldSolidBrep(@topology.ManifoldSolidBrep)
  BrepWithVoids(@topology.BrepWithVoids)
  ClosedShell(@topology.ClosedShell)
  OpenShell(@topology.OpenShell)
  ConnectedFaceSet(@topology.ConnectedFaceSet)
  ShellBasedSurfaceModel(@topology.ShellBasedSurfaceModel)
  AdvancedFace(@topology.AdvancedFace)
  FaceSurface(@topology.FaceSurface)
  Subface(@topology.Subface)
  ShapeAspect(@product.ShapeAspect)
  FaceOuterBound(@topology.FaceOuterBound)
  FaceBound(@topology.FaceBound)
  EdgeLoop(@topology.EdgeLoop)
  OrientedEdge(@topology.OrientedEdge)
  EdgeCurve(@topology.EdgeCurve)
  VertexPoint(@topology.VertexPoint)
  ColorRgb(@presentation.ColorRgb)
  DraughtingPreDefinedColour(@presentation.DraughtingPreDefinedColour)
  FillAreaStyleColor(@presentation.FillAreaStyleColor)
  FillAreaStyle(@presentation.FillAreaStyle)
  SurfaceStyleFillArea(@presentation.SurfaceStyleFillArea)
  SurfaceSideStyle(@presentation.SurfaceSideStyle)
  SurfaceStyleUsage(@presentation.SurfaceStyleUsage)
  PresentationStyleAssignment(@presentation.PresentationStyleAssignment)
  PresentationLayerAssignment(@presentation.PresentationLayerAssignment)
  MechanicalDesignGeometricPresentationRepresentation(
    @presentation.MechanicalDesignGeometricPresentationRepresentation,
  )
  StyledItem(@presentation.StyledItem)
  OverRidingStyledItem(@presentation.OverRidingStyledItem)
  HiddenElementOverRidingStyledItem(
    @presentation.HiddenElementOverRidingStyledItem,
  )
  AnnotationOccurrence(@presentation.AnnotationOccurrence)
  TextLiteral(@presentation.TextLiteral)
  DimensionalExponents(@units.DimensionalExponents)
  UncertaintyMeasureWithUnit(@units.UncertaintyMeasureWithUnit)
  PlaneAngleMeasureWithUnit(@units.PlaneAngleMeasureWithUnit)
  MeasureWithUnit(@units.MeasureWithUnit)
  DerivedUnitElement(@units.DerivedUnitElement)
  DerivedUnit(@units.DerivedUnit)
  CtxWrap(@context.CtxWrap)
  ComplexInstance(@context.ComplexInstance)
}

///|
/// Wrap a `@step.RawEntity` as an `AnyEntity`.
pub fn any_entity_raw_entity(e : @step.RawEntity) -> AnyEntity {
  AnyEntity::RawEntity(e)
}

///|
/// Wrap a `@geometry.CartesianPoint` as an `AnyEntity`.
pub fn any_entity_cartesian_point(p : @geometry.CartesianPoint) -> AnyEntity {
  AnyEntity::CartesianPoint(p)
}

///|
/// Wrap a `@geometry.Direction` as an `AnyEntity`.
pub fn any_entity_direction(d : @geometry.Direction) -> AnyEntity {
  AnyEntity::Direction(d)
}

///|
/// Wrap a `@geometry.Axis1Placement` as an `AnyEntity`.
pub fn any_entity_axis1_placement(a : @geometry.Axis1Placement) -> AnyEntity {
  AnyEntity::Axis1Placement(a)
}

///|
/// Wrap a `@geometry.Axis2Placement2D` as an `AnyEntity`.
pub fn any_entity_axis2_placement_2d(
  a : @geometry.Axis2Placement2D,
) -> AnyEntity {
  AnyEntity::Axis2Placement2D(a)
}

///|
/// Wrap a `@geometry.Axis2Placement3D` as an `AnyEntity`.
pub fn any_entity_axis2_placement_3d(
  a : @geometry.Axis2Placement3D,
) -> AnyEntity {
  AnyEntity::Axis2Placement3D(a)
}

///|
/// Wrap a `@geometry.Plane` as an `AnyEntity`.
pub fn any_entity_plane(p : @geometry.Plane) -> AnyEntity {
  AnyEntity::Plane(p)
}

///|
/// Wrap a `@geometry.Vector` as an `AnyEntity`.
pub fn any_entity_vector(v : @geometry.Vector) -> AnyEntity {
  AnyEntity::Vector(v)
}

///|
/// Wrap a `@geometry.Line` as an `AnyEntity`.
pub fn any_entity_line(l : @geometry.Line) -> AnyEntity {
  AnyEntity::Line(l)
}

///|
/// Wrap a `@geometry.Circle` as an `AnyEntity`.
pub fn any_entity_circle(c : @geometry.Circle) -> AnyEntity {
  AnyEntity::Circle(c)
}

///|
/// Wrap a `@geometry.Ellipse` as an `AnyEntity`.
pub fn any_entity_ellipse(e : @geometry.Ellipse) -> AnyEntity {
  AnyEntity::Ellipse(e)
}

///|
/// Wrap a `@geometry.Parabola` as an `AnyEntity`.
pub fn any_entity_parabola(p : @geometry.Parabola) -> AnyEntity {
  AnyEntity::Parabola(p)
}

///|
/// Wrap a `@geometry.SurfaceCurve` as an `AnyEntity`.
pub fn any_entity_surface_curve(c : @geometry.SurfaceCurve) -> AnyEntity {
  AnyEntity::SurfaceCurve(c)
}

///|
/// Wrap a `@geometry.PCurve` as an `AnyEntity`.
pub fn any_entity_pcurve(c : @geometry.PCurve) -> AnyEntity {
  AnyEntity::PCurve(c)
}

///|
/// Wrap a `@geometry.DefinitionalRepresentation` as an `AnyEntity`.
pub fn any_entity_definitional_representation(
  c : @geometry.DefinitionalRepresentation,
) -> AnyEntity {
  AnyEntity::DefinitionalRepresentation(c)
}

///|
/// Wrap a `@geometry.Hyperbola` as an `AnyEntity`.
pub fn any_entity_hyperbola(h : @geometry.Hyperbola) -> AnyEntity {
  AnyEntity::Hyperbola(h)
}

///|
/// Wrap a `@geometry.CylindricalSurface` as an `AnyEntity`.
pub fn any_entity_cylindrical_surface(
  s : @geometry.CylindricalSurface,
) -> AnyEntity {
  AnyEntity::CylindricalSurface(s)
}

///|
/// Wrap a `@geometry.ConicalSurface` as an `AnyEntity`.
pub fn any_entity_conical_surface(s : @geometry.ConicalSurface) -> AnyEntity {
  AnyEntity::ConicalSurface(s)
}

///|
/// Wrap a `@geometry.SphericalSurface` as an `AnyEntity`.
pub fn any_entity_spherical_surface(
  s : @geometry.SphericalSurface,
) -> AnyEntity {
  AnyEntity::SphericalSurface(s)
}

///|
/// Wrap a `@geometry.ToroidalSurface` as an `AnyEntity`.
pub fn any_entity_toroidal_surface(s : @geometry.ToroidalSurface) -> AnyEntity {
  AnyEntity::ToroidalSurface(s)
}

///|
/// Wrap a `@geometry.BSplineCurve` as an `AnyEntity`.
pub fn any_entity_b_spline_curve(c : @geometry.BSplineCurve) -> AnyEntity {
  AnyEntity::BSplineCurve(c)
}

///|
/// Wrap a `@geometry.BSplineCurveWithKnots` as an `AnyEntity`.
pub fn any_entity_b_spline_curve_with_knots(
  c : @geometry.BSplineCurveWithKnots,
) -> AnyEntity {
  AnyEntity::BSplineCurveWithKnots(c)
}

///|
/// Wrap a `@geometry.CompositeCurve` as an `AnyEntity`.
pub fn any_entity_composite_curve(c : @geometry.CompositeCurve) -> AnyEntity {
  AnyEntity::CompositeCurve(c)
}

///|
/// Wrap a `@geometry.CompositeCurveSegment` as an `AnyEntity`.
pub fn any_entity_composite_curve_segment(
  c : @geometry.CompositeCurveSegment,
) -> AnyEntity {
  AnyEntity::CompositeCurveSegment(c)
}

///|
/// Wrap a `@geometry.BSplineSurface` as an `AnyEntity`.
pub fn any_entity_b_spline_surface(s : @geometry.BSplineSurface) -> AnyEntity {
  AnyEntity::BSplineSurface(s)
}

///|
/// Wrap a `@geometry.BSplineSurfaceWithKnots` as an `AnyEntity`.
pub fn any_entity_b_spline_surface_with_knots(
  s : @geometry.BSplineSurfaceWithKnots,
) -> AnyEntity {
  AnyEntity::BSplineSurfaceWithKnots(s)
}

///|
/// Wrap a `@geometry.RationalBSplineCurve` as an `AnyEntity`.
pub fn any_entity_rational_b_spline_curve(
  c : @geometry.RationalBSplineCurve,
) -> AnyEntity {
  AnyEntity::RationalBSplineCurve(c)
}

///|
/// Wrap a `@geometry.RationalBSplineSurface` as an `AnyEntity`.
pub fn any_entity_rational_b_spline_surface(
  s : @geometry.RationalBSplineSurface,
) -> AnyEntity {
  AnyEntity::RationalBSplineSurface(s)
}

///|
/// Wrap a `@geometry.TrimmedCurve` as an `AnyEntity`.
pub fn any_entity_trimmed_curve(c : @geometry.TrimmedCurve) -> AnyEntity {
  AnyEntity::TrimmedCurve(c)
}

///|
/// Wrap a `@geometry.OffsetCurve3D` as an `AnyEntity`.
pub fn any_entity_offset_curve_3d(c : @geometry.OffsetCurve3D) -> AnyEntity {
  AnyEntity::OffsetCurve3D(c)
}

///|
/// Wrap a `@geometry.OffsetSurface` as an `AnyEntity`.
pub fn any_entity_offset_surface(s : @geometry.OffsetSurface) -> AnyEntity {
  AnyEntity::OffsetSurface(s)
}

///|
/// Wrap a `@geometry.SurfaceOfLinearExtrusion` as an `AnyEntity`.
pub fn any_entity_surface_of_linear_extrusion(
  s : @geometry.SurfaceOfLinearExtrusion,
) -> AnyEntity {
  AnyEntity::SurfaceOfLinearExtrusion(s)
}

///|
/// Wrap a `@geometry.SurfaceOfRevolution` as an `AnyEntity`.
pub fn any_entity_surface_of_revolution(
  s : @geometry.SurfaceOfRevolution,
) -> AnyEntity {
  AnyEntity::SurfaceOfRevolution(s)
}

///|
/// Wrap a `@geometry.SweptSurface` as an `AnyEntity`.
pub fn any_entity_swept_surface(s : @geometry.SweptSurface) -> AnyEntity {
  AnyEntity::SweptSurface(s)
}

///|
/// Wrap a `@geometry.RectangularTrimmedSurface` as an `AnyEntity`.
pub fn any_entity_rectangular_trimmed_surface(
  s : @geometry.RectangularTrimmedSurface,
) -> AnyEntity {
  AnyEntity::RectangularTrimmedSurface(s)
}

///|
/// Wrap a `@geometry.Polyline` as an `AnyEntity`.
pub fn any_entity_polyline(p : @geometry.Polyline) -> AnyEntity {
  AnyEntity::Polyline(p)
}

///|
/// Wrap a `@geometry.BooleanResult` as an `AnyEntity`.
pub fn any_entity_boolean_result(b : @geometry.BooleanResult) -> AnyEntity {
  AnyEntity::BooleanResult(b)
}

///|
/// Wrap a `@geometry.CsgSolid` as an `AnyEntity`.
pub fn any_entity_csg_solid(c : @geometry.CsgSolid) -> AnyEntity {
  AnyEntity::CsgSolid(c)
}

///|
/// Wrap a `@geometry.Block` as an `AnyEntity`.
pub fn any_entity_block(b : @geometry.Block) -> AnyEntity {
  AnyEntity::Block(b)
}

///|
/// Wrap a `@geometry.Sphere` as an `AnyEntity`.
pub fn any_entity_sphere(s : @geometry.Sphere) -> AnyEntity {
  AnyEntity::Sphere(s)
}

///|
/// Wrap a `@geometry.RightCircularCylinder` as an `AnyEntity`.
pub fn any_entity_right_circular_cylinder(
  c : @geometry.RightCircularCylinder,
) -> AnyEntity {
  AnyEntity::RightCircularCylinder(c)
}

///|
/// Wrap a `@geometry.RightCircularCone` as an `AnyEntity`.
pub fn any_entity_right_circular_cone(
  c : @geometry.RightCircularCone,
) -> AnyEntity {
  AnyEntity::RightCircularCone(c)
}

///|
/// Wrap a `@geometry.Torus` as an `AnyEntity`.
pub fn any_entity_torus(t : @geometry.Torus) -> AnyEntity {
  AnyEntity::Torus(t)
}

///|
/// Wrap a `@geometry.RectangularPyramid` as an `AnyEntity`.
pub fn any_entity_rectangular_pyramid(
  p : @geometry.RectangularPyramid,
) -> AnyEntity {
  AnyEntity::RectangularPyramid(p)
}

///|
/// Wrap a `@geometry.RightAngularWedge` as an `AnyEntity`.
pub fn any_entity_right_angular_wedge(
  w : @geometry.RightAngularWedge,
) -> AnyEntity {
  AnyEntity::RightAngularWedge(w)
}

///|
/// Wrap a `@geometry.HalfSpaceSolid` as an `AnyEntity`.
pub fn any_entity_half_space_solid(h : @geometry.HalfSpaceSolid) -> AnyEntity {
  AnyEntity::HalfSpaceSolid(h)
}

///|
/// Wrap a `@product.RepresentationRelationship` as an `AnyEntity`.
pub fn any_entity_representation_relationship(
  r : @product.RepresentationRelationship,
) -> AnyEntity {
  AnyEntity::RepresentationRelationship(r)
}

///|
/// Wrap a `@product.RepresentationRelationshipWithTransformation` as an `AnyEntity`.
pub fn any_entity_representation_relationship_with_transformation(
  r : @product.RepresentationRelationshipWithTransformation,
) -> AnyEntity {
  AnyEntity::RepresentationRelationshipWithTransformation(r)
}

///|
/// Wrap a `@product.ShapeRepresentationRelationship` as an `AnyEntity`.
pub fn any_entity_shape_representation_relationship(
  r : @product.ShapeRepresentationRelationship,
) -> AnyEntity {
  AnyEntity::ShapeRepresentationRelationship(r)
}

///|
/// Wrap a `@product.AdvancedBrepShapeRepresentation` as an `AnyEntity`.
pub fn any_entity_advanced_brep_shape_representation(
  r : @product.AdvancedBrepShapeRepresentation,
) -> AnyEntity {
  AnyEntity::AdvancedBrepShapeRepresentation(r)
}

///|
/// Wrap a `@product.CsgShapeRepresentation` as an `AnyEntity`.
pub fn any_entity_csg_shape_representation(
  r : @product.CsgShapeRepresentation,
) -> AnyEntity {
  AnyEntity::CsgShapeRepresentation(r)
}

///|
/// Wrap a `@product.ShapeRepresentation` as an `AnyEntity`.
pub fn any_entity_shape_representation(
  r : @product.ShapeRepresentation,
) -> AnyEntity {
  AnyEntity::ShapeRepresentation(r)
}

///|
/// Wrap a `@product.Representation` as an `AnyEntity`.
pub fn any_entity_representation(r : @product.Representation) -> AnyEntity {
  AnyEntity::Representation(r)
}

///|
/// Wrap a `@product.ShapeDefinitionRepresentation` as an `AnyEntity`.
pub fn any_entity_shape_definition_representation(
  r : @product.ShapeDefinitionRepresentation,
) -> AnyEntity {
  AnyEntity::ShapeDefinitionRepresentation(r)
}

///|
/// Wrap a `@product.DescriptiveRepresentationItem` as an `AnyEntity`.
pub fn any_entity_descriptive_representation_item(
  d : @product.DescriptiveRepresentationItem,
) -> AnyEntity {
  AnyEntity::DescriptiveRepresentationItem(d)
}

///|
/// Wrap a `@product.MeasureRepresentationItem` as an `AnyEntity`.
pub fn any_entity_measure_representation_item(
  m : @product.MeasureRepresentationItem,
) -> AnyEntity {
  AnyEntity::MeasureRepresentationItem(m)
}

///|
/// Wrap a `@product.ContextDependentShapeRepresentation` as an `AnyEntity`.
pub fn any_entity_context_dependent_shape_representation(
  c : @product.ContextDependentShapeRepresentation,
) -> AnyEntity {
  AnyEntity::ContextDependentShapeRepresentation(c)
}

///|
/// Wrap a `@product.ItemDefinedTransformation` as an `AnyEntity`.
pub fn any_entity_item_defined_transformation(
  t : @product.ItemDefinedTransformation,
) -> AnyEntity {
  AnyEntity::ItemDefinedTransformation(t)
}

///|
/// Wrap a `@product.NextAssemblyUsageOccurrence` as an `AnyEntity`.
pub fn any_entity_next_assembly_usage_occurrence(
  n : @product.NextAssemblyUsageOccurrence,
) -> AnyEntity {
  AnyEntity::NextAssemblyUsageOccurrence(n)
}

///|
/// Wrap a `@product.ProductDefinitionShape` as an `AnyEntity`.
pub fn any_entity_product_definition_shape(
  p : @product.ProductDefinitionShape,
) -> AnyEntity {
  AnyEntity::ProductDefinitionShape(p)
}

///|
/// Wrap a `@product.ProductDefinition` as an `AnyEntity`.
pub fn any_entity_product_definition(
  p : @product.ProductDefinition,
) -> AnyEntity {
  AnyEntity::ProductDefinition(p)
}

///|
/// Wrap a `@product.ProductDefinitionContext` as an `AnyEntity`.
pub fn any_entity_product_definition_context(
  c : @product.ProductDefinitionContext,
) -> AnyEntity {
  AnyEntity::ProductDefinitionContext(c)
}

///|
/// Wrap a `@product.ProductDefinitionFormation` as an `AnyEntity`.
pub fn any_entity_product_definition_formation(
  f : @product.ProductDefinitionFormation,
) -> AnyEntity {
  AnyEntity::ProductDefinitionFormation(f)
}

///|
/// Wrap a `@product.ProductDefinitionFormationWithSpecifiedSource` as an `AnyEntity`.
pub fn any_entity_product_definition_formation_with_specified_source(
  f : @product.ProductDefinitionFormationWithSpecifiedSource,
) -> AnyEntity {
  AnyEntity::ProductDefinitionFormationWithSpecifiedSource(f)
}

///|
/// Wrap a `@product.PropertyDefinition` as an `AnyEntity`.
pub fn any_entity_property_definition(
  p : @product.PropertyDefinition,
) -> AnyEntity {
  AnyEntity::PropertyDefinition(p)
}

///|
/// Wrap a `@product.PropertyDefinitionRepresentation` as an `AnyEntity`.
pub fn any_entity_property_definition_representation(
  p : @product.PropertyDefinitionRepresentation,
) -> AnyEntity {
  AnyEntity::PropertyDefinitionRepresentation(p)
}

///|
/// Wrap a `@product.ProductRelatedProductCategory` as an `AnyEntity`.
pub fn any_entity_product_related_product_category(
  c : @product.ProductRelatedProductCategory,
) -> AnyEntity {
  AnyEntity::ProductRelatedProductCategory(c)
}

///|
/// Wrap a `@product.Product` as an `AnyEntity`.
pub fn any_entity_product(p : @product.Product) -> AnyEntity {
  AnyEntity::Product(p)
}

///|
/// Wrap a `@product.ProductContext` as an `AnyEntity`.
pub fn any_entity_product_context(c : @product.ProductContext) -> AnyEntity {
  AnyEntity::ProductContext(c)
}

///|
/// Wrap a `@product.ApplicationProtocolDefinition` as an `AnyEntity`.
pub fn any_entity_application_protocol_definition(
  a : @product.ApplicationProtocolDefinition,
) -> AnyEntity {
  AnyEntity::ApplicationProtocolDefinition(a)
}

///|
/// Wrap a `@product.ApplicationContext` as an `AnyEntity`.
pub fn any_entity_application_context(
  a : @product.ApplicationContext,
) -> AnyEntity {
  AnyEntity::ApplicationContext(a)
}

///|
/// Wrap a `@product.Approval` as an `AnyEntity`.
pub fn any_entity_approval(a : @product.Approval) -> AnyEntity {
  AnyEntity::Approval(a)
}

///|
/// Wrap a `@product.ApprovalStatus` as an `AnyEntity`.
pub fn any_entity_approval_status(a : @product.ApprovalStatus) -> AnyEntity {
  AnyEntity::ApprovalStatus(a)
}

///|
/// Wrap a `@product.ApprovalRole` as an `AnyEntity`.
pub fn any_entity_approval_role(a : @product.ApprovalRole) -> AnyEntity {
  AnyEntity::ApprovalRole(a)
}

///|
/// Wrap a `@product.ApprovalPersonOrganization` as an `AnyEntity`.
pub fn any_entity_approval_person_organization(
  a : @product.ApprovalPersonOrganization,
) -> AnyEntity {
  AnyEntity::ApprovalPersonOrganization(a)
}

///|
/// Wrap a `@product.Person` as an `AnyEntity`.
pub fn any_entity_person(p : @product.Person) -> AnyEntity {
  AnyEntity::Person(p)
}

///|
/// Wrap a `@product.Organization` as an `AnyEntity`.
pub fn any_entity_organization(o : @product.Organization) -> AnyEntity {
  AnyEntity::Organization(o)
}

///|
/// Wrap a `@product.PersonAndOrganization` as an `AnyEntity`.
pub fn any_entity_person_and_organization(
  p : @product.PersonAndOrganization,
) -> AnyEntity {
  AnyEntity::PersonAndOrganization(p)
}

///|
/// Wrap a `@product.DateAndTime` as an `AnyEntity`.
pub fn any_entity_date_and_time(d : @product.DateAndTime) -> AnyEntity {
  AnyEntity::DateAndTime(d)
}

///|
/// Wrap a `@product.LocalTime` as an `AnyEntity`.
pub fn any_entity_local_time(l : @product.LocalTime) -> AnyEntity {
  AnyEntity::LocalTime(l)
}

///|
/// Wrap a `@product.CalendarDate` as an `AnyEntity`.
pub fn any_entity_calendar_date(c : @product.CalendarDate) -> AnyEntity {
  AnyEntity::CalendarDate(c)
}

///|
/// Wrap a `@product.CoordinatedUniversalTimeOffset` as an `AnyEntity`.
pub fn any_entity_coordinated_universal_time_offset(
  c : @product.CoordinatedUniversalTimeOffset,
) -> AnyEntity {
  AnyEntity::CoordinatedUniversalTimeOffset(c)
}

///|
/// Wrap a `@product.SecurityClassification` as an `AnyEntity`.
pub fn any_entity_security_classification(
  s : @product.SecurityClassification,
) -> AnyEntity {
  AnyEntity::SecurityClassification(s)
}

///|
/// Wrap a `@product.SecurityClassificationLevel` as an `AnyEntity`.
pub fn any_entity_security_classification_level(
  s : @product.SecurityClassificationLevel,
) -> AnyEntity {
  AnyEntity::SecurityClassificationLevel(s)
}

///|
/// Wrap a `@product.Certification` as an `AnyEntity`.
pub fn any_entity_certification(c : @product.Certification) -> AnyEntity {
  AnyEntity::Certification(c)
}

///|
/// Wrap a `@product.CertificationType` as an `AnyEntity`.
pub fn any_entity_certification_type(
  c : @product.CertificationType,
) -> AnyEntity {
  AnyEntity::CertificationType(c)
}

///|
/// Wrap a `@product.Document` as an `AnyEntity`.
pub fn any_entity_document(d : @product.Document) -> AnyEntity {
  AnyEntity::Document(d)
}

///|
/// Wrap a `@product.DocumentType` as an `AnyEntity`.
pub fn any_entity_document_type(d : @product.DocumentType) -> AnyEntity {
  AnyEntity::DocumentType(d)
}

///|
/// Wrap a `@product.DocumentReference` as an `AnyEntity`.
pub fn any_entity_document_reference(
  d : @product.DocumentReference,
) -> AnyEntity {
  AnyEntity::DocumentReference(d)
}

///|
/// Wrap a `@kinematics.KinematicLink` as an `AnyEntity`.
pub fn any_entity_kinematic_link(k : @kinematics.KinematicLink) -> AnyEntity {
  AnyEntity::KinematicLink(k)
}

///|
/// Wrap a `@kinematics.KinematicJoint` as an `AnyEntity`.
pub fn any_entity_kinematic_joint(k : @kinematics.KinematicJoint) -> AnyEntity {
  AnyEntity::KinematicJoint(k)
}

///|
/// Wrap a `@kinematics.KinematicPair` as an `AnyEntity`.
pub fn any_entity_kinematic_pair(k : @kinematics.KinematicPair) -> AnyEntity {
  AnyEntity::KinematicPair(k)
}

///|
/// Wrap a `@tolerancing.GeometricTolerance` as an `AnyEntity`.
pub fn any_entity_geometric_tolerance(
  g : @tolerancing.GeometricTolerance,
) -> AnyEntity {
  AnyEntity::GeometricTolerance(g)
}

///|
/// Wrap a `@tolerancing.Datum` as an `AnyEntity`.
pub fn any_entity_datum(d : @tolerancing.Datum) -> AnyEntity {
  AnyEntity::Datum(d)
}

///|
/// Wrap a `@tolerancing.DatumFeature` as an `AnyEntity`.
pub fn any_entity_datum_feature(d : @tolerancing.DatumFeature) -> AnyEntity {
  AnyEntity::DatumFeature(d)
}

///|
/// Wrap a `@tolerancing.DimensionalSize` as an `AnyEntity`.
pub fn any_entity_dimensional_size(
  d : @tolerancing.DimensionalSize,
) -> AnyEntity {
  AnyEntity::DimensionalSize(d)
}

///|
/// Wrap a `@topology.ManifoldSolidBrep` as an `AnyEntity`.
pub fn any_entity_manifold_solid_brep(
  m : @topology.ManifoldSolidBrep,
) -> AnyEntity {
  AnyEntity::ManifoldSolidBrep(m)
}

///|
/// Wrap a `@topology.BrepWithVoids` as an `AnyEntity`.
pub fn any_entity_brep_with_voids(b : @topology.BrepWithVoids) -> AnyEntity {
  AnyEntity::BrepWithVoids(b)
}

///|
/// Wrap a `@topology.ClosedShell` as an `AnyEntity`.
pub fn any_entity_closed_shell(c : @topology.ClosedShell) -> AnyEntity {
  AnyEntity::ClosedShell(c)
}

///|
/// Wrap a `@topology.OpenShell` as an `AnyEntity`.
pub fn any_entity_open_shell(o : @topology.OpenShell) -> AnyEntity {
  AnyEntity::OpenShell(o)
}

///|
/// Wrap a `@topology.ConnectedFaceSet` as an `AnyEntity`.
pub fn any_entity_connected_face_set(
  c : @topology.ConnectedFaceSet,
) -> AnyEntity {
  AnyEntity::ConnectedFaceSet(c)
}

///|
/// Wrap a `@topology.ShellBasedSurfaceModel` as an `AnyEntity`.
pub fn any_entity_shell_based_surface_model(
  s : @topology.ShellBasedSurfaceModel,
) -> AnyEntity {
  AnyEntity::ShellBasedSurfaceModel(s)
}

///|
/// Wrap a `@topology.AdvancedFace` as an `AnyEntity`.
pub fn any_entity_advanced_face(a : @topology.AdvancedFace) -> AnyEntity {
  AnyEntity::AdvancedFace(a)
}

///|
/// Wrap a `@topology.FaceSurface` as an `AnyEntity`.
pub fn any_entity_face_surface(f : @topology.FaceSurface) -> AnyEntity {
  AnyEntity::FaceSurface(f)
}

///|
/// Wrap a `@topology.Subface` as an `AnyEntity`.
pub fn any_entity_subface(f : @topology.Subface) -> AnyEntity {
  AnyEntity::Subface(f)
}

///|
/// Wrap a `@product.ShapeAspect` as an `AnyEntity`.
pub fn any_entity_shape_aspect(s : @product.ShapeAspect) -> AnyEntity {
  AnyEntity::ShapeAspect(s)
}

///|
/// Wrap a `@topology.FaceOuterBound` as an `AnyEntity`.
pub fn any_entity_face_outer_bound(b : @topology.FaceOuterBound) -> AnyEntity {
  AnyEntity::FaceOuterBound(b)
}

///|
/// Wrap a `@topology.FaceBound` as an `AnyEntity`.
pub fn any_entity_face_bound(b : @topology.FaceBound) -> AnyEntity {
  AnyEntity::FaceBound(b)
}

///|
/// Wrap a `@topology.EdgeLoop` as an `AnyEntity`.
pub fn any_entity_edge_loop(e : @topology.EdgeLoop) -> AnyEntity {
  AnyEntity::EdgeLoop(e)
}

///|
/// Wrap a `@topology.OrientedEdge` as an `AnyEntity`.
pub fn any_entity_oriented_edge(e : @topology.OrientedEdge) -> AnyEntity {
  AnyEntity::OrientedEdge(e)
}

///|
/// Wrap a `@topology.EdgeCurve` as an `AnyEntity`.
pub fn any_entity_edge_curve(e : @topology.EdgeCurve) -> AnyEntity {
  AnyEntity::EdgeCurve(e)
}

///|
/// Wrap a `@topology.VertexPoint` as an `AnyEntity`.
pub fn any_entity_vertex_point(e : @topology.VertexPoint) -> AnyEntity {
  AnyEntity::VertexPoint(e)
}

///|
/// Wrap a `@presentation.ColorRgb` as an `AnyEntity`.
pub fn any_entity_color_rgb(c : @presentation.ColorRgb) -> AnyEntity {
  AnyEntity::ColorRgb(c)
}

///|
/// Wrap a `@presentation.DraughtingPreDefinedColour` as an `AnyEntity`.
pub fn any_entity_draughting_pre_defined_color(
  c : @presentation.DraughtingPreDefinedColour,
) -> AnyEntity {
  AnyEntity::DraughtingPreDefinedColour(c)
}

///|
/// Wrap a `@presentation.FillAreaStyleColor` as an `AnyEntity`.
pub fn any_entity_fill_area_style_color(
  c : @presentation.FillAreaStyleColor,
) -> AnyEntity {
  AnyEntity::FillAreaStyleColor(c)
}

///|
/// Wrap a `@presentation.FillAreaStyle` as an `AnyEntity`.
pub fn any_entity_fill_area_style(s : @presentation.FillAreaStyle) -> AnyEntity {
  AnyEntity::FillAreaStyle(s)
}

///|
/// Wrap a `@presentation.SurfaceStyleFillArea` as an `AnyEntity`.
pub fn any_entity_surface_style_fill_area(
  s : @presentation.SurfaceStyleFillArea,
) -> AnyEntity {
  AnyEntity::SurfaceStyleFillArea(s)
}

///|
/// Wrap a `@presentation.SurfaceSideStyle` as an `AnyEntity`.
pub fn any_entity_surface_side_style(
  s : @presentation.SurfaceSideStyle,
) -> AnyEntity {
  AnyEntity::SurfaceSideStyle(s)
}

///|
/// Wrap a `@presentation.SurfaceStyleUsage` as an `AnyEntity`.
pub fn any_entity_surface_style_usage(
  s : @presentation.SurfaceStyleUsage,
) -> AnyEntity {
  AnyEntity::SurfaceStyleUsage(s)
}

///|
/// Wrap a `@presentation.PresentationStyleAssignment` as an `AnyEntity`.
pub fn any_entity_presentation_style_assignment(
  p : @presentation.PresentationStyleAssignment,
) -> AnyEntity {
  AnyEntity::PresentationStyleAssignment(p)
}

///|
/// Wrap a `@presentation.PresentationLayerAssignment` as an `AnyEntity`.
pub fn any_entity_presentation_layer_assignment(
  p : @presentation.PresentationLayerAssignment,
) -> AnyEntity {
  AnyEntity::PresentationLayerAssignment(p)
}

///|
/// Wrap a `@presentation.MechanicalDesignGeometricPresentationRepresentation` as an `AnyEntity`.
pub fn any_entity_mechanical_design_geometric_presentation_representation(
  r : @presentation.MechanicalDesignGeometricPresentationRepresentation,
) -> AnyEntity {
  AnyEntity::MechanicalDesignGeometricPresentationRepresentation(r)
}

///|
/// Wrap a `@presentation.StyledItem` as an `AnyEntity`.
pub fn any_entity_styled_item(s : @presentation.StyledItem) -> AnyEntity {
  AnyEntity::StyledItem(s)
}

///|
/// Wrap a `@presentation.OverRidingStyledItem` as an `AnyEntity`.
pub fn any_entity_over_riding_styled_item(
  s : @presentation.OverRidingStyledItem,
) -> AnyEntity {
  AnyEntity::OverRidingStyledItem(s)
}

///|
/// Wrap a `@presentation.HiddenElementOverRidingStyledItem` as an `AnyEntity`.
pub fn any_entity_hidden_element_over_riding_styled_item(
  s : @presentation.HiddenElementOverRidingStyledItem,
) -> AnyEntity {
  AnyEntity::HiddenElementOverRidingStyledItem(s)
}

///|
/// Wrap a `@presentation.AnnotationOccurrence` as an `AnyEntity`.
pub fn any_entity_annotation_occurrence(
  a : @presentation.AnnotationOccurrence,
) -> AnyEntity {
  AnyEntity::AnnotationOccurrence(a)
}

///|
/// Wrap a `@presentation.TextLiteral` as an `AnyEntity`.
pub fn any_entity_text_literal(t : @presentation.TextLiteral) -> AnyEntity {
  AnyEntity::TextLiteral(t)
}

///|
/// Wrap a `@units.DimensionalExponents` as an `AnyEntity`.
pub fn any_entity_dimensional_exponents(
  d : @units.DimensionalExponents,
) -> AnyEntity {
  AnyEntity::DimensionalExponents(d)
}

///|
/// Wrap a `@units.UncertaintyMeasureWithUnit` as an `AnyEntity`.
pub fn any_entity_uncertainty_measure_with_unit(
  u : @units.UncertaintyMeasureWithUnit,
) -> AnyEntity {
  AnyEntity::UncertaintyMeasureWithUnit(u)
}

///|
/// Wrap a `@units.PlaneAngleMeasureWithUnit` as an `AnyEntity`.
pub fn any_entity_plane_angle_measure_with_unit(
  p : @units.PlaneAngleMeasureWithUnit,
) -> AnyEntity {
  AnyEntity::PlaneAngleMeasureWithUnit(p)
}

///|
/// Wrap a `@units.MeasureWithUnit` as an `AnyEntity`.
pub fn any_entity_measure_with_unit(m : @units.MeasureWithUnit) -> AnyEntity {
  AnyEntity::MeasureWithUnit(m)
}

///|
/// Wrap a `@units.DerivedUnitElement` as an `AnyEntity`.
pub fn any_entity_derived_unit_element(
  d : @units.DerivedUnitElement,
) -> AnyEntity {
  AnyEntity::DerivedUnitElement(d)
}

///|
/// Wrap a `@units.DerivedUnit` as an `AnyEntity`.
pub fn any_entity_derived_unit(d : @units.DerivedUnit) -> AnyEntity {
  AnyEntity::DerivedUnit(d)
}

///|
/// Wrap a `@context.CtxWrap` as an `AnyEntity`.
pub fn any_entity_ctx_wrap(c : @context.CtxWrap) -> AnyEntity {
  AnyEntity::CtxWrap(c)
}

///|
/// Wrap a `@context.ComplexInstance` as an `AnyEntity`.
pub fn any_entity_complex_instance(c : @context.ComplexInstance) -> AnyEntity {
  AnyEntity::ComplexInstance(c)
}

///|
struct Entry {
  id : @step.EntityId
  entity : AnyEntity
}

///|
/// In-memory STEP entity store: assigns sequential entity ids, preserves insertion order, and carries the HEADER section to emit.
/// `index` maps an entity id to its position in `entities` so `get` is O(1);
/// `entities` only grows, so positions stay valid for the life of the repository.
pub struct Repository {
  entities : Array[Entry]
  order : Array[@step.EntityId]
  mut header : @header.HeaderSection
  mut next_id : Int32
  index : Map[Int32, Int32]
}

///|
/// Create an empty repository whose id counter starts at 1 and the header is empty.
pub fn new() -> Repository {
  Repository::{
    entities: [],
    order: [],
    header: @header.HeaderSection::empty(),
    next_id: 1,
    index: Map([]),
  }
}

///|
/// Return the stored header section.
pub fn Repository::get_header(self : Repository) -> @header.HeaderSection {
  self.header
}

///|
/// Replace the stored header section and return the repository for chaining.
pub fn Repository::set_header(
  self : Repository,
  header : @header.HeaderSection,
) -> Repository {
  let repo = self
  repo.header = header

  //
  repo
}

///|
/// Number of entities currently stored in the repository.
pub fn Repository::len(self : Repository) -> Int32 {
  self.order.length()
}

///|
/// Repository::each visits every entity in insertion order.
///
/// Unlike scanning ids through `get`, this is linear in the entity count and
/// allocates nothing, so read-back walks (e.g. face discovery) stay cheap.
pub fn Repository::each(self : Repository, f : (AnyEntity) -> Unit) -> Unit {
  for entry in self.entities {
    f(entry.entity)
  }
}

///|
/// Repository::each_with_id visits every entity with its id in insertion
/// order.
///
/// Importers use it to copy or transform an entity graph while preserving the
/// ids that the entities' `@step.Ref` fields resolve against.
pub fn Repository::each_with_id(
  self : Repository,
  f : (@step.EntityId, AnyEntity) -> Unit,
) -> Unit {
  for entry in self.entities {
    f(entry.id, entry.entity)
  }
}

///|
/// Look up the entity stored under `id`; returns None when no entity has that id. O(1) via the internal id→index map.
pub fn Repository::get(self : Repository, id : @step.EntityId) -> AnyEntity? {
  match self.index.get(id.value) {
    Some(pos) => Some(self.entities[pos].entity)
    None => None
  }
}

///|
/// Append `entity` under the next sequential id; returns the repository and the assigned id.
pub fn Repository::add(
  self : Repository,
  entity : AnyEntity,
) -> (Repository, @step.EntityId) {
  let repo = self
  let id = @step.EntityId::{ value: repo.next_id, }
  repo.next_id = repo.next_id + 1
  let pos = repo.entities.length()
  repo.entities.push(Entry::{ id, entity, })
  repo.order.push(id)
  // Ids from `add` are always fresh; guard anyway to keep first-wins semantics.
  if repo.index.get(id.value) is None {
    repo.index.set(id.value, pos)
  }

  //
  (repo, id)
}

///|
/// Insert `entity` under a caller-chosen `id`; advances the internal counter when `id` is at or past the next id so later `add` calls do not collide.
pub fn Repository::insert_with_id(
  self : Repository,
  id : @step.EntityId,
  entity : AnyEntity,
) -> Repository {
  let repo = self
  let pos = repo.entities.length()
  repo.entities.push(Entry::{ id, entity, })
  repo.order.push(id)
  // First insert wins, matching the historical first-match semantics of `get`.
  if repo.index.get(id.value) is None {
    repo.index.set(id.value, pos)
  }
  if id.value >= repo.next_id {
    repo.next_id = id.value + 1
  }

  //
  repo
}

///|
fn entity_to_step(entity : AnyEntity) -> String {
  match entity {
    RawEntity(e) => @step.Entity::to_step(e)
    CartesianPoint(p) => @step.Entity::to_step(p)
    Direction(d) => @step.Entity::to_step(d)
    Axis1Placement(a) => @step.Entity::to_step(a)
    Axis2Placement2D(a) => @step.Entity::to_step(a)
    Axis2Placement3D(a) => @step.Entity::to_step(a)
    Plane(p) => @step.Entity::to_step(p)
    Vector(v) => @step.Entity::to_step(v)
    Line(l) => @step.Entity::to_step(l)
    Circle(c) => @step.Entity::to_step(c)
    Ellipse(e) => @step.Entity::to_step(e)
    Parabola(p) => @step.Entity::to_step(p)
    Hyperbola(h) => @step.Entity::to_step(h)
    SurfaceCurve(c) => @step.Entity::to_step(c)
    PCurve(c) => @step.Entity::to_step(c)
    DefinitionalRepresentation(c) => @step.Entity::to_step(c)
    CylindricalSurface(s) => @step.Entity::to_step(s)
    ConicalSurface(s) => @step.Entity::to_step(s)
    SphericalSurface(s) => @step.Entity::to_step(s)
    ToroidalSurface(s) => @step.Entity::to_step(s)
    BSplineCurve(c) => @step.Entity::to_step(c)
    BSplineCurveWithKnots(c) => @step.Entity::to_step(c)
    CompositeCurve(c) => @step.Entity::to_step(c)
    CompositeCurveSegment(c) => @step.Entity::to_step(c)
    BSplineSurface(s) => @step.Entity::to_step(s)
    BSplineSurfaceWithKnots(s) => @step.Entity::to_step(s)
    RationalBSplineCurve(c) => @step.Entity::to_step(c)
    RationalBSplineSurface(s) => @step.Entity::to_step(s)
    TrimmedCurve(c) => @step.Entity::to_step(c)
    OffsetCurve3D(c) => @step.Entity::to_step(c)
    OffsetSurface(s) => @step.Entity::to_step(s)
    SurfaceOfLinearExtrusion(s) => @step.Entity::to_step(s)
    SurfaceOfRevolution(s) => @step.Entity::to_step(s)
    SweptSurface(s) => @step.Entity::to_step(s)
    RectangularTrimmedSurface(s) => @step.Entity::to_step(s)
    Polyline(p) => @step.Entity::to_step(p)
    BooleanResult(b) => @step.Entity::to_step(b)
    CsgSolid(c) => @step.Entity::to_step(c)
    Block(b) => @step.Entity::to_step(b)
    Sphere(s) => @step.Entity::to_step(s)
    RightCircularCylinder(c) => @step.Entity::to_step(c)
    RightCircularCone(c) => @step.Entity::to_step(c)
    Torus(t) => @step.Entity::to_step(t)
    RectangularPyramid(p) => @step.Entity::to_step(p)
    RightAngularWedge(w) => @step.Entity::to_step(w)
    HalfSpaceSolid(h) => @step.Entity::to_step(h)
    RepresentationRelationship(r) => @step.Entity::to_step(r)
    RepresentationRelationshipWithTransformation(r) => @step.Entity::to_step(r)
    ShapeRepresentationRelationship(r) => @step.Entity::to_step(r)
    AdvancedBrepShapeRepresentation(r) => @step.Entity::to_step(r)
    CsgShapeRepresentation(r) => @step.Entity::to_step(r)
    ShapeRepresentation(r) => @step.Entity::to_step(r)
    Representation(r) => @step.Entity::to_step(r)
    ShapeDefinitionRepresentation(r) => @step.Entity::to_step(r)
    DescriptiveRepresentationItem(d) => @step.Entity::to_step(d)
    MeasureRepresentationItem(m) => @step.Entity::to_step(m)
    ContextDependentShapeRepresentation(c) => @step.Entity::to_step(c)
    ItemDefinedTransformation(t) => @step.Entity::to_step(t)
    NextAssemblyUsageOccurrence(n) => @step.Entity::to_step(n)
    ProductDefinitionShape(p) => @step.Entity::to_step(p)
    ProductDefinition(p) => @step.Entity::to_step(p)
    ProductDefinitionContext(c) => @step.Entity::to_step(c)
    ProductDefinitionFormation(f) => @step.Entity::to_step(f)
    ProductDefinitionFormationWithSpecifiedSource(f) => @step.Entity::to_step(f)
    PropertyDefinition(p) => @step.Entity::to_step(p)
    PropertyDefinitionRepresentation(p) => @step.Entity::to_step(p)
    ProductRelatedProductCategory(c) => @step.Entity::to_step(c)
    Product(p) => @step.Entity::to_step(p)
    ProductContext(c) => @step.Entity::to_step(c)
    ApplicationProtocolDefinition(a) => @step.Entity::to_step(a)
    ApplicationContext(a) => @step.Entity::to_step(a)
    Approval(a) => @step.Entity::to_step(a)
    ApprovalStatus(a) => @step.Entity::to_step(a)
    ApprovalRole(a) => @step.Entity::to_step(a)
    ApprovalPersonOrganization(a) => @step.Entity::to_step(a)
    Person(p) => @step.Entity::to_step(p)
    Organization(o) => @step.Entity::to_step(o)
    PersonAndOrganization(p) => @step.Entity::to_step(p)
    DateAndTime(d) => @step.Entity::to_step(d)
    LocalTime(l) => @step.Entity::to_step(l)
    CalendarDate(c) => @step.Entity::to_step(c)
    CoordinatedUniversalTimeOffset(c) => @step.Entity::to_step(c)
    SecurityClassification(s) => @step.Entity::to_step(s)
    SecurityClassificationLevel(s) => @step.Entity::to_step(s)
    Certification(c) => @step.Entity::to_step(c)
    CertificationType(c) => @step.Entity::to_step(c)
    Document(d) => @step.Entity::to_step(d)
    DocumentType(d) => @step.Entity::to_step(d)
    DocumentReference(d) => @step.Entity::to_step(d)
    KinematicLink(k) => @step.Entity::to_step(k)
    KinematicJoint(k) => @step.Entity::to_step(k)
    KinematicPair(k) => @step.Entity::to_step(k)
    GeometricTolerance(g) => @step.Entity::to_step(g)
    Datum(d) => @step.Entity::to_step(d)
    DatumFeature(d) => @step.Entity::to_step(d)
    DimensionalSize(d) => @step.Entity::to_step(d)
    ManifoldSolidBrep(m) => @step.Entity::to_step(m)
    BrepWithVoids(b) => @step.Entity::to_step(b)
    ClosedShell(c) => @step.Entity::to_step(c)
    OpenShell(o) => @step.Entity::to_step(o)
    ConnectedFaceSet(c) => @step.Entity::to_step(c)
    ShellBasedSurfaceModel(s) => @step.Entity::to_step(s)
    AdvancedFace(a) => @step.Entity::to_step(a)
    FaceSurface(f) => @step.Entity::to_step(f)
    Subface(f) => @step.Entity::to_step(f)
    ShapeAspect(s) => @step.Entity::to_step(s)
    FaceOuterBound(b) => @step.Entity::to_step(b)
    FaceBound(b) => @step.Entity::to_step(b)
    EdgeLoop(e) => @step.Entity::to_step(e)
    OrientedEdge(e) => @step.Entity::to_step(e)
    EdgeCurve(e) => @step.Entity::to_step(e)
    VertexPoint(e) => @step.Entity::to_step(e)
    ColorRgb(c) => @step.Entity::to_step(c)
    DraughtingPreDefinedColour(c) => @step.Entity::to_step(c)
    FillAreaStyleColor(c) => @step.Entity::to_step(c)
    FillAreaStyle(s) => @step.Entity::to_step(s)
    SurfaceStyleFillArea(s) => @step.Entity::to_step(s)
    SurfaceSideStyle(s) => @step.Entity::to_step(s)
    SurfaceStyleUsage(s) => @step.Entity::to_step(s)
    PresentationStyleAssignment(p) => @step.Entity::to_step(p)
    PresentationLayerAssignment(p) => @step.Entity::to_step(p)
    MechanicalDesignGeometricPresentationRepresentation(r) =>
      @step.Entity::to_step(r)
    StyledItem(s) => @step.Entity::to_step(s)
    OverRidingStyledItem(s) => @step.Entity::to_step(s)
    HiddenElementOverRidingStyledItem(s) => @step.Entity::to_step(s)
    AnnotationOccurrence(a) => @step.Entity::to_step(a)
    TextLiteral(t) => @step.Entity::to_step(t)
    DimensionalExponents(d) => @step.Entity::to_step(d)
    UncertaintyMeasureWithUnit(u) => @step.Entity::to_step(u)
    PlaneAngleMeasureWithUnit(p) => @step.Entity::to_step(p)
    MeasureWithUnit(m) => @step.Entity::to_step(m)
    DerivedUnitElement(d) => @step.Entity::to_step(d)
    DerivedUnit(d) => @step.Entity::to_step(d)
    CtxWrap(c) => @step.Entity::to_step(c)
    ComplexInstance(c) => @step.Entity::to_step(c)
  }
}

///|
// Minimal serializer for now (DATA section only).

///|
/// Serialize the stored entities as DATA-section statements, one `#id=ENTITY(...);` line per entity, in insertion order.
pub fn Repository::to_step_data_section(self : Repository) -> String {
  let lines : Array[String] = []
  for entry in self.entities {
    lines.push("#\{entry.id.value}=\{entity_to_step(entry.entity)};")
  }
  lines.join("\n")
}

///|
// Serialize a full ISO-10303-21 STEP file.
//
// - Always emits ISO-10303-21 wrapper lines.
// - Emits HEADER section using the repository's stored header.
// - Emits DATA section from the repository entities.

///|
/// Serialize a full ISO-10303-21 file: the stored header, the DATA section, and the wrapper lines; carriage returns are stripped.
pub fn Repository::to_step_file(self : Repository) -> String {
  let header_section = self.header.to_step_header_section()
  let data_section = self.to_step_data_section()
  let out = if data_section.length() == 0 {
    "ISO-10303-21;\n\{header_section}\nDATA;\nENDSEC;\nEND-ISO-10303-21;"
  } else {
    "ISO-10303-21;\n\{header_section}\nDATA;\n\{data_section}\nENDSEC;\nEND-ISO-10303-21;"
  }

  // Normalize Windows CRLF (or stray CR) so output is stable/idempotent.
  let builder = StringBuilder()
  for c in out {
    if c != '\r' {
      builder.write_char(c)
    }
  }
  builder.to_string()
}
