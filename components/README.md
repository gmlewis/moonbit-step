# Parametric Mechanical Components

A pure-MoonBit library for dimensioned mechanical components and assemblies that
export to STEP through the `gmlewis/step` CAD pipeline. The component packages
depend only on the root module: no native runtime, OCCT, or Python is required
to build models.

## Quick start

```bash
# One ISO 4762 M4 x 20 socket head cap screw
moon run components/examples/fasteners -- \
  --standard iso4762 --size M4 --length 20 --detail detailed -o M4x20.step

# Screw + washer + nut kit
moon run components/examples/hardware_kit -- --size M4 --length 20 -o kit.step

# Screw placed in a nut by named mate connectors
moon run components/examples/mate_assembly -- --size M4 --length 20 -o mate.step

# Generic 2020 T-slot frame
moon run components/examples/extrusion_frame -- \
  --width 400 --depth 300 --height 500 --series 2020 -o frame.step

# Involute gear pair
moon run components/examples/gear_pair -- \
  --module 2 --teeth 20 --mateTeeth 40 -o gear-pair.step

# Straight bevel gear (20 teeth meshing with 40 at a 90-degree shaft angle)
moon run components/examples/bevel_gear -- \
  --module 2 --teeth 20 --mateTeeth 40 --faceWidth 10 --bore 6 \
  -o bevel-gear.step
# A standalone bevel gear with an explicit pitch cone angle
moon run components/examples/bevel_gear -- \
  --module 2 --teeth 16 --pitchAngle 30 --faceWidth 8 -o bevel-standalone.step
# The meshing bevel pair (driver + mate, phased, common pitch apex)
moon run components/examples/bevel_gear -- \
  --module 2 --teeth 20 --mateTeeth 40 --faceWidth 10 --backlash 0.05 --pair \
  -o bevel-pair.step
# Hub, bore keyway, radial set-screw hole, 45-degree edge breaks, and an
# explicit parametric chamfer band around the front tooth outline
# (the keyway, screw hole, and edge breaks are trimmed by OCCT, so export
# with --evaluated; the end chamfer is ordinary geometry)
moon run components/examples/bevel_gear -- \
  --module 2 --teeth 20 --mateTeeth 20 --faceWidth 10 --bore 15 \
  --hubDiameter 34 --hubLength 14 --keywayWidth 5 --keywayDepth 2.3 \
  --setScrew 5 --edgeChamfer 0.375 --endChamfer 0.2 --tipLand 21.0607 \
  --endFace backCone --evaluated -o bevel-keyed.step

# NEMA 17 stepper-motor envelope
moon run components/examples/stepper_motor -- \
  --frame NEMA17 --bodyLength 40 -o nema17.step

# Parameterized outrunner brushless-motor envelope (measured 360KV defaults)
moon run components/examples/brushless_motor -- -o brushless-motor.step
# A measured 42 mm motor: override every dependent dimension.
moon run components/examples/brushless_motor -- \
  --bellDiameter 42 --faceDiameter 38 --hubDiameter 15 \
  --windowInner 16 --windowOuter 35 --lipRadius 20 \
  --statorDiameter 24 --shaftDiameter 3 --propHoleCircle 10 \
  -o motor42.step

# Parameterized A12 8318 outrunner motor envelope (91 x 33 mm defaults)
moon run components/examples/a12_motor -- -o a12-8318.step
# A scaled-down 72 mm motor: override the coupled envelope dimensions.
moon run components/examples/a12_motor -- \
  --bellDiameter 72 --skirtLength 18 --windowOuter 63 --magnetDiameter 69 \
  --magnetLength 14 --statorDiameter 64 --statorInner 50 --stackLength 14 \
  --slotFloor 56 --coilInner 56.4 --coilOuter 64.6 --coilWidth 4.4 \
  --plateDiameter 48 --plateWindowInner 40 --plateWindowOuter 46 \
  --plateWindowCorner 1.0 --bearingTube 20 \
  --propDiameter 26 --propHoleCircle 20 --propScrewCircle 20 \
  --shaftDiameter 10 -o a12-72mm.step

# Parameterized tire/wheel envelope (measured 177.8 x 38.1 defaults)
moon run components/examples/tire -- -o tire.step

# Matching measured tire mounting flange
moon run components/examples/tire_mount -- -o tire-mount.step

# LM8UU linear bushing and flanged housing
moon run components/examples/linear_bearing -- --bearing LM8UU -o lm8uu.step
moon run components/examples/linear_bearing -- \
  --bearing LM8UU --flanged -o lm8uu-flanged.step

# Extrusion T-nut or heat-set insert
moon run components/examples/extrusion_hardware -- \
  --part tnut --thread M3 --slot 5 -o tnut.step
moon run components/examples/extrusion_hardware -- \
  --part heat-set --length long -o heatset.step

# Steel angle or plate blank
moon run components/examples/stock_primitive -- \
  --part angle --legA 40 --legB 40 --thickness 4 --length 50 -o angle.step

# OpenBuilds V-Slot system
moon run components/examples/vslot -- \
  --part profile --profile 2020 --length 100 -o vslot-2020.step
moon run components/examples/vslot -- --part wheel -o vwheel.step
moon run components/examples/vslot -- --part tnut -o vslot-tnut.step
moon run components/examples/vslot -- --part bracket -o bracket.step
moon run components/examples/vslot -- --part spacer -o spacer.step
moon run components/examples/vslot -- --part eccentric -o eccentric.step

# EMT tube, shaft collar, and tube mount plate
moon run components/examples/tubing -- \
  --part emt --trade 1/2 --length 304.8 -o emt.step
moon run components/examples/tubing -- \
  --part collar --bore 8 --outer 16 --width 8 -o collar.step

# Set-screw shaft collar with a real trimmed radial hole and a set screw
# (OCCT-evaluated compound)
moon run components/examples/set_screw_collar -- \
  --bore 8 --outer 16 --width 8 --thread M4 --drill 4.1 -o set-screw-collar.step

# One-piece clamp shaft collar with a real slit, clamp-screw hole, and head
# counterbore plus an ISO 4762 clamp screw (OCCT-evaluated compound)
moon run components/examples/clamp_shaft_collar -- \
  --bore 20 --outer 40 --width 15 --thread M6 \
  --screwOffset 14.73 --screw M6 --screwLength 16 -o clamp-collar.step

# SC8UU rod/bearing block (OCCT-evaluated transverse bearing seat)
moon run components/examples/stock_primitive -- --part sc8uu -o sc8uu.step

# M3 x 4 heat-set insert test boss (Ø7.6 x 8, Ø4.4 x 5 pocket)
moon run components/examples/stock_primitive -- --part heat-boss -o heat-boss.step

# Counterbored plate and smooth idler
moon run components/examples/stock_primitive -- \
  --part counterbore --width 50 --height 40 --plateThickness 8 \
  --holeSpacing 24 --through 5.5 --counterbore 9 --counterboreDepth 2 -o cb.step
moon run components/examples/stock_primitive -- \
  --part bearing --width 50 --height 40 --plateThickness 6 \
  --bearingOD 22 --fit 0.1 --boltDiameter 5.5 --holeSpacing 30 -o bearing.step
moon run components/examples/motion_stack -- \
  --part idler --idlerOuter 20 --idlerBore 8 --idlerWidth 10 \
  --idlerFlangeDiameter 24 --idlerFlangeThickness 1.5 -o idler.step

# EMT end cap and split clamp
moon run components/examples/tubing -- --part endcap --trade 1/2 -o endcap.step
moon run components/examples/tubing -- --part clamp --trade 1/2 -o clamp.step

# Generic extrusion adapters (motor, channel, and tube clamp)
moon run components/examples/adapters -- --part motor -o motor-adapter.step
moon run components/examples/adapters -- --part channel -o channel-adapter.step
moon run components/examples/adapters -- \
  --part clamp --tubeOD 17.9324 -o tube-clamp.step

# Countersunk plate and tube-to-V-Slot bracket
moon run components/examples/stock_primitive -- \
  --part countersink --width 50 --height 40 --plateThickness 8 \
  --holeSpacing 24 --through 5.5 --countersinkDiameter 9 \
  --countersinkDepth 2 -o countersink.step
moon run components/examples/stock_primitive -- \
  --part tube-bracket --tubeOD 17.9324 --tubeClearance 0.5 \
  --width 60 --height 40 -o tube-bracket.step

# P1000-style strut channel and channel nut
moon run components/examples/profile_extrusion -- \
  --profile channel-p1000 --length 1000 -o strut.step
moon run components/examples/profile_extrusion -- \
  --profile channel-nut --thread 5 -o channel-nut.step

# Rigid coupling and flanged bearing housing
moon run components/examples/motion_stack -- \
  --part coupling --couplingBore 8 --couplingOuter 16 \
  --couplingLength 20 -o coupling.step
moon run components/examples/motion_stack -- \
  --part flange-housing --housingBearingOD 22 \
  --housingBearingWidth 7 -o housing.step

# UCP-series pillow block bearing assembly (OCCT-evaluated, 8 solids)
moon run components/examples/motion_stack -- \
  --part pillow-block --pillowBlock UCP204 -o ucp204.step
moon run components/examples/motion_stack -- \
  --part pillow-block --pillowBlock UCP205 -o ucp205.step

# Helical beam coupling with clamp hubs (OCCT-evaluated body + M3 screws)
moon run components/examples/motion_stack -- \
  --part helical-coupling -o helical-coupling.step

# Generic solid rivet
moon run components/examples/rivet -- --shank 3 --length 10 -o rivet.step

# MakerBeam 10 x 10 mm extrusion (drawing article 100168)
moon run components/examples/makerbeam -- --length 100 -o makerbeam.step
moon run components/examples/makerbeam -- --length 250 --cornerRadius 0.2 -o mb.step

# DIN 471 type A external retaining ring (A 10 to A 34)
moon run components/examples/retaining_ring -- --size 20 -o din471-20.step

# DIN 472 internal retaining ring (all table sizes 8 to 40; ten measured outlines plus a parametric fallback)
moon run components/examples/din472_ring -- --size 10 -o din472-10.step
moon run components/examples/din472_ring -- --size 20 -o din472-20.step
moon run components/examples/din472_ring -- --size 22 -o din472-22.step
moon run components/examples/din472_ring -- --size 40 -o din472-40.step

# Built-in M3/M4/M5 fastener catalog
mkdir -p components/examples/output
moon run components/examples/fasteners -- --catalog components/examples/output
```

