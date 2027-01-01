# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## First Actions Every Session

1. Read `docs/agent_brief.md` — build status, protocols, and recent decisions are there.
2. Check `graphify-out/` — if it exists, read `graphify-out/GRAPH_REPORT.md` before opening any source file. If `graphify-out/wiki/index.md` exists, navigate it instead of reading raw files. Only fall back to grep/read if the graph is missing or doesn't answer the question.

## Commands

Godot binary: `/Applications/Godot.app/Contents/MacOS/Godot` (4.8, used in the commands below).

**Syntax check (headless):**
```
/Applications/Godot.app/Contents/MacOS/Godot --headless --check-only --script res://path/to/File.gd
```
Autoload names (e.g. `GameEventBus`) show as false "not declared" errors in this mode; ignore those. The check and a running game write the same `user://logs/godot.log`; do not tail it during a check.

**Live editor testing:** the `godot-ai` MCP server (editor must be open) runs scenes, reads game logs, takes screenshots, and simulates input (`project_run`, `logs_read`, `editor_screenshot`, `game_manage`). Always stop the game when done.

**Update knowledge graph after code changes:**
```
graphify update .
```

**Run a test scene (requires desktop Godot):** Open the project in the Godot editor and run `test/<TestScene>.tscn`. Key test scenes:
- `test/PilotLoopTest.tscn` — player vs AI, full Pilot + Tactical mode loop
- `test/ShipFactoryTest.tscn` — ship assembly, AI attach
- `test/ShipPhysicsTest.tscn` — physics / thruster budget
- `test/CombatTest.tscn` — weapons and VFX
- `test/StarFieldTest.tscn` — galaxy skybox; Space = warp, R = regenerate
- `test/LocalMapCheck.tscn` — headless check of the local map (view transform, order per right-click target, boundary clamp)
- `test/StationViewLiveTest.tscn` — Main + dock at the start hub (`sol_start/planet_2`), then the station view by real input (hover, F overview, click a module, MARKET, Esc, pan, undock); screenshots with `-- --shots <dir>`
- `test/LocationWarpTest.tscn` — location warps, system jump, escorts, edge hold and loss (test-only small radius)
- `test/InstanceIsolationTest.tscn` — AI battle in one location while the player flies in another; checks isolation
- `test/NetLagTest.tscn` — integrated server under artificial lag/loss (P5 exit run)
- `test/TestSystemCoverageCheck.tscn` — headless check that every location kind, site type and flotsam entry has a test location in the authored test systems `test_hub` / `test_gates` (exceptions in `data/test_systems.tres`), gate pairing, and that every test location builds
- `test/SiteGenCheck.tscn` — headless check of site generation (deterministic, hub cap, unpopulated systems, counts follow the curves)
- `test/LocationSeedCheck.tscn` — headless check that authored locations do not change seeded generation
- `test/TrafficCheck.tscn` — headless check of traffic sites and spawns (determinism, counts by population, path flight by thrust, no hostile traffic); wrap it in PhysicsMotionCheck for the physics-only rule
- `test/KitShipTest.tscn` — spawns the kit-built Zenith and prints parts, hulls, hardpoints, engine points; with `-- --out <folder>` (windowed) saves top, angle and rear pictures
- `test/FleetTabCheck.tscn` — windowed: Main, dock, FLEET tab, buy and fit through the loadout screen; pictures with `-- --shots <dir>`
- `test/ShipMenuCheck.tscn` — windowed: Main, in-flight ship menu (I), module off / on, fire groups; pictures with `-- --shots <dir>`
- `test/TradeLifeCheck.tscn` — headless check of trade depth (shortage, contracts, pirates, drops and pickup, patrol scan, black market)
- `test/OutfitCheck.tscn` — headless check of the outfitting requests (buy, fit, swap, remove, sell, refusals, new stats after rebuild)
- `test/FitCheck.tscn` — headless check of the loadout fit rules (slot type, weapon and core size, part swap), stat sums, weapon modules and the energy supply
- `test/KitClassCheck.tscn` — headless check of the kit classes with a core (`-- --class <id>` for one): every part fits, touches its parent, has the mounts its data names, starts armed, and no variant or hungriest mix drains its own energy
- `test/FixedCantCheck.tscn` — headless check that a fixed hardpoint cants up to ±2° toward the aim point
- `test/CommanderCheck.tscn` — headless check of the AI commander and raid director (relations, patrol attacks together, flank, escort, withdraw, raid from a source system; no faction, class or tactic id in system code)
- `test/TurretCheck.tscn` — headless check that a built-in turret aims within its arc, its hardpoints share the yaw, and other hardpoints still aim alone
- `test/DisruptionCheck.tscn` — headless check of system disruption (states, recovery, hysteresis, each system effect) and the EMP gun
- `test/TetherCheck.tscn` — headless check of the grapple, electrified grapple and tractor beam (bounce, equal force, break, laser cut, disrupt, pull / hold / escape, refused requests)
- `test/TetherLiveTest.tscn` — playable: a Civic Roadster with grapple, electric grapple and tractor beam, three target ships (`-- --start test_hub`); `--shots <dir>` drives it with mouse and keys and saves pictures (windowed)
- `test/BehaviorCheck.tscn` — headless check of jamming, ship interactions (cargo demand data) and the Corsair / Maelstrom / Rust doctrines (`-- --only jam|demand|corsair|maelstrom|rust`); wrap it in PhysicsMotionCheck for the physics-only rule
- `test/DamageCheck.tscn` — headless check of collision, part and ram damage (part data, armor, broken part stops systems and hardpoints, record and repair, light bump does nothing, ram contact: same impact both sides, the ram takes less)
- `test/BehaviorLiveTest.tscn` — windowed: `-- --start test_hub [--shots <dir>]`; a Corsair group demands cargo (message), then a Maelstrom group jams the player (pilot and Tactical pictures)
- `test/Arena.tscn` — playable arena match with bots (`system-arena.md` §14): death match and team death match, arenas `open_space` / `asteroid_belt`; `-- --arena <id> --mode <id> --duration <s> --respawn <s> --per-team <n> --players <n> --ff on|off --skill <level>`
- `test/ArenaSetupCheck.tscn` — headless check of the arena setup screen flow (refusals, presets, start, back to setup); windowed with `-- --shots <dir>` for pictures
- `test/ArenaLoadoutCheck.tscn` — headless check of the arena loadout screen flow (no spawn before the choice, refusals, save / load / delete); windowed with `-- --shots <dir>`
- `test/ArenaModesCheck.tscn` — headless check of asteroid haul (bots tow and deliver), flagship, carrier war and the four arenas
- `test/ArenaNetCheck.tscn` — two processes (`-- --host`, `-- --join 127.0.0.1`): join, team change, spawn, rematch, leave
- `test/MainMenuCheck.tscn` — headless: each data studio tool, then menu, arena, menu, main game, menu, arena each start
- **Data studio** (`docs/spec/system-studio/system-studio.md`): main menu, DATA STUDIO (debug builds) groups the weapon, effects and asteroid labs, the station builder and the ship viewer
- `test/ArenaPrematchCheck.tscn` — headless (`--fixed-fps 60`): no ship in the pre-match countdown, all pilots spawn after it
- `test/ArenaCheck.tscn` — headless (`--fixed-fps 60`) check of the arena loop: bot hulls armed, kills and credit, respawn, friendly fire, timer end, frozen ships, no score after end, rematch; wrap it in PhysicsMotionCheck for the physics-only rule
- `test/PilotCheck.tscn` — headless (`--fixed-fps 60`): skill levels (ace hits more than rookie, all above zero), same seed same pilots, each command-loss response, hire / transfer refusals; `-- --measure` prints hit rate and time-to-kill per level (about 5 minutes)
- `test/BoardingCheck.tscn` — headless check of crew and boarding (crew limits from size and part stats, derelict and crew factor, record, hire / dismiss at a habitat with refusals, board refusals, fight win / repelled / recall / cut, take cargo / crew / capture / leave, player ship lost when captured, Rust AI boarding)
- `test/CarrierDockCheck.tscn` — headless (`--fixed-fps 60`): carrier docking refusals, capture margins, chase of a straight and a turning carrier, repair, refit from the carrier's hold, ride along in the transfer record, launch velocity, carrier loss with and without escape
- `test/CarrierDockLiveTest.tscn` — playable: a Civic Roadster and an own Sovereign carrier flying a circle (`-- --start test_hub`); G docks and undocks; `--shots <dir>` saves approach, docked, hangar and launch pictures (windowed)
- `test/TurretImportCheck.tscn` — headless check that turrets from a real parts.blend (`test/turret_parts/`, made by its `make_parts.py`) import under their hull parts, share meshes, carry weapons and aim
- `test/MuzzleHeightCheck.tscn` — windowed check that a shot from a muzzle 1.6 m up is drawn there and falls to the plane
- `test/GuidedHitCheck.tscn` — headless check that a guided missile hits and damages a ship
- `test/ProjectileTriggerCheck.tscn` — headless (`--fixed-fps 60`) check of the weapon and projectile data: every trigger condition and result, fire modes, charge, spread, magazine, recharge, ammunition, projectile change, guidance, shoot-down, mining tier (uses the `test_*` files in `content/weapons/` and `content/projectiles/`)
- `test/PhysicsOnlyCheck.tscn` — headless guard: fails on each motion line (position, rotation, velocity) that `test/motion_lines.txt` does not hold; a new line for a physical object needs the user's approval
- `test/PhysicsMotionCheck.tscn` — runtime guard: wraps another test (`-- --target res://test/X.tscn [--max-sec N]`) and fails when a ship changes position, yaw or velocity by more than one physics step allows
- `test/UIStyleCheck.tscn` — headless guard: fails on new color literals, own style boxes or number font sizes in UI files past the reviewed per-file counts
- `test/AsteroidMeshCheck.tscn` — headless check of the asteroid generator (same seed same mesh, closed meshes under `tri_max`, convex shape size, metal mask range, build time, site richness, drops by richness, strange system rule); for each mesher (`surface_nets`, `surface_nets_lod`, `radial_lod`, `radial_two_shell`): determinism, triangles, closed shells, hull points under `hull_points_max`, LOD arrays valid
- `test/WeaponLab.tscn` — windowed weapon lab (`docs/spec/system-weapons/system-weapon_lab.md`): choose weapon, projectile, modules and target; mouse aim, left button or Space fires, T auto aim, R reset numbers, P panel (edit, Save, Reset); `-- --shots <dir>` fires by itself and saves pictures. Balance table: `Godot --headless --fixed-fps 60 --path . res://test/WeaponLab.tscn -- --auto [--out <file>] [--only <weapon id part>]` writes `build/weapon_lab.csv` (about 2 minutes, same settings give the same file)
- `test/EffectsLab.tscn` — windowed effects lab (`docs/spec/system-vfx/system-effects_lab.md`): library of all composites (search, type, preview, new, duplicate, delete) and an editor (timeline = layers, atom values, moving shot); `-- --open <composite>` opens one, `-- --shots <dir>` saves pictures of each screen
- `test/EffectsLabCheck.tscn` — headless (`--fixed-fps 60`) check of the effects lab: new, add each atom, drag delay and order, copy / remove, colors above 1 after a save, files changed by another program, save as copy, delete, Reset, a moving shot for each composite, random values per play (range, HOLD ROLL, bursts); it writes and removes `zz_check*` composites
- `test/WeaponLabEditCheck.tscn` — headless (`--fixed-fps 60`) check of the Projectiles tab of the weapon lab: composite per slot, add / remove triggers and results, every result kind, saved copy, removal while shots fly, Reset; and of its library: each projectile can be picked, new / copied / deleted weapons and projectiles, no loadout draws a new weapon
- `test/EffectDataCheck.tscn` — headless check of the effect data (merge order atom, layer, slot; the atom API of every kind; override fields exist; slots name existing effects; overrides survive a save; death and weapon explosion per damage type and size; composite edits of the lab)
- `test/AsteroidLab.tscn` — windowed look lab for the asteroid meshes: R seed, +/- richness, [ ] count, T type, L view, M mesher, G game scale view (true size, pilot camera at 50 / 200 / 500 m: keys 1 2 3), Space reload `data/asteroid_gen.tres`, P hides / shows the settings panel (a control per setting of `AsteroidGenConfig` and its noise layers, rebuild 0.25 s after a change, Save / Reset buttons); `-- --demo-layers <dir>` saves 3 pictures with other noise types on the layers; `-- --out <dir>` saves pictures per mesher (top-down and game scale), `-- --lod-px <n>` sets the mesh LOD threshold
- `test/AsteroidBench.tscn` — windowed bench of the asteroid meshers (`-- --lod-px 1,2,4 --frames 300`): 100 asteroids at 200 / 500 m (GPU ms, draw calls, triangles drawn) and 100 RigidBody3D asteroids with 10 bumpers (physics ms), table on the console
- `test/GroupMoveCheck.tscn` — headless check of group moves (speed, formation, obstacle path, follower dodge, player-only order, stop)
- `test/GroupMoveLiveTest.tscn` — Main + warp to a belt + Tactical group move of the player and escorts (path line, formation)
- `test/HostedSessionTest.tscn` — 2-player hosted session: run the host in the editor, then start a client with `/Applications/Godot.app/Contents/MacOS/Godot --path . res://test/HostedSessionTest.tscn -- --join 127.0.0.1 --bot`

