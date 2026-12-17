# System Spec — Galaxy Map

*Deep March · Tier 2 System Spec*

**Status:** Implemented — billboard field + selectable `GalaxyStar` overlays, container navigation (rewritten as built 2026-11-28, R3)
**Supersedes:** `feature_spec-star_field_2.md` §Galactic Map (2D SubViewport implementation — replaced)
**Related:** `feature_spec-pilot_galaxy_transition.md` (pilot lock, per-system tilt, instant open / close)

---

## 1. Overview

The Galaxy Map is a physical 3D object (`GalaxyContainer`) that holds the star catalog
(`StarField`, 80 000 systems in `data/galaxy_data_config.tres`; every catalog star is a
destination) at scaled galaxy positions. In Pilot and Tactical it is the sky: the container is
pinned to the camera (`PILOT_LOCK`), so the stars do not parallax as the ship moves. When the
player opens the galaxy map, the camera jumps straight down at `galaxy_entry_height` in one frame
and the player moves the **container** (drag, rotate, zoom); the camera stays fixed.

**What this system is not:**
- Not a 2D canvas map
- Not a SubViewport overlay
- Not a separate scene loaded on demand
- Not a decorative background — stars have real 3D positions in scaled galaxy space

**Design goals:**
- The galaxy reads correctly from inside at any scale
- A single tunable value (`galaxy_scale`) controls how large the galaxy feels relative to world space
- The billboard buffer is populated once at startup and never rebuilt during navigation
- Technically correct first; visual polish is a subsequent pass

---

## 2. Scene Tree

```
Main.tscn
├── LocationManager            (location instances; the shown one is the root world)
├── GameCamera (Camera3D)
│   └── ProceduralField (MeshInstance3D, made by GameCamera)
├── GalaxyContainer (Node3D)   ← sibling of GameCamera; finds the camera with get_viewport().get_camera_3d()
│   ├── BillboardField (MultiMeshInstance3D)
│   ├── StarContainer (Node3D)   ← GalaxyStar overlays, galaxy map only
│   ├── CurrentSystemMarker (MeshInstance3D)
│   └── Route (MeshInstance3D, Q5)
└── UILayer (CanvasLayer)
    ├── PilotHUD
    └── ModeSwitch
```

The map view switch (§4.1) is part of `SystemMap`. There is no separate galaxy-map UI layer.

> **Coordinate rule:** Star positions inside `GalaxyContainer` are always set using `position` (local). Never `global_position`.

---

## 3. Render Layers

| Object | 3D visual layer | Seen by |
|---|---|---|
| `BillboardField`, `ProceduralField` | 1 | Gameplay camera |
| `GalaxyStar` hover / selection rings, labels, debug tilt visuals; route line; `CurrentSystemMarker` | 2 | Scene camera (celestial pass) |

Galaxy materials use additive blend with no depth write, so ships and gameplay objects draw
on top. The project-wide layer convention is in `system-camera.md` (Visual layer convention).

---

## 4. Modes

| Mode | Camera behavior | Galaxy rendering |
|---|---|---|
| Pilot / Tactical | Follows ship / pans | Container in `PILOT_LOCK` (pinned to the camera, per-system tilt); `BillboardField` visible; `StarContainer` hidden; the current system's star and marker hidden (the location backdrop stands in) |
| Galaxy map (`galaxy_map`) | Fixed, straight down at `galaxy_entry_height` | Container in `MAP_FREE`; `StarContainer` populated near the camera; current star + marker shown |

Mode transitions are driven by `game_mode_changed` from `PlayerState` (M toggles `galaxy_map`).
`GameCamera` calls `GalaxyContainer.activate_map_rendering()` on open and
`set_state_pilot_lock()` on close; the container tears down the close-detail tier on close.

**Open and close are instant (Q3, user decision 2026-11-26, `docs/plan/pre_merge_polish.md` §2).**
There is no camera fly. On open, in one frame, the camera goes straight down at
`galaxy_entry_height`, the location backdrop is hidden, and `GalaxyContainer` enters `MAP_FREE` at
the pilot pose, so the current system is at screen centre with its marker. On close (M or Esc), in
one frame, the camera is back over the ship at pilot zoom and the container is back in
`PILOT_LOCK`. Detail: `feature_spec-pilot_galaxy_transition.md` §10, §12. Closing the map window
returns to the mode it had when it opened (§4.1).

