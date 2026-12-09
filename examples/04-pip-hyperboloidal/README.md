# `04-pip-hyperboloidal`

A **captive, print-in-place skew-axis hyperboloidal gear fidget**.

## Design

- **Rolling Hyperboloidal Pair:** Two skew-axis hyperboloidal involute gears
  (`16T : 24T`, $1.5:1$ ratio at $35^\circ$ skew angle by default) with
  straight generatrix teeth that maintain positive 3D clearance across a full
  $360^\circ$ rotation.
- **Captive Twin-Skew-Axle Cradle:** A flat palm-sized stadium base plate on
  `z = 0` carries two rigid axle posts (one vertical along `+Z`, one tilted by
  `shaftAngle` around `+X`). Each post is embedded solidly into the base plate
  and has a bottom thrust collar plus a $45^\circ$ flared conical top
  retention cap, permanently trapping both gears at the exact skew centre
  distance so the fidget spins freely in your hands without falling apart.
- **Separate Gear & Bearing Clearances:**
  - `--tolerance` (`-T`, default `0.0020` mm, matching example 38) controls the
    tight meshing flank clearance and tip relief between the two gears.
  - `--axleClearance` (`-c`, default `0.3` mm) independently sets the radial
    running clearance between each gear bore and its axle post (with axial
    collar/cap clearance `1.25 * axleClearance`), so gears spin freely on their
    axles even with 2-micron gear-to-gear spacing.
- **3D Printing:** Slice with **"Support on build plate only"** to support the
  underside of the two gears above the base plate; the base plate, both axle
  posts, and both $45^\circ$ top retention caps are self-supporting.

## Usage

```bash
# Default (2-micron gear meshing clearance + 0.3 mm axle bearing clearance):
./run-example.sh 04 -o /tmp/pip-hyperboloidal.step

# FDM print with wider gear flank clearance + 3MF export:
./run-example.sh 04 --tolerance 0.2 --axleClearance 0.3 -o /tmp/pip-hyperboloidal-fdm.step -o /tmp/pip-hyperboloidal-fdm.3mf
```
