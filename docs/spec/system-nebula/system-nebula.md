# System Spec — Nebulae and Regions

Status: draft, not built (2026-12-07). Section 9 lists the open points.

## 1. Purpose

Nebulae give the galaxy visible regions and give each system a detailed, varied sky.

Three parts use the same region data:

1. Galaxy map: 3D nebula clouds in and around the stars.
2. System background: a detailed 2D sky in the play view.
3. System foreground: thick cloud in gameplay. Later work (section 7).

## 2. Decisions (user, 2026-12-07)

| # | Decision |
|---|---|
| 1 | Every star system belongs to one region. |
| 2 | A region is static. It is visual now. Later it can weight which resources generate. |
| 3 | Politics, economy and trade are not region data. They belong to systems and can be changed by players and AI. |
| 4 | The region sets the colour. |
| 5 | Nebula strength is 0 to 1, weighted toward 0.25. It changes with position: some systems have a nebula, some have none. |
| 6 | Only colour and strength carry from the galaxy map to the system background. Shapes do not. |
| 7 | The system background is separate from the system foreground. |
| 8 | The system background has no parallax. |
| 9 | Stars stay as they are, except that a nebula can hide them. |
| 10 | The nebula tints the light on ships and planets (weak tint). |

## 3. Region data

- Each region has an id, a name, a main colour, one or two accent colours, and a strength.
- The region strength is the maximum for its systems. The cloud density at a system's galaxy
  position sets the system strength, from 0 up to that maximum. 0 means no nebula.
- Regions and strengths come from the galaxy seed. All players see the same result.
- The galaxy map and the system background read the same function, so they agree.
- Tunables are in `.tres` files.

## 4. Galaxy map

- 3D volumetric-looking clouds in region colours, among the stars. A new nebula mesh.
- Detailed and interesting. It does not need the detail of the system background.
- Stars, markers, names and the jump range stay readable at every zoom.

## 5. System background

- A detailed 2D sky. It replaces the single noise cloud (`backdrop_nebula.gdshader`).
- Generated once per system, from `galaxy_seed + system_id`. All locations of a system share it.
- Styles vary by system, for example: soft cloud, streaks, plasma.
- Small live layers on top, in some systems only: slow movement, lightning flashes.
- A brightness limit keeps ships and projectiles readable.
- The light on ships and planets takes a weak tint from the region colour, scaled by strength.
- No parallax: camera movement and in-system warp do not shift it. Planets and moons move as now.

## 6. Warp

- In-system warp: the nebula does not shift. This changes `system-warp_transition.md` (warp view,
  "System sky").
- Interstellar jump: no transition effect is needed. The new background is generated behind the
  fold's dark screen and must be ready within `jump_flash_sec + jump_dark_sec` (2.9 s).

## 7. System foreground (later)

- Some systems are so thick that clouds are visible in gameplay.
- Thick cloud can change gameplay, for example detection radius.
- Gameplay effects are server-authoritative, and AI obeys them.
- Needs its own design before work starts.

## 8. Reference

- https://www.shadertoy.com/view/33cSWx (user). Visual reference only. The page and its licence
  were not read. Shadertoy's default licence does not permit commercial use.

## 9. Open points

- Region shape and count. Proposal: seeded region centres; a system takes the nearest.
- The 24 `SFNebulaVolume` entries `StarField` generates (not drawn on the map): reuse or replace.
- Rendering method for the map clouds and for the background, with a performance budget.
- Whether the background keeps the `nebula_tilt_follow` rotation rule.
- Whether colours blend at region borders.