All dimensions are millimeters, Z is up, and components use the origins and
axes documented in each builder. Every `-o` path above is a local output.
`components/examples/output/` is generated by
`components/examples/generate_all.sh` and is Git-ignored: no STEP, STL, or SVG
example artifact is stored in this repository.

## Mechanism kit and design families

`components/mechanisms` provides generic, parametric mechanism and structural
envelopes. Each builder validates every dimension, exposes named
`MateConnector`s, has analytic tests, and is an engineering envelope rather than
a vendor part or a strength claim.

```bash
# Barrel hinge with an included pin and real pin bores
moon run components/examples/mechanism_kit -- --part hinge -o hinge.step

# Clevis fork, pin, rod end, linkage bar, linear rail and carriage
moon run components/examples/mechanism_kit -- --part clevis -o clevis.step
moon run components/examples/mechanism_kit -- --part pin -o pin.step
moon run components/examples/mechanism_kit -- --part rod-end -o rod-end.step
moon run components/examples/mechanism_kit -- --part linkage -o linkage.step
moon run components/examples/mechanism_kit -- --part rail -o rail.step
moon run components/examples/mechanism_kit -- --part carriage -o carriage.step

# Lead screw and flanged nut (the thread is declared, never modeled)
moon run components/examples/mechanism_kit -- --part lead-screw -o screw.step
moon run components/examples/mechanism_kit -- --part lead-nut -o nut.step

# Belt loop, eccentric cam, roller follower, and Oldham coupling
moon run components/examples/mechanism_kit -- --part belt -o belt.step
moon run components/examples/mechanism_kit -- \
  --part belt-unequal --pulleyB 40 -o belt-unequal.step
moon run components/examples/mechanism_kit -- --part cam -o cam.step
moon run components/examples/mechanism_kit -- --part roller -o roller.step
moon run components/examples/mechanism_kit -- --part oldham -o oldham.step

# Extension and torsion springs, snap latch, O-ring, and grooved shaft
moon run components/examples/mechanism_kit -- --part extension-spring -o ext.step
moon run components/examples/mechanism_kit -- --part torsion-spring -o tor.step
moon run components/examples/mechanism_kit -- --part snap -o snap.step
moon run components/examples/mechanism_kit -- --part o-ring -o oring.step
moon run components/examples/mechanism_kit -- --part grooved-shaft -o shaft.step

# L bracket, U/Z brackets, tapped boss, and rack
moon run components/examples/mechanism_kit -- --part bracket -o bracket.step
moon run components/examples/mechanism_kit -- --part u-bracket -o u-bracket.step
moon run components/examples/mechanism_kit -- --part z-bracket -o z-bracket.step
moon run components/examples/mechanism_kit -- --part boss -o boss.step
moon run components/examples/mechanism_kit -- --part rack -o rack.step

# ANSI #40 roller-chain sprocket (measured CC0 16T/24T outlines)
moon run components/examples/mechanism_kit -- \
  --part sprocket --sprocketTeeth 16 --evaluated -o sprocket-16t.step
moon run components/examples/mechanism_kit -- \
  --part sprocket --sprocketTeeth 24 --evaluated -o sprocket-24t.step

# ANSI #40 10-pitch roller-chain segment (CC0 layout reference)
moon run components/examples/mechanism_kit -- \
  --part chain-segment --chainPitches 10 -o chain-segment.step

# Design from scratch with the typed parameter API and the @cad DSL
moon run components/examples/mechanism_design -- \
  --length 140 --width 24 --pivot 8 -o linkage.step
moon run components/examples/mechanism_design -- \
  --variant compact -o linkage-compact.step

# Assemble a clevis, rod end, and pin by a named MatePair
moon run components/examples/mechanism_assembly -- \
  -o clevis-rod-end.step
moon run components/examples/mechanism_assembly -- --mode assembly \
  -o clevis-rod-end-assembly.step

# Fuse a layered mechanism body into one OCCT-evaluated manifold
moon run components/examples/mechanism_kit -- \
  --part hinge --evaluated -o hinge-evaluated.step

# Two-pulley GT2 belt drive with a declared pitch length
moon run components/examples/belt_drive -- \
  --teethA 20 --teethB 40 --pitchLength 400 -o belt-drive.step

# Basic rack and involute pinion at the layout center distance
moon run components/examples/rack_pinion -- \
  --module 2 --pinionTeeth 20 --rackTeeth 20 -o rack-pinion.step

# Planar four-bar linkage from the four-bar layout helper
moon run components/examples/four_bar -- \
  --ground 40 --crank 10 --coupler 40 --rocker 30 --crankAngle 45 \
  -o four-bar.step
```

`components/common` adds an additive parameter/design-family API. Existing
builders keep their direct `Double` signatures; a family wraps one for
interactive or scripted exploration:

```moonbit
let specs = [
  @common.ParamSpec::new(
    name="length", default_mm=120.0, min_mm=60.0, max_mm=400.0,
    description="linkage bar length",
  ),
  @common.ParamSpec::new(name="pivot", default_mm=8.0, min_mm=4.0, max_mm=20.0),
]
let family = @common.DesignFamily::new(
  name="pivot-linkage",
  specs~,
  build=fn(parameters) {
    @mechanisms.linkage_bar(
      @common.expect_ok(parameters.get("length")),
      @common.expect_ok(parameters.get("pivot")),
      6.0,
      8.0,
    )
  },
)
let part = family.build_values([("length", 140.0)])
```

