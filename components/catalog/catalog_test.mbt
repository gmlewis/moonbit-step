///|
test "fastener catalog carries features and parameters" {
  let entries = @catalog.fastener_catalog()
  assert_true(entries.length() >= 9)
  let screw = match @catalog.lookup(entries, "ISO 4762 - M4 x 20") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(screw.family == "hexagon socket head cap screw")
  assert_true(screw.standard == "ISO 4762:2004")
  assert_true(screw.features.has_modeled("head-chamfer"))
  assert_true(screw.supported_parameters.any(fn(p) { p == "length" }))
  assert_true(screw.detail_levels.any(fn(d) { d == "Detailed" }))
  assert_true(screw.provenance.contains("ISO 4762"))
}

///|
test "catalog lookup rejects an unknown designation" {
  let entries = @catalog.fastener_catalog()
  match @catalog.lookup(entries, "ISO 9999 - M4") {
    Ok(_) => abort("expected an unknown-designation error")
    Err(@catalog.UnknownDesignation(name)) =>
      assert_true(name.contains("ISO 9999"))
  }
}

///|
test "catalog query filters by standard" {
  let entries = @catalog.full_catalog()
  let nuts = @catalog.query(entries, standard="ISO 4032:2023")
  assert_eq(nuts.length(), 3)
  assert_true(nuts.all(fn(e) { e.features.has_modeled("nut-face-chamfer") }))
}

///|
test "bearing catalog lists analytic spheres" {
  let entries = @catalog.bearing_catalog()
  assert_eq(entries.length(), @motion.bearing_designations().length())
  let bearing = match @catalog.lookup(entries, "Bearing 608") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(bearing.features.has_modeled("ball-sphere"))
  assert_true(bearing.features.omission_reason("seal") is Some(_))
}

///|
test "profile catalog is explicit about the generic envelope" {
  let entries = @catalog.profile_catalog()
  assert_eq(entries.length(), 8)
  let p2020 = match
    @catalog.lookup(entries, "Generic T-slot generic-2020 x 100") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(p2020.supported_parameters.any(fn(p) { p == "corner_radius" }))
  assert_true(p2020.standard.contains("Generic"))
  assert_true(p2020.features.has_modeled("t-slot-cavities"))
}

///|
test "gear catalog records modeled and omitted features" {
  let entries = @catalog.gear_catalog()
  assert_eq(entries.length(), 3)
  let spur = match @catalog.lookup(entries, "Spur gear m2-z20") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(spur.features.has_modeled("involute-tooth-envelope"))
  assert_true(spur.features.omission_reason("root-fillet") is Some(_))
  let ring = match @catalog.lookup(entries, "Internal ring gear m2 z36") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  // The exact internal involute envelope is now modeled rather than omitted.
  assert_true(ring.features.has_modeled("internal-involute-tooth-envelope"))
  assert_true(ring.features.has_approximated("internal-involute-flank"))
  assert_true(
    ring.features.omission_reason("exact-involute-internal-envelope") is None,
  )
  let bevel = match @catalog.lookup(entries, "Bevel gear m2-z20-d45.00") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(bevel.features.has_modeled("straight-bevel-cones"))
  assert_true(bevel.features.has_modeled("back-cone-end"))
  assert_true(bevel.features.has_modeled("backing-plane"))
  assert_true(bevel.features.has_modeled("hub"))
  assert_true(bevel.features.has_approximated("involute-flank"))
  assert_true(
    bevel.features.omission_reason("exact-octoid-or-spherical-involute")
    is Some(_),

    //
  )
}

///|
test "motion catalog carries the keyed shaft, key, and measured tire" {
  let entries = @catalog.motion_catalog()
  assert_eq(entries.length(), 3)
  let shaft = match
    @catalog.lookup(entries, "Keyed shaft d20 x 40, keyway 6 x 3.5") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(shaft.features.has_modeled("keyway"))
  assert_true(shaft.features.has_omitted("keyway-end-radius"))
  assert_true(shaft.supported_parameters.any(fn(p) { p == "keyway_depth" }))
  assert_eq(
    @catalog.query(@catalog.full_catalog(), family="keyed shaft").length(),
    1,
  )
  let tire = match
    @catalog.lookup(entries, "Tire Ø177.8 x 38.1, hub Ø25.4 x 34.925") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(tire.features.has_modeled("inset-plate"))
  assert_true(tire.supported_parameters.any(fn(p) { p == "rib_count" }))
}

