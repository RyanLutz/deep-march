# System Spec — Parametric Ship and Station Generator

Status: Godot build in progress on branch `feat/shipgen` (2026-12-10). Test class: Sol **Zenith**, template in `assets/blender/shipgen/zenith.py`. Section 12 is the Godot design; where an older section disagrees, section 12 wins. Plan and step list: `assets/blender/shipgen/GODOT_PLAN.md`.

## 1. Purpose

Generate unique ships and stations when a system loads. Each faction has hand-written templates. A template holds the faction's style rules. A seed picks 10 to 30 parameter values inside the template's ranges. The generator then builds the mesh from those values.

The goal: thousands of modelling decisions become tens of parameters.

Terms:

- **Class:** named and authored by hand, per faction (example: Sol "Zenith"). Holds a template ship and the parameter ranges the generator uses.
- **Variant:** the ship the generator builds from one class for one system. Unique per system. Same meaning as `system-ship.md` §1, but generated from class parameters instead of a combination of parts. If this test is accepted, update `system-ship.md` §1.

Out of scope here: fleet mix, identification, capture, codex. Those are in `docs/spec/system-ship/system-faction_fleets.md` and `docs/spec/system-sensors/system-ship_identification.md` on `feat/sol-faction`.

**Test scope:** one class of one faction, Sol "Zenith" (built in Blender 2026-12-09/10; the Luminary model was dropped as the test). Ships only. Stations come after the ship test passes.

## 2. Decisions (user, 2026-12-09)

| # | Decision |
|---|---|
| 1 | Build and test on branch `feat/shipgen`, inside this repo. No separate Godot project. |
| 2 | The old hand model in `content/ships/sol/zenith/` (on `main` only) is not the prototype. It is removed; the name now belongs to the generated class (2026-12-10). |
| 3 | Use the geometry nodes concept for variation (section 6). Superseded: the template is direct point math in Python (`zenith.py`), no geometry nodes. |
| 4 | Each variant is unique per system. Variant seed = (galaxy seed, system id, faction, class id). Ships of one variant look the same, apart from small Tier 3 variation. |
| 5 | Scope: if the test is viable, this is how all ships and stations of all factions are built. Sol is only the test faction. |
| 6 | This is a viability test. Changes to existing systems are allowed on `feat/shipgen` only; nothing goes to `main` until the user accepts the result (2026-12-10). |
| 7 | Classes are named and authored by hand, per faction. Each class has a template ship and the parameters the generator uses. New classes are not generated. |
| 8 | Variants do not need to show class or role by shape. Radar, icons and hover text show the class. Only a ship scan shows the variant. The limit on variant range is faction style, not identification. |
| 9 | This branch tests variant generation only, with one class: Sol "Zenith". |

## 3. Three layers

1. **Genome.** 10 to 30 numbers for one variant. Examples: hull length, nose sharpness, halo radius, spike count, arm sweep, engine width. The variant seed picks the values inside the class ranges.
2. **Class template.** Written by hand, one per class. Holds the template ship, the faction style rules, the parameter ranges, the links between parameters, and the slots (hardpoints, engines, colour zones). Classes of one faction share style rules and signature parts.
3. **Builder kernel.** Shared code. Builds meshes from a small set of operations (section 5). Output matches hand-made ships, so the rest of the game sees no difference (section 7).

Genome decides. Template sets the look. Kernel draws.