`ParamSet` validates names, ranges, and units; `DesignFamily` records named
variants and builds only validated parameter sets. `ParamSet::length` returns a
typed `@cad.Length`; the `*_from_lengths` builders (for example
`linkage_bar_from_lengths`) make the millimeter unit explicit. Bare `Double`
dimensions are millimeters. `@mechanisms.linkage_family()` is a ready-made
family with `compact` and `long` presets; the design example uses it.
`@mechanisms.four_bar_layout()` closes a planar four-bar linkage at a crank
angle and reports its joint positions, the Grashof condition, and whether it is
a crank-rocker.

`components/examples/mechanism_design` is the design-from-scratch example. It
runs with `--headless` for agents and `--view` for the owner; see
[`docs/boundaries.md`](../docs/boundaries.md) for the view/iterate loop. It and
`mechanism_kit` accept `--evaluated` to fuse their layers with OCCT when a
single trimmed manifold is needed.
`components/examples/mechanism_assembly` shows the interface side: it places a
rod end in a clevis with a named `MatePair` (`eye-seat` ↔ `eye-bore`), inserts
the pin through both prongs and the eye, checks connectivity, and can write the
assembly product structure.

## Construction systems and commodity tubing

`profile` V-Slot parts use the OpenBuilds 20-series cross-section: 20 x 20 or
20 x 40, a 9.16 mm V mouth narrowing to a 6.25 mm neck, 90 degree included V
lips, an 11 mm cavity, 1.5 mm diagonal webs, and 4.2 mm core bores. V-Slot is
**not** the generic T-slot envelope in `profiles/tslot.mbt` and is not
interchangeable with a vendor B-slot6 section; keep the mating geometry with
the intended rail.

The V-wheel body is modeled at its published boundary (23.89 mm OD, 10.23 mm
wide, 90 degree groove, Ø16 bearing pockets, Ø11 mid-lip bore). Bearing pockets
and core bores are analytic cylinders. Bearings, shims, threads, and structural
ratings are not modeled.

MakerBeam 10 x 10 mm uses the section of MakerBeam's drawing article 100168: a
3 mm slot on each face over a 41.1 degree dovetail undercut, a 4 x 4 mm core,
and a Ø2.5 mm center bore that is the M3 end-thread tap drill. The section area
is 48.75 mm². It is **not** the generic T-slot or the OpenBuilds V-Slot section,
and a generic T-nut does not automatically fit it. MakerBeam's R0.2 drawing
radii and the M3 x 8 mm end threads are not modeled; the end threads are
declared by `end-thread-a`/`end-thread-b` connectors only. MakerBeamXL 15 x 15
and OpenBeam 15 x 15 are not implemented: their dimensioned sections could not
be obtained under usable terms.

EMT tubes use the measured ANSI C80.3 / UL 797 outside diameter and nominal
wall (a 1/2 in EMT is 17.9324 mm OD, not 12.7 mm). No coupling, thread, bend, or
electrical/structural rating is claimed. The EMT end cap is a spigot closure
sized from the tube OD/ID, and the split clamp is a generic one-bolt collar
whose ring is a slit tube and whose ears are separate prisms embedded into the
slit edges.

`components/makerpipe` adds Maker Pipe-compatible structural EMT fittings and
accessories for 1/2, 3/4, and 1 in EMT, plus the 1-3/8 in top-rail family.
Implemented connectors are the T, the 45/90/135/180/4-way/5-way saddle family,
the structural coupling, the flange, the adjustable angle hinge, the adjustable
180, the adjustable angle flange, and the Top Rail T. Implemented accessories
are the 1 in-3/4 in and 3/4 in-1/2 in adapter shims, the thin pipe/tube shim,
the push-in end cap, rubber pipe feet, 1/4-20 and 3/8-16 threaded pipe inserts,
one-hole/two-hole/mounting straps, the cross-over clamp, the 1/2 in-into-3/4 in
telescoping clamp, the 0.94 in barrel hinge, the 3D-printed EMT hinge, the
printed snap clip for the spring/cover/GadgetKlips family, and elastomer
friction bands. Every builder carries named
pipe mates (`run-a`, `run-b`, `branch-1`, `socket-*`, `mouth-*`, `through`,
`through-bore`, `pivot-*`, `socket-end-*`, `rail`, `rail-bore`, `pipe`,
`mount*`, `thread`, `barrel-*`, `hinge-axis`, `pipe-seat`). The 1 in and
top-rail envelopes are derived from the published 3/4 in dimension drawings and
marked approximate; 1/2 in is not a native fitting (the shop uses a 3/4 in
connector plus adapter shims). Geometry is a nominal layered shell: a C-sleeve
run for the T, clamp rims plus full socket cups for the saddle family, one
nominal sleeve for the coupling, a circular base with real mounting holes plus
a socket for the flange, a ring-or-solid-base plus central pin lug, outer
straps, pin, and pivoting socket for the adjustable fittings, and closed
C-sleeves/cups/collars for the accessories. The printed latch, drilling jig,
and Mini scale replicas are not implemented yet.

```bash
moon run components/examples/makerpipe_kit -- --part tee --size 3/4 -o tee.step
moon run components/examples/makerpipe_kit -- --part elbow --size 3/4 --angle 90 -o e90.step
moon run components/examples/makerpipe_kit -- --part saddle --size 3/4 --branches 0,90,180 -o fourway.step
moon run components/examples/makerpipe_kit -- --part coupling --size 3/4 -o coupling.step
moon run components/examples/makerpipe_kit -- --part flange --size 3/4 -o flange.step
moon run components/examples/makerpipe_kit -- --part adj-hinge --size 3/4 --angle 30 -o adj-hinge.step
moon run components/examples/makerpipe_kit -- --part top-rail-tee -o top-rail-tee.step
moon run components/examples/makerpipe_kit -- --part shim --from 3/4 --to 1 -o shim.step
moon run components/examples/makerpipe_kit -- --part foot --trade 1/2 -o foot.step
moon run components/examples/makerpipe_kit -- --part strap-1 --trade 3/4 -o strap.step
moon run components/examples/makerpipe_kit -- --part barrel-hinge -o barrel-hinge.step
moon run components/examples/makerpipe_kit -- --part printed-hinge --trade 3/4 -o printed-hinge.step
moon run components/examples/makerpipe_kit -- --part clip --trade 3/4 -o clip.step
moon run components/examples/makerpipe_kit -- --part friction-band --trade 3/4 -o friction-band.step
moon run components/examples/makerpipe_frame -- --width 1000 --depth 600 --height 800 -o table-frame.step
```

`components/examples/makerpipe_frame` builds a rectangular table frame: four
continuous legs, four X rails, four Y rails, and eight 90 degree connectors. It
prints a pipe cut list and connector BOM to stderr and can write either the
flat STEP or the assembly product structure with `--mode assembly`.

P1000-style strut channel uses the published 41.3 mm envelope, 2.6 mm (12
gauge) wall, 22.2 mm front opening, and 14.3 mm back-wall holes on 47.6 mm
centers. It is manufacturer-style geometry, not a universal standard; the
brand's serrated lip teeth, end treatment, and load rating are not modeled.
The channel nut is a generic block sized to enter the opening and bear on the
lips, not a vendor spring nut.

A conical countersink is not a prismatic cut. `plate_with_countersinks` builds
each seat as an exact annular wedge of revolution layered between a stepped
through-hole layer and a countersink-diameter layer, so the seat is a real
`CONICAL_SURFACE` and the layer volumes sum exactly. The layered split clamp and
the layered channel have the same property; where a layer deliberately embeds
into another (the clamp ears), the documentation states the embed and the union
is a nominal rather than a boolean result.

