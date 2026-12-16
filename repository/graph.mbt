///|
/// Scans a serialized STEP entity for `#id` references outside single-quoted
/// strings, deduplicated in first-seen order.
fn serialized_references(text : String) -> Array[@step.EntityId] {
  let out : Array[@step.EntityId] = []
  let seen : Map[Int32, Unit] = Map([])
  let n = text.length()
  let cu = fn(i : Int32) -> Int32 { String::code_unit_at(text, i).to_int() }
  let quote = Char::to_int('\'')
  let hash = Char::to_int('#')
  let mut i = 0
  let mut in_str = false
  while i < n {
    let c = cu(i)
    if c == quote {
      if in_str {
        // A doubled quote is an escaped quote; both stay inside the string.
        if i + 1 < n && cu(i + 1) == quote {
          i = i + 2
          continue
        }
        in_str = false
      } else {
        in_str = true
      }
      i = i + 1
      continue
    }
    if !in_str && c == hash {
      let mut j = i + 1
      let mut value = 0
      let mut digits = 0
      while j < n {
        let d = cu(j)
        if d >= Char::to_int('0') && d <= Char::to_int('9') {
          value = value * 10 + (d - Char::to_int('0'))
          j = j + 1
          digits = digits + 1
        } else {
          break
        }
      }
      if digits > 0 {
        if !seen.contains(value) {
          seen.set(value, ())
          out.push(@step.EntityId::{ value, })
        }
        i = j
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
/// STEP entity type name of `entity`, taken from its serialized form
/// (`CARTESIAN_POINT`, `PRODUCT`, ...). For a complex instance it is the first
/// part's type name; an entity that does not start with a name is `UNKNOWN`.
pub fn AnyEntity::type_name(self : AnyEntity) -> String {
  let text = entity_to_step(self)
  let n = text.length()
  let cu = fn(i : Int32) -> Int32 { String::code_unit_at(text, i).to_int() }
  let is_ws = fn(c : Int32) -> Bool {
    c == Char::to_int(' ') ||
    c == Char::to_int('\t') ||
    c == Char::to_int('\n') ||
    c == Char::to_int('\r')
  }
  let is_name = fn(c : Int32) -> Bool {
    (c >= Char::to_int('A') && c <= Char::to_int('Z')) ||
    (c >= Char::to_int('a') && c <= Char::to_int('z')) ||
    (c >= Char::to_int('0') && c <= Char::to_int('9')) ||
    c == Char::to_int('_') ||
    c == Char::to_int('-')
  }
  let mut i = 0
  while i < n && is_ws(cu(i)) {
    i = i + 1
  }
  if i < n && cu(i) == Char::to_int('(') {
    i = i + 1
    while i < n && is_ws(cu(i)) {
      i = i + 1
    }
  }
  let start = i
  while i < n && is_name(cu(i)) {
    i = i + 1
  }
  if i == start {
    "UNKNOWN"
  } else {
    text[start:i].to_owned()
  }
}

///|
/// Every `#id` reference carried by `entity`, deduplicated in first-seen order.
///
/// Works for every entity family, including `RawEntity` and complex instances,
/// by scanning the serialized STEP text outside quoted strings.
pub fn AnyEntity::references(self : AnyEntity) -> Array[@step.EntityId] {
  serialized_references(entity_to_step(self))
}

///|
/// Ids referenced by the entity stored under `id`, or an empty array when the
/// repository has no entity with that id.
pub fn Repository::references_from(
  self : Repository,
  id : @step.EntityId,
) -> Array[@step.EntityId] {
  match self.get(id) {
    Some(entity) => entity.references()
    None => []
  }
}

///|
/// Ids of every entity that references `id`, in insertion order.
pub fn Repository::referrers_of(
  self : Repository,
  id : @step.EntityId,
) -> Array[@step.EntityId] {
  let out : Array[@step.EntityId] = []
  self.each_with_id(fn(source_id, entity) {
    for target in entity.references() {
      if target.value == id.value {
        out.push(source_id)
        break
      }
    }
  })

  //
  out
}

///|
/// Every `(source, target)` pair whose target id is not present in the
/// repository, in entity insertion order.
pub fn Repository::dangling_references(
  self : Repository,
) -> Array[(@step.EntityId, @step.EntityId)] {
  let out : Array[(@step.EntityId, @step.EntityId)] = []
  self.each_with_id(fn(source_id, entity) {
    for target in entity.references() {
      if self.get(target) is None {
        out.push((source_id, target))
      }
    }
  })

  //
  out
}

///|
/// Largest entity id currently stored, or 0 for an empty repository.
pub fn Repository::max_id(self : Repository) -> Int32 {
  let mut max_id = 0
  self.each_with_id(fn(id, _entity) {
    if id.value > max_id {
      max_id = id.value
    }
  })

  //
  max_id
}

///|
/// Returns a new repository with the first entity stored under `id` replaced
/// by `entity`, preserving entity order, other entities, and the header.
/// Returns `None` when no entity has that id. The receiver is unchanged.
pub fn Repository::replace_entity(
  self : Repository,
  id : @step.EntityId,
  entity : AnyEntity,
) -> Repository? {
  if self.get(id) is None {
    return None
  }
  let out = new()
  let _ = out.set_header(self.get_header())
  let mut replaced = false
  self.each_with_id(fn(entry_id, entry) {
    let value = if !replaced && entry_id.value == id.value {
      replaced = true
      entity
    } else {
      entry
    }
    let _ = out.insert_with_id(entry_id, value)
  })
  Some(out)
}

///|
/// Returns a new repository without the entity stored under `id`, preserving
/// entity order, other entities, and the header. Returns `None` when no entity
/// has that id. The receiver is unchanged. References to the removed id are
/// not checked; callers guard against dangling references (see
/// `Repository::referrers_of` and `Repository::dangling_references`).
pub fn Repository::remove_entity(
  self : Repository,
  id : @step.EntityId,
) -> Repository? {
  if self.get(id) is None {
    return None
  }
  let out = new()
  let _ = out.set_header(self.get_header())
  self.each_with_id(fn(entry_id, entry) {
    if entry_id.value != id.value {
      let _ = out.insert_with_id(entry_id, entry)
    }
  })
  Some(out)
}
