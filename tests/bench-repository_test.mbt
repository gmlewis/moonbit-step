///|
// Entity-lookup benchmarks (run via `moon bench --release --target native tests/`).
//
// `Repository::get` backs planar-face discovery and sketch-on-face placement,
// which probe the repository once per face per loop edge. These benches keep
// the lookup honest as the entity count grows.

///|
fn bench_repo(entity_count : Int32) -> @repository.Repository {
  let body = StringBuilder()
  for i in 1..<=entity_count {
    body.write_string("#\{i}=CARTESIAN_POINT('p\{i}',(\{i}.0,0.0,0.0));\n")
  }
  let full = "ISO-10303-21;\n" +
    "HEADER;\n" +
    "FILE_DESCRIPTION(('bench'),'2;1');\n" +
    "FILE_NAME('bench.step','2025-01-01T00:00:00',('gmlewis/step'),('gmlewis/step'),'moon','moonbit','none');\n" +
    "FILE_SCHEMA(('AUTOMOTIVE_DESIGN'));\n" +
    "ENDSEC;\n" +
    "DATA;\n" +
    body.to_string() +
    "ENDSEC;\n" +
    "END-ISO-10303-21;\n"
  match @parse.parse_repository_from_string_result(full) {
    @parse.ParseRepositoryResult::Ok(repo) => repo
    @parse.ParseRepositoryResult::Err(_) => abort("bench fixture parse failed")
  }
}

///|
test "bench repository_get/2000" (b : @bench.T) {
  let repo = bench_repo(2000)
  let target = @step.EntityId::{ value: 2000, }
  b.bench(fn() { b.keep(if repo.get(target) is Some(_) { 1 } else { 0 }) })
}

///|
test "bench repository_get/20000" (b : @bench.T) {
  let repo = bench_repo(20000)
  let target = @step.EntityId::{ value: 20000, }
  b.bench(fn() { b.keep(if repo.get(target) is Some(_) { 1 } else { 0 }) })
}