A layered accessory exports by default as several touching closed solids. When
one watertight solid is wanted (for downstream mesh or boolean consumers),
`Component::to_step_evaluated` / `write_step_evaluated` fuses the layers into
one boolean union and evaluates it with OCCT, producing a single trimmed
`MANIFOLD_SOLID_BREP` with the same physical volume as the layer sum. This is
an opt-in development path: it requires `python3`, OCCT (`occt-draw` or
`DRAWEXE`), and `$MOONBIT_STEP_ROOT`, and the library itself stays kernel-free.
The default layered `to_step` / `write_step` output is unchanged. A
single-layer flat component is already one closed solid and is returned
unchanged. The evaluated file keeps the component description and the
machine-readable feature record in its header; only the geometry is replaced by
OCCT's trimmed result. The set-screw shaft collar makes this evaluated result
its primary artifact because the flat writer cannot trim its radial hole; the
example's set screw is a second, disjoint solid in the same evaluated compound.

## Maker Store USA parts

A Maker Store USA reconstruction set carries real SKU, price, material, and
source-URL provenance:

- `makerstore_l_plate` / `l_plate_family()` — 20-series L plate calibrated to
  the `PLATE-40X40L` dimensioned drawing (40 x 40 mm legs, 3 mm thick, 3 x 3
  Ø5 holes on 10 mm centers with 10 mm margins), with a `PLATE-40X80L` preset.
  It is a provenance preset of the single `l_bracket` grid builder, not a
  second bracket.
- `makerstore_hex_tnut` (`HARD-TNUT-SLIDING`, M3/M4/M5) and
  `makerstore_sliding_tnut` (`HARD-40S-TNUT-STEEL-SLID-18`, 20 x 19.1 x 9.1 mm,
  M4/M5/M6/M8), each with a `*_family()` thread-preset design family.
- `makerstore_aluminum_spacer` / `makerstore_spacer_family()` (`SHIM-SPAC`,
  OD 10 / ID 5; lengths 3, 6, 6.5, 9, 10, 20, 30, 35, and 40 mm).
- `makerstore_corner_bracket` / `makerstore_corner_bracket_family()`
  (`BRAC-90CAST` 20-series, `BRAC-40S-90CAST-B` 40-series; gusseted envelope).
- `thrust_bearing` / `thrust_bearing_family()` (`BEAR-F`; F5-10M, F5-12M,
  F6-12M, F8-16M envelopes).

Every Maker Store entry appears in `makerstore_catalog()` and therefore in
`full_catalog()`. Geometry is analytic and exact where a drawing is published;
cast draft, thread helices, and rolling elements are declared omissions.

## goBILDA

`components/gobilda` reconstructs the goBILDA® pattern: **4 mm through holes on
an 8 mm grid**, 14 mm bearing holes every 24 mm, and 2.5 mm aluminum sheet.

- `gobilda_grid_plate(cols, rows, thickness~=2.5)` — a plate named `cols x rows`
  is `cols*8` by `rows*8` mm with a 4 mm edge margin (5 x 5 = 40 x 40 mm,
  11 x 29 = 88 x 232 mm). Every hole is a true analytic cylinder.
- `gobilda_grid_plate_family()` — presets for the 1116 Series Grid Plate Bundle
  sizes (3x5, 5x5, 5x7, 5x9, 5x11, 5x17, 7x7, 7x11, 11x29).
- `gobilda_u_channel(holes~=8)` — the 1120-series U-channel as one exact B-rep:
  48 x 48 x 2.5 mm section (43 mm inside), length `(holes+1)*24` mm, with the
  **measured** base and leg patterns from the vendor STEP: the 4 mm grid, the
  14 mm bearing seats on a 24 mm pitch, the 45-degree clocked hole pairs, the
  short center slots, and the long station slots. The three plates are fused by
  the evaluated export (the flat STEP is nominal).
- `gobilda_u_channel_family()` — presets for the published bearing-hole counts.
- `gobilda_square_beam(holes~=4)` — the 1106-series 8 x 8 mm bar, length
  `holes*8` mm, with a 4 mm through hole and a crossing 4 mm hole per station
  plus the **M4 x 0.7 end tap drills (3.3 mm x 10 mm)**. The crossing holes and
  taps are a `difference()` resolved by the evaluated export; the threads are
  declared by connectors.
- `gobilda_square_beam_family()` — presets for the published hole counts.
- `gobilda_sonic_hub()` — the 1309 Sonic hub as a **measured** B-rep: the
  vendor's flat-sided flange outline, the central flexure void (a 7 mm
  across-flats hex bore that opens into two crescent slots), the two raised boss
  halves, four M4 tapped holes on the 16 mm square, and two tangential clamp
  screws with 7.2 mm socket-head counterbores.
- `gobilda_sonic_hub_family()` — validated parameter family for the hub.

Source: https://www.gobilda.com/pattern and https://www.gobilda.com/grid-plates.
The 1120/1106/1309 sections, hole patterns, and slot shapes were measured
clean-room from the vendor STEP files; no vendor CAD is committed. goBILDA® is a
trademark of its owner.

## MotEDis metric T-slot

`components/profiles/mot-edis.mbt` adds MotEDis I-type metric T-slot extrusions:

- `mot_edis_section(series)` — the section geometry for `"20"` (slot 5), `"30"`
  (slot 6), and `"40"` (slot 8): size, opening, lip, cavity, depth, core bore,
  and corner radius.
- `mot_edis_profile_of(section, length_mm~=100)` (plus the 20/30/40 convenience
  wrappers) — a rounded-square extrusion with a core bore and four T-slots. The
  slots are a **nominal `@cad.difference`**: the flat STEP concatenates the
  cutter faces and the CAD kernel (SolidCraft / OCCT) trims them.
- `mot_edis_tnut(section, thread~="M5")` — an I-type T-nut with a 3 mm flange,
  a 4.5 mm neck, and a real tap-drill bore; the thread is declared by a
  `Threaded` connector.
- `mot_edis_profile_family()` — length presets for the 40-series.

The datasheets dimension the opening, lip, depth, and core bore; the undercut
width is an engineering value (20: solved to the published 182 mm²; 30: FreeCAD
slot-6 table; 40: 916 mm² within about 1%), recorded as an approximation.

### MotEDis B-type

`components/profiles/mot-edis-b.mbt` adds the **B-type** metric T-slot sections
with their stepped, edge-sloping lip:

- `mot_edis_b_profile_of(series, length_mm~=100)` — 20 B (slot 6), 30 B (slot 8),
  and 40 B (slot 10). The outer section, the central bore, and the four corner
  cavities are the **exact measured** loops of the vendor STEP sections
  (enclosed areas 190.981, 439.005, and 880.456 mm²). Because the T-slots are
  part of the outer loop, the flat STEP is already one closed solid with no
  nominal boolean.
- `mot_edis_b_family()` — length presets.

## REV DUO

`components/profiles/rev-15mm.mbt` and `rev-45mm-channel.mbt` add the REV DUO
structural extrusions with **measured** sections:

- `rev_15mm_extrusion(length_mm~=120)` — the 15 x 15 mm extrusion with its four
  5.7 mm face slots and the central Ø2.5 through bore (measured outer area
  95.701 mm²). The published 5 x 2.54 mm M3-tappable end holes are declared by
  `Threaded` connectors, because the vendor extrusion STEP is prismatic.
- `rev_45mm_uchannel(length_mm~=440)` — the 45 x 45 mm U-channel with 2.5 mm
  side walls, a 6 mm back wall with a T-slot on both faces, and the measured
  corner breaks (section area 339.855 mm²). The dense **Extended Motion
  Pattern** of Ø3.2 and Ø9 holes is not modeled; it is recorded as an
  omission in the feature record and `devnotes/`.
- `rev_15mm_family()`, `rev_45mm_family()` — the published length presets
  (120/225/420/1000 mm and 24-1000 mm).