**Signature parts.** A few parts per faction stay hand-made in Blender (cockpits, emblem pieces, weapon housings). The template places them by name. Every shipped game with good results uses hand-made parts under rules (No Man's Sky, Spore, Stellaris). Pure generation gives a kitbash-noise look (research, section 11).

**Parameter tiers.** The seed picks values in this order:

| Tier | Kind | Examples | Count |
|---|---|---|---|
| 1. Silhouette | Discrete choices | Archetype, blade count, ring yes/no, symmetry mode, engine layout | 3 to 6 |
| 2. Proportion | Continuous, tight ranges | Length-to-width ratio, taper, blade sweep, dome radius | Most |
| 3. Surface | Free | Greeble density, groove pattern, panel splits | Most |

Tier 1 makes the variants of one class look new from system to system. Tiers 2 and 3 add more difference. All variants must still keep the class's faction style.

## 4. How to build a template

1. **Hero first.** Make one ship by hand to final quality. It must look right before it gets any parameters. Source: user model, or a sketch with top, side and front views that agree.
2. **Split by operation.** Write each part as one operation. Example: "core = revolved dome", "halo = partial revolve of a diamond section, plus spikes", "blade = extruded side outline with chamfer".
3. **Find the parameters.** For each part, find the 3 to 6 numbers that change its silhouette. Record each range and each link (example: halo radius = 1.3 to 1.6 × core radius).
4. **Add slots.** Hardpoints, engine faces and colour zones attach to parts. They move when the parameters change.
5. **Sweep one parameter at a time.** Render minimum, middle, maximum. Narrow any range that breaks the style.
6. **Then random seeds.** Render 25 seeds from the top, at gameplay zoom. If they look too similar, the ranges are too narrow or the parameters change only small details.
7. **Validate.** Every system gets a variant, so the generator cannot use a fixed list of good seeds. Narrow the ranges until almost every seed is good. Add checks (for example, minimum feature width after offsets). If a check fails, re-roll with the next seed; the re-roll is deterministic, so all clients get the same result.

Authoring tool: a `@tool` preview scene that rebuilds on each edit and shows a grid of 25 seeds. The artist tunes a style, not one ship.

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

Geometry2D rules (Godot wraps Clipper2):

- Chamfers come from inward offsets with `JOIN_MITER`. Do not use `JOIN_ROUND`. It is soft, and it became much slower in 4.3 (Godot issue #97964). A miter past the limit falls back to a square join.
- Godot removes collinear vertices. Do not rely on them for edge loops.
- Godot uses the EvenOdd fill rule.
- An inward offset can split a narrow feature or delete it. The template must clamp parameters so the offsets keep each feature.
- Overlapping coplanar faces flicker (z-fighting). Offset them by a small epsilon in the template.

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

No tool translates a Geometry Nodes graph to Godot code. NodeToPython only outputs Blender Python. Houdini Engine for Godot (HEGo) needs a paid Houdini Engine licence at runtime, so it is only an option for offline authoring and baking.

Learning path for the user: build the Luminary halo in Blender geometry nodes. Curve Circle, Curve to Mesh with a diamond profile, Instance on Points for spikes, Random Value for spike length. Each node maps to one kernel operation above.

## 7. Output contract

The generated ship must match a hand-made ship (`assets/blender/README.md`, `system-ship.md`):

- Parts as top-level meshes: `core_*`, `engine_*`, `appendage_*`.
- Face colour codes: primary (1,0,0), secondary (0,1,0), glow (1,1,0), engine (0,0,1). Each connected engine island = one plume.
- Hardpoint markers with the `HardpointEmpty_<part>_<location>_<size>` meaning. Identity rotation fires forward.
- Hitbox per part: one convex shape per generated part, built from the part's parametric profile, not from the final mesh. The server's hitbox is authoritative. Client hitboxes are for prediction and effects only.
- Faction materials from `data/factions/<faction>.tres`.

## 8. Where it runs

- **Blender:** hand-model hero ships. Learn geometry nodes. Not shipped with the game.
- **Godot:** the kernel. Recommended to build it directly in Godot (`ArrayMesh` / `SurfaceTool`, GDScript), so there is no port later. Mesh generation in Godot is CPU only. Build once at system load, then cache. Cost not yet measured. The heavy 2D operations are native code. If the time per vertex in GDScript is too high, move only the measured hot loops to C#. That move needs a deviation, because `core_spec.md` allows C# only in `ProjectileManager`.
- **Do not use at runtime:** Godot CSG nodes (Manifold booleans, which hold the main thread), SDF meshing, straight-skeleton bevels. Manifold CSG is acceptable offline, for pre-cut module variants.
- **Test scene:** `test/ShipGenTest.tscn` shows seeds side by side. Final check: fly a generated ship in `test/ShipFactoryTest.tscn`.

## 9. Fit with the game

- **Multiplayer:** the server picks the genome from the seed and sends the genome; clients build from the genome and do not pick (§12 decision 4, as built: system-netcode.md §5.3 Generated ships).
- **Determinism:**
  - Use our own integer PRNG, seeded from (template id, seed, template version). Do not use `RandomNumberGenerator`: its docs say its stream can change between Godot versions. `StationGenerator.gd` has the same risk.
  - Use our own trig (a table or a polynomial). `sin`, `cos` and `pow` can differ in the last bit between macOS, Windows and Linux. `+ - × ÷ sqrt` are the same on all of them.
  - Round 2D inputs and 3D outputs to a fixed grid.
  - Test: hash the generated mesh on each platform and compare the hashes.
- **Stats first:** role and stats pick the genome. Hardpoints and engines sit in template slots, so gameplay values stay authored. Mass and hull points can scale with generated volume.
- **Stations:** the module grid layout already exists (`StationGenerator.gd`). The generator makes variants of each module mesh. Layout code does not change.
- **Rejected for this pipeline:** AI text-to-3D tools (Meshy, Hunyuan3D, TRELLIS.2). Offline only, not reliable for exact hard-surface parts, no colour codes or hardpoints. Concept art use only.

## 10. Open points

1. Variant range: variants must look new across systems, not only differ in numbers, and keep the faction style. Tier 1 needs enough discrete choices that two systems seldom share a silhouette.
2. Template format: `.tres` operation list, or GDScript per template with parameters in `.tres`?
3. Build cost and cache: measure on Luminary.
4. Volume to mass and hull points: formula and limits.
5. Risk: many numbers change but ships look the same ("10,000 bowls of oatmeal"). Parameters must change the silhouette.
6. Risk: generated ships are only as good as the template. Template edges must be crisp by default.
7. Which parts stay hand-made signature parts, per faction?
8. Can the server and clients use the same convex hull code and get the same result? Not verified for Godot.

## 11. Research summary (2026-12-09)

A research agent compared the options. Ranking:

1. Custom 2D-profile kernel plus hand-made signature parts per faction. **Chosen direction.**
2. The same kernel without signature parts, if art time is short.
3. Manifold CSG, offline only, for pre-cut module variants.
4. Houdini HDA through HEGo, offline only, if Houdini is already owned.
5. AI generators (TRELLIS.2, Hunyuan3D, Meshy, Rodin, Sloyd), for concept reference only. They make dense meshes with no parameters, and sharp edges come out rounded.
6. Rejected for runtime: SDF + dual contouring, straight-skeleton bevels, translated Geometry Nodes.

No open-source runtime generator makes crisp, faction-styled hard-surface ships. No maintained Godot 4 add-on does extrude with chamfer. We write both.

Unverified in the research: whether Godot's convex hull output is the same on all platforms; whether Sloyd allows custom generators; the speed of GDScript per-vertex loops.

## 12. Godot design (user decisions 2026-12-10)

| # | Decision |
|---|---|
| 1 | Every class of every faction becomes a generator template. `ShipFactory` gets one ship path: class template to parts tree. Until a class has a template, a stand-in "parts file" template loads its parts file. |
| 2 | Template files: `content/ships/<faction>/<class>/`, read by `ContentRegistry`. Numbers in a `ShipGenTemplate` `.tres` (constants, ranges, choices); rules in one GDScript builder per class; shared code in a kernel. |
| 3 | The `.tres` numbers are written from `zenith.py` by `assets/blender/shipgen/export_template.py`. Blender and Godot use the same numbers. |
| 4 | The server picks the genome from the variant seed (own hash + own PRNG, one stream per part), then sends the genome to clients. Clients do not pick. |
| 5 | Picks are uniform inside each range. Picked numbers are rounded to 0.01. A failed check re-rolls with the next sub-seed. |
| 6 | Weapon mounts: 1.5 m = medium, 1.0 m = small. No Sol weapons yet: mounts stay empty. |
| 7 | Build-time budget: up to 2 s extra pause at system load is fine; 15 s total is too much. The nose glow may move to C# if GDScript is too slow (deviation to log when it happens). |
| 8 | `Vector2` / `PackedVector2Array` are allowed in mesh-build space inside the generator (not world space). |
| 9 | Replaced by 10 (was: nose glow triangulation by conforming Delaunay). |
| 10 | (user 2026-12-11) The nose glow is drawn by the ship shader, not built as triangles. No raised lip. `NoseGlow.pattern()` turns the genome into line segments (position, glow half width, lip size per end); `ship_colorize.gdshader` colours the nose surface where the same distance field as `zenith.py` is below 0. The segments travel as shader parameters on a per-nose material. Blender (`zenith.py`) keeps its raised glow. |

Kernel operations as built (replace section 5 for Sol): superellipse shell sweep with a domed end (nose and engine), loft between cross-sections (halos), surface lookup by ray (thrusters, halo legs), flat outline to slab (block, weapon solid). No 2D outline booleans are needed.

Output names as built: `core_1-orb`, `appendage_1-nose`, `appendage_2-engine`, `appendage_3-thrusters`, `appendage_4-halos`, `structure_1-block`, `structure_2-weapon-faces`. Halos get one convex hitbox per side.

Axes: Blender (x, y, z) = Godot (x, z, -y). Blender +Y (nose) = Godot -Z (ship forward).


### 12.1 Build state (2026-12-10)

| Piece | File | State |
|---|---|---|
| Mesh writer (weld, angle normals, Blender to Godot axes) | `gameplay/shipgen/MeshWriter.gd` | Done |
| Shell sweep (nose, engine) | `ShellSweep.gd`, `NoseMath.gd` | Matches Blender |
| Nose glow | `NoseGlow.gd`, `ship_colorize.gdshader`, `FactionMaterial.for_mesh()` | Shader glow (decision 10), flat on the shell; at most 256 segments. `test/ShipGenGlowCheck.tscn`; visual `test/ShipGenTest.tscn` |
| Shell lookup (ray, nearest point) | `ShellLookup.gd` | Ray test has an edge margin (Blender's is watertight) |
| Zenith parts | `ZenithBuilder.gd` | All 7 parts match Blender on 17 dumps (`test/ShipGenCompareCheck.tscn`) |
| Seed to genome | `ShipGenRng.gd` (PCG32, FNV-1a), `ZenithGenome.gd` | Same genome in two processes; 16 tries, then the base ship |
| Entry, parts root, cache | `ShipGen.gd` | Metric `ShipGen.build` (main-thread builds only) |
| Thread build | `ShipGen.prewarm()`, called by `ContentRegistry` after its scan | Worker: genome, parts, mesh arrays (`MeshWriter.arrays`). Main thread: nodes, `ArrayMesh`, shapes. `scene()` waits for a running task; not prewarmed = main-thread build. `Mutex` on the cache. `test/ShipGenThreadCheck.tscn` |
| Genome over the network (decision 4) | `ShipGen.genome()`, `scene_from_genome()`, `prewarm_genome()`; `Ship.genome`; `client_spawn` field `genome`; `Session.client_genomes` | Built 2026-12-11 (system-netcode.md §5.3 Generated ships). `test/ShipGenNetCheck.tscn` |
| Game hook | `ShipFactory._parts_root()` (`assets.template`), `ContentRegistry` faction folders | `test/ShipGenSpawnCheck.tscn` passes, Axum path kept |

Builder contract (every class builder script): static `pick(tpl, seed, attempt)`, `hero_genome(tpl)`,
`build_parts(p)` (`{}` when a check fails), `hardpoints(p)`, and constants `HITBOX`, `HARDPOINT_PART`.

Open: seed from (galaxy, system, faction, class, version) instead of the variant seed (`variant_seed()` exists, not used; a genome not in the join list builds on the client main thread), build time
(on a worker thread since startup prewarm), Axum stand-in template.
