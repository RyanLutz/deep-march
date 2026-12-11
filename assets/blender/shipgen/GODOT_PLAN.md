# Plan: Zenith ship generator in Godot

Status: plan only, 2026-12-10. No game code until the user approves.
Source of truth: `zenith.py`. Where the spec disagrees, the script wins (section 9).

Godot APIs checked in the 4.7 docs (Context7): `Geometry2D.triangulate_delaunay`,
`triangulate_polygon`, `offset_polygon`, `merge_polygons`, `SurfaceTool.set_smooth_group` /
`generate_normals`, `ArrayMesh.add_surface_from_arrays`, `Mesh.create_convex_shape`,
`Geometry3D.ray_intersects_triangle`, `RandomNumberGenerator.seed`.

## 1. Summary

- Almost all of `zenith.py` is plain point math. It ports to GDScript line for line.
- Five Blender tools need a replacement: constrained triangulation (nose glow), KD tree
  (glow field), BVH ray cast (thrusters, halo legs), `remove_doubles`, and
  "sharp by angle" normals.
- The largest risk is the nose glow: its triangulation and its build time in GDScript. It
  is step 1.
- Recommended glow fix: conforming Delaunay with the native `triangulate_delaunay` (section 3).
- New code only. Nothing in the game changes until the user accepts the result.

## 2. Mesh build per part

Axes: Blender (x, y, z) becomes Godot (x, z, -y). The nose (+Y in Blender) then points to
-Z, which is ship forward. Godot front faces wind clockwise, so every face list is reversed.

All parts go through one mesh writer (new). It takes faces (n-gons), a colour code per
face and a hard flag per edge. It splits n-gons into triangles, splits vertices where the
code or a hard edge changes, computes normals, and writes an `ArrayMesh`
(`add_surface_from_arrays`, with `ARRAY_COLOR`).

| Part | Godot API | Ports line for line | Must change |
|---|---|---|---|
| Core (`core_1-orb`) | `SphereMesh.get_mesh_arrays()`, add colour array | Radius, segments | Godot ring count means a different thing from Blender's. Match the counts by hand. No point compare (a sphere is a sphere). |
| Nose shell (`appendage_1-nose`) + `flare` | Mesh writer | `point_shape`, `meridian`, `section`, `shell_end`, `nose_shell`, `flare` | Globals become a parameter object. `remove_doubles` becomes a weld by snapped position. `recalc_face_normals` is not needed: the winding is known; a check confirms it. `set_sharp_from_angle(35°)` becomes our own angle split (about 40 lines, shared by all parts). |
| Engine shell (`appendage_2-engine`) | Same code as the nose | `engine_shell`, `arm_field`, `arm_outline`, `arm_ring`, `filled_ring`, `plain_ring`, `engine_width` | The `globals()` swap becomes a second parameter object. The final rotation matrix becomes an axis swap. `assert` becomes a check that fails the build (section 4, re-roll). |
| Weapon solid (`structure_2-weapon-faces`), block (`structure_1-block`) | Mesh writer; caps with `triangulate_polygon` | `weapon_faces`, `flat_walls`, `engine_block` | Caps are n-gons in Blender. Godot needs triangles. The caps are simple outlines, so `triangulate_polygon` is enough. |
| Thrusters (`appendage_3-thrusters`) | Mesh writer | `_ends`, `thrusters_fit`, `random_thrusters`, `thrusters` | `shell_y` uses a BVH. Replace it with a grid of the shell's rear triangles, seen from behind, and `Geometry3D.ray_intersects_triangle` on the triangles of one cell. Same hit as the BVH. A brute force search over all triangles is too slow (about 3,000 lookups × 3,000 triangles). |
| Ray halos (`appendage_4-halos`) | Mesh writer | `halo_arch`, `halo_legs`, `halo_y`, `halo_tips`, `halos`, `loft` | `foot` casts 6 rays only: brute force `ray_intersects_triangle` is fine. |
| Nose glow (on the nose mesh) | Mesh writer + section 3 | `shapes`, `circle_y`, `dot_max`, `contours`, `resample`, `stand`, the field formula | `delaunay_2d_cdt` (section 3). `KDTree` becomes a bucket grid of the skeleton points. The field only matters up to `LIP[-1]` past each shape, so cells far from every shape get 99 at once. NumPy arrays become `PackedFloat32Array`. |