///|
test "mechanism catalog lists every generic family" {
  let entries = @catalog.mechanisms_catalog()
  assert_eq(entries.length(), 27)
  let hinge = match @catalog.lookup(entries, "Hinge L40 W20 t6") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(hinge.features.has_modeled("pin-bores"))
  assert_true(hinge.supported_parameters.any(fn(p) { p == "leaf_angle" }))
  let rail = match @catalog.lookup(entries, "Linear rail 20 wide x 300") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(rail.features.has_modeled("mounting-holes"))
  assert_true(rail.supported_parameters.any(fn(p) { p == "base_thickness" }))
  assert_eq(
    @catalog.query(@catalog.full_catalog(), family="lead screw (envelope)").length(),
    1,

    //
  )
}

///|
test "new construction and motion catalog families are discoverable" {
  let hardware = @catalog.extrusion_hardware_catalog()
  assert_eq(hardware.length(), 5)
  assert_true(hardware.any(fn(e) { e.family == "extrusion T-nut" }))
  assert_true(hardware.any(fn(e) { e.family == "heat-set threaded insert" }))
  let tnut = match @catalog.lookup(hardware, "Extrusion T-nut M3, slot 5 mm") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(tnut.features.has_modeled("hexagonal-prism"))
  assert_true(tnut.supported_parameters.any(fn(p) { p == "slot_width" }))

  let linear = @catalog.linear_bearing_catalog()
  assert_eq(linear.length(), 2)
  assert_true(linear.any(fn(e) { e.family == "linear ball bushing" }))
  assert_true(
    linear.any(fn(e) { e.family == "flanged linear bushing housing" }),
  )

  let motors = @catalog.motor_catalog()
  assert_eq(motors.length(), @motors.nema_designations().length() + 3)
  assert_true(motors.any(fn(e) { e.family == "stepper motor envelope" }))
  assert_true(motors.any(fn(e) { e.family == "motor-to-extrusion adapter" }))
  assert_true(
    motors.any(fn(e) { e.family == "brushless outrunner motor envelope" }),
  )
  assert_true(
    motors.any(fn(e) {
      e.family == "large agricultural outrunner brushless motor envelope"
    }),
  )
  let brushless = match
    @catalog.lookup(motors, "Brushless outrunner bell 50 x 23") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(brushless.features.has_modeled("bell-cone"))
  assert_true(
    brushless.supported_parameters.any(fn(p) { p == "shaft_diameter" }),
  )
  let a12 = match
    @catalog.lookup(motors, "XAIRCRAFT A12 8318 100KV outrunner motor envelope") {
    Ok(e) => e
    Err(err) => abort(err.message())
  }
  assert_true(a12.features.has_modeled("stator-windings"))
  assert_true(a12.supported_parameters.any(fn(p) { p == "stator_tooth_count" }))

  let stock = @catalog.stock_catalog()
  assert_eq(stock.length(), 4)
  assert_true(stock.any(fn(e) { e.family == "steel angle section" }))
  assert_true(stock.any(fn(e) { e.family == "flat plate blank" }))
  assert_true(stock.any(fn(e) { e.family == "channel-to-extrusion adapter" }))
  assert_true(stock.any(fn(e) { e.family == "extrusion-to-tube clamp" }))

  let pvc = @catalog.pvc_catalog()
  assert_eq(pvc.length(), 71)
  assert_true(pvc.any(fn(e) { e.family == "PVC pipe" }))
  assert_true(pvc.any(fn(e) { e.family == "PVC 90-degree elbow" }))
  assert_true(pvc.any(fn(e) { e.family == "PVC 3-way corner" }))
}
