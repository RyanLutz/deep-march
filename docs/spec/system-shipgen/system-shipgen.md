# System Spec — Parametric Ship and Station Generator

**User 2026-12-14: Blender only makes the part assets and places the turrets. Godot kitbashes each ship from a seed when a system loads ("Kit assembly in the game", at the end).** Sections 1 to 11, the idea that Godot builds the meshes itself (branch `feat/shipgen`), are replaced for ships and kept as history. Nobody builds from them.

## 1. Purpose

Generate unique ships and stations when a system loads. Each faction has hand-written templates. A template holds the faction's style rules. A seed picks 10 to 30 parameter values inside the template's ranges. The generator then builds the mesh from those values.

The goal: thousands of modelling decisions become tens of parameters.

Terms:

- **Class:** named and authored by hand, per faction (example: Sol "Luminary"). Holds a template ship and the parameter ranges the generator uses.
- **Variant:** the ship the generator builds from one class for one system. Unique per system. Same meaning as `system-ship.md` §1, but generated from class parameters instead of a combination of parts. If this test is accepted, update `system-ship.md` §1.

Out of scope here: fleet mix, identification, capture, codex. Those are in `docs/spec/system-ship/system-faction_fleets.md` and `docs/spec/system-sensors/system-ship_identification.md` on `feat/sol-faction`.

**Test scope:** one class of one faction, Sol "Luminary". Ships only. Stations come after the ship test passes.

## 2. Decisions (user, 2026-12-09)

| # | Decision |
|---|---|
| 1 | Build and test on branch `feat/shipgen`, inside this repo. No separate Godot project. |
| 2 | Zenith (`content/ships/sol/zenith/`) is not the prototype. Its edges are soft and its shapes are guesses. |
| 3 | Use the geometry nodes concept for variation (section 6). The user is still learning geometry nodes. |
| 4 | Each variant is unique per system. Variant seed = (galaxy seed, system id, faction, class id). Ships of one variant look the same, apart from small Tier 3 variation. |
| 5 | Scope: if the test is viable, this is how all ships and stations of all factions are built. Sol is only the test faction. |
| 6 | This is a viability test. It must not break the current game: no changes to existing systems or content until the user accepts the result. |
| 7 | Classes are named and authored by hand, per faction. Each class has a template ship and the parameters the generator uses. New classes are not generated. |
| 8 | Variants do not need to show class or role by shape. Radar, icons and hover text show the class. Only a ship scan shows the variant. The limit on variant range is faction style, not identification. |
| 9 | This branch tests variant generation only, with one class: Sol "Luminary". |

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
- Hardpoint markers with the `HardpointEmpty_<part>_<location>_<size>` meaning. `<size>` is a size name of the OMF scale (`system-weapon_data.md`, "Hardpoint sizes"). Identity rotation fires forward.
- Hitbox per part: one convex shape per generated part, built from the part's parametric profile, not from the final mesh. The server's hitbox is authoritative. Client hitboxes are for prediction and effects only.
- Faction materials from `data/factions/<faction>.tres`.

## 8. Where it runs

- **Blender:** hand-model hero ships. Learn geometry nodes. Not shipped with the game.
- **Godot:** the kernel. Recommended to build it directly in Godot (`ArrayMesh` / `SurfaceTool`, GDScript), so there is no port later. Mesh generation in Godot is CPU only. Build once at system load, then cache. Cost not yet measured. The heavy 2D operations are native code. If the time per vertex in GDScript is too high, move only the measured hot loops to C#. That move needs a deviation, because `core_spec.md` allows C# only in `ProjectileManager`.
- **Do not use at runtime:** Godot CSG nodes (Manifold booleans, which hold the main thread), SDF meshing, straight-skeleton bevels. Manifold CSG is acceptable offline, for pre-cut module variants.
- **Test scene:** `test/ShipGenTest.tscn` shows seeds side by side. Final check: fly a generated ship in `test/ShipFactoryTest.tscn`.

## 9. Fit with the game

- **Multiplayer:** server sends template id + seed. Each client builds the same mesh. Same pattern as `StationGenerator.gd`.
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

## General part-kit method (user 2026-12-16)