Order rule: GDScript dictionaries keep insertion order, like Python. The contour loops come
out in the same order only if the cell scan order is the same (row by row, like
`np.nonzero`). The port keeps that order.

## 3. Nose glow: replacing the constrained triangulation

The script draws the pattern on the unrolled nose, traces outlines (glow edge and lip
steps), and joins them with `delaunay_2d_cdt`. That call keeps every outline edge.
Godot has no call that does this.

| Option | How | Code | Speed | Look |
|---|---|---|---|---|
| **A. Conforming Delaunay** (recommended) | `triangulate_delaunay` on all outline points. If an outline edge is missing, add its midpoint and run again. Stop when every edge is there. Drop triangles by the centre test the script already has (`n > LIP[-1]`). | ~60 lines | Native triangulation. A few passes. | Same outlines, same hard edge where glow meets primary. Some more points along the outlines (to be measured, step 1). |
| B. Strip stitching | Join each outline to the next level outward with a zipper strip, as `loft` does. Fill the glow inside with `triangulate_polygon`. | ~120 lines | Fastest | Fewest triangles, clean strips. Fails where outlines join or split between levels (dot inside a circle, a line that touches the circle). The extra points at a sharp nose tip cannot go in, so the tip glow gets flat facets. |
| C. Port a constrained Delaunay to GDScript | Sloan or Chew algorithm | ~400 lines | Slowest | Closest to Blender. Most bugs. |
| D. Mesh straight from the field grid | Emit triangles from each marching cell, no triangulator | ~50 lines | Fast | 5 to 10 times the triangles. Rough faces. Bad for the polygon budget. |

Recommendation: **A**, with B as the fallback when A does not finish in its pass limit.
A uses native code, keeps the exact outlines and needs little code.

## 4. Seed to ship

### Seed

- Variant seed = our own hash of (galaxy seed, system id, faction, class id, template
  version). FNV-1a over the UTF-8 bytes, masked to 32 bits.
- Our own PRNG: PCG32 (about 20 lines). Mask to 32 bits after each step, because GDScript
  `>>` on a negative `int` keeps the sign.
- One sub-stream per part: `rng(seed, "nose")`, `rng(seed, "engine")`, and so on. Then a new
  parameter in one part does not change the other parts.

### Pick order (each pick can depend only on picks before it)

| # | Pick | Kind | Depends on | Rule from the script / handoff |
|---|---|---|---|---|
| 1 | `ENGINE_STYLE` | A / B / C / D, weights | — | Sets `MOUNTS`, `ENGINE_ARMS`, width |
| 2 | `ENGINE_ROUND` | -1 .. 1 | — | |
| 3 | `HALO_BLADES` | 5 / 7 / 9 | — | Odd |
| 4 | `HALO_LEGS` | both / fore / rear | 6, 2 | `halo_legs()` turns "both" into "rear" on a big arch |
| 5 | `HALO_TARGET`, `HALO_LENGTH`, `HALO_THICK`, `HALO_SHIFT` | ranges | — | |
| 6 | `HALO_ARCH` | 1.5 .. 3.5 | 5 | At most `HALO_TARGET - 1` |
| 7 | `BODY_LENGTH`, `NOSE_POINT` | ranges | — | |
| 8 | Decoration | `random_decoration` (exists) | 7 | Dot max from `dot_max()` (needs `NOSE_POINT`) |
| 9 | Thrusters | `random_thrusters` (exists) | 1, 2 | Rules 1 to 7 of the handoff |

- Round every picked number to 0.01, as `random_thrusters` already does. Small float
  differences then do not change the genome.
- After the picks, run the checks: mounts fit (`mounts()` asserts), halo legs hit the shell,
  thrusters fit, glow outlines found. If one fails, pick again with the next sub-seed. The
  re-roll is deterministic. Stop after 16 tries and use the base ship (the hero).
