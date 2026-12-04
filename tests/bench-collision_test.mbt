///|
// pair_reports benchmarks (run via `moon bench --release --target native tests/`).
//
// A dense grid of boxes forces a large number of broad-phase-overlapping
// pairs through the narrow phase and the per-pair aggregate lookup, the two
// hot spots in pair_reports.

///|
fn bench_shapes(count : Int32) -> Array[@collision.PlacedShape] {
  let shapes : Array[@collision.PlacedShape] = []
  let side = 8
  for i in 0..<count {
    let ix = i % side
    let iy = i / side % side
    let iz = i / (side * side)
    let cx = ix.to_double() * 3.0
    let cy = iy.to_double() * 3.0
    let cz = iz.to_double() * 3.0
    // Permute axes per box so the separating-axis test sees varied
    // orientations while staying cheap to construct.
    let axes : (@cad.Vec3, @cad.Vec3, @cad.Vec3) = match i % 3 {
      0 => ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
      1 => ((0.0, 1.0, 0.0), (0.0, 0.0, 1.0), (1.0, 0.0, 0.0))
      _ => ((0.0, 0.0, 1.0), (1.0, 0.0, 0.0), (0.0, 1.0, 0.0))
    }
    shapes.push({
      instance_name: "inst_\{i}",
      layer_name: "layer",
      obb: @collision.Obb::{
        center: (cx, cy, cz),
        half_extents: (2.0, 2.0, 2.0),
        axes,
      },
    })
  }
  shapes
}

///|
test "bench pair_reports/216" (b : @bench.T) {
  let shapes = bench_shapes(216)
  b.bench(fn() { b.keep(@collision.pair_reports(shapes).length()) })
}