### 4.1 Map window (user decision 2026-12-05, replaces the 2026-11-24 view switch)

One map window with three tabs: **LOCAL** (`system-local_map.md`), **SYSTEM**
(`system-locations.md §8`) and **GALAXY** (this spec). Tab stays the Pilot ↔ Tactical toggle
while no map is open.

| Input | Result |
|---|---|
| M (`toggle_map`), window closed | The window opens on LOCAL (SYSTEM while the own fleet is in an in-system transit; LOCAL is disabled then) |
| M or Esc, window open | The window closes from any tab. The game mode goes back to the mode it had when the window opened (Pilot or Tactical) |
| 1 / 2 / 3 (`map_tab_1..3`), or a click on a tab | LOCAL / SYSTEM / GALAXY |
| C (`scan`), window open or closed | `request_scan` (`system-discovery.md` Build 10). The galaxy map shows no discovery data beyond catalog facts and found gate links |

- **Tabs:** centred at the top of the screen. Each tab shows its key: `1  LOCAL`, `2  SYSTEM`,
  `3  GALAXY`. The shown tab is highlighted (`UITokens.style_button(active)`).
- **Full screen:** every tab fills the screen. LOCAL and SYSTEM draw on an opaque full-screen
  panel (`UITokens.MAP_WINDOW_FRACTION` = 1.0). GALAXY is the `galaxy_map` game mode (the 3D
  view, §4) under the tab bar; the window asks `PlayerState.request_mode("galaxy_map")` and,
  when it leaves GALAXY for another tab or closes, `request_mode(<mode at open>)`.
- **Captured focus:** while the window is open it takes every key. A full-screen Control of
  `SystemMap` (mouse filter IGNORE, so the mouse still reaches the map views and the galaxy
  camera) holds the keyboard focus and accepts every key event. Only the map keys act: M, Esc,
  1, 2, 3, `scan` (C, any tab; Build 10, `system-discovery.md`), and on LOCAL `tactical_stop` (`system-local_map.md`). Esc on LOCAL stops the
  selected ships when there is a selection, else closes. Tab, dock, tactical and other game keys
  do nothing. `PlayerState` ignores `toggle_mode` while the window is open.
- `system_map_toggled(open)` now means "map window open, any tab". Ship input is neutral for
  the whole time the window is open (`InputManager`). HUD parts that would show beside the galaxy view hide while it
  is open: `NetPanel`, `EscortPanel`, `ArrivalBanner`; `ShipPips` draws nothing in `galaxy_map` mode.
- InputMap: `toggle_map` (M), `map_tab_1` (1), `map_tab_2` (2), `map_tab_3` (3). The old
  `toggle_local_map` (L), `toggle_system_map` (Y) and `toggle_galaxy_map` are removed.

The window is `SystemMap` (client UI). It uses `UITokens` colours and fonts and asks the mode
owner (`PlayerState.request_mode`); it emits no new signals.

---

## 5. Resources

There is no single `GalaxyMapConfig`. Three Resources, referenced from `data/world_config.tres`:

| Resource | File | Fields used here |
|---|---|---|
| `GalaxyDataConfig` | `data/galaxy_data_config.tres` | Catalog generation (`StarField`): seed, `system_count`, radius, zones, colours, nebulae, `base_jump_range`, star types |
| `GalaxySceneConfig` | `data/galaxy_scene_config.tres` | `galaxy_scale`, billboard size / scale / core / halo, `mesh_star_radius`, `lod_distance`, `lod_fade_range`, `spawn_check_interval`, procedural field cell size and sphere radius |
| `GalaxyMapCameraConfig` | `data/galaxy_camera_config.tres` | `pilot_offset_distance`, `system_tilt_max_degrees`, container drag / rotation / zoom speed, zoom min / max, drag damping, `route_width` |

