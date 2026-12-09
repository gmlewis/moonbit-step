///|
test "sanitize_name replaces non-alnum and caps at 40 chars" {
  inspect(
    sanitize_name("bfem:conductor:series"),
    content="bfem_conductor_series",
  )
  let long = "a".repeat(50)
  assert_eq(sanitize_name(long).length(), 40)
}

///|
test "build_fasthenry_deck_from_json generates valid deck" {
  let json =
    #|{
    #|  "schema": "bfem:conductor-network:v1",
    #|  "units": "mm",
    #|  "cross_section": {"width_mm": 1.0},
    #|  "paths": [
    #|    {
    #|      "name": "bfem:conductor:series",
    #|      "points": [[0.0, 0.0, 0.0], [10.0, 0.0, 0.0], [10.0, 5.0, 0.0]]
    #|    }
    #|  ]
    #|}
  let deck = build_fasthenry_deck_from_json(json, 5.8e7, 1, 1, 1.0, 1000.0, 2)
  assert_true(deck.contains(".units m\n"))
  assert_true(
    deck.contains(".default sigma=58000000 w=0.001 h=0.001 nhinc=1 nwinc=1\n"),
  )
  assert_true(deck.contains("N_bfem_conductor_series_0 x=0 y=0 z=0\n"))
  assert_true(deck.contains("N_bfem_conductor_series_1 x=0.01 y=0 z=0\n"))
  assert_true(
    deck.contains(
      "E_bfem_conductor_series_0_1 N_bfem_conductor_series_0 N_bfem_conductor_series_1\n",
    ),
  )
  assert_true(
    deck.contains(
      ".external N_bfem_conductor_series_0 N_bfem_conductor_series_2 BFEM_IN_OUT\n",
    ),
  )
  assert_true(deck.contains(".freq fmin=1 fmax=1000 ndec=2\n"))
  assert_true(deck.has_suffix(".end\n"))
}

///|
test "parse_args requires --out-inp" {
  assert_true(parse_args(["--numPairs", "8"]) is Err(_))
  assert_true(parse_args(["--out-inp", "/tmp/a.inp"]) is Ok(Some(_)))
}