- The genome is about 25 numbers plus the thruster list (0 to 9 shapes). It is not a fixed
  length (spec §3 assumes it is).

## 5. Data format

- **Numbers in `.tres`, rules in GDScript.** This answers spec open point 2.
- `ShipGenTemplate` (new Resource script): every constant at the top of `zenith.py`, plus
  each varying parameter as (min, base, max) or a weighted choice list. Profiles (halo
  cross-sections) as `PackedVector3Array`.
- A small Python script reads the constants of `zenith.py` and writes the `.tres`. Then
  Blender and Godot use the same numbers. No hand copy.
- `ShipGenKernel.gd` (shared): mesh writer, angle normals, weld, shell sweep (the
  `nose_shell` code, used for nose and engine), loft, field + contours + glow, shell lookup
  grid.
- `ZenithBuilder.gd` (one per class): which parts, in what order, with which kernel calls,
  and the class pickers (`random_decoration`, `random_thrusters`).
- **A second class** gets its own `.tres` and its own builder. It calls the same kernel. The
  shell sweep is already general: the script builds the nose and the engine from one
  function with different numbers. A second Sol class mostly changes numbers; a new
  faction adds builder code.
- Viability test location (no registry change): `gameplay/shipgen/` for code,
  `content/shipgen/sol-zenith/template.tres` for data, loaded by path from the test scene.
  `ContentRegistry` does not scan it yet.

## 6. Game data

The generator returns one `Node3D` that looks like an imported parts file. Then the game
code that reads parts needs no new logic.

| Need | How |
|---|---|
| Parts | One `MeshInstance3D` per part, with the script's names. |
| Colour codes | `ARRAY_COLOR` per vertex. Blender stores colour per face corner; the mesh writer splits vertices where codes meet, so each face keeps one code. |
| Engine plumes | Free. `ShipFactory._find_engine_points` finds blue islands in any mesh. Each thruster (and each mirror copy) is its own island. |
| Hardpoints | One `Node3D` per mount from `mounts()`, named `HardpointEmpty_<part>_<location>_<size>`. Basis = identity (fires -Z), turned about -Z by the mount tilt on forked styles. Size names need a decision (section 10). |
| Hitboxes | `<part>-hitbox` (`StaticBody3D` + `CollisionShape3D`), as Godot imports them. Core: `SphereShape3D`. Nose, engine, block, weapon solid: `ConvexPolygonShape3D` from coarse points of the parametric outline (spec §7). Halos: one convex shape per side; one hull over both sides would cover the whole ship. |
| Faction look | `FactionMaterial.build(faction, scheme, strength)` (existing static call, read only). |
| `ShipDefinition` | Built in memory per variant: base stats from the template, one variant, `hardpoint_types` and `default_loadout` from the mounts (count changes with the style: A = 2, B, C, D = 4). |

Flying the ship in `test/ShipFactoryTest.tscn` needs one hook in `ShipFactory._assemble_parts`
(take the parts root from the generator instead of `load`). That changes an existing
system, so it waits for the user (section 10).

## 7. Determinism (spec §9)

Key point: clients need the same **genome** and the same **gameplay data** (hardpoints,
hitboxes). A last-bit difference in a vertex is not visible. The server's hitbox is
authoritative.

| Spec §9 item | Now or later | Why |
|---|---|---|
| Own integer PRNG | **Now** | 20 lines. Galaxies must stay the same after a Godot update. |
| Round inputs (genome) to a grid | **Now** | Already done in the script (0.01). |
| Hash test | **Now, one machine:** build each seed twice, hash the arrays, compare. Catches order bugs. **Later:** compare hashes between platforms. | Only macOS builds exist now. |
| Own trig | Later | Only matters across platforms. Risk: a float test (`thrusters_fit`, `halo_legs`) flips on another platform and picks another genome. Removed entirely if the server sends the genome (decision 4). |
| Round 3D outputs to a grid | Later | Only for the cross-platform hash. |
| Same convex hull on all peers (open point 8) | Not needed | Server hitbox is authoritative. Clients use theirs for prediction only. |

## 8. Proof

