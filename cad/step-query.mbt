///|
// Read-only queries over an imported STEP repository.
//
// These queries inspect the parsed entity graph without a CAD kernel: entity
// counts, product and color records, reference edges, dangling references,
// and the planar faces already discovered by `face-query.mbt`. Edits live in
// `step-edit.mbt`; neither module repairs or re-authors imported topology.

///|
/// One `PRODUCT` entity in an imported STEP repository.
pub(all) struct StepProductInfo {
  /// Entity id of the `PRODUCT` record in the repository.
  entity_id : Int32
  /// Product name written as the first `PRODUCT` string.
  name : String
  /// Product identifier written as the second `PRODUCT` string.
  product_id : String
  /// Product description string.
  description : String
}

///|
/// One `COLOUR_RGB` entity in an imported STEP repository.
pub(all) struct StepColorInfo {
  /// Entity id of the `COLOUR_RGB` record in the repository.
  entity_id : Int32
  /// Color name string.
  name : String
  /// Red channel, 0 to 1.
  red : Double
  /// Green channel, 0 to 1.
  green : Double
  /// Blue channel, 0 to 1.
  blue : Double
}

///|
/// One entity-to-entity reference edge, as integer entity ids.
pub(all) struct StepReference {
  /// Entity id carrying the reference.
  from_id : Int32
  /// Entity id being referenced.
  to_id : Int32
}

///|
/// Counts and metadata describing an imported STEP repository.
///
/// Counts are derived from the entity variants the repository models; unknown
/// entities are counted as `raw_entities` and remain untouched.
pub(all) struct StepSummary {
  /// Total number of stored entities.
  entities : Int32
  /// Entities preserved as opaque `RawEntity` records.
  raw_entities : Int32
  /// `PRODUCT` entities.
  products : Int32
  /// `MANIFOLD_SOLID_BREP` and `BREP_WITH_VOIDS` solid entities.
  solids : Int32
  /// `CLOSED_SHELL` and `OPEN_SHELL` entities.
  shells : Int32
  /// `ADVANCED_FACE` and `FACE_SURFACE` entities.
  faces : Int32
  /// `EDGE_CURVE` entities.
  edges : Int32
  /// `VERTEX_POINT` entities.
  vertices : Int32
  /// `CARTESIAN_POINT` entities.
  points : Int32
  /// `COLOUR_RGB` entities.
  colors : Int32
  /// Reference edges whose target id is missing from the repository.
  dangling_references : Int32
}

///|
/// Summarizes `repo` as `StepSummary`.
pub fn step_summary_of(repo : @repository.Repository) -> StepSummary {
  let mut raw_entities = 0
  let mut products = 0
  let mut solids = 0
  let mut shells = 0
  let mut faces = 0
  let mut edges = 0
  let mut vertices = 0
  let mut points = 0
  let mut colors = 0
  repo.each(fn(entity) {
    match entity {
      RawEntity(_) => raw_entities += 1
      Product(_) => products += 1
      ManifoldSolidBrep(_) | BrepWithVoids(_) => solids += 1
      ClosedShell(_) | OpenShell(_) => shells += 1
      AdvancedFace(_) | FaceSurface(_) => faces += 1
      EdgeCurve(_) => edges += 1
      VertexPoint(_) => vertices += 1
      CartesianPoint(_) => points += 1
      ColorRgb(_) => colors += 1
      _ => ()
    }
  })

  //
  {
    entities: repo.len(),
    raw_entities,
    products,
    solids,
    shells,
    faces,
    edges,
    vertices,
    points,
    colors,
    dangling_references: repo.dangling_references().length(),
  }
}

///|
/// Every `PRODUCT` record in `repo`, in insertion order.
pub fn step_products_of(
  repo : @repository.Repository,
) -> Array[StepProductInfo] {
  let out : Array[StepProductInfo] = []
  repo.each_with_id(fn(id, entity) {
    match entity {
      Product(p) =>
        out.push({
          entity_id: id.value,
          name: p.name,
          product_id: p.id,
          description: p.description,
        })
      _ => ()
    }
  })

  //
  out
}

