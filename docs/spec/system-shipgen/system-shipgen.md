# System Spec — Parametric Ship and Station Generator

Status: concept, not built (2026-12-09). Section 10 lists the open points.

## 1. Purpose

Generate unique ships and stations when a system loads. Each faction has hand-written templates. A template holds the faction's style rules. A seed picks 10 to 30 parameter values inside the template's ranges. The generator then builds the mesh from those values.

The goal: thousands of modelling decisions become tens of parameters.

## 2. Decisions (user, 2026-12-09)

| # | Decision |
|---|---|
| 1 | Build and test on branch `feat/shipgen`, inside this repo. No separate Godot project. |
| 2 | Zenith (`content/ships/sol/zenith/`) is not the prototype. Its edges are soft and its shapes are guesses. |
| 3 | Use the geometry nodes concept for variation (section 6). The user is still learning geometry nodes. |

## 3. Three layers

1. **Genome.** 10 to 30 numbers for one ship. Examples: hull length, nose sharpness, halo radius, spike count, arm sweep, engine width. Seed + faction + role pick the values.
2. **Faction template.** Written by hand, one per faction and hull type. Holds the style rules, the parameter ranges, the links between parameters, and the slots (hardpoints, engines, colour zones).
3. **Builder kernel.** Shared code. Builds meshes from a small set of operations (section 5). Output matches hand-made ships, so the rest of the game sees no difference (section 7).

Genome decides. Template sets the look. Kernel draws.

## 4. How to build a template

1. **Hero first.** Make one ship by hand to final quality. It must look right before it gets any parameters. Source: user model, or a sketch with top, side and front views that agree.
2. **Split by operation.** Write each part as one operation. Example: "core = revolved dome", "halo = partial revolve of a diamond section, plus spikes", "blade = extruded side outline with chamfer".
3. **Find the parameters.** For each part, find the 3 to 6 numbers that change its silhouette. Record each range and each link (example: halo radius = 1.3 to 1.6 × core radius).
4. **Add slots.** Hardpoints, engine faces and colour zones attach to parts. They move when the parameters change.
5. **Sweep one parameter at a time.** Render minimum, middle, maximum. Narrow any range that breaks the style.
6. **Then random seeds.** Render 10 seeds from the top. If they look too similar, the ranges are too narrow or the parameters change only small details.

First template: **Luminary** (`content/ships/sol/luminary/`, approved by the user). First test: rebuild Luminary with kernel operations only, then compare it to the hand model.

## 5. Kernel operations (no 3D booleans)

3D booleans are slow, can fail, and gave Zenith soft, wavy edges. Axum parts are already modelled without booleans. Sol shapes use these operations:

| Operation | Use | Sol example |
|---|---|---|
| 2D outline operations | Union, clip and inset of outlines, then make 3D from the result. Godot: `Geometry2D.merge_polygons`, `clip_polygons`, `offset_polygon`, `triangulate_polygon`. | Blade side outline with the C cutout around the sphere. Inset rims, glow grooves. |
| Extrude with chamfer | Outline to solid with crisp edges. | Blade, cradle arms. |
| Partial revolve | Profile swept around an axis, over an angle range. | Domes, engine ring, halo, crescent. A weapon notch is a gap in the sweep, not a cut. |
| Loft between sections | Smooth hull between cross-sections. | Crescent body. |
| Mirror | Port/starboard symmetry. | Everything. |
| Overlap placement | Closed meshes pass through each other. The renderer does not need them joined. Hidden inner faces cost some triangles. | Sphere through blade. Spikes into the halo ring. |

Sharp edges by construction: each flat face and each chamfer gets its own normals. No auto-smooth on shapes that are not smooth.

The game camera is top-down. The top outline is what the player sees most. 2D outline work is therefore the main tool.

## 6. Geometry nodes concepts to use

Geometry nodes do not run in Godot. The kernel copies their ideas, not their code.

| Concept | Meaning | Kernel form |
|---|---|---|
| Node graph | A model is a chain of operations, not a list of vertices. | A template is an ordered list of operations with inputs. Data, not code. |
| Fields | A value computed per element, from position or index. | A parameter can be a Godot `Curve` instead of one number. Example: spike length as a function of angle around the halo. `Curve` is a Resource, so it goes in `.tres`. |
| Curve to Mesh | Sweep a profile along a path. | Loft and partial revolve. |
| Instance on Points | Copy a part onto points spread along a curve or surface, aligned to it. | Spikes, vents, fins, greebles. Parameters: count, spacing, jitter, scale curve. |
| Random Value (seed, ID) | A random number per element, always the same for the same seed. | Per-element variation from `RandomNumberGenerator` seeded with ship seed + element index. |
| Named attributes | Data carried through every operation. | Colour zone codes (primary, secondary, glow, engine) stay on faces through all operations. |

Learning path for the user: build the Luminary halo in Blender geometry nodes. Curve Circle, Curve to Mesh with a diamond profile, Instance on Points for spikes, Random Value for spike length. Each node maps to one kernel operation above.

## 7. Output contract

The generated ship must match a hand-made ship (`assets/blender/README.md`, `system-ship.md`):

- Parts as top-level meshes: `core_*`, `engine_*`, `appendage_*`.
- Face colour codes: primary (1,0,0), secondary (0,1,0), glow (1,1,0), engine (0,0,1). Each connected engine island = one plume.
- Hardpoint markers with the `HardpointEmpty_<part>_<location>_<size>` meaning. Identity rotation fires forward.
- Hitbox per part: convex hull of the part.
- Faction materials from `data/factions/<faction>.tres`.

## 8. Where it runs

- **Blender:** hand-model hero ships. Learn geometry nodes. Not shipped with the game.
- **Godot:** the kernel. Recommended to build it directly in Godot (`ArrayMesh` / `SurfaceTool`, GDScript), so there is no port later. Mesh generation in Godot is CPU only. Build once at system load, then cache. Cost not yet measured.
- **Test scene:** `test/ShipGenTest.tscn` shows seeds side by side. Final check: fly a generated ship in `test/ShipFactoryTest.tscn`.

## 9. Fit with the game

- **Multiplayer:** server sends template id + seed. Each client builds the same mesh. Same pattern as `StationGenerator.gd`.
- **Stats first:** role and stats pick the genome. Hardpoints and engines sit in template slots, so gameplay values stay authored. Mass and hull points can scale with generated volume.
- **Stations:** the module grid layout already exists (`StationGenerator.gd`). The generator makes variants of each module mesh. Layout code does not change.
- **Rejected for this pipeline:** AI text-to-3D tools (Meshy, Hunyuan3D, TRELLIS.2). Offline only, not reliable for exact hard-surface parts, no colour codes or hardpoints. Concept art use only.

## 10. Open points

1. Uniqueness: every ship instance unique, or unique ship classes per faction per galaxy seed? Recommendation: classes per galaxy seed (for example 6 Sol classes), small variation per instance. Players must be able to read threats.
2. Template format: `.tres` operation list, or GDScript per template with parameters in `.tres`?
3. Build cost and cache: measure on Luminary.
4. Volume to mass and hull points: formula and limits.
5. Risk: many numbers change but ships look the same ("10,000 bowls of oatmeal"). Parameters must change the silhouette.
6. Risk: generated ships are only as good as the template. Template edges must be crisp by default.
