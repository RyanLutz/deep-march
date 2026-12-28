# Hollow asteroid hideouts

Status: approved for build 2026-12-27 (user: "Just build it."). All phases built (see §10 As built).
Items marked (proposal) are Claude's choices; the user can change them.
Idea: `docs/ideas/asteroid-dwellings.md`. Related: `system-pirates.md`,
`system-asteroids.md`, `system-stations/system-stations.md`, `system-stations/system-docking.md`.

## 1. Goal

A very large hollow asteroid with a base inside. Ships fly in through the side and dock
inside. Any faction can use it; pirates use it most.

## 2. User decisions (2026-12-27)

- Parts: a top shell, a bottom shell, and a ring of segments. The segment count depends
  on the asteroid size.
- Station parts attach to the inner faces of the segments. The bottom cap shows
  decorative station elements. Docking parts are inside.
- The top cap fades so the player sees inside.
- Entry: a missing segment, a gate segment, or two gate segments. Ships fly through
  the ring from outside.
- A gate opens for friends and ships with docking permission, stays shut to enemies,
  and can be shot open.
- The rock takes the system rock colour.

### Review of the first build (user, 2026-12-27)

- "It looks like 2 hollow shells. The part that is supposed to be solid, I think should just
  be black or the sections should have all their sides."
- Station modules need "a structural extension that embeds into the asteroid" (or stilts).
- "The station modules reliably connect to one another in a ring": the ring size is known.
- "Not a deck, a sky bridge between modules."
- "I don't want to build too many systems, but I definitely want to do it the right way."
- Rework the small size first; the user approves it before medium and large change.

## 3. Rock shell

- Made by the game's asteroid generator (`AsteroidMeshBuilder`), with its shader and
  `rock_color(system, galaxy_seed)`. No second generator and no Blender rock.
- (proposal) The generator gets a shell mode: outer rock shape minus an inner cavity,
  cut into top cap, bottom cap and ring sectors. So the pieces join with no seam gap,
  and the closed asteroid looks like any other large asteroid.
- Deterministic from the galaxy seed and the station key. Server and client build the
  same rock. Build runs off the main thread, as for other rocks.
- Each piece (top cap, bottom cap, each ring sector) is a closed solid: the shell field
  intersected with the piece's region (half-space for a cap; height band and angular wedge
  for a sector), meshed on the same grid lattice. Its cut faces (the flat faces on the cut
  planes) are drawn flat black in their own surface. With the top cap faded, the ring
  reads as solid rock with a black top, not as two shells. Applies to every size.

## 4. Layout

| Part | Rule |
|---|---|
| Ring | `segments` equal sectors. Each is `rock`, `station`, `gap` or `gate`. |
| Top cap | Above the play plane. Visual only. |
| Bottom cap | Below the play plane. Visual only, holds decoration modules. |
| Station modules | Fixed to the inner face of a `station` sector, facing the centre. In ring layouts (below), on an arm. |
| Docks | Berth lanes point to the cavity centre. |

- Sizes (proposal), in `data/`, one entry per size:

| Size | Outer radius | Segments | Entries | Largest ship through |
|---|---|---|---|---|
| small | 350 m | 8 | 1 | corvette |
| medium | 600 m | 12 | 1 or 2 | frigate |
| large | 900 m | 16 | 2 | capital |

- A layout is data (`StationDefinition`): size, sector kinds, modules per sector.
  Generation picks a layout from the faction's list, as `hideout_stations` does now.

### Ring layout (`StationDefinition.hollow_ring = true`; small first)

- One module per `station` sector, centred on the sector line, facing the centre. All
  back edges lie on one ring radius: the nearest inner wall of the station sectors minus
  `ring_standoff_m`. So the joins do not depend on the rock noise.
- Arm: each module stands on one structural arm from the middle of its back edge outward
  into the wall, `arm_embed_m` deep. One reusable arm part; it is longer than the gap, so
  the rest is buried in the rock (stretched only when the wall is further than its length).