## Hiwin linear guideways

`components/mechanisms/hiwin-guides.mbt` adds Hiwin HGR rails and HGH carriages:

- `hiwin_hgr_rail(size~="HGR15", length_mm~=400)` — HGR15 (15 x 15 mm, P 60,
  E 20, counterbore 7.5 x 5.3 mm, through hole 4.5 mm) and HGR20 (20 x 17.5 mm,
  counterbore 9.5 x 8.5 mm, through hole 6 mm). Each mounting hole is a real
  counterbore through the top layer plus a through hole in the base layer.
- `hiwin_hgh_block(size~="HGH15CA")` — the HGH15CA (B x C 26 x 26 mm) and
  HGH20CA (32 x 36 mm) carriage envelopes with real tapped bolt holes and a
  real rail channel.
- `hiwin_rail_family()`, `hiwin_block_family()` — length/size presets.

The rail cross-section is the catalog rectangle; the longitudinal raceway
grooves and the carriage recirculation details are recorded as approximations.

## Maker Store low-profile screws

`components/fasteners/low-profile-screw.mbt` adds the `SCREWS-M5-LP` M5
low-profile socket screw: an **8.9 mm** head only **1.5 mm** thick, a 3 mm hex
socket, and an M5 x 0.8 shank envelope, with `low_profile_screw_family()`
covering all 16 published lengths (6-65 mm). It is a genuine low-profile head,
not a relabeled button head.

## Named connectors and the golden preview

Every public component builder exposes at least one named `MateConnector`
(`cylindrical-bore`, `cylindrical-shaft`, `plane-face`, `threaded`,
`profile-slot`, or `datum`). Connectors are metadata: they never add geometry,
change the volume or bounding box, or appear in the STEP file.

For developer inspection, `Component::connector_sidecar()` lists each
connector's origin, primary axis, and a deterministic secondary axis. The
secondary axis stays on a global axis unless the connector's placement
deliberately carries a twist. With `STEP_CONNECTOR_SIDECAR` set,
`Component::write_step` writes a sibling `<out>.connectors.tsv`.

`./compare-golden.sh` uses this by default: it generates the sidecar, opens the
golden and parametric pair in SolidCraft, and adds a named `joint.origin`
(`connector/<name>`) at every connector frame. SolidCraft's native joint
origins are the interactive equivalent of OnShape mate connectors; STEP itself
has no standard visual mate connector. The `joint.origin` frames are a
developer visualization only: they are application features in the running
SolidCraft session, never part geometry, and they do not change the STEP file,
its volume, bounding box, layer count, or golden measurement. A missing sidecar,
an unavailable GUI, a refused tab, or a failed `joint.origin` prints a note and
never fails generation or measurement. Use `--no-connectors` to disable the
frames or `--no-helper` to fall back to `open -a` without them; automated agents
use `--headless`.

## Package map

| Package | Contents |
|---|---|
| `common` | Units-aware validation, detail levels, thread representation, metadata, placement, `Component`, `MateConnector`, and `MatePair`. |
| `standards` | Metric thread data and ISO/DIN dimension tables (ISO 4032/4035/4762/7089/709x/7380/8752/10642, DIN 471/472/557/913/916/976/1587, …). |
| `fasteners` | Screws, bolts, nuts, washers, pins, rods, set screws, generic solid rivets, DIN 471 type A external retaining rings (A 10 to A 34), DIN 472 internal retaining rings (all table sizes 8 to 40; measured outlines for 10, 12, 14, 16, 18, 20, 24, 28, 32, and 40 mm, parametric for the rest), and Maker Store M5 low-profile socket screws (8.9 x 1.5 mm head, 16 lengths). |
| `profiles` | Generic T-slot sections, the vendor 2020 B-slot6 A section, OpenBuilds-compatible V-Slot 2020/2040 sections and the C-Beam gantry plate (SKU 970), the MakerBeam 10 x 10 section, a gusseted V-Slot corner bracket, MotEDis I-type metric T-slot sections (20 slot-5, 30 slot-6, 40 slot-8; nominal difference) and measured B-type sections (20/30/40) with a slot-8 T-nut, P1000-style strut channel, a generic channel nut, and REV DUO 15 mm extrusion and 45 mm U-channel with measured sections. |
| `motion` | Shafts, stepped/keyed shafts, spacers and V-Slot wheel spacers (plain and eccentric), bushings, plain, set-screw, and clamp shaft collars, keys, dowel pins, standoffs, compression springs, ball bearings (envelope, shielded, and full-complement deep-groove), LM-series linear bushings, flanged linear housings, UCP-series pillow-block bearing boundaries, approximated GT2 timing pulleys, smooth idlers, V-Slot wheels, EMT tubing with end caps and split clamps, rigid couplings, helical beam couplings, flanged bearing housings, a parameterized tire/wheel envelope measured from the owner-authored `tire.step` model, and a matching tire mounting flange measured from `tire-mount.step`. |
| `mechanisms` | Generic engineering envelopes for a barrel hinge, clevis, pin, rod end, linkage bar, linear rail and carriage, lead screw and flanged nut, equal- and unequal-pulley timing-belt loops, eccentric cam and roller follower, Oldham coupling, extension and torsion springs, snap latch, O-ring, grooved shaft, L/U/Z brackets (L with optional gusset), tapped boss, a straight-flank basic rack with a pinion-layout helper, ANSI #40 roller-chain sprockets (measured CC0 16T/24T outlines), a CC0-matched ANSI #40 10-pitch chain segment, and Hiwin HGR rails and HGH carriages with real counterbored and tapped holes. |
| `gobilda` | goBILDA® grid plates (4 mm through holes on the 8 mm pattern, 2.5 mm aluminum, 1116 Series bundle sizes), the measured 1120-series U-channel (full base and leg patterns, clocked holes and slots), the 1106-series square beam with M4 end tap drills, and the measured 1309 Sonic hub (flexure void, boss halves, clamp screws), each with a design family. |
| `makerpipe` | Maker Pipe-compatible structural EMT fittings and accessories for 1/2, 3/4, and 1 in, plus the 1-3/8 in top rail: T connector, 45/90/135/180/4-way/5-way saddle family, structural coupling, flange, adjustable angle hinge, adjustable 180, adjustable angle flange, Top Rail T, adapter shims, end cap, rubber feet, threaded inserts, one-hole/two-hole/mounting straps, cross-over clamp, telescoping clamp, barrel hinge, printed EMT hinge, printed snap clip, and friction bands, each with built-in pipe mates. Nominal layered shells; 1 in and top-rail envelopes derived from the 3/4 in drawing. |
| `motors` | NEMA 8, 11, 14, 17, 23, 24, 34, and 42 stepper-motor envelopes, mounting interfaces, NEMA mounting plates, a generic NEMA-to-20-series extrusion adapter, a parameterized outrunner brushless-motor envelope measured from the owner-authored 360KV model (conical 5-spoke bell, windows, rim and lip, stator hub, prop and mount holes, shaft), and a parameterized XAIRCRAFT A12 8318 100KV agricultural outrunner envelope measured from the motor (6-spoke bell with 3 alternating forked spokes and 4 inner arcing hub slots, 42 curved magnets, machined prop adapter with 4 open M4 holes and 4 screw-filled counterbores, 36-slot stator with pole shoes and exact per-tooth copper frames, stepped 8-window mount plate with narrow spokes carrying M3/M4 circles, 6901Z bearing tube, front insulator ring, through shaft). |
| `stock` | EN 10056 angle sections, configurable flat plate blanks with analytic circular holes and obround slots, counterbored and countersunk plates, bearing-housing plates, tube-to-plate and tube-to-V-Slot adapter brackets, generic channel-to-extrusion adapters and extrusion-to-tube clamps, SC8UU-style rod/bearing blocks, and heat-set insert bosses. |
| `gears` | Involute spur gears, a smooth single-extrusion arc-run spur presentation, external pairs, exact-internal-involute planetary sets, and external straight bevel gears with the Tredgold back-cone tooth sector, standard back-cone tooth ends (or an opt-in flat-back variant), an optional analytic bore, a coaxial backing/hub with a 45-degree hub-to-root backing on the back-cone end, an optional back-cone root fillet, an optional tip chamfer, an explicit parametric 45-degree front chamfer band, an optional physical tip-land outside radius, and evaluated-export bore keyway, radial set-screw hole/thread, and 45-degree bore/hub edge breaks. |
| `planetary` | Fully parametric herringbone planetary gearbox (sun, equally spaced planets, inward-facing ring) with every generator option as a parameter, exact line/arc extrusions when `num_elbows` is 0, and otherwise the true helical twist of each elbow as smooth ruled B-spline flanks with sharp piecewise-linear elbow creases; named mate connectors on every gear. |
| `assemblies` | Rigid placements, linear/circular patterns, hardware kits, extrusion frames, bolted joints, collision/contact reports, connectivity checks. |
| `collision` | Kernel-free AABB/OBB collision and contact classification. |
| `catalog` | Machine-readable catalog/query API over the component families. |
| `examples/*` | Runnable generation programs and generated STEP output. |