- `test/StartOverrideLiveTest.tscn` — windowed: `-- --start test_hub [--shots <dir>]`, system map lists all locations, warps to 3 kinds, common gate jump to `test_gates`
- `test/HazardFeelLiveTest.tscn` — windowed: `-- --start test_hub --start-location test_hub/radiation_1 --shots <dir>`; ship at 5 distances from a zone centre (test-only placement), prints camera blend, dust and Geiger rate, one picture each
- `test/GasFogTest.tscn` — windowed: `-- --start test_hub --start-location test_hub/planet_2 --shots <dir>`; GPU frame time with and without the gas fog at 3 camera heights, pictures in a thick and a thin patch at 7 heights
- `test/MineLiveTest.tscn` — windowed: `-- --start test_hub --start-location test_hub/minefield_1 --shots <dir>`; a mine at 3 camera heights, before and after a scan, 5 pictures each over one blink period
- `test/MiningBeamCheck.tscn` — headless: mining beam, body units, hold full, scan marks, replica units
- `test/MiningOrdersCheck.tscn` — headless (`--fixed-fps 60`): Mine, Ore transport and Unload orders, waiting miner, refusals, a kept location; wrap it in PhysicsMotionCheck for the physics-only proof
- `test/MiningLiveTest.tscn` — playable: new game with a mining beam, an Atlas and 50 000 credits; `-- --auto [--shots <dir>]` runs the whole loop, `-- --auto --new-game` runs it from a normal new game (add `--fixed-fps 60`)
- `test/MiningBeamLiveTest.tscn` — windowed: `-- --start test_hub --start-location test_hub/belt_1 --shots <dir>`; ore looks, beam, hover text, HOLD FULL
- `test/HollowAsteroidCheck.tscn` — headless check of the hollow asteroid hideouts (`-- --only shell|dock|gate|sizes`): shell determinism, closed pieces with black cut faces, sector shapes, rock colour, cap fade, ring layout (arms, sky bridges), wall and floor parts, path and docking flight through the gap, undock out, gate open / shut / dock grant / destroyed, ship through an opened gate, medium and large layouts, guards outside
- `test/HollowAsteroidLiveTest.tscn` — windowed: `-- --start test_hub --start-location test_hub/hollow_1 --shots <dir> [--gate] [--warp test_hub/hollow_3]`; pictures outside with the cap closed, above with the cap faded, entry, pilot camera inside, gate shut and open, docking flight, docked
- `test/StressTest.tscn` — budget run (1000 entities, 250 AI ships): `--server` on one process, `--join 127.0.0.1 --bot` on the others