- Sky bridges: an enclosed bridge joins the facing sides of neighbouring modules, near
  their back edge, at the play plane. The ring of bridges breaks at each entry (`gap` or
  `gate` between two modules). One reusable bridge segment, laid end to end; the segments
  of one bridge share one length scale (0.8 to 1.25).
- Arms and bridges are visual only (no collision, no services, not in the directory),
  faction coloured, drawn with one MultiMesh each per station.
- Floor decoration in ring layouts is placed on purpose: symmetric about the entry axis.
- Parts: `content/station_modules/shared/hollow_parts/` (Blender script
  `assets/blender/sitekit/build_hollow_parts.py`): `hollow_arm`, `hollow_bridge`. Low poly,
  continuous lofted meshes, smooth shading with sharp edges.

## 5. Collision and flight

- Each ring sector has its own collision shape on the play plane. A `gap` has none.
  Caps have none.
- Ships fly in and out with thrust only.
- Docking approach: outer point of an entry, the entry, a point in the cavity, then the
  berth lane. The path must not cross a rock sector. AI move orders and the autopilot
  use the same entry points.
- (proposal) Shots and beams stop on ring sectors, so the shell is cover.

## 6. Gates

- A gate sector is a station part with doors, hit points and a faction.
- Opens when a permitted ship is near, closes after. Permitted: owner faction, friendly
  factions, and a ship with a dock grant.
- Shut to all others. Weapon fire destroys it; it then stays open.
- (proposal) Destroyed gates are not saved; they return when the location is built again.
- The door moves. Its motion code needs the user's approval under the physics-only rule.

## 7. Top cap fade

- Client only. The cap fades out when the local player's ship or camera focus is inside
  the outer radius, or the player is docked there. It fades in when they leave.
- The bottom cap and ring stay solid.
- Outside, the closed cap hides the base.

## 8. Phases

| Phase | Content |
|---|---|
| H1 | Shell mode in the generator, one small layout with a gap, test location, fade |
| H2 | Station parts on sectors, decoration in the bottom cap, docking through the gap |
| H3 | Gates: open, shut, destroy; two-gate layouts |
| H4 | Medium and large sizes, generation for factions, AI and guard behaviour inside |

## 9. Open

- Which factions use it (proposal: Corsair and Rust first).
- Do the skull cove and flank hideouts stay as other layouts? (proposal: yes)
- Guards inside or outside the shell.
- Does the shell block radar (`detection-scanning-evasion` idea)?

## 10. As built (2026-12-27)

Code: `core/resources/HollowAsteroidConfig.gd` + `data/hollow_asteroid_config.tres` (sizes, shape,
gate tunables), `AsteroidMeshBuilder.build_hollow` / `hollow_request` / `hollow_collect` (worker
thread), `gameplay/world/HollowRock.gd` (pieces, shapes, wall and floor module placement, cap
material), `gameplay/world/HollowGate.gd`, `Station.gd` (hollow helpers, cap fade),
`GroupPath.gd` (entry routing), `AIPilot.gd` and `DockingService.gd` (dock and leave through an
entry). Layout fields on `StationDefinition`: `hollow_size`, `hollow_sectors`, `hollow_floor`.
Layouts: `corsair_hollow_small` (gap), `independent_hollow_medium` (1 gate), `rust_hollow_large`
(2 gates). Gate part: `content/station_modules/shared/hollow_gate/` (Blender script
`assets/blender/sitekit/build_hollow_gate.py`). Tests: `test/HollowAsteroidCheck.tscn`,
`test/HollowAsteroidLiveTest.tscn`; locations `test_hub/hollow_1..3`.

- Shell: an SDF of the generator's outer body minus a superellipse cavity and wedge openings at the
  play plane, meshed by the generator's surface nets on a box grid (small 52, medium 68, large 84
  cells). Seed `hash([galaxy_seed, station_key, "/hollow"])`. The spawner asks for it when the
  location loads; it builds on a worker (small about 1 s).