## Verification

```bash
./test-all.sh
moon run scripts/compare-golden            # fixtures against the downloaded corpus
moon run scripts/validate-step -- components/examples/output/iso4762-M4x20.step
moon run scripts/validate-step -- --no-mesh \
  components/examples/output/mechanism-hinge.step
moon run scripts/validate-frame-geometry -- \
  components/examples/output/frame-2020-400x300x500.step \
  --width 400 --depth 300 --height 500 --series 2020
```

`scripts/validate-step` checks ISO 10303-21 syntax, references, per-shell
topology and orientation, PLANE planarity, OCCT `checkshape`, and watertight
tessellation. OCCT and Python OCP are required for the repository's validators
and `moon test` suite; the library itself does not depend on them.

Assembly checks are available in MoonBit:

```moonbit
let collisions = assembly.collisions()
let contacts = assembly.contacts()
let floating = assembly.disconnected_instances()
```

## Mate connectors and pairs

`MateConnector` is a named attachment frame on one component. `MatePair` is the
relationship between two named connectors. Both types are defined once in
`components/common`; `gmlewis/urdf` and `gmlewis/cad` import them rather than
keeping local copies.

```moonbit
let hole = @common.MateConnector::new(
  "bore",
  placement=@common.Placement::translation(0.0, 0.0, 0.0),
  axis=(0.0, 0.0, 1.0),
  kind=@common.MateKind::CylindricalBore,
  gender=@common.MateGender::Female,
  diameter_mm=5.0,
  depth_mm=10.0,
)

let pair = @common.MatePair::new(parent="bore", child="shaft", offset_mm=2.0)
let alignment = pair.resolve(parent_connector, child_connector)
```

- **Units.** The connector stores a `Placement` in millimeters and degrees. At a
  URDF boundary use `from_m_rad` and `to_m_rad`, which convert to and from
  meters/radians.
- **Axis.** `axis` is an independent unit direction in the component-local
  frame, not the placement's +Z. It is the insertion, approach, or joint axis.
- **Names.** Names are stable, unique within a component, and lower-case
  kebab-case (`shaft`, `bore`, `mount-front`, `bolt-hole-1`).
- **Kinds and genders.** `MateKind` classifies the interface; `MateGender`
  describes geometric engagement, never strength. A bore is female, a shaft is
  male, and datum/plane/slot frames are neutral.
- **Fit.** `fit` reuses `@cad.Fit`; it records declared clearance intent and does
  not change the nominal STEP geometry.
- **Snapping.** `snap_connectors` reproduces the URDF offset/twist/flip frame
  snap. `MatePair::resolve` additionally checks kind, gender, diameter, and fit,
  and records any interface-convention axis flip in `MateAlignment`.
- **Assembly.** `Assembly::add_mate_pair(parent_instance, child, pair)` resolves
  the pair against a placed parent and returns the updated assembly plus the
  alignment.

Connectors are metadata: adding one, rebasing a component to a connector, or
resolving a pair never changes exported STEP geometry, layer count, or volume.
A geometric mate is not a structural-strength or safety claim.

### Motor rotor/stator convention

Both outrunner builders (`brushless_motor` and `a12_motor`) name every motor
connector with an explicit **rotor** or **stator** role so an assembly is
unambiguous:

- **Rotor** — the large windowed **endbell**. It rotates. Attach gears,
  pulleys, propellers, or couplings through `rotor-output-face`,
  `rotor-output-hole-*`, or either `rotor-shaft-*` end.
- **Stator** — the circular hub or mount plate on the opposite side, which
  carries the fixed mounting holes. Bolt it to the enclosure, frame, or
  gearbox housing through `stator-mount-face` and `stator-mount-hole-*`.

Never attach a moving part to a `stator-*` connector, and never clamp a
`rotor-*` connector to the enclosure. The connector descriptions repeat these
words so they survive into the STEP connector sidecar.

Every implemented family exposes at least one named connector: fasteners expose
shaft/thread/head or bore/bearing-face frames, bearings expose bore and
outer-seat frames, shafts expose end frames, extrusions expose four face slots
and end datums, NEMA motors expose mounting, pilot, shaft, rear, and per-hole
frames, the brushless outrunner envelope exposes both rotating shaft ends, the
rotating endbell output face and its screw holes, the fixed stator mount face,
and its mount holes, and the A12 envelope exposes both rotating shaft ends, the
rotating endbell output face and its four open 23 mm M4 prop holes (the four
larger screw-filled counterbores omit connectors), the fixed stator mount face,
and its interleaved 30 mm M3 / 32 mm M4 mounting holes on the eight spokes, and
plates expose face and per-hole frames. The mechanism kit's
clevis/pin and lead-screw/nut interfaces are exercised through
`MatePair::resolve` in its tests, which checks kind, gender, and nominal
diameter.

## CAD kernel boundary

This component library is **kernel-free by design**. **SolidCore / SolidCraft
is the required CAD engine** for boolean trimming, fillets and chamfers,
tessellation, import of vendor parts, and interactive edits. The flat writer's
`difference()`/`union_all()` concatenate faces; that nominal representation is
the architectural contract, not a limitation of the library. Resolve real
geometry with `write_step_evaluated` (OCCT) or by opening the STEP in
SolidCraft (`./run-example.sh <example> --view`). A component that needs a
blind socket or a real trim is built as one closed solid with explicit faces,
so the flat output is never an untrimmed stack.

The full Tier 1 / engine / Tier 2–3 boundary, including the `--view` iteration
loop and how imported vendor parts are referenced through SolidCraft, is in
[`docs/boundaries.md`](../docs/boundaries.md).

## Limitations

- Helical threads use the ISO 68-1 basic profile as a swept ridge. They are not
  tolerance-class threads and omit runout and root relief.
- Generic T-slot profiles are engineering envelopes, not a claim of
  cross-manufacturer compatibility. The 2020 B-slot6 A section is a faithful
  reproduction of its vendor reference.
- Extrusion frames use full-height posts and rails cut to the clear span;
  brackets, T-nuts, and end machining are not modeled.
- Bearing rolling elements are analytic spheres; ball diameter and ring
  chamfers are envelope geometry.
- Detailed fastener chamfers are real ruled or conical faces with
  engineering-default sizes where the standard leaves them open.
- Every component carries a machine-readable feature record (modeled,
  approximated with deviation, omitted with reason) in the STEP header.
- Evaluated 3D fillets/chamfers are optional (OCCT); the flat writer refuses
  them with a typed error.
- The internal ring gear uses an exact involute envelope with a declared
  `0.05 * module` backlash; profile shift, helix, and ring root fillets are
  omitted.
