///|
test "analyze_json verifies valid single-path conductor network" {
  let json =
    #|{
    #|  "schema": "bfem:conductor-network:v1",
    #|  "units": "mm",
    #|  "terminals": [
    #|    {"label": "IN", "point": [0.0, 0.0, 0.0]},
    #|    {"label": "OUT", "point": [2.0, 0.0, 0.0]}
    #|  ],
    #|  "paths": [
    #|    {"name": "series", "points": [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0], [2.0, 0.0, 0.0]]}
    #|  ]
    #|}
  let lines = analyze_json(json, 1.0e-3)
  assert_true(lines.contains("endpoints: 3"))
  assert_true(lines.contains("paths (edges): 2"))
  assert_true(lines.contains("components: 1"))
  assert_true(
    lines.contains(
      "OK: graph is a single path (IN/OUT are terminals; all internal nodes degree-2)",
    ),
  )
}

///|
test "analyze_json detects disconnected components" {
  let json =
    #|{
    #|  "schema": "bfem:centerlines:v1",
    #|  "units": "mm",
    #|  "paths": [
    #|    {"name": "a", "points": [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0]]},
    #|    {"name": "b", "points": [[5.0, 0.0, 0.0], [6.0, 0.0, 0.0]]}
    #|  ]
    #|}
  let lines = analyze_json(json, 1.0e-3)
  assert_true(lines.contains("components: 2"))
  assert_true(lines.contains("  - reason: multiple connected components"))
}

///|
test "analyze_json rejects bad schema" {
  let json = "{\"schema\": \"unknown\", \"units\": \"mm\", \"paths\": []}"
  let res = Some(analyze_json(json, 1.0e-3)) catch { _ => None }
  assert_true(res is None)
}