## 6. Nodes and Responsibilities

### GalaxyContainer

The root of all galaxy rendering. Reads the catalog from `StarField`, builds a spatial grid,
runs the `PILOT_LOCK` / `MAP_FREE` state machine (`feature_spec-pilot_galaxy_transition.md §7`),
populates `StarContainer` on a timer (`spawn_check_interval`) while the map is open, positions the
current-system marker and the route line. Listens to `game_mode_changed` and
`shown_location_changed` (current system, tilt, marker).

### BillboardField (MultiMeshInstance3D)

Renders the full catalog in one draw call. Populated once in `GalaxyContainer._ready()`; it is
visible in every mode. Per-instance data: transform, colour, brightness, blend alpha.
`reset_alphas()` restores full alpha; the current star is hidden in `PILOT_LOCK`.

### ProceduralField (MeshInstance3D)

A large sphere mesh made and moved by `GameCamera` (`proc_field_sphere_radius`). Its shader
(`core/starfield/galaxy_map_field.gdshader`) evaluates procedural galaxy density — core
brightness, disc thinning at radius, spiral arm modulation. Shares noise utility functions
(`hash`, `vnoise`) with the star field sky shader. These functions must match exactly.

### StarContainer

A `Node3D` child of `GalaxyContainer`. Holds the `GalaxyStar` nodes during the galaxy map.
Hidden and emptied when the map closes.

### GalaxyStar (Area3D)

A selectable overlay for a billboard star within `lod_distance` of the camera. It has no star
mesh (the billboard is the visual). All GalaxyStars share one `SphereShape3D` (for
comfortable hover and click). Its radius follows the zoom: `0.06 × focus depth`, at most 6 × the
star radius (3 units), so it keeps the same size on screen when zoomed in and neighbour spheres do
not cover each other (user, 2026-12-05). It draws nothing: the hover, selection and current-system markers
are drawn in screen space by `GalaxyMapUI` (§11.1; user, 2026-12-05, replaces the 3D rings, name
label, debug tilt visuals and the 3D `CurrentSystemMarker`).

---

## 7. Coordinate Scaling

> All galaxy catalog positions are divided by `galaxy_scale` before placement in `GalaxyContainer` local space.

A star at galaxy position `(50000, 400, 80000)` with `galaxy_scale = 100` sits at local position
`(500, 4, 800)`. LOD distances and the procedural field are expressed in this scaled space.
Changing `galaxy_scale` requires no code changes — it is a value in `GalaxySceneConfig`.

---

## 8. LOD Strategy

**Billboard tier** — the full catalog MultiMesh. One draw call. Always present.

**Overlay tier** — `GalaxyStar` nodes for the stars near the focus point (XZ), while the map is
open, so every star on screen can be hovered and clicked. Radius:
`clamp(pick_radius_per_depth × focus depth, lod_distance + lod_fade_range, pick_radius_max)`
(`GalaxySceneConfig`: 1.2 and 25; 1.2 × depth covers the screen at fov 60 and 16:9 up to depth
≈ 21, farther out only the centre is pickable; radius 100 gave ~2 500 nodes and a 27 ms update, 40 gave ~450 and up to 16 ms; user, 2026-12-05: before,
only stars within 12 units of the centre could be picked). Found through the spatial grid (XZ columns of 25
local units, so a query covers the full disc thickness and scans few stars near the core; 400-unit
3D cells scanned ~28 000 stars there, 13–15 ms) on an
interval (`spawn_check_interval`), and only when the focus moved, or the radius changed, by more
than 10 % of the radius. The overlays add selection and hover only; the billboard
stays the visual. There is no crossfade pass (removed 2026-12-05).

---

## 9. Navigation — Container (MAP_FREE)

The camera is fixed straight down; all input moves `GalaxyContainer.global_transform`
(`GameCamera._galaxy_map_input`, `_galaxy_map_process`):