**Multiplayer:** command-line flags `--host`, `--server` (dedicated, no local player), `--join <ip>`, `--port` (default 7777), `--scene <res://…>`, `--sim-latency`, `--sim-jitter`, `--sim-loss` (after `--`). Server and clients must run the same scene. **Start override:** `--start <authored system id>` (for example `test_hub`, `test_gates`) and `--start-location <location id>` start a new game in an authored test system by hand: `Godot --path . res://Main.tscn -- --start test_hub`. In game, F2 shows the session panel (HOST / JOIN by direct IP).

**Dedicated server export:**
```
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release "macOS Dedicated Server" build/server/AllSpaceServer.app
"build/server/AllSpaceServer.app/Contents/MacOS/All Space" --headless -- --server
```

## Architecture

**Engine:** Godot 4.8 (.NET, net10.0), GDScript everywhere except `gameplay/weapons/ProjectileManager.cs` (C# only, performance-critical). Renderer: Forward+.

**Play plane:** All gameplay lives on the XZ plane at Y = 0. Velocities are `Vector3` with Y always 0. Rotations are Y-axis only (yaw). Ship forward is `-transform.basis.z`.

**Autoloads** (registered in `project.godot`, available globally by name):
- `PerformanceMonitor` — timing/count instrumentation; always bootstrapped first
- `GameEventBus` — global (session, UI, mode, map, local-player) signals and the client mirror of the shown instance's signals. Instance-scoped signals live on each location's `LocationEventBus` (core_spec §5.1)
- `ContentRegistry` — scans `/content/` at startup; indexes ships, weapons, modules, effects, locations
- `PlayerState` — local player view only (shown ship, mode). Ship identity and loadout live in `PlayerRecord` on the server
- `EffectsService` — effect pool orchestration (replaces the former VFXManager)
- `Session` — integrated server: transport (OfflineMultiplayerPeer in single player), PlayerRecords, RequestRouter (ownership checks), snapshots, per-player fleet layer
- `GameBootstrap` — registers custom Performance monitors
- `UITokens` — design tokens for UI
- `StarField` — galaxy catalog, skybox, nebulae
- `MCPRuntimeBridge`, `_mcp_game_helper` — editor-tooling autoloads from the `godot_ai` addon (live testing only; no game logic; the dedicated-server export leaves addons out)

**Per-instance services** (nodes under each `LocationInstance`, not autoloads): `LocationEventBus`, `ProjectileManager` (C# dumb pool), `GuidedProjectilePool`, `DamageResolver` (sole subscriber to its instance bus's `projectile_impact`; without it nothing in that instance takes weapon damage). A scene with no `LocationInstance` (e.g. older test scenes) becomes a default instance and gets these services on first use.

**Directory map:**
```
core/           GameEventBus, GameBootstrap, services/ (PerformanceMonitor, ContentRegistry, PlayerState), resources/ (Resource scripts), starfield/
gameplay/       All game systems — ai/, camera/, effects/, entities/, fleet_command/, net/, physics/, weapons/, world/
content/        Per-item content folders (ships, weapons, modules, effects, locations) — one folder per item, .tres files
data/           Global config .tres files (factions, AI profiles, damage types, world_config)
ui/             UI scenes and UITokens
test/           Standalone test scenes
docs/spec/      Authoritative system specs — read before implementing any system
assets/         Shaders, fonts, Blender source files
```

**Content pattern:** Adding a ship, weapon, or module requires only a new folder under `/content/<type>/<id>/` containing a `<type>.tres` file (e.g., `content/ships/my-ship/ship.tres`). No code changes needed. ContentRegistry auto-discovers it. Authored locations follow the same pattern: `content/locations/<id>/location.tres`. Location kinds too: `content/location_kinds/<id>/kind.tres` (generation rules, spawn tables, background layers, lighting override; a new kind with an existing placement strategy needs no code).

**World model:** a system is a set of locations (100 km radius each). `LocationManager` (in the main scene) owns location instances; players warp between locations from the system map and between systems from the galaxy map (one map window: M opens it, 1 / 2 / 3 = LOCAL / SYSTEM / GALAXY). No chunk streaming, no origin shifting.

**Cross-system communication:** signals only, on the correct bus (core_spec §5.1). Systems inside a location instance use that instance's `LocationEventBus`, found through the instance root, never under `/root`. Global and client systems use `GameEventBus`; client systems never connect to a `LocationEventBus` (the `InstanceRelay` mirrors the shown instance onto `GameEventBus`). No `get_node()` across system boundaries, no direct references between systems. Local parent-child signals are fine within a scene. Instance systems get their bus with `LocationEventBus.of(self)`; client systems listen to the mirrored signals on `GameEventBus`. Each signal's scope is in `docs/spec/system-game_event_bus/system-game_event_bus.md` and `SIGNAL_CATALOG.md`.

**Data format:** `.tres` Resource files are the default. JSON requires a stated justification (external tooling, batch pipelines). All tunables use `@export` properties with type hints so they're inspector-editable.

**PerformanceMonitor:** Every system with significant work wraps it in `_perf.begin("MetricName")` / `_perf.end("MetricName")`. Canonical metric name strings are in `docs/spec/core_spec.md §7`. Never instrument inside inner loops.

## Hard Constraints

- **No 2D nodes** — `Node2D`, `RigidBody2D`, `Area2D`, `Camera2D`, etc. are banned entirely
- **No `Vector2` or `Vector2i` for world-space**
- **Y = 0 always** — the Jolt axis locks keep bodies on the plane; do not correct `position.y` in a script
- **No hardcoded values** — everything tunable goes in `.tres` files under `/content/` or `/data/`
- **No direct cross-system calls** — signals only, on the scoped bus (`LocationEventBus` per instance, `GameEventBus` global)
- **Only physics moves ships (core principle, user 2026-11-28)** — no code anywhere (Ship.gd, AI, warp, form-up, arrival, transfer, fleet command) writes a ship's position, rotation or velocity for motion; ships move and turn only through thruster forces/torque from the unified input interface. Allowed exceptions: initial spawn placement of a new ship, zeroing `position.y`, and client replicas copying the server's physics state. Warp departure and arrival must be flown with thrust (no teleport into place, no snapping headings)
- **UI uses the design system** — use `UITokens` and its shared styles; no colors, font sizes or style boxes of your own in UI files. Read `docs/spec/system-ui/system-ui_design.md` (Design Tokens) before UI work
- **C# only for `ProjectileManager`** — everything else is GDScript
- **Resource paths in exported builds** — use `ResourceLoader.exists` / `ResourceLoader.list_directory` for `res://` resources, never `FileAccess.file_exists` / `DirAccess` (exports remap files)
- **Never save project settings from an editor session that predates a `project.godot` change** — restart the editor first, or it writes its stale in-memory settings back

## Where Things Go

| Document | Question | Content | Location |
|---|---|---|---|
| **Idea** | What if? | What the user might want. Can be vague, incomplete or contradictory. Nobody builds from it. | `docs/ideas/` |
| **Spec** | How does it work? | How a system must work. Exact and authoritative. The code must agree with it. | `docs/spec/` |
| **Todo** | What is next? | Work that must be done. One short line with a checkbox, linked to a spec or idea for details. | `docs/todo.md` |

**Saved state:** state that must survive a restart goes in the register of `docs/spec/system-saving/system-saving.md` §3 (one row: what, owner spec, status). The owner spec gets a "Saved state" line that points to the row. Add the row when the state is decided, not when it is built.

Flow: idea, spec, todo, code. A small bug or tuning task can go directly to the todo.

**Remind the user:** when the user puts something in the wrong place, or does not know where it goes, name the correct place and the reason.

**Idea rules:** you organize `docs/ideas/`. `README.md` is the index (one line and a status per idea: `raw`, `decided`, `in spec`). One file per topic. Keep the user's meaning; do not add your own design to an idea; mark your questions and suggestions as yours. Tell the user when an idea conflicts with a spec.

## Protocols

**Branch protocol:** Ask the user before you create a branch. Name the proposed branch and the reason. Do not run `git switch -c`, `git checkout -b` or `git worktree add` until the user agrees.

**Systems protocol (user 2026-12-27):** Never build a one-off or a feature for one faction. Before you design or build any feature, ask two questions and state the answers:
1. Could there be more things like this later? If yes, build a general, data-driven system, and make this feature its first use.
2. Is there a similar system already? If yes, extend it so the feature fits into it. Do not add a second one.

Document the general system in its spec, not only the first use.

**Deviation protocol:** If a spec cannot be followed as written (Godot API limitation, logical conflict), stop and report in this format before writing any code:
```
[DEVIATION REQUIRED]
Spec:     <filename> §<section>
Problem:  <what the spec says and exactly why it cannot be followed>
Options:
  A. <description> — <tradeoffs>
  B. <description> — <tradeoffs>
Recommendation: A because <reason>
```
After confirmation: implement, update the spec, append to `docs/decisions_log.md`.

**Living spec protocol:** Any decision affecting a system's behavior, data format, signals, or algorithms that deviates from a spec requires a spec update in the same session BEFORE any development is done. Code change and spec update are one atomic commit.

**Spec-before-code protocol:** If working on a spec and making a decision that changes behavior — update the spec markdown before writing any code.

## Key Docs

| File | Purpose |
|---|---|
| `docs/agent_brief.md` | Build status table, session-end checklist, recent decisions |
| `docs/spec/core_spec.md` | Architecture rules, data format policy, PerformanceMonitor contract |
| `docs/ideas/README.md` | Index of ideas (not authoritative) |
| `docs/decisions_log.md` | Full history — append only, never edit existing entries |
| `docs/SYSTEMS.md` | System lookup: build step → spec file, PerformanceMonitor metrics |
| `.claude/skills/shipbuilding/`, `assets/blender/shipgen/factions/<name>.md` | Building ship parts in Blender: load the `shipbuilding` skill (general method), then read the faction's style file (`sol.md`, `pirate.md`). Files in `assets/blender/shipgen/` |
| `docs/spec/system-game_event_bus/SIGNAL_CATALOG.md` | Complete signal list |
| `docs/spec/system-*/system-*.md` | Per-system specs (authoritative for each system) |

## Session End Checklist

1. Run `graphify update .`
2. Update build status table in `docs/agent_brief.md`
3. Append decisions to `docs/decisions_log.md` with `Spec updated: yes/no/pending`