- NEMA motor envelopes model the mounting interface, pilot boss, and plain
  shaft. Body length and shaft length are parameters, not standards; electrical
  internals, rear shafts, shaft flats, and load ratings are omitted.
- The brushless outrunner envelope is measured from the owner-authored
  `components/testdata/golden/external/brushless-motor-360kv.step` model (kept locally,
  Git-ignored). Its conical bell sheet is represented by five flat
  conical-sector spokes, and the measured 2 mm window corner rounds are not
  modeled. Stator windings, magnets, bearings, phase wires, and every
  electrical or performance rating are omitted. All dimensions are parameters
  so a measured motor can be matched; the defaults are not a FlyCat or any
  other manufacturer's published drawing.
- The A12 8318 envelope uses measured motor dimensions, not a manufacturer
  drawing: 91 mm bell outside diameter,
  33 mm overall height, 23 mm M4 prop circle, and 30 mm M3 / 32 mm M4 mount
  circles; "8318" denotes an 83 mm stator with an 18 mm stack. Every body is an
  exact line/arc extrusion or revolution (no B-spline surfaces and no
  tessellation), and each stator tooth carries one exact copper bundle frame.
  The bell face, skirt, and hub boss are explicit stacked bodies rather than a
  nominal boolean. Individual wire turns and lacing, rolling bearings, phase
  wires, and every electrical or performance rating are omitted. All
  dimensions are parameters.
- The tire/wheel envelope is measured from the owner-authored
  `components/testdata/golden/external/tire.step` model (kept locally,
  Git-ignored). It is a smooth tire ring, a hub tube and bore, a 2 mm inset back
  plate, and straight radial ribs; the defaults include 6 ribs. Tread blocks,
  grooves, rubber compound, carcass, bead wires, valves, and every load, speed,
  or inflation rating are omitted. All dimensions are parameters, including the
  rib count and phase.
- The tire mounting flange is measured from the owner-authored
  `components/testdata/golden/external/tire-mount.step` model (kept locally,
  Git-ignored). It is a solid front plate with three bolt holes, a rear ring,
  a hub tube and bore, and six 2 mm radial slots. The mating bolts and the tire
  are separate parts; no finish, material, or strength rating is implied. All
  dimensions are parameters.
- LM-series linear bushings and flanged housings are boundary envelopes. Rolling
  elements, cages, seals, recirculation grooves, flange hole patterns, and load
  ratings are omitted.
- UCP-series pillow blocks (UCP204, UCP205) reproduce the CC0 Innerscene
  references (Koyo published dimensions) as eight separate solids: a housing
  casting with a rounded base plate, two obround mounting slots on the bolt
  pitch, a bottom center relief, and a horseshoe arch around the insert seat; a
  self-aligning outer race (spherical outside diameter); an extended inner race
  with 45 degree rim chamfers and two radial set-screw holes; two contact
  seals; two DIN 916 M6 set screws; and a hex grease fitting on the crown. Both
  mating interfaces are real (the shaft bore and the two base mounting slots).
  The compound bounding box and overall height match the references exactly,
  the volume is within 0.02%, and the outer race, seals, set screws, and housing
  match the reference part-by-part. The parts sit at the reference's
  0.025-0.05 mm clearances, so they stay separate under the OCCT union. The
  rolling elements and cage between the races are omitted, the set-screw holes
  are 6.1 mm tap drills (the M6 threads are declared by connectors), and the
  grease fitting is a plain envelope. `detail = Simplified` collapses the insert
  to a plain sleeve (two solids). The flat writer cannot trim the relief, seat
  bore, or set-screw holes, so `write_step_evaluated` (OCCT) is the accepted
  artifact. No load, life, or safety rating is implied.
- UCP-series pillow-block dimensions use the published Koyo boundary values; the
  cast arch flank and skirt coordinates, insert races, seal widths, set-screw
  positions, and grease-fitting dimensions are measured from the references and
  are not derivable from the other parameters.
- The 5-to-8 mm helical beam coupling reproduces the CC0 Innerscene reference:
  an OD 25 x 30 sleeve with 45 degree x 0.5 mm outer chamfers, a stepped 5/8 mm
  bore, a continuous 0.7 mm helical slit through the wall (3 turns at a 3.2 mm
  pitch), and two clamp hubs (0.8 mm axial radial slits with a 3.2 mm clearance
  hole, a 6.1 mm head counterbore along Y, and two M3 x 12 ISO 4762 clamp
  screws). The helical slit has two smooth ruled B-spline walls sampled at 60
  cross-sections per turn, and each clamp slit opens through its end face. The
  body is within 0.05% of the reference volume and the three-solid compound is
  within 0.15%. Clamp screws default to presentation orange so they stand out
  against the sleeve; color is not a material claim. The clamp-screw threads
  are declared by connectors, never modeled. No torque, torsional stiffness,
  or misalignment rating is implied.
- Extrusion T-nuts use one generic hex body for every cataloged retention
  style. The bore is a thread envelope; spring balls and style-specific
  retention are not modeled.
- Heat-set inserts model the two raised knurl bands as cylindrical reliefs, not
  a diamond knurl. Pull-out and torque strength require testing.
- The EN 10056 angle root fillet is one analytic cylindrical surface; its toe
  radii are analytic arcs.
- A plate blank is a generic primitive. Hole patterns do not imply a
  standardized commercial part.
- V-Slot has real lip, cavity, web, and core-bore geometry, plus V-wheels,
  T-nuts, a gusseted corner bracket, and plain/eccentric wheel spacers. The
  V-Slot section is verified analytically; the wheel and corner-bracket goldens
  are Xem Studio references (CC BY 4.0). EMT couplings, saddles, bends, and
  other conduit fittings are not implemented; the EMT end cap, split clamp,
  tube mount plate, tube-to-V-Slot bracket, and generic extrusion-to-tube clamp
  are.
- The generic adapters — NEMA motor to 20-series extrusion, P1000 channel to
  20-series extrusion, and extrusion-to-tube clamp — are original parametric
  engineering constructions built from the verified NEMA frame, P1000 channel,
  20-series slot, and EMT interfaces. They do not reproduce a vendor part and
  no reference STEP was used as a geometry source. The tube clamp is a layered
  ring/ear/base part whose accepted artifact is the OCCT-evaluated union. No
  thread, fastener, clamp force, or strength rating is claimed.
- DIN 471 type A external retaining rings are flat stamped rings with two
  lugs, plier holes, a free bore, and a declared shaft-groove interface. The
  DIN 471 table (d1, s, d3, a, b, d5, d2, m, t, n) is cross-checked between two
  independent sources and covers A 10 to A 34. The *free-state outline*
  between the back and the lugs is not dimensioned by DIN 471; it is the
  published FreeCAD-library model geometry (CC BY 3.0, by nachotineo), so the
  model bore can differ from d3 by up to 0.13 mm. Sharp edges, no edge breaks,
  no spring temper, and no load or fatigue rating. The shaft groove is
  declared by the `groove-seat` connector but is not modeled.
