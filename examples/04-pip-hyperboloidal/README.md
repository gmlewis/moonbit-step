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
- **3D Printing:** Slice with **"Support on build plate only"** to support the
  underside of the two gears above the base plate; the base plate, both axle
  posts, and both $45^\circ$ top retention caps are self-supporting. Pass
  `--tolerance 0.25` to `0.35` (mm) to match your printer's clearance.

## Usage

```bash
# Default (nominal 2-micron clearance, matching example 38):
./run-example.sh 04 -o /tmp/pip-hyperboloidal.step

# Ready for FDM 3D printing (e.g. 0.3 mm clearance + 3MF):
./run-example.sh 04 --tolerance 0.3 -o /tmp/pip-hyperboloidal-fdm.step -o /tmp/pip-hyperboloidal-fdm.3mf
```