**Point by point (Godot against Blender).**
1. Add an `apply(genome)` helper and a `dump(path)` helper to `zenith.py`. `dump` writes each
   part's vertices and faces as JSON (external tool: a stated reason for JSON).
2. Godot builds the same genome and reads the dump in a headless check
   (`test/ShipGenCompareCheck.tscn`).
3. Per part: vertex count, face count, and the largest distance from each point to the
   nearest point of the other mesh, both ways. Pass: under 0.1 mm for the exact ports.
4. Glow: the triangles differ (other triangulator). Compare instead the outline loops per
   level (count, length, largest distance) and the glow area. Pass: within `OUTLINE_TOL`.
5. Test genomes: the `ship.blend` hero, the 4 styles × `ENGINE_ROUND` -1 / 0 / 1, and 10
   random genomes. Godot picks the random genomes and writes them for Blender, so the
   picker is tested too.

**Many seeds side by side.** `test/ShipGenTest.tscn` (named in spec §8): a 5 × 5 grid,
grey wireframe, top view and angled view, game look on a key. R = next 25 seeds. Click a
ship to print its seed and genome. Screens with `editor_screenshot`.

## 9. Cost

| Measure | How | When |
|---|---|---|
| Build time per part and total (ms) | `Time.get_ticks_usec` around each part; a new `PerformanceMonitor` metric `ShipGen.build` (needs a line in `core_spec.md §7`) | Step 1 (glow only), every later step, and step 7 over 100 seeds: mean and max |
| Triangles per part and total | Sum of index counts / 3 | Every compare run, against the Blender count of the same genome |
| Vertex count, memory per ship | Array sizes | Step 7 |
| Off main thread | Build on `WorkerThreadPool`, add the node on the main thread | Step 7 |

Budget numbers are a decision (section 10). Cache: build once per variant per system load,
keep in memory by genome hash. A disk cache can come later if load time needs it.

## 10. Build steps (largest risk first)