| Input | Action |
|---|---|
| Left drag (past 20 px) | Translate the container in the galaxy plane; stars move `container_drag_speed` (0.35) × the cursor distance; momentum after release, decays with `container_drag_damping` |
| Right drag | Turn the galaxy about its own up axis (no limit) and pitch it from zenith (straight down) to nadir (straight up). Pivot: the selected star, else the focus point at screen centre (`container_rotation_speed`); momentum |
| Scroll | Change the focus depth, clamped to `container_zoom_min .. container_zoom_max` (`container_zoom_speed`) |
| Left click (under 20 px of drag) | Select the star under the cursor; a click off a star clears the selection. The jump is the panel's JUMP button (§11.1) |
| Mouse move | Hover marker on the star under the cursor (`GalaxyContainer.set_hovered_star`) |
| Esc, M | Close the map (`request_mode("pilot")`) |

There is no free flight, no focused orbit, and no Tab cycling (removed with the transition
rework, `feature_spec-pilot_galaxy_transition.md`).

---

## 10. (Removed) Focused Orbit

Removed. See §9.

---

## 11. Star Selection

Every catalog star is a destination. Selection is a raycast (areas) from the camera through the
click position against `GalaxyStar` collision shapes. `GameCamera` keeps the selected
`StarRecord` and calls `GalaxyContainer.select_star()`; no signal is emitted for a selection.
Reachable = galaxy distance from `StarField.current_system` ≤ the jump range
(`SFStarRecord.can_reach`). The jump range comes from one function, `StarField.jump_range_for(origin)`;
today it returns `GalaxyDataConfig.base_jump_range` for every system (user, 2026-12-16; before: a
seeded per-star `warp_range`, removed because a jump A → B could have no jump back). Reach is
symmetric: if B is reachable from A, A is reachable from B. Open: a ship jump range (loadout,
escorts' minimum) overrides the base range through `jump_range_for`; not designed yet.

**Reach (user decision, 2026-12-15; `docs/ideas/galaxy-population-density.md`):** civilization
is hard to find, so only about 3 to 6 systems are reachable at the start. Reach is a radius:
`GalaxyDataConfig.base_jump_range` (data, `data/galaxy_data_config.tres`: 1 500 galaxy units, the
same for every system, authored systems too; was a seeded 1 400 to 1 600 per star, and before that
8 000 to 20 000, about 2 000 reachable stars). The start system is chosen so that 3 to 6 systems are reachable
from it (`SitesConfig.start_reach_min` / `start_reach_max`, `system-start_systems.md`).
Elsewhere the count follows the local star density (measured with the base range 1 500, 2026-12-16: 201 sampled
systems median 4, range 0 to 16; 6 023 of 80 000 systems, 7.5 percent, reach none). Many stars are out of reach on purpose until the player has a better ship or ship systems (user, 2026-12-16). Open: how reach grows later (better ships unlock
more by radius, per the idea; fuel, discovered gates). A star that reaches no other star is not a fault: reach is symmetric, so a player cannot jump into one with the base range.

**Jump confirm (user, 2026-12-05; before: a second click on the selected star):** the JUMP
button of the panel (§11.1), shown for a reachable selected star, emits
`warp_destination_selected(system_id)` and closes the map. `SystemMap` turns
it into `request_warp(LocationDirectory.arrival_of(system_id))` (the `is_arrival` location, `system-sites.md` rule 10) (`system-locations/system-warp_transition.md`).

**Route line (Q5, 2026-11-26):** while a reachable star other than the current system is
selected, `GalaxyContainer` draws a straight line from the current system's star to it (a thin
unshaded box child of the container, so it follows the map pan and tilt). Colour
`UITokens.MAP_ROUTE`, width `GalaxyMapCameraConfig.route_width` (container-local units). No line
for an unreachable star or with no selection; the line is removed when the map closes.
No route animation plays during the jump (the fold plays instead).

**Gate links (Step 7, 2026-12-17; `system-locations/system-sites_gate.md` §3, §7):** `GalaxyMapUI`
draws a screen line (`ACCENT_DIM`, `MAP_LINE_WIDTH`) from each found common gate system to its
partner (`GateNetwork.known_links(PlayerState.found_gates)`). Nothing shows before a gate is found;
ancient gates have no line. The partner of a found gate in the current system counts as reachable
(route line). Selected, its `CHARGE` is the gate charge and the button reads `VIA GATE`: it shows
the toast `FLY THROUGH THE GATE TO <PARTNER>` and returns to Pilot (the gate is the way; no warp).

