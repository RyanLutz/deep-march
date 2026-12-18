# Sol parameters and rules (moved from the old HANDOFF.md, 2026-12-12)

Constants are at the top of `assets/blender/shipgen/zenith.py`. The kit picks are in `assets/blender/shipgen/kit/sol/*_params.json`.

## Sol rules

- Every Sol ship has a round fusion core visible at the centre. Core size, count and arrangement are set by class.
- Glow decorations sit only on primary parts: raised rim in primary, flat glow in the middle.
- Hard edges only where glow meets primary (plus the sharp edges of the halo cross-sections).
- Halo blade count is always odd.

## Parameters

Axes: +Y nose, +Z up, origin = core centre, 1 unit = 1 m. All values are named constants at the top of `zenith.py`.

### Core (set by class)

Radius 3 m, 32 segments, 16 rings, secondary colour. No variance within a class.

### Nose shape

| Parameter | Base | Range |
|---|---|---|
| `BODY_LENGTH` | 3.0 | 2.6 .. 4.5 |
| `NOSE_POINT` | 0 (round) | -1 flat .. 1 pointed |

### Nose decoration

Any mix of dot, circle and lines, centred on the nose point. At most one dot and one circle. 1..4 lines through the point, thickest there, pointed ends, symmetric left/right. Any variant with lines has the vertical one. No lines inside the circle.

| Parameter | Range |
|---|---|
| `DOT` | 0 (none), or 0.45 .. 1.15 (0.6 max on the pointiest nose; 0.8 max with a circle) |
| `CIRCLE` | None, or 0 small .. 1 far back |
| `LINE_WIDTH` | 0.45 .. 0.75 (shared by lines and circle) |
| `LINE_V`, `LINE_H`, `LINE_PAIR` | 0 (none), or 0.4 .. 1 of the way to the edge |
| `PAIR_ANGLE` | 25 .. 70 degrees |

`ship.blend` shows: `DOT=0.7, CIRCLE=0.25, LINE_V=1, LINE_H=1, LINE_PAIR=0.65, PAIR_ANGLE=45`. The script defaults show one vertical line only.

### Engine shell

Two variances only. No width variance (width follows from the weapon mounts).

| Parameter | Values |
|---|---|
| `ENGINE_STYLE` | A: one 1.5 m mount per side (10 m wide). B: 1.5 + 1.0 m mounts (12.1 m). C: forked, even (10.5 m). D: forked, uneven (11.5 m) |
| `ENGINE_ROUND` | -1 flat .. 0 half circle (base) .. 1 peak with vertical ridge. The user says this as 0..1 with 0.5 = round |

Weapon solid: one block through the core, front face at y = 0 (`WALL_FRONT`), 3 m deep (`WALL_DEPTH`). Copied from the user's hand edit.

### Thrusters

A list of circles and bars (`THRUSTERS`), made by `random_thrusters(rng, style, pointiness)`.

1. Left mirrors right.
2. No overlap, nothing past the shell edge, no circle under 0.2 m radius.
3. Further out = same size or smaller.
4. Middle: empty or one large circle. A bar may cross the middle only when pointiness is round or flatter.
5. Styles A/B, each side: 1..3 circles, or an upright grill, or 1..2 flat bars.
6. Grill: large long bars 1 per side; smaller bars 2 or 3 per side.
7. Styles C/D: every lobe the same: 1 circle, 2 circles, or 1 bar along the lobe. Bigger lobe, bigger thruster.

### Ray halos

One flat (horizontal) halo per side, mirrored. Other classes may use vertical ones.

| Parameter | Min | Base | Max |
|---|---|---|---|
| `HALO_BLADES` (odd) | 5 | 7 | 9 |
| `HALO_ARCH` (solid arc radius, m) | 1.5 | 2.5 | 3.5 |
| `HALO_TARGET` (blade tip arc, outward, m) | 4 | 6 | 8 |
| `HALO_LENGTH` (blade tip arc, front to rear, m) | 10 | 14 | 18 |
| `HALO_THICK` (arc and blade base: 1 m wide, 0.333 m high at 1) | 0.75 | 1 | 1.25 |
| `HALO_SHIFT` (tip arc moved aft / forward) | -1 | 0 | 1 |
| `HALO_LEGS` | "both", "fore", "rear" | "both" | |

Fixed: arc centre 1 m from the engine body at z = 0 (see the spec, "Kitbash attach points"). Kit halos are built with `HALO_Y = HALO_ONE_LEG_Y = 0` in their own frame.

Rules: tips evenly spaced by distance from 0 to 180 degrees; blades point at the arc centre; blades at least 1 m (so the arc radius is at most `HALO_TARGET` - 1); two legs only up to arc radius 2.5 (2.1 on the flattest engine), else one leg; a rear-only halo moves forward and a fore-only halo moves aft, so the single leg joins at the mount (kit: forward -1, middle -2.5, back -4). The glow strip is on the inner face of the arc, not on the legs, and is hidden from straight above (user did not ask to tilt it).

## Vertex colours

`FLOAT_COLOR`, per corner, attribute "Attribute": primary (1,0,0), secondary (0,1,0), glow (1,1,0), engine glow (0,0,1).