- DIN 472 internal retaining rings are flat stamped rings with two inward
  lugs, plier holes, a free outside diameter, and a declared bore-groove
  interface. The DIN 472 table (d1, s, d3, a, b, d5, d2, m, t, n) is
  cross-checked between the Aspen Fasteners sheet, the Stpektas table, and the
  Xem Studio sheet (CC BY 4.0) and covers 8 to 40 mm. The *free-state outline*
  is not dimensioned by DIN 472. Ten sizes use licensed measured outlines, each
  re-encoded as this library's own line/arc loop: 12/20 mm from CC0 Innerscene
  models, and 10/14/16/18/24/28/32/40 mm from CC BY-SA 4.0
  FreeCAD-parts_library B-reps. Those eight measured outline data sets remain
  CC BY-SA 4.0; the rest of the source remains Apache-2.0. Their reference
  edge breaks are real 45° chamfers equal to 10% of ring thickness (0.1, 0.12,
  or 0.175 mm), applied to both face boundaries as evaluated multi-edge
  chamfers; those eight sizes require `write_step_evaluated`. The 12/20 mm
  CC0 rings remain flat and sharp. The 40 mm reference measures 1.75 mm thick
  (the Aspen table row gives 1.8 mm); the encoded outline follows the measured
  reference. **Every other DIN 472 table size is generated parametrically from
  the standard's `d3`, `a`, `b`, `d5`, and `s`**, so the builder does not
  depend on which reference B-reps exist. The parametric construction
  reproduces the ten measured envelopes within about 0.1 mm and their material
  areas within a few percent; it is recorded as a 0.1 mm engineering
  approximation and those rings are sharp. No spring temper, load, or fatigue
  rating. The bore groove is declared by the `groove-seat` connector but is not
  modeled.
- MakerBeam 10 x 10 is the exact dimensioned section of drawing article 100168
  (3 mm slot, 1 mm lip, 41.1 degree dovetail, 4 x 4 core, Ø2.5 bore), verified
  against an independent MIT-licensed implementation of the same drawing. The
  R0.2 drawing radii and M3 end threads are omitted. MakerBeamXL 15 x 15 and
  OpenBeam 15 x 15 are not implemented: the drawing folder is access-restricted
  and no licensed step model matched the published dimensions.
- GT2 timing pulleys use an approximate trapezoidal tooth form built from the
  published 2 mm pitch, 0.254 mm pitch-line offset, 0.76 mm depth, and 1.49 mm
  width. Adjacent-tooth joint points are deduplicated (including the 2π seam),
  so the extruded toothed body is a valid watertight solid; optional end
  flanges are separate abutting annular layers (three solids). They are a
  prototyping approximation, not a licensed exact profile, and carry no torque
  or belt-life rating.
- Set-screw shaft collars are one boolean difference (a chamfered annular body
  minus a radial hole). Their primary artifact is the OCCT-evaluated trimmed
  solid from `write_step_evaluated`; the flat writer cannot trim the radial hole
  and is not the accepted output. The builder's hole diameter defaults to the
  ISO metric internal minor diameter (tap drill) of the declared thread; a
  caller may pass a measured clearance hole instead. The thread itself is
  declared by the `set-screw-thread` connector and is never modeled. The
  example additionally places a DIN 916 plain-envelope set screw in the hole;
  `--noScrew` exports the collar alone. No holding torque, material, or strength
  rating is included.
- NEMA mounting plates are generic plate blanks with the frame bolt pattern and
  pilot clearance bore. Plate size, thickness, and clearance are caller
  parameters; no stiffness or strength rating is implied.
- SC8UU-style rod/bearing blocks reproduce the CC BY 4.0 Xem Studio reference:
  34 x 30 x 22 mm, R2 rounds on the four edges parallel to the +Y bearing axis,
  a nominal Ø15 LM8UU seat, and four Ø3.3 mounting holes on a 24 x 18 mm pitch.
  The matching rod interface is Ø8. Seat clearance is a separate diametral
  parameter; press/free-fit intent is connector metadata and does not add a
  tolerance or imply retention strength. The reference and model share the same
  envelope, surface inventory, and nominal volume. The bearing and rod are
  separate parts. Use `write_step_evaluated` for the real mounting bores; no
  load, life, or mounting-strength rating is implied.
- The M3 x 4 heat-set test boss reproduces the CC BY 4.0 Xem Studio reference:
  Ø7.6 x 8 mm, a Ø4.4 x 5 mm blind pocket opening at +Z, and a Ø3.4 through
  screw-clearance bore. Geometry is true-size nominal; insert pocket clearance
  and fit intent are separate, and a 0.1 mm minimum radial shelf above the
  clearance bore is a validation default. The insert, thread, and diamond knurl
  are separate or omitted. No pull-out, torque, boss-strength, or material
  rating is implied.

- The `mechanisms` package is a set of generic engineering envelopes, not a
  vendor catalog. A hinge, clevis, pin, rod end, linkage, rail, carriage, lead
  screw, nut, belt loop, cam, follower, Oldham coupling, spring, snap latch,
  O-ring, groove, bracket, boss, or rack here is a dimensioned parametric
  construction; no load, torque, fatigue, wear, or safety rating is implied.
- Extension springs model straight end legs by default, or closed planar wire
  loops with `hook_loop_radius_mm`; an axial hook bend is omitted. Torsion
  springs use two straight legs without a leg bend radius.
- Threads are never modeled in `mechanisms`: they are declared by `Threaded`
  connectors. Lead-screw and tapped-boss bores are the ISO metric internal minor
  diameter. Belt loops are smooth envelopes without teeth; the equal- and
  unequal-pulley builders compute the exact open-belt pitch length
  (`2 C + pi D`, and `pi (r1+r2) + 2 alpha (r2-r1) + 2 sqrt(C^2-(r2-r1)^2)`) and
  the unequal builder uses the exact external tangents. Pulleys are separate
  parts declared by their axes.
- Linear-rail mounting holes are real through holes in a separate base slab;
  the base slab and the profiled upper body abut nominally rather than through a
  kernel union. The carriage channel and bolt holes are real geometry.
- Layered mechanism parts (hinge leaves/knuckles/pin, clevis prongs, carriage
  walls/top slab, Oldham hub bodies/slotted faces/disc, bracket legs/gusset,
  roller/pin) are separate closed bodies with nominal abutments. They are not
  fused by the flat writer; use `write_step_evaluated` (or
  `mechanism_kit --evaluated`) or SolidCraft when one manifold is required. The
  `rail` base slab is also fused by that path.
- The ANSI #40 sprocket's 16T and 24T tooth outlines are measured from the CC0
  Innerscene references and re-encoded as original line/arc data; other tooth
  counts use the fitted tip-angle engineering envelope. The plate and hub are
  separate layers and the accepted artifact fuses them with
  `write_step_evaluated`. The ANSI #40 10-pitch chain segment reproduces the CC0
  layout reference exactly (42 solids); both the reference and this envelope are
  layout models with overlapping plate rows, not a functional articulated chain.
  Chain links/rollers are modeled only in that segment; `roller_chain_path_length_mm`
  gives the open-chain pitch path. No load, wear, or fatigue rating.
- The Oldham coupling has real slotted hub faces and real disc tongues with a
  declared `slot_clearance`; the slot must be narrower than the hub bore so the
  inner sector arc remains continuous. No torque, misalignment, or wear rating
  is implied.
- Spiral and hypoid bevel gears remain recorded gaps. Their exact tooth forms
  need a licensed, dimensioned reference or a defensible standard tooth-space
  construction; a guessed envelope is not shipped. The parametric worm drive
  models a true helical worm thread on a bored shaft and an involute worm-wheel
  envelope; a throated/hobbed wheel tooth form is not modeled. **Straight bevel
  gears are now parametric**: the tooth sector is the Tredgold back-cone
  equivalent spur gear projected to the pitch apex, and the exact
  octoid/spherical involute is not modeled. The default large end uses the
  standard **back-cone tooth ends** with a flat root-circle backing plane, so
  its outside diameter matches `d + 2 h_a cos(delta)`. The opt-in `flat` end
  face passes through the reference plane and has a larger outside diameter,
  recorded as `flat-back-envelope`. The rack uses exact straight basic-rack
  flanks; the mating pinion uses the existing involute spur-gear builder.

## License

Apache-2.0, matching the parent repository. The measured DIN 472 outline data
for the 10/14/16/18/24/28/32/40 mm sizes is derived from
[FreeCAD-parts_library](https://github.com/sisul01/FreeCAD-parts_library) by
sisul01, re-encoded as original line/arc loops, and remains
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The
parametric fallback is original Apache-2.0 code derived from the standard's
published dimensions; all other source remains Apache-2.0.
