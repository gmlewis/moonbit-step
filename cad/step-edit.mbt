///|
// Entity-level edits over an imported STEP repository.
//
// Edits replace, add, or remove entities in the parsed repository while
// keeping entity ids that other entities reference. Every edit validates that
// it introduces no dangling reference, recomputes the imported bounding box,
// and leaves the receiver unchanged. This is repository editing, not a CAD
// kernel: no operation sews, trims, re-tessellates, or repairs topology.

///|
/// Failure of an `ImportedStep` repository edit.
#derive(Debug)
pub(all) enum StepEditError {
  /// No entity exists under the given entity id.
  EntityNotFound(Int32)
  /// The entity cannot be removed because the listed entities still reference it.
  EntityReferenced(Int32, Array[Int32])
  /// A typed edit found a different STEP entity type at the id; carries the expected type name.
  WrongEntityKind(Int32, String)
  /// The edit would leave a reference from one entity to a missing entity id.
  DanglingReference(Int32, Int32)
  /// A coordinate or direction array must hold two or three values; carries the rejected length.
  InvalidLength(Int32, Int32)
}

///|
/// One-line human-readable description of a `StepEditError`.
pub fn StepEditError::message(self : StepEditError) -> String {
  match self {
    EntityNotFound(id) => "entity #\{id} does not exist"
    EntityReferenced(id, referrers) => {
      let names = referrers.map(fn(r) { "#" + r.to_string() }).join(", ")
      "entity #\{id} is still referenced by \{names}"
    }
    WrongEntityKind(id, expected) => "entity #\{id} is not a \{expected} entity"
    DanglingReference(from_id, to_id) =>
      "edit of #\{from_id} would leave a dangling reference to #\{to_id}"
    InvalidLength(id, length) =>
      "entity #\{id} needs two or three values, got \{length}"
  }
}

///|
fn step_eid(id : Int32) -> @step.EntityId {
  @step.EntityId::{ value: id, }
}

///|
fn imported_after_edit(
  self : ImportedStep,
  repo : @repository.Repository,
) -> ImportedStep {
  ImportedStep::from_repository(repo, source=self.source)
}

///|
/// Returns the first dangling pair in `after` that was not already present in
/// `before`, as integer ids.
fn first_new_dangling(
  before : Array[(@step.EntityId, @step.EntityId)],
  after : Array[(@step.EntityId, @step.EntityId)],
) -> (Int32, Int32)? {
  for pair in after {
    let source = pair.0.value
    let target = pair.1.value
    let existed = before.any(fn(old_pair) {
      old_pair.0.value == source && old_pair.1.value == target
    })
    if !existed {
      return Some((source, target))
    }
  }

  //
  None
}

///|
/// Replaces the entity stored under `id` with `entity`, keeping every other
/// entity, its order, the header, and `id` itself.
///
/// Returns `EntityNotFound` when `id` is absent, and `DanglingReference` when
/// the replacement refers to an entity id the repository does not contain (or
/// breaks a reference by dropping one). The caller's import is unchanged, and
/// the returned import has its bounding box recomputed. Because the retained
/// source text would be stale, a later `shifted()` re-serializes the edited
/// repository instead of using the original bytes.
pub fn ImportedStep::with_entity(
  self : ImportedStep,
  id : Int32,
  entity : @repository.AnyEntity,
) -> Result[ImportedStep, StepEditError] {
  let eid = step_eid(id)
  match self.repository.replace_entity(eid, entity) {
    None => Err(EntityNotFound(id))
    Some(repo) =>
      match
        first_new_dangling(
          self.repository.dangling_references(),
          repo.dangling_references(),
        ) {
        Some((from_id, to_id)) => Err(DanglingReference(from_id, to_id))
        None => Ok(imported_after_edit(self, repo))
      }
  }
}

///|
/// Replaces the `CARTESIAN_POINT` at `id` with new coordinates while keeping
/// its name. `coordinates` must hold two or three values.
pub fn ImportedStep::with_cartesian_point(
  self : ImportedStep,
  id : Int32,
  coordinates : Array[Double],
) -> Result[ImportedStep, StepEditError] {
  match self.repository.get(step_eid(id)) {
    None => Err(EntityNotFound(id))
    Some(CartesianPoint(p)) => {
      let length = coordinates.length()
      if length != 2 && length != 3 {
        return Err(InvalidLength(id, length))
      }
      self.with_entity(
        id,
        @repository.any_entity_cartesian_point(
          @geometry.CartesianPoint::new(p.name, coordinates),
        ),
      )
    }
    Some(_) => Err(WrongEntityKind(id, "CARTESIAN_POINT"))
  }
}