///|
/// Every `COLOUR_RGB` record in `repo`, in insertion order.
pub fn step_colors_of(repo : @repository.Repository) -> Array[StepColorInfo] {
  let out : Array[StepColorInfo] = []
  repo.each_with_id(fn(id, entity) {
    match entity {
      ColorRgb(c) =>
        out.push({
          entity_id: id.value,
          name: c.name,
          red: c.red,
          green: c.green,
          blue: c.blue,
        })
      _ => ()
    }
  })

  //
  out
}

///|
/// Every dangling `(source, target)` reference in `repo`, as integer ids.
pub fn step_dangling_references_of(
  repo : @repository.Repository,
) -> Array[StepReference] {
  let out : Array[StepReference] = []
  for pair in repo.dangling_references() {
    out.push({ from_id: pair.0.value, to_id: pair.1.value, })
  }

  //
  out
}

///|
/// The parsed repository behind an `ImportedStep`.
///
/// Queries (`step_summary_of`, `step_products_of`, `planar_faces_of`) and the
/// per-repository graph helpers can be run directly on it; editing it through
/// `ImportedStep` methods returns a new import with its bounding box
/// recomputed.
pub fn ImportedStep::repository(self : ImportedStep) -> @repository.Repository {
  self.repository
}

///|
/// Number of entities in the imported repository.
pub fn ImportedStep::entity_count(self : ImportedStep) -> Int32 {
  self.repository.len()
}

///|
/// Counts and entity metadata for the imported repository.
pub fn ImportedStep::summary(self : ImportedStep) -> StepSummary {
  step_summary_of(self.repository)
}

///|
/// `PRODUCT` records of the imported file, in insertion order.
pub fn ImportedStep::products(self : ImportedStep) -> Array[StepProductInfo] {
  step_products_of(self.repository)
}

///|
/// `COLOUR_RGB` records of the imported file, in insertion order.
pub fn ImportedStep::colors(self : ImportedStep) -> Array[StepColorInfo] {
  step_colors_of(self.repository)
}

///|
/// Dangling references currently present in the imported repository.
pub fn ImportedStep::dangling_references(
  self : ImportedStep,
) -> Array[StepReference] {
  step_dangling_references_of(self.repository)
}

///|
/// Ids of every entity whose serialized STEP type name equals `type_name`,
/// for example `"PRODUCT"`, `"CARTESIAN_POINT"`, or `"ADVANCED_FACE"`.
pub fn ImportedStep::entity_ids_of_type(
  self : ImportedStep,
  type_name : String,
) -> Array[Int32] {
  let out : Array[Int32] = []
  self.repository.each_with_id(fn(id, entity) {
    if entity.type_name() == type_name {
      out.push(id.value)
    }
  })

  //
  out
}

///|
/// STEP type name of the entity stored under `id`, or `None` when no entity
/// has that id.
pub fn ImportedStep::entity_type_name(
  self : ImportedStep,
  id : Int32,
) -> String? {
  match self.repository.get(@step.EntityId::{ value: id, }) {
    Some(entity) => Some(entity.type_name())
    None => None
  }
}

///|
/// Ids referenced by the entity stored under `id`, or an empty array when
/// the id is absent.
pub fn ImportedStep::references_from(
  self : ImportedStep,
  id : Int32,
) -> Array[Int32] {
  let ids = self.repository.references_from(@step.EntityId::{ value: id, })
  ids.map(fn(ref_id) { ref_id.value })
}

///|
/// Ids of entities that reference `id`, in insertion order.
pub fn ImportedStep::referrers_of(
  self : ImportedStep,
  id : Int32,
) -> Array[Int32] {
  let ids = self.repository.referrers_of(@step.EntityId::{ value: id, })
  ids.map(fn(ref_id) { ref_id.value })
}

///|
/// Planar faces of the imported B-Rep, discovered with the same face query
/// used for compiled designs.
///
/// Only `MANIFOLD_SOLID_BREP -> CLOSED_SHELL -> ADVANCED_FACE -> PLANE` faces
/// are returned; curved faces are reported by `summary().faces` but not
/// sampled here.
pub fn ImportedStep::planar_faces(self : ImportedStep) -> FaceSet {
  { faces: planar_faces_of(self.repository), }
}