- Rework (2026-12-27, after review): each piece is meshed on its own as a closed solid: shell field
  max its region planes, in its own box of the shared lattice. A piece reaches 1.5 grid cells past
  its cut planes into its neighbours (there both meshes are the same triangles, so seams close and
  cut faces lie hidden inside the neighbour). Vertices in cells the cut plane crosses go onto the
  plane, and near the surface onto the line where plane and surface meet. Triangles on a cut plane
  form the mesh surface "cut", drawn flat black (`cut_color`) and 0.6 grid cell back along the view
  ray (`cut_push`), so no cut edge pokes out of a neighbour's rock. Rock normals come from the shell
  field alone. `ring_band` = `entry_height` (0.3): a thinner slab over an entry than one cell
  vanished from the mesh. Applies to every size.
- (proposal) Deviation: the shell uses surface nets, not the configured radial mesher (a radial
  mesh cannot hold a cavity). A few edges are shared by four triangles where two sheets touch; the
  test counts only odd-use edges as holes.
- (proposal) Deviation: crater radii are clamped to 60 % of the thinner wall so no crater opens a
  hole through the ring.
- Materials: the asteroid shader with an instance `fade` (screen-door) on the rock surfaces, a flat
  unlit black shader with the same `fade` on the cut surfaces (`HollowRock.cut_material`).
- Collision: one concave shape per `rock` or `station` sector on the station body. Caps, gaps and
  decorations have none.
- Ring layout (`hollow_ring`, small only so far): back edges on one ring, one arm per module (one
  `MultiMeshInstance3D` "HollowArms"), sky bridges between neighbours broken at entries ("HollowBridges"),
  bridge ends 6 m inside the module side faces. Small layout: 7 modules (storage, 2 defense mounts
  flanking the gap, reactor, survey, the pier opposite the gap, storage); floor: habitat hulk in the
  middle on the entry axis, two depots and two survey arrays mirrored about it.
- Other layouts: wall modules sit with their back edge on the measured wall (`wall_embed_m`). A
  module entry can say `"facing": "nz"` for parts whose berth lane is on their -Z side (landing
  pads, hangar bays). Module grid cells of free parts are approximate (nearest cell).
- Docking: the berth mouth is the entry; the route is outer point, inner point, berth. Undock goes
  back out the same entry. Wait points are outside the entry.
- Gates: a `hollow_gate` frame scaled to the entry and a `HollowGate` StaticBody3D with one door box.
  Server tick every `gate_tick_sec`: open while a permitted ship is within `gate_open_radius_m`;
  shut `gate_close_delay_sec` later when the doorway is clear. A dock grant is learned from
  `request_dock_goal` goals that name the station. Hit points are the module `hull_hp` (stored as
  `hp`, not `hull_hp`, so DamageResolver emits no `ship_destroyed`). New signal
  `hollow_gate_changed` [I+M]; mirrored; sent to a joining peer for gates not shut.
- Generation: `hideout_stations` of `corsair_fleet` lists `corsair_hollow_small`; `rust_warlords`
  lists `rust_station_a` only. Only the small size generates for now (user 2026-12-27); medium and large
  stay as test locations. Ship spawn tables at a hollow site get
  `min_radius` = 1.3 x outer radius + 100 m, so guards start outside the shell (answer to the open
  item, proposal).
- Worker crash (TestSystemCoverageCheck, 1 run in about 13 before the fix): the "propagate_notification
  on /root" error is the crash notice of a worker thread that died, not the cause. Likely cause: the
  hollow config script loaded lazily on the main thread while asteroid workers ran GDScript. Fix:
  `HollowRock` preloads it. After the fix: 31 coverage builds (25 in a loop, 6 full runs), no crash.
  Not proven, as the fault was rare.
- Not built: radar blocking; AI combat flight inside the cavity does not plan through entries
  (only move orders, docking and undocking do).