### 11.1 Map interface (user, 2026-12-05; Figma "Galaxy Map" page, `GalaxyMapScreen v2`)

`ui/galactic_map/GalaxyMapUI.gd` (a `CanvasLayer` at `UITokens.MAP_CANVAS_LAYER`) is a child of
`GalaxyContainer`. It is shown only in `MAP_FREE`. It reads the
selection, the hovered star and star positions from its parent `GalaxyContainer` each frame and
uses only `UITokens` colours, fonts and sizes.

**Screen markers** (drawn with `_draw`, star positions projected by the map camera; nothing is
drawn for a point behind the camera):

| Marker | Look |
|---|---|
| Current system | Two accent rings, name (Data) and `HERE` (Data Small, muted) |
| Selected star | Four accent corner brackets, name (Data) and galaxy distance (Data Small) |
| Hovered star | One thin primary ring and name (Data); none on the selected or current star |
| Jump range | Dashed accent-dim circle in the galaxy plane around the current system, radius = the jump range (`StarField.jump_range_for`); label `JUMP RANGE <range>` (Data Small, muted) under it |

Reach is a 3D distance, so the flat circle is only a guide. The billboard shader dims every star
out of range (`u_reach_center`, `u_reach_radius`, alpha × `UITokens.GALAXY_OUT_OF_RANGE_ALPHA`) so
a star above or below the plane that looks inside the circle still reads as out of range. Pilot
mode has no dimming.

**Right panel** (`UITokens.GALAXY_PANEL_W` wide, full height, `panel_style()`):

| Section | Content |
|---|---|
| NEARBY | The `UITokens.GALAXY_NEARBY_ROWS` stars nearest the current system, nearest first. Built when the shown system changes (warp arrival, game start) and cached, so opening the map does no search (user, 2026-12-05); the build searches outward (one grid cell, doubled up to the jump range, until the rows are found) and keeps the best while it scans: ~1 ms, was ~20 ms with a sort of the ~2 000 reachable stars of the old jump range (today about 3 to 6 stars are in range, so most NEARBY rows are out of range) |
| RECENT | Systems visited this session (client memory, newest first, `UITokens.GALAXY_RECENT_ROWS` at most, the current system left out). Not saved |
| SELECTED | Shown with a selection: name (Title), `STAR` type, `DISTANCE`, `CHARGE` (the jump charge time, `SFStarRecord.jump_charge_time`); a `JUMP` button, disabled as `OUT OF RANGE` or `YOU ARE HERE` |

A row shows the system name and its distance (Data). The distance of a star out of range is
`STATUS_WARNING`. The selected star's row is active (`style_button(active)`). A click on a row
emits `galaxy_select_requested(system_id)`: `GameCamera` selects the star and moves the map so
the star is at screen centre. JUMP emits `warp_destination_selected(system_id)` and
`request_mode("pilot")`. Distances are galaxy units, whole numbers with a space between
thousands (`12 400`).

A key hint (Data Small, muted) sits at the bottom left: `Left drag: pan.  Right drag: turn.
Wheel: zoom.  M / Esc: close.`

---

## 12. Signals

| Signal | Direction | Payload | Purpose |
|---|---|---|---|
| `game_mode_changed(old_mode, new_mode)` | Consumed (GalaxyContainer, GameCamera, GalaxyMapUI) | Strings | Map open / close |
| `shown_location_changed(location_id)` | Consumed (GalaxyContainer) | StringName | Current system, tilt, marker |
| `galactic_map_toggled(open)` | Emitted (GameCamera) | bool | No listener (reserved) |
| `warp_destination_selected(system_id)` | Emitted (GalaxyMapUI JUMP) | StringName | Confirms travel to a reachable system → SystemMap |
| `galaxy_select_requested(system_id)` | Emitted (GalaxyMapUI row) → GameCamera | StringName | Select a star from the panel and centre the map on it |