| Step | Work | What you see or run |
|---|---|---|
| 0 | Template `.tres` from `zenith.py` (Python script). `apply` / `dump` in `zenith.py`. Dumps of the hero genome. | The `.tres` file; JSON dumps for the hero. |
| 1 | **Nose glow alone**: `shapes`, field, `contours`, `resample`, option A triangulation, `stand`. Timing. | Test scene shows the hero glow in wireframe. Outline compare report. Build time in ms. If too slow: stop and decide (C# deviation, or optimise). |
| 2 | Mesh writer, angle normals, weld. Core, nose shell, flare. Glow on the nose. | Hero nose next to the Blender screen. Compare report: nose under 0.1 mm. |
| 3 | Engine shell (4 styles), weapon solid, block. | 12 engine compares pass. Grid of the 12 in the test scene. |
| 4 | Thrusters (shell grid), halos. | Whole hero ship. All compares pass. Triangle table against Blender. |
| 5 | PCG32, seed hash, genome picker, checks, re-roll. | `test/ShipGenTest.tscn`: 25 seeds. Double-build hash check passes. |
| 6 | Hardpoints, hitboxes, engine points, faction material, in-memory `ShipDefinition`. | Game-look grid. Debug draw of hitboxes and hardpoints. Plume markers on every thruster. |
| 7 | Cost run: 100 seeds, threaded build. | Table: ms per part, mean and max; triangles; memory. |

After step 7, with the user's approval: the `ShipFactory` hook and a flight in
`ShipFactoryTest`.

## 11. Rule check (deviation protocol)

| # | Rule | Item | Status |
|---|---|---|---|
| R1 | No `Vector2` for world-space | Kernel 2D math (unrolled nose, cross-sections) uses `Vector2` / `PackedVector2Array`; `Geometry2D` takes only these. This is mesh-build space, not world-space. | **Confirm** (decision 3) |
| R2 | C# only in `ProjectileManager` | If GDScript misses the time budget, the glow field and contours move to C#. | **Deviation only if step 1 fails** |
| R3 | JSON needs a stated reason | Blender dumps for the compare check. Reason: external tool (Blender). Test-only. | Reason stated |
| R4 | No hardcoded values | All script constants and profiles go to the `.tres`. | Follows the rule |
| R5 | No changes to existing systems (viability) | `ShipFactory` hook for the flight test. | **Waits for approval** |
| R6 | PerformanceMonitor metric names live in `core_spec.md §7` | New `ShipGen.build` metric. | Spec line added in the same commit |
| R7 | No cross-system calls | Test scene calls `FactionMaterial.build` and `ShipFactory._find_engine_points` (static helpers, read only). | Test-only, no change |
| R8 | Spec before code | Spec `system-shipgen.md` gets the section 12 fixes before step 1. | Planned |

## 12. Spec disagreements (Blender work wins)

| # | Spec says | Blender work does |
|---|---|---|
| 1 | Test class "Luminary" (§1, §2 #9, §4) | Built class is "Zenith". |
| 2 | "Zenith" (`content/ships/sol/zenith/`) is an old model, not the prototype (§2 #2) | Same name as the new class. Name clash (decision 7). |
| 3 | 2D outline operations: `merge` / `clip` / `offset_polygon` (§5) | Direct point math; the glow uses a distance field, smooth union (fillet) and contours. Godot `Geometry2D` is only needed for triangulation. |
| 4 | Kernel ops: extrude with chamfer, partial revolve, loft (§5) | Superellipse shell sweep (nose and engine), loft (halos), field + contours (glow), surface lookup (thrusters). |
| 5 | Geometry nodes concepts and learning path (§2 #3, §6) | No geometry nodes. Pickers are Python functions. |
| 6 | Template = operation list as data (§6 "node graph") | Template = builder code + numbers in `.tres` (section 5). |
| 7 | Part names `core_*`, `engine_*`, `appendage_*` (§7) | Engine is `appendage_2-engine`; new prefix `structure_*` (block, weapon solid). |
| 8 | One convex hitbox per part (§7) | Halos part spans both sides: needs one shape per side. |
| 9 | Genome is 10 to 30 numbers (§3) | About 25 numbers plus a variable-length thruster list. |
| 10 | Camera is top-down (§5) | Handoff: not strictly top-down. Glow sides and halo depth are seen. |
| 11 | Sol style (`assets/blender/README.md`): halo all secondary, one engine ring | Zenith: core secondary, halos primary with a glow strip, many thrusters. The README Sol section describes Luminary only. |
| 12 | Server sends template id + seed (§9) | Unchanged in the script; this plan proposes sending the genome (decision 4). |

## 13. Decisions (user, 2026-12-10)

| # | Question | Answer |
|---|---|---|
| 1 | Glow triangulation | A (conforming Delaunay), B as fallback |
| 2 | Time budget, C# | Extra pause at system load: up to 2 s is fine; 15 s total is too much. C# for the glow is allowed if GDScript is too slow (deviation to log) |
| 3 | `Vector2` in mesh-build space | Allowed |
| 4 | Network | Server picks the genome from the seed, then sends the genome to clients |
| 5 | Pick spread | Even (uniform) inside each range |
| 6 | Mount sizes | 1.5 m = medium, 1.0 m = small. No Sol weapons yet: mounts stay empty |
| 7 | Old `content/ships/sol/zenith/` | Test only; remove it. (Not on `feat/shipgen`; only on `main`. Remove on merge.) |
| 8 | ShipFactory hook | No second way to make ships. Refactor ShipFactory to one path. Allowed on `feat/shipgen` only; nothing goes to `main` yet |
| 9 | Template place | `content/ships/sol/zenith/`, read by `ContentRegistry` |
| 10 | `zenith.py` helpers | Allowed: do what it takes to get Zenith into the game |

Changes to this plan from these answers:
- Template lives in `content/ships/sol/zenith/` and `ContentRegistry` reads it. This changes
  an existing system (registry, then ShipFactory), so the viability rule (R5) is relaxed by
  the user for this work.
- Step 8 (new): one ship-building path in `ShipFactory`. Needs a spec update of
  `system-ship.md` before code.
- Every class of every faction becomes a generator template in the end. Until Axum has one,
  its parts file is loaded by a stand-in "parts file" template, so ShipFactory still has one path.
