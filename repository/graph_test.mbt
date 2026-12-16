///|
/// Black-box tests for entity-graph queries and repository replacement.

///|
fn eid(n : Int32) -> @step.EntityId {
  @step.EntityId::{ value: n, }
}

///|
test "entity type_name reads the serialized STEP entity name" {
  let point = @geometry.CartesianPoint::new("", [1.0, 2.0, 3.0])
  let raw = @step.RawEntity::new("CUSTOM_META", "('x',#1)")
  assert_eq(
    @repository.AnyEntity::type_name(
      @repository.any_entity_cartesian_point(point),
    ),
    "CARTESIAN_POINT",
  )
  assert_eq(
    @repository.AnyEntity::type_name(@repository.any_entity_raw_entity(raw)),
    "CUSTOM_META",
  )
}

///|
test "entity references ignore ids inside strings and deduplicate" {
  let raw = @step.RawEntity::new("CUSTOM_META", "('#2','it''s #3',#1,#4,#1)")
  let refs = @repository.any_entity_raw_entity(raw).references()
  assert_eq(refs.length(), 2)
  assert_eq(refs[0].value, 1)
  assert_eq(refs[1].value, 4)
}

///|
test "repository resolves forward, backward, and dangling references" {
  let repo = @repository.new()
  let (repo, p_id) = repo.add(
    @repository.any_entity_cartesian_point(
      @geometry.CartesianPoint::new("", [0.0, 0.0, 0.0]),
    ),
  )
  let (repo, raw_id) = repo.add(
    @repository.any_entity_raw_entity(
      @step.RawEntity::new("CUSTOM_META", "(#1,#99)"),
    ),
  )
  assert_eq(repo.max_id(), 2)
  let forward = repo.references_from(raw_id)
  assert_eq(forward.length(), 2)
  assert_eq(forward[0].value, p_id.value)
  assert_eq(forward[1].value, 99)
  let referrers = repo.referrers_of(p_id)
  assert_eq(referrers.length(), 1)
  assert_eq(referrers[0].value, raw_id.value)
  assert_eq(repo.referrers_of(raw_id).length(), 0)
  let dangling = repo.dangling_references()
  assert_eq(dangling.length(), 1)
  assert_eq(dangling[0].0.value, raw_id.value)
  assert_eq(dangling[0].1.value, 99)
}

///|
test "repository replace and remove preserve order, header, and the receiver" {
  let repo = @repository.new()
  let header = @repository.new().get_header()
  let _ = repo.set_header(header)
  let (repo, first) = repo.add(
    @repository.any_entity_raw_entity(@step.RawEntity::new("FIRST", "()")),
  )
  let (repo, second) = repo.add(
    @repository.any_entity_raw_entity(@step.RawEntity::new("SECOND", "()")),
  )
  let replaced = match
    repo.replace_entity(
      first,
      @repository.any_entity_raw_entity(@step.RawEntity::new("EDITED", "()")),
    ) {
    Some(r) => r
    None => fail("replace_entity should find the entity")
  }
  // Original is unchanged; the replacement is a new repository.
  assert_true(
    @repository.AnyEntity::type_name(repo.get(first).unwrap()) == "FIRST",
  )
  assert_eq(replaced.len(), 2)
  assert_true(
    @repository.AnyEntity::type_name(replaced.get(first).unwrap()) == "EDITED",
  )
  assert_true(
    @repository.AnyEntity::type_name(replaced.get(second).unwrap()) == "SECOND",
  )
  let removed = match repo.remove_entity(first) {
    Some(r) => r
    None => fail("remove_entity should find the entity")
  }
  assert_eq(removed.len(), 1)
  assert_true(removed.get(first) is None)
  assert_true(removed.get(second) is Some(_))
  assert_true(
    repo.replace_entity(
      eid(99),
      @repository.any_entity_raw_entity(@step.RawEntity::new("X", "()")),
    )
    is None,
  )
  assert_true(repo.remove_entity(eid(99)) is None)
}