One general method serves every faction. A faction adds only a style file (`assets/blender/shipgen/factions/<faction>.md`). The skill `shipbuilding` holds the method. Shared code is `partkit.py`; `kit_template.py` is the skeleton for a new kit.

- **Split.** The agent proposes 4 to 7 part types from the ship concept. The user approves. Part names are free; there are no fixed types (nose, engine and halo were Sol's).
- **Variants.** 4 unique variants per part, labelled by id and name, in a grey 2 x 2 sheet. The user picks by id or asks for a re-roll. A random sheet of 16 to 30 is still allowed.
- **Part contract.** +Y forward, +Z up, 1 unit = 1 m. A joining hull part has a flat joint face (`partkit.collar`); a side part has a round attach flange. Hardpoint mounts are empty sockets. Nozzles are empty openings. Parts are never scaled. Each part has a hull and its mount empties.
- **Join empties (user 2026-12-16).** Parts are joined by empties named `Mount_<place>` on the joint face or flange centre, as in "Kit assembly in the game". A Blender script never places a part on another part by an offset.
- **Preview in Godot (user 2026-12-16).** Blender never assembles a ship. Sample ships are built by `ShipFactory` from the kit file (`kit:<ids>`) in a test scene and compared with the concept image. A Blender picture of parts side by side is only a part check.
- **Scripts.** Blender-side tools only. The game reads their output: parts, mounts, picks JSON. The Sol and Iron Accord scripts below are examples of the method, not rules.
- **Pirate Skiff kit** (first kit made with this method): 4 parts (core, prow, pod, outrigger), 4 variants each. Style in `factions/pirate.md`.

## Hull with plots (user 2026-12-28)

A second form of the part-kit method, for any class of any faction. It uses the kit assembly and the loadout system; it adds no second system. **Status: the civic shuttle uses it. The models come from `assets/blender/shipgen/hulltest/`.**

- **Hull first.** The class hull is one large shape that is complete without its parts. It has plots: places for parts. There are no plot size classes. Parts belong to one class; factions share only the look. Some hulls are not mirrored.
- **No seam matching.** A part plugs into a plot. It has no plate under it. Its foot is its own base extruded into the hull. A part in a hole forms out from the outline of the hole.
- **Plots.** Each plot is a mount empty on the hull, `Mount_<place>__<hull id>`. The part has `Mount_hull__<part id>`. The join only moves the part.
- **Roles first.** The user approves one role for each variant of a position before the part is designed.
- **Fixed mounts** face outward in the play plane, never up or down. Each is a flat square of the weapon base size (`system-weapon_data.md` "Hardpoint sizes").
- **Turrets** are on top and are part of their part, as in "Turrets (user 2026-12-14)". Not tested with plots.
- **Method:** skill `shipbuilding`.

## Flat vertex style (user 2026-12-18)

All new ship kits use one simple surface style: **vertex colours only, smooth shading with sharp edges marked** (the user replaced flat shading, 2026-12-24). This replaces the baked-image approach for kits made from now on.

- **No normal maps, no baked detail, no UV unwrapping.** A part carries no UV layer and no texture. Godot's import ignores tangents and UVs for these parts.
- **Colour:** each face takes one of the four codes (primary, secondary, glow, engine; section 7). Detail is colour and real geometry, for example a recessed panel, a vent, a window strip or a raised plate, all cut out of the part's own surface.
- **Edges:** sharp edges are the only edge mark that reaches Godot (as split normals). Seam, crease and bevel weight are not used. Crease and bevel work only through modifiers, which the skill does not use.
- **One mesh per part where it makes sense.** Details are insets and extrusions of the part's own faces, not separate pieces laid on top. A part may be several meshes when it must move (a turret) or when joining the pieces makes no sense.
- **Polygon budget:** set per faction in `factions/<faction>.md`. There is no global outline-only rule. A part is as many triangles as its detail needs and no more. Report the triangle count of each part when a kit is built.
- **Tools:** hand modelling in Blender (the user's open file, through the Blender MCP) and scripts (`partkit.py`, `Shell`) are both allowed. A script pays off when a part has variants or must be mirrored. A hand-modelled part needs a `Color` layer with the four codes, `Mount_` empties, and the hardpoint empties of the part contract.
- **Sections below that use baked images** (Baked nose detail, Polygon budget (2026-12-11), Core sun rays, Engine motifs, Iron Accord rivets, `kit.detail_normals`) describe the existing Sol and Accord ships. They stay until those ships are reworked, and no new kit copies them.

## Kitbash attach points (user 2026-12-11, branch `feat/blender-ships`)

Parts share one origin, as on the Axum ships. Halos are the exception, because engine sides differ in width and shape.

- Each engine module carries six halo empties, children of the engine mesh: `AttachEmpty_halo_<r|l>_<mount>_<engine id>`, for the mounts `forward` (y = -1), `middle` (y = -2.5) and `back` (y = -4). Each sits on the outer surface of the engine side at z = 0 (the body, in the notch on a forked engine). No rotation. A halo part picks the empty named by its own `mount`.
- A halo part has its origin at the base of its leg. Left and right halos are separate meshes.
- Halo parts are built (`assets/blender/shipgen/kit_halos.py`, `kit/<faction>/kit_halos.blend`): `halo_L_<id>` and `halo_R_<id>`, origin at the attach point, arch centre `HALO_STANDOFF` (1 m) outward from it, the leg sunk `HALO_LEG_SINK` deeper (hidden in the engine). A part carries `mount_y` (forward -1, middle -2.5, back -4): where its empty sits on the engine. The factory places a halo on the empty that has its mount. Not built yet: placing halos in `ShipFactory`.
- The 1 m is measured from the engine body at z = 0, level with the core, not from lobe tips. On a forked engine (C, D) the arch tucks into the notch between the lobes. On A and B nothing changes.

## Kit hardpoints and hulls (user 2026-12-12, branch `feat/blender-ships`)

- Weapon hardpoints: the engine carries one empty per mount, mirrored left and right, at the face (y = `WALL_FRONT`) on the mount centre. No rotation: the muzzle faces the nose. Name `HardpointEmpty_engine_hp_<r|l><n>_<OMF120|OMF200>@<engine id>`; mount size up to 1.0 m is `OMF120`, larger is `OMF200` (2026-12-29; older kit files say `small` / `medium`). Blender object names are global, so the kit adds `@<engine id>`. The script that builds a ship's `parts.blend` removes it, which gives the hardpoint id `engine_hp_<r|l><n>`.
- **Replaced 2026-12-16 (system-ship.md "Collision Shapes"): Godot builds the collision and ignores these hulls.** Was: every kit nose, engine and halo has a top-level `<part>-hitbox-convcolonly`. It is the convex hull of the vertex farthest out in each of 96 directions (`kit_hulls.py`): at most 96 points. Engines 50 to 61 points, noses 43 to 56, halos 10 to 16 (a halo is flat, so its hull is a thin plate). The hull can be up to 0.44 m inside the shell. The core has no hull in the kit yet.
- Replaced 2026-12-14 by "Kit assembly in the game". Was: ship folder `<ship_folder>/<faction_name-ship_variant_name>/parts.blend` holds only the picked parts, copied from the kit by `assets/blender/shipgen/build_parts.py`. It runs by hand, never in the game: `Blender -b --factory-startup --python build_parts.py -- <ship folder>`. The folder holds `recipe.json` (`{"nose": "07", "engine": "C01", "halo": "F20", "core": true}`). Output: nose, engine, left and right halo and core, each with its hull. The halos are already moved onto the engine's empty for their mount, so the halo empties are removed and `ShipFactory` places nothing. The nose images `nose_<id>_normal.png` and `nose_<id>_glow.png` are copied beside `parts.blend`.

## Kit ships in Godot (2026-12-12)

First kit ship: class `content/ships/zenith/` (`ship.tres`, stats copied from the patrol corvette, placeholders), variant `zenith_sol_c01`, (nose 07, engine C01, halo F20, core; since 2026-12-14 a fixed kit id). Checked with `test/KitShipTest.tscn`: parts load with vertex colours and tangents, five hulls become `CollisionShape3D_<category>`, the four hardpoints are found (type from `hardpoint_types`, muzzle faces -Z), five engine points are found from the engine glow. Baked images and the shader: see system-ship.md "Variant parts file and baked detail images". Not done: colour scheme for Sol, balance values, a rule for which parts go together.

## Engine front face (user 2026-12-11, branch `feat/blender-ships`)

- The engine shell keeps its lip: the curved cut-out stays `SHELL_GAP` clear of the core. The shell never touches the core.
- Inside the shell, as part of the engine mesh, a sub shape carries a flat face at y = `WALL_FRONT` (the core centre). Weapons mount on it.
- The sub shape sits just under the shell skin (half the wall thickness down), fills the cut-out and passes through the core, with no hole for it. It reaches `FACE_DEPTH` back, under the skin.
- Nothing hidden is built: no shell inner wall behind the face, no back end on the sub shape.
- The separate weapon solid (`structure_2-weapon-faces`) is removed.

## Nose infill (user 2026-12-11)

The nose gets the same sub shape as the engine: a flat face at the core centre, facing aft, in a shape just under the shell. The nose lip and its flare do not change and stay clear of the core. Only the sub shape passes through the core. It never reaches further than `BODY_LENGTH`, where the point starts. The nose has no inside wall forward of the face.

## Baked nose detail (user 2026-12-11, test)

*Superseded for new kits by "Flat vertex style" (2026-12-18). Kept for the existing ships.*

The game nose is the plain shell with two images, instead of the decoration geometry. `assets/blender/shipgen/bake_nose.py` bakes the decorated nose (source only, never shown in the game) onto the plain shell: a tangent-space normal map and a glow mask. More detail maps may follow. The game shader does not read them yet.

## Polygon budget (user 2026-12-11)

*Superseded for new kits by "Flat vertex style" (2026-12-18). Kept for the existing ships.*

Detail lives in baked images, so meshes only hold the outline: nose 32 points around (`NOSE_AROUND`), engine 40 (`ENGINE_AROUND`, forked 64 `ARM_AROUND`), 10 cuts on the engine rear (`ENGINE_DOME_ROWS`), 2 in a flare, 16 on a halo arc, 6 points around a halo blade. Only the faces marked `outside` get room on the nose image.

## Bar thrusters are flat across (user 2026-12-11)

Along its length a bar bends around the body. Across its width it is straight from one side to the other, with no bulge in the middle: the glow has cuts across the bar only, none along it. At each point along the bar the straight cross line moves back until it clears the shell. Circles are unchanged.

## Lobe edge loops (user 2026-12-11)

The curve on the outside of each engine lobe has 2 more lengthwise edge loops than the rest of the shell spacing gives: one above the lobe tip and one below it, each at the sharpest bend on that side. A plain engine has 2 lobes (left and right sides). A forked engine has one lobe per arm on each side. The nose is unchanged.

## Thrusters are welded into the engine (user 2026-12-11)

Thrusters are part of the engine mesh. There is no separate thruster object, and this replaces the earlier "laid over the shell, no cutting" rule. No booleans and no remesh.

- A thruster is its glow, wall and flat rim. It has no slope of its own.
- The shell faces within `THRUSTER_BLEND` of any rim are removed. Thrusters close together share one hole.
- The hole is filled with triangles from the hole edge to every rim. The surface rises smoothly from the body to the rim height over `THRUSTER_BLEND`.
- The result has no gap: every edge of the joint joins two faces.

## Core sun rays (user 2026-12-11, first pass)

*Superseded for new kits by "Flat vertex style" (2026-12-18). Kept for the existing ships.*

The exposed parts of the core carry a sun-ray relief, baked into a tangent-space normal map (`bake/core_normal.png`, 1024 x 512) for the core's own UV sphere (u = longitude, v = latitude, nose at u = 0.75).
- Rays are wedges along lines of longitude. They fan from the top pole and from the bottom pole and point at the equator.
- Long and short rays alternate (`RAYS` = 24 per pole). The bottom set sits one ray over, so the tips interlock at the equator. The pattern is mirrored left/right and front/back.
- The relief is made in `core_rays.py` from a height field (no high-poly bake). The covered parts of the core are baked too, because it costs nothing.

## Engine motifs (user 2026-12-12)

*Superseded for new kits by "Flat vertex style" (2026-12-18). Kept for the existing ships.*

The engine carries an art deco relief in a normal map. There are six shared 512 x 512 maps, one per mix. Each kit engine has one mix (`motif` in `engine_params.json`).

| Mix | Centre | Side lobes |
|---|---|---|
| 1 | Ziggurat steps | Fluting |
| 2 | Ziggurat steps | Portholes and bands |
| 3 | Diamond chain | Fluting |
| 4 | Nested arches | Fluting |
| 5 | Scallop scales | Portholes and bands |
| 6 | Nested arches | Diamond chain |

- All engines use one UV layout, a view from above: x -5.5 .. 5.5, y -11.5 .. 1.5. So any map fits any engine. Only faces that point mostly up show the motif. All other faces get a flat corner of the map.
- `build_parts.py` writes the engine's map into `kit.detail_normals` in `ship.tres`, keyed by engine part.
- `kit_motifs.py` makes the maps from height fields, in `content/ships/zenith/shared/`.

## Luminary kit (user 2026-12-13 and 2026-12-14)

A light, fast Sol ship: front crescent, 2 m core, rear engine, rear halo. All four parts share the ship origin.

- **Front crescent** (`crescents.py`, `kit_crescents.py`): 12 picks. 0.1 m gap to the core, two small or one medium weapon cut, glow lines that end in points, baked normal and glow maps. A05 is 10 m wide with a 5.4 m nose (`RESIZE`). The back face is built of strips.
- **Rear engine** (`caps_rear.py`, `thrusters_rear.py`, `weld_rear.py`, `kit_engines_rear.py`): 19 picks, one mesh each. Round caps take rings and circles, long caps take bars and circles. The game mesh is coarse with a simple flare at each nozzle; a fine mesh is baked into `engine_<id>_normal.png`.
- **Rear halo** (`halos_rear.py`, `halos_melt.py`, `kit_halos_rear.py`): 6 picks. Spikes melt into the arch with 0.4 m round inside corners; tips and outer edge stay sharp. Each halo clears every engine by at least 0.1 m.
- **Ship**: class `content/ships/luminary`, recipe keys `crescent`, `engine_rear`, `halo_rear`, `core_radius`.
- Known faults: 1.5d is ragged where its three flares meet; 2.1e and 4.1c have tiny holes. Stats are first guesses. Not flight-tested.

## Iron Accord kit (user 2026-12-14)

One frigate class (`content/ships/accord_frigate`; the name is a placeholder). Flat bevelled armour blocks. A ship is one prow, one spine, one aft engine block and a pair of side pods. Every picked part fits every other part.

| Part | Picks | Script |
|---|---|---|
| Prow | A01, B03, C01, D04 | `accord_prows.py` |
| Spine | A01, B04, C01, D03 | `accord_spines.py` |
| Aft engine block | A01, B01, C03, D02 | `accord_engines.py` |
| Side pod (mirrored pair) | A01, A04, B02, B04, C01, C04, D01, D03 | `accord_pods.py` |

- **Joint (changed, user 2026-12-14: narrow joints made the ship look like an insect):** prow, spine and engine block butt together, with no neck. Each part is at full width at its joint face, and each spine end slopes at 45 degrees to the joint section of its neighbour, so there is no shelf. A collar (`JOINT`: 3.2 x 1.7 m) sits inside the two parts. A nacelle pylon is as high and long as the pod body allows.
- **No weapons are modelled.** Each octagon seat is a hardpoint: up to 1.25 m `small` (1.0 m seat), else `medium` (1.5 m seat). The empty sits on top of the seat, forward = nose.
- **Kit file** as for the Sol kits ("Kit assembly in the game"). `recipe.json` holds the turrets per part.
- **Size (user 2026-12-14: the ship was too small, the turret too big for its seat):** the kit scales every hull part by `SCALE = 1.5`; the seats are 1.5 m (`small`) and 2.25 m (`medium`), a ship is about 24 m long. Weapons are never scaled.
- The ship's box centre is the origin. A part is a set of overlapping solids, not one welded shell.
- **Heavy iron dressing (user 2026-12-14, `accord_iron.py`):** every prow has a domed bridge (a spire on A and C). Only the A block and B hammer prows have ram teeth. Every spine has two banded boiler pipes and riveted side belts, every engine block a periscope (no exhaust stacks), every pod three iron bands.
- **Rivets are not geometry.** One shared normal map `content/ships/accord_frigate/shared/rivets_normal.png` (written by the build) holds a rivet strip and a rivet ring. Parts have UVs: rivet faces map onto them, all other faces onto a flat area. Each variant names the map in `detail_normals` for every category.
- Colour codes: hull primary; armour plates, sockets and vents secondary; view slits glow; nozzle throats engine.
- Stats are first guesses.

## Turrets (user 2026-12-14)

- Turrets are built into the hull parts: the class `kit.blend` holds `turret_<name>` mesh objects, each a child of its hull part, with its `HardpointEmpty_<turret name>_hp_<n>_<size>` empties as children. The game turns the turret node (system-ship.md §5 Turret Nodes, system-weapons_and_projectiles.md §5 Built-in Turrets).
- The turret models are a kit per faction (like prows). The kit recipe picks the turret model for each seat of each part. Turrets of one model share one mesh (linked copies).
- The model sets how many hardpoints a turret carries (its empties) and their size.
- **Iron Accord turret kit (user 2026-12-14):** drum turrets (`accord_turrets.py`): A03 (2 small), B03 (1 medium), C03 (2 medium), D03 (3 small), E03 (1 small hardpoint, user 2026-12-14). The recipe entry of a part names a model for every seat (`turrets`, front seat first, then port) and may override the table below (`aim`: `[facing, arc]` per seat). **A turret is never scaled (user 2026-12-14):** the seat is built to the turret, as a riveted barbette of its width, and the hull part changes if the turret does not fit. The entry `raise` (metres per seat) makes a taller barbette, so a rear or inner turret fires over its neighbour. A turret replaces the seat's empty and adds a riveted ring under it.
- **Arcs (user 2026-12-14, first values):** the kit sets each turret's rest facing (`ARCS` in `accord_kit.py`); the class `turret_arcs` holds the same arc widths.

| Turret place | Faces | Arc | Type |
|---|---|---|---|
| Spine | ahead | 360° | `full_turret` |
| Prow, centre line | ahead | 270° | `partial_turret` |
| Prow or pod, off the centre line | 60° outward | 180° | `partial_turret` |
| Engine block | aft | 240° | `partial_turret` |

## Kit assembly in the game (user 2026-12-14)

**Blender makes the parts and places the turrets on them. Godot builds each ship from a seed when a system loads.** Built for Zenith, Luminary and the Iron Accord frigate. No ship is pre-built.

- A variant is one pick per kit slot (`system-ship.md` §1). The seed is (galaxy seed, system id, faction, class id). Every combination is allowed.
- **Kit file.** `content/ships/<class>/kit.blend` holds each part once, with its hardpoint empties, turrets and mount empties. `build_parts.py <class folder>` reads `recipe.json` beside it and writes `kit.blend`, the detail images and the kit data in `ship.tres`. Sol classes hold every part of `kit/sol/`; the Accord frigate holds its picks.

| Class | Slots | Mounts (empties named `<mount>__<part>`) |
|---|---|---|
| Zenith | nose, engine, halo pair; fixed core | engine `Mount_halo_<l,r>_<forward,middle,back>`; halo `Mount_hull_<its mount>`. Nose, engine and core share the ship origin |
| Luminary | crescent, engine, halo pair; fixed core | none: all parts share the ship origin |
| Accord frigate | prow, spine, engine block, pod pair | spine `Mount_fore`, `Mount_aft`, `Mount_pod_l`, `Mount_pod_r`; prow `Mount_aft`; engine `Mount_fore`; pod `Mount_hull` |

- **Class data** (`ShipDefinition.kit`): `parts_file`, `slots` (`parts` per category as `name_%s`, and `ids`), `fixed`, `joins` (`[category, parent, parent mount, own mount]`), `centre`, `detail_normals` per part. A named variant in `variants` is a fixed `kit_id`.
- **Assembly** (`ShipFactory`): every part starts at the ship origin. Each join moves a part so that its mount meets the parent's. A suffix on the part's mount name (`Mount_hull_back`) picks the parent mount with the same suffix. `centre` centres the ship on its length. Collision hulls move with their parts.
- **Variant id.** `kit:<id>-<id>-<id>…` in slot order holds the whole ship, so server, clients and saves build the same ship. Spawning a kit class with variant id `kit` resolves it from the seed of the location's system.
- **Hardpoint names** in a kit file end in `__<part>`; the factory drops the suffix.
- **Accord joint.** Every spine end, prow aft face and engine front face has one standard section (`JOINT_SECTION`), reached with 45 degree slopes.
- **Accord turrets** are part of their part: model, facing, arc and raise travel with it. A turret is never scaled; the seat is a barbette of its width. A part without a recipe entry gets E03 on small seats and B03 on medium seats.
- **Not checked:** turrets of parts that never met on a hand-picked ship can overlap; a Sol halo can hang free past a short engine.

### Civic Transit Union classes (user, 2026-12-24)

Rules: a class is a hull size with its own set of part slots. Every class has a hull and an engine; the other slots differ per class (pairs at the fore sides, pairs at the aft sides, sponsons, an interchangeable bridge on top, an upper and a lower hull, a dorsal module). The shape letter is one role on every part of the class. Mount count, size and type follow the role. Plan by Claude; the user reviews the look.

Runabout (`civic_shuttle`) keeps cab, hull, engine, wings and nacelles.

**Roadster** (`civic_roadster`, fighter, small core, 12 to 14 m). A patrol, B interceptor, C enforcer.

| Slot (kit order) | Place | A | B | C |
|---|---|---|---|---|
| `hull` | fuselage with its own nose and canopy | coupe, wrap visor; no mount | needle nose, slim fastback; 1 medium fixed spinal gun in the nose | broad ram nose, targa bar; no mount |
| `engine` | aft centre | twin round | one big oval | four in a row |
| `flank_l/r` | fore sides, beside the cockpit | intake cheeks; 1 small gimbal each | long thin strakes; none | heavy gun cheeks; 1 medium fixed each |
| `tail_l/r` | aft sides | swept wings with raised tips; none | booster booms that pass the engine; none | short thick wings; 1 small fixed each |
| `spine` | top, behind the canopy | police light bar; 1 small full turret | dorsal intake and fin; none | gun hump; 1 medium partial turret (120) |

**Grand Tourer** (`civic_grand_tourer`, corvette, medium core, 26 to 30 m). A patrol, B courier, C service. A two-layer ship with a split bow.

| Slot | Place | A | B | C |
|---|---|---|---|---|
| `hull` | lower hull: keel, short bow, engine seat | knife keel | smooth boat keel | broad flat work barge |
| `deck` | upper hull on the lower one: canopy, roof, secondary colour | low canopy, raised gun ring aft; 1 medium full turret | long glazed fastback; 1 small full turret aft | short bridge fore, open work deck with a crane arm; 1 small full turret |
| `engine` | aft centre | two angular | one wide slot | three, the middle one larger |
| `prong_l/r` | fore sides, reach past the bow | gun prongs; 1 medium fixed each | slim aero prongs; 1 small gimbal each | claw forks that hold a gate part; none |
| `quarter_l/r` | aft sides | finned armed quarters; 1 small partial turret each | long smooth cargo nacelles; none | utility pods with a dish and a tank; none |

**Sovereign** (`civic_sovereign`, frigate, large core, 40 to 46 m). A cruise, B luxury, C heavy escort. A superyacht with stacked decks.

| Slot | Place | A | B | C |
|---|---|---|---|---|
| `hull` | main hull with its bow | yacht bow, one long window line; 1 medium full turret on the foredeck | round glass bow of at most 14 panes; none | armoured wedge bow; 2 medium fixed |
| `bridge` | on top, forward; interchangeable | low wing bridge, wider than the deck; none | glass bubble; none | raised armoured bridge; 1 small full turret |
| `promenade` | upper hull behind the bridge | two stepped decks; 1 small full turret aft | open sun deck with a pool well and a curved lounge; none | gun deck; 1 large full turret |
| `engine` | aft centre | two large | four small in a curved stern | one large, two small, belted |
| `gallery_l/r` | sponsons amidships | launch boats on davits; none | broad glazed wing suites; 1 small gimbal each | gun sponsons; 1 medium partial turret each |
| `fantail_l/r` | aft sides | swept vanes; 1 small partial turret each | tall sail-like fins; none | drive blocks with armour; 1 small partial turret each |

**Atlas** (`civic_atlas`, frigate, large core, 36 to 42 m). A freighter, B tug, C express. A road train: a cab, a spine and loads.

| Slot | Place | A | B | C |
|---|---|---|---|---|
| `hull` | thin spine with four load seats and a roof seat | box beam | short thick beam | slim tube with a waist |
| `cab` | fore; a tractor unit, wider than the spine | B-29 glass nose, at most 14 panes; none | flat wheelhouse with a push bumper; 1 small gimbal | long bullet; none |
| `engine` | aft centre | two large | four in a square | one long bell and two jets |
| `forehold_l/r` | fore load pair | square containers; none | folded tow arms with grapples; 1 medium fixed (cutter) each | slim tanks; none |
| `afthold_l/r` | aft load pair | long containers; 1 small partial turret each, facing aft | big swivel drive pods; none | slim tanks with fins; 1 small partial turret each, facing aft |
| `rig` | on top, amidships | gantry crane over the loads; 1 medium full turret | winch house and mast; 1 small full turret | crew deck; 1 medium partial turret facing aft |

- **Mount ids.** `<slot category>_<fixed, gimbal, partial or full>` plus `_<n>` when a part has two. The same id is used on every shape and tier, so a part swap keeps the weapon when the new part has that mount. The type belongs to the id, the size to the part.
- **Tiers.** Tier 1 is the plain shape. Tier 2 adds one feature of the role (windows, a fin, a hatch). Tier 3 adds one more, and its main gun mount is one size larger. The limit is the core size: small core medium, other cores large. A tier 3 turret keeps a low profile.
- **Default weapons.** `default_loadout` names a weapon for every mount id of the class; mounts a ship does not have are dropped (`ShipFactory.resolve_loadout`).
- **Check.** `test/KitClassCheck.tscn` (`-- --class <id>`).

### Pirate capital ships (user, 2026-12-26)

First pirate builds: the largest ship of each clan, to judge the look in the Ship Viewer. One shape and one tier
(A01) per slot; more shapes and tiers come after the user's review. Same kit method, mesh technique and mount rules
as the civic classes. 75 to 90 m long, at most 12,000 triangles, large core (`core_civic_large` until the pirates
have cores). Reference pictures: `docs/ideas/faction-pirate-*-classes.*`, the largest ship of each sheet.

| Class id | Faction id | Name | Slots (kit order) |
|---|---|---|---|
| `corsair_manowar` | `corsair_fleet` | Man-o'-War | hull, sterncastle, engine, sail pair, broadside bay pair |
| `steppe_kagan` | `steppe_horde` | Kagan | hull, citadel, engine, bow horn pair, flank pod pair |
| `maelstrom_blackwall` | `maelstrom_syndicate` | Blackwall | hull, tower, engine, pier pair |
| `draugr_jormungandr` | `draugr_raiders` | Jormungandr | hull, hammer prow, citadel, engine |
| `rust_doomsday` | `rust_warlords` | Doomsday | hull, plow, citadel, crane, engine |

### Turrets and gun mounts (2026-12-26)

- Each capital ship has its own turret bodies per mount size, in the clan style, and a visible gun port on every fixed mount.
- A turret with two guns has two hardpoints of the same type; the second id ends in `_b`.
- Turret arcs are cut where a full circle would hit the ship.
- Capital ships arm `autocannon_large`, `autocannon_medium` and `autocannon_light` (first-draft stats;
  medium and large are the small model scaled 1.6 and 2.4 times, `assets/blender/shipgen/make_cannons.py`).

**Steppe Horde fleet (2026-12-26).** Scout, Outrider, Vanguard, Horde, Warlord, Khanate and Kagan are kit classes (`pirate_steppe_*.py`), one version per part.

**Draugr fleet (2026-12-26).** Thrall, Skirmisher, Longship, Berserker, Jarl, Drakkar and Jormungandr are kit classes (`pirate_draugr_*.py`), one version per part.
