///|
test "an overlapping pair of layers is reported as negative" {
  let square = fn(x : Double) -> @cad.Shape {
    @cad.ExtrudedProfile::new(
      [(x, 0.0), (x + 4.0, 0.0), (x + 4.0, 4.0), (x, 4.0)],
      4.0,
    )
  }
  let component = @common.Component::new(
      name="pair",
      metadata=@common.Metadata::new(designation="pair"),
    )
    .add_layer(square(0.0), name="a")
    .add_layer(square(3.0), name="b")
  let (pairs, _) = measure(component, 3, 1.0)
  assert_eq(pairs.length(), 1)
  assert_true(pairs[0].clearance_mm < 0.0)
  assert_eq(pairs[0].a, "a")
  assert_eq(pairs[0].b, "b")
}

///|
test "layer names drop the component prefix" {
  assert_eq(short_name("box/body"), "body")
  assert_eq(short_name("body"), "body")
}
