# `hyperboloid_gear`

Parametric skew-axis **hyperboloidal involute gears** and meshing pairs.

At `--shaftAngle 0`, the two gears degenerate smoothly into parallel cylinders
(standard spur gears). As `|shaftAngle|` increases away from parallel, the
cylinders flare into one-sheeted **hyperboloids of revolution** (hourglasses)
whose straight generatrix teeth remain in continuous line contact across the
full face width.

## Geometry and Kinematics

Consider two skew rotation axes separated by shortest centre distance $a$ along
the $X$ axis and tilted by shaft angle $\Sigma$ around $X$:

- **Driver (Gear 1)** rotates around $\hat{e}_1 = (0, 0, 1)$ passing through
  $(0, 0, 0)$ with angular speed $\omega_1$ and $z_1$ teeth.
- **Driven (Gear 2)** rotates around $\hat{e}_2 = (0, -\sin\Sigma, \cos\Sigma)$
  passing through $(a, 0, 0)$ with angular speed $\omega_2$ and $z_2$ teeth,
  where $\omega_1 / \omega_2 = z_2 / z_1$.

### 1. Instantaneous Screw Axis and Throat Helix Angles

For external meshing ($\vec{\omega}_1 = +\omega_1 \hat{e}_1$,
$\vec{\omega}_2 = -\omega_2 \hat{e}_2$), the relative angular velocity is:

$$\vec{\omega}_{12} = \vec{\omega}_1 - \vec{\omega}_2 = \bigl(0,\; -\omega_2 \sin\Sigma,\; \omega_1 + \omega_2 \cos\Sigma\bigr)$$

The instantaneous screw axis (the **contact generatrix** $L$) intersects the
common perpendicular ($X$ axis) at the throat point $(r_1, 0, 0)$ where the
relative velocity $\vec{v}_{12}$ is parallel to $\vec{\omega}_{12}$. Solving
$\vec{v}_{12} \times \vec{\omega}_{12} = \vec{0}$ yields the exact throat helix
angles $\beta_1, \beta_2$ between $L$ and each gear's axis:

$$\tan\beta_1 = \frac{z_1 \sin\Sigma}{z_2 + z_1 \cos\Sigma}, \qquad \beta_2 = \Sigma - \beta_1$$

and the exact throat pitch radii in terms of the shared **normal module**
$m_n$ at the throat:

$$r_1 = \frac{m_n z_1}{2 \cos\beta_1}, \qquad r_2 = \frac{m_n z_2}{2 \cos\beta_2}, \qquad a = r_1 + r_2$$

Limiting cases:

- **Parallel axes ($\Sigma = 0^\circ$):** $\beta_1 = \beta_2 = 0^\circ$,
  $r_k = m_n z_k / 2$, $a = m_n (z_1 + z_2) / 2$ (standard cylindrical spur
  gears).
- **Equal tooth counts ($z_1 = z_2$):** $\beta_1 = \beta_2 = \Sigma / 2$ and
  $r_1 = r_2 = a / 2$ for any shaft angle $\Sigma$.
- **Orthogonal axes ($\Sigma = 90^\circ$):**
  $r_1 / r_2 = (z_1 / z_2)^2$.

### 2. Pitch Hyperboloids and Exact Normal-Pitch Invariance

Sweeping the straight generatrix $L$ around each gear's axis generates two
tangent one-sheeted hyperboloids of revolution. Parameterizing $L$ by distance
$u$ from the throat:

- Axial coordinate on Gear $k$: $z_k(u) = u \cos\beta_k$
- Pitch radius at $u$:
  $$R_k(u) = \sqrt{r_k^2 + u^2 \sin^2\beta_k} = r_k \sqrt{1 + \left(\frac{u \sin\beta_k}{r_k}\right)^2}$$
- Generatrix azimuthal twist at $u$:
  $$\theta_{k,\text{gen}}(u) = -\operatorname{atan2}\bigl(u \sin\beta_k,\; r_k\bigr)$$

Both hyperboloids share the **same hand** and coincide identically in 3D world
space along the entire line $L$:
$P_1(u) = (r_1, -u\sin\beta_1, u\cos\beta_1) \equiv (a, 0, 0) + R_x(\Sigma)(-r_2, +u\sin\beta_2, u\cos\beta_2) = P_2(u)$.

Because $\frac{r_1 \cos\beta_1}{z_1} = \frac{r_2 \cos\beta_2}{z_2} = \frac{m_n}{2}$
and $\frac{\sin\beta_1}{z_1} = \frac{\sin\beta_2}{z_2} = \frac{\sin\Sigma}{\sqrt{z_1^2 + z_2^2 + 2 z_1 z_2 \cos\Sigma}}$,
the normal circular pitch perpendicular to $L$ satisfies:

$$p_{n,1}(u) = 2\pi \sqrt{\left(\frac{r_1 \cos\beta_1}{z_1}\right)^2 + u^2 \left(\frac{\sin\beta_1}{z_1}\right)^2} \equiv p_{n,2}(u) \quad \forall u$$

Scaling each cross-section radially by $s_k(u) = R_k(u) / r_k$ matches the
normal tooth pitch at **every** point along the hourglass, while the relative
screw motion glides each tooth smoothly along $L$ with axial sliding velocity
$v_{\text{slide}} = \omega_1 a \frac{\sin\beta_1 \sin\beta_2}{\sin\Sigma}$.
In the smooth B-Rep (`SweptProfile` with `smooth_sides=true` and `scales`),
the outer teeth follow the hyperboloid flare while the central through-bore
(`straight_holes=true`) remains an unscaled straight cylinder.

## Usage

```bash
# Default: 16T:24T (1.5:1) hyperboloidal gear pair at 45 deg skew
moon run components/examples/hyperboloid_gear -- --info -o /tmp/hyperboloid-pair.step

# Parallel-axis (0 deg) cylindrical spur gear pair limit
moon run components/examples/hyperboloid_gear -- \
  --shaftAngle 0 --info -o /tmp/hyperboloid-parallel.step

# Asymmetric (axially shifted) single hyperboloidal gear
moon run components/examples/hyperboloid_gear -- \
  --single --axialOffset 10 --shaftAngle 45 -o /tmp/hyperboloid-shifted.step
```

## Parameters

| Flag | Short | Default | Description |
| --- | --- | --- | --- |
| `--module` | `-m` | `2.0` | Normal module at the throat (mm) |
| `--teeth` | `-n` | `16` | Driver tooth count |
| `--mateTeeth` | `-N` | `24` | Driven tooth count |
| `--shaftAngle` | `-a` | `45.0` | Skew angle between axes (degrees; `0` = parallel) |
| `--pressureAngle` | `-A` | `20.0` | Normal pressure angle (degrees) |
| `--contactLength` | `-L` | `52.0` | Active face length along the contact generatrix (mm) |
| `--axialOffset` | | `0.0` | Shift of the active face window relative to the throat (mm) |
| `--bore` | `-b` | `8.0` | Driver straight through-bore diameter (mm; `0` = solid) |
| `--mateBore` | `-B` | `12.0` | Driven straight through-bore diameter (mm; `0` = solid) |
| `--backlash` | | `0.05` | Per-gear normal tooth-thickness reduction at the throat (mm) |
| `--offset` | | `0.0` | Additional centre-distance offset (mm) |
| `--single` | | `false` | Emit only the driver gear instead of the meshing pair |
| `--faceted` | | `false` | Emit planar facets instead of smooth ruled B-spline surfaces |
| `--info` | | `false` | Print derived hyperboloid geometry summary to stderr |