---

## 13. Dependencies

| System | Contract |
|---|---|
| `StarField` autoload | `get_catalog()`, `get_destinations()`, `current_system` (StarField sets it on `shown_location_changed`, C-13) |
| `GameEventBus` | `game_mode_changed`, `shown_location_changed`, `galactic_map_toggled`, `warp_destination_selected` |
| `GameCamera` | Galaxy-map input, fixed map camera, `activate_map_rendering()` / `set_state_pilot_lock()` calls |
| `PlayerState` | The mode owner (`request_mode`) |
| `InputManager` | Sends neutral ship commands while the galaxy map mode is active |
| `world_config.tres` | `galaxy_data`, `galaxy_scene`, `galaxy_camera` |

---

## 14. Performance Instrumentation

| Metric | Name | Expected range |
|---|---|---|
| Overlay population check | `GalaxyMap.population_update` | < 2ms |
| Active overlay nodes | `GalaxyMap.mesh_star_nodes` | 0 (pilot), 0–50 (galaxy map) |
| Billboard instances | `GalaxyMap.billboard_instances` | = catalog size (constant) |

Godot monitors: `DeepMarch/galaxy_mesh_stars`, `DeepMarch/galaxy_billboard_stars`,
`DeepMarch/galaxy_population_ms` (registered by `GalaxyContainer`).

---

## 15. Files

| Path | Purpose |
|---|---|
| `ui/galactic_map/GalaxyContainer.gd` | Root; catalog, state machine, overlay population, marker, route |
| `ui/galactic_map/GalaxyBillboardField.gd` | MultiMeshInstance3D; full catalog, one draw call |
| `ui/galactic_map/galaxy_billboard.gdshader` | Billboard shader |
| `ui/galactic_map/GalaxyStar.gd` / `.tscn` | Selectable overlay (Area3D + SphereShape3D) |
| `ui/galactic_map/GalaxyMapUI.gd` | Screen markers, jump range circle, right panel (§11.1) |
| `core/starfield/galaxy_map_field.gdshader` | Procedural galaxy density field shader |
| `gameplay/camera/GameCamera.gd` | Map camera, container navigation input, selection |

---

## 16. Constraints and Invariants

- `BillboardField.populate()` is called once, in `GalaxyContainer._ready()`. The buffer is static.
- `GalaxyStar` nodes are always children of `StarContainer`, never of any other node.
- `GalaxyStar` positions are always set using local `position`, never `global_position`.
- `galaxy_scale` is the single value that controls perceived galaxy size. Changing it requires no code changes.
- The `ProceduralField` sphere uses the same noise utility functions as the star field sky shader — these must remain in sync.

---

## 17. Success Criteria

- [ ] Galaxy stars are visible in pilot mode as background — no mode switch required
- [ ] Stars do not parallax during ship movement (container in `PILOT_LOCK`)
- [ ] 3 (or the GALAXY tab) opens the galaxy view instantly with the current system at screen centre and its marker shown
- [ ] Left drag pans the container with momentum; right drag yaws it about screen centre; scroll zooms within the clamp
- [ ] A click selects a star (corner brackets, panel SELECTED block); a click off a star clears it
- [ ] JUMP on a reachable selection emits `warp_destination_selected` and closes the map; out of range shows OUT OF RANGE
- [ ] NEARBY lists the nearest stars; RECENT lists systems visited this session; a row click selects and centres
- [ ] Stars out of jump range are dimmed; the dashed range circle surrounds the current system
- [ ] The route line shows only for a selected reachable star other than the current system
- [ ] Esc or M returns to pilot mode following the player ship, instantly
- [ ] Overlay nodes are never present in pilot mode
- [ ] Procedural field shows galaxy structure — bright core, visible spiral arms, thin disc
- [ ] Changing `galaxy_scale` in `galaxy_scene_config.tres` requires no code changes
- [ ] `GalaxyMap.billboard_instances` equals the catalog size in the performance overlay
- [ ] `GalaxyMap.population_update` reads under 2ms in the performance overlay