///|
/// Replaces the `DIRECTION` at `id` with new ratios while keeping its name.
/// `ratios` must hold two or three values.
pub fn ImportedStep::with_direction(
  self : ImportedStep,
  id : Int32,
  ratios : Array[Double],
) -> Result[ImportedStep, StepEditError] {
  match self.repository.get(step_eid(id)) {
    None => Err(EntityNotFound(id))
    Some(Direction(d)) => {
      let length = ratios.length()
      if length != 2 && length != 3 {
        return Err(InvalidLength(id, length))
      }
      self.with_entity(
        id,
        @repository.any_entity_direction(
          @geometry.Direction::new(d.name, ratios),
        ),
      )
    }
    Some(_) => Err(WrongEntityKind(id, "DIRECTION"))
  }
}

///|
/// Replaces the `COLOUR_RGB` at `id` with new channel values while keeping
/// its name.
pub fn ImportedStep::with_color_rgb(
  self : ImportedStep,
  id : Int32,
  red : Double,
  green : Double,
  blue : Double,
) -> Result[ImportedStep, StepEditError] {
  match self.repository.get(step_eid(id)) {
    None => Err(EntityNotFound(id))
    Some(ColorRgb(c)) =>
      self.with_entity(
        id,
        @repository.any_entity_color_rgb(
          @presentation.ColorRgb::new(c.name, red, green, blue),
        ),
      )
    Some(_) => Err(WrongEntityKind(id, "COLOUR_RGB"))
  }
}

///|
/// Replaces the `PRODUCT` at `id` with a product named `name`, writing `name`
/// to both the product name and product identifier (matching
/// `ImportedStep::renamed`) while keeping its description and context refs.
pub fn ImportedStep::with_product_name(
  self : ImportedStep,
  id : Int32,
  name : String,
) -> Result[ImportedStep, StepEditError] {
  match self.repository.get(step_eid(id)) {
    None => Err(EntityNotFound(id))
    Some(Product(p)) =>
      self.with_entity(
        id,
        @repository.any_entity_product(
          @product.Product::new(name, name, p.description, p.frame_of_reference),
        ),
      )
    Some(_) => Err(WrongEntityKind(id, "PRODUCT"))
  }
}

///|
/// Removes the entity stored under `id` when no other entity references it.
///
/// Returns `EntityNotFound` when `id` is absent, and `EntityReferenced` with
/// the referencing ids when removal would leave a dangling reference. The
/// returned import keeps the header and recomputes its bounding box.
pub fn ImportedStep::without_entity(
  self : ImportedStep,
  id : Int32,
) -> Result[ImportedStep, StepEditError] {
  let eid = step_eid(id)
  match self.repository.get(eid) {
    None => Err(EntityNotFound(id))
    Some(_) => {
      let referrers = self.repository.referrers_of(eid)
      if !referrers.is_empty() {
        let ids = referrers.map(fn(ref_id) { ref_id.value })
        return Err(EntityReferenced(id, ids))
      }
      match self.repository.remove_entity(eid) {
        None => Err(EntityNotFound(id))
        Some(repo) => Ok(imported_after_edit(self, repo))
      }
    }
  }
}

///|
/// Adds `entity` under a fresh entity id (the largest existing id plus one)
/// and returns the edited import with that id.
///
/// Fails with `DanglingReference` when `entity` refers to an id the repository
/// does not contain, in which case the import is unchanged. The new entity is
/// not linked into the model graph; use `with_entity` to point an existing
/// entity at it.
pub fn ImportedStep::with_added_entity(
  self : ImportedStep,
  entity : @repository.AnyEntity,
) -> Result[(ImportedStep, Int32), StepEditError] {
  let new_id = self.repository.max_id() + 1
  let out = @repository.new()
  let _ = out.set_header(self.repository.get_header())
  self.repository.each_with_id(fn(id, entry) {
    let _ = out.insert_with_id(id, entry)
  })
  let _ = out.insert_with_id(step_eid(new_id), entity)
  for target in entity.references() {
    if out.get(target) is None {
      return Err(DanglingReference(new_id, target.value))
    }
  }
  Ok((imported_after_edit(self, out), new_id))
}

///|
/// Serializes the current imported repository as an ISO 10303-21 STEP file.
///
/// The emitted data reflects every edit applied through the `ImportedStep`
/// methods, preserves unknown entities verbatim, and carries the stored header.
pub fn ImportedStep::to_step_file(self : ImportedStep) -> String {
  self.repository.to_step_file()
}
