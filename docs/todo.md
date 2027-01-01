Owners (2026-12-20): `[Ryan]` = needs Ryan (play test, design decision, interview, judging a look); `[Claude]` = Claude can do it alone. Items marked before 2026-12-20 were sorted by keyword: move any that are wrong.

## Busy world (user, 2026-12-25)
[x] [Claude] No empty location, 2 to 3 fields on average, crowded belts, debris at wrecks, much more traffic (system-sites.md, Never empty and busy)
[x] [Claude] Traffic uses the Civic Transit Union ship classes; the ancient mystery is a mirror relic
[ ] [Claude] Audit all game systems with the CLAUDE.md "Systems protocol": find one-offs and similar systems; reduce and reuse where it makes sense (report first, user approves changes)
[ ] [Ryan] Play test density and frame rate in a belt and at a populated planet; tune counts
[ ] [Claude] Rogue body vent, dim star and blue dust; strange planet machine-world look; map icons (user agreed 2026-12-25); ion storm after its event design

## Play test when Ryan is home from vacation (user, 2026-12-25; start the game with `--start test_hub`)
[ ] [Ryan] Ancient gate (Test Ancient Gate): the mirror shows the galaxy, nebula and sun; brightness of the stars in it
[ ] [Ryan] Collapsed gate (Test Deep Space): fly between the shells, go through the three folded shard pairs (blue, violet, orange) in both directions, watch the camera on each jump; tune the fold places in `content/sites/ancient_ruin/site.tres`
[ ] [Ryan] Folded shards with two players in a hosted session: both see the same jump
[ ] [Ryan] Gate hum with headphones at both gates: loudness, pitch, harshness (`NEAR_DB`, `RANGE_M` in `gameplay/world/AncientHum.gd`)
[ ] [Ryan] Gas cloud wind: it now plays its full 4 s loop, so it can sound different
[ ] [Ryan] Strange planet (Test Strange World): fly the gaps of the crystal labyrinth and the lane in the leviathan ribs, destroy crystal clusters and sell Strange Crystal, look at the mote veil (faint)
[ ] [Ryan] Rogue body (Test Rogue Body): the ice shard field looks sparse
[ ] [Ryan] Wrecks, props, natural wonder, spatial rift, jump gate (hole radius now 240 m) and pirate hideout: look and collision
[ ] [Ryan] Docking at the pirate hideout: four station and docking tests reached their time limit and are not verified
[ ] [Ryan] Carrier docking (built 2026-12-27, spec docs/spec/system-stations/system-carrier_docking.md §9): play `test/CarrierDockLiveTest.tscn -- --start test_hub`, judge the chase and launch; decide the proposals (bay places and sizes, CarrierConfig values, dock key target rule, a docked player when the carrier leaves the location)
[ ] [Ryan] Hollow asteroid hideouts (built 2026-12-27, reworked small 2026-12-27, spec docs/spec/system-locations/system-hollow_asteroid.md §4, §10): fly into Test Hollow Small (`--start test_hub --start-location test_hub/hollow_1`); judge the closed rock with black cut faces, the arms and sky bridges, the floor layout; approve the small before medium and large get the ring layout
[ ] [Claude] Hollow asteroids medium and large: ring layout (arms, sky bridges) after the user approves the small
[ ] [Claude] Hollow asteroids: AI combat flight inside the cavity does not route through the entries; radar blocking by the shell (idea detection-scanning-evasion)

## Asteroid fields and backdrop (2026-12-20, built; spec `docs/spec/system-asteroids/system-asteroid_fields.md`)
[ ] [Ryan] Test the asteroid fields in play: density and rock size feel, activation radius (1000 m), shots passing through rocks over 1000 m away, local map showing only rocks with bodies
[ ] [Ryan] Test the backdrop: generated rock mesh, system rock colour across several systems, frame cost
[ ] [Ryan] Test a hosted session (host plus client bot) to check that field rocks reach a remote client
[ ] [Ryan] Decide the tuning values: `cell_m`, noise, `p_max`, activation radii (`data/asteroid_field_config.tres`), kind-specific density ranges, drops by size
[ ] [Ryan] Decide what to do with `project.godot` (the editor reformatted it; only the Jolt limit line is committed)
[ ] [Claude] Run NetLagTest and InstanceIsolationTest again (no result line after the field build) and trace the LocationWarpTest flake
[ ] [Claude] Measure the backdrop triangle cost; drop the metal shell from the backdrop mesh if it is heavy
[ ] [Claude] Add metric `AsteroidField.rocks`; check the remote client path in a headless run
[ ] [Claude] Check the backdrop rotation and zoom direction
[ ] [Claude] Large asteroid spawn overlap with field rocks; PhysicsOnlyCheck StarField.gd count (old failure)

## Mining MVP (2026-12-25; spec `docs/spec/system-mining/system-mining.md`)
[ ] [Ryan] Review the mining spec, mainly the items marked proposed
[x] [Claude] M1 goods, recipe change, config, body type and grade, refine roll (2026-12-25, test/MiningDataCheck.tscn)
[x] [Claude] M2: rocks of the `asteroids` spawn table (sol_start/planet_2) have ore (2026-12-25)
[x] [Claude] M2 mining beam, body units, scan marks, asteroid looks (2026-12-25, test/MiningBeamCheck.tscn, look: test/MiningBeamLiveTest.tscn)
[ ] [Ryan] Judge the mining look: green beam, crystalline rocks (`crystal_*` in `data/asteroid_gen.tres`), small rocks give only 2 or 3 units
[ ] [Claude] Mining: show the ore of field rocks without a body (over 1 km from a ship) on the local map after a scan
[x] [Claude] M3 REFINE tab, goods storage, market rows (2026-12-25, test/RefineBuyCheck.tscn)
[x] [Claude] M4 buy the Atlas, new game start (2026-12-25, test/RefineBuyCheck.tscn)
[x] [Claude] M5 mine, ore transport and unload orders (2026-12-25, test/MiningOrdersCheck.tscn)
[x] [Claude] M6 test/MiningLiveTest.tscn with full mining gear (2026-12-25, automated loop with `-- --auto`)
[ ] [Ryan] Play test/MiningLiveTest.tscn: feel of the orders, transfer rate, prices, the 45 km flights at the start
[ ] [Claude] StanceCheck "repeat attack" is unstable; it also fails without the M5 code

## Weapons System
[ ] [Ryan] Decide how the player gets ammunition (station shop row, and whether the old autocannons use it) (system-weapon_data.md "Basic weapon set")
[ ] [Ryan] Decide the equipment groups and the weapon kit, then an equipment spec (docs/ideas/weapons-and-equipment.md)
[ ] [Claude] Model separate medium and large autocannon meshes; today they are the small mesh scaled by make_cannons.py (user accepts this for now, 2026-12-26)
[x] [Claude] Build tethers and system disruption, phases E1 to E4 (docs/spec/system-equipment/system-tethers_and_disruption.md)
[ ] [Ryan] Test the EMP gun in game: disruption on each system, electric arcs, warp interrupt (approve before grapple phase E2)
[ ] [Ryan] Test grapple and tractor beam (test/TetherLiveTest.tscn) and approve the (proposal) items in the tethers spec §7
[x] [Ryan] Approve the draft spec: crew and boarding (approved and built 2026-12-28, test/BoardingCheck)
[ ] [Ryan] Play the pirate behaviors in test_hub (corsair_raid_1, maelstrom_trap_1, rust_swarm_1) and approve the (proposal) items in system-ship_interactions.md, system-cargo_demand.md, system-jamming.md §7, system-ai_commander.md §12
[x] [Claude] AI grapples often miss: lead now uses the shooter-relative velocity and the slowest shot of the fire groups, no fire out of range (system-ai_behavior.md §7, §8; 0 % to about 20 % per hook shot)
[ ] [Claude] AI fixed weapons still miss while the nose lags the aim point more than the ±2° cant (15° fire angle); proposal: fire a group only when its shot line passes the target (needs user approval)
[ ] [Claude] PhysicsMotionCheck spin false positive at a cruise switch: the ship applies torque under the old max_torque in the frame its AIPilot turns cruise on (2 frames per ship); fix the check sample or the script order (user approval: it changes a bound)
[ ] [Claude] Loot flotsam can be destroyed by shots still in flight when the target dies (Rust strip, Corsair collect)
[ ] [Claude] Player jammer key (needs a project.godot InputMap action; editor must restart first) (system-jamming.md §7)
[ ] [Ryan] Weapon builder and test tool: build, test and tune weapons and weapon effects (user, 2026-12-02)
[ ] [Ryan] Weapon muzzle off the play plane, for looks only (user, 2026-12-12; docs/ideas/weapon-height-and-cant.md). Ships stay on Y = 0
[x] Spec: core_spec Y = 0 exception and weapons spec §5 (Fixed Cant, Muzzle Height) written 2026-12-12. Open: real-height hits (no, per spec)
[x] Muzzle height built for dumb projectiles (2026-12-12): spawn `position.y` carries h, ProjectileManager draws it falling at 2°. Beams and muzzle flash already used the real muzzle. Guided missile visuals: with the missile spec. Checked with test/MuzzleHeightCheck.tscn (windowed)
[x] Fixed cant built (test/FixedCantCheck.tscn): ±2° yaw tracking for `fixed` hardpoints (HardpointComponent, ShipFactory arc 4°, replica aim_yaw). Axum gimbal hardpoints (donut) already track within 25°
[ ] [Claude] Check what assumes Y = 0 for shots: WeaponComponent muzzle_pos.y (lines 289, 311, 363), ProjectileManager, guided pool, beams, snapshots
[ ] [Claude] Missile barrage fan-out pattern: own spec, later
[ ] [Claude] Develop the weapon system further: torpedo / dumb rocket area damage with falloff and explosion effect (spec review D-11, 2026-11-28)
[x] Collision, part and ram damage (D-4): one damage path, per-part armor and HP, broken parts stop systems and hardpoints, Draugr strikers ram (phase-damage_resolution.md §Collision, part and ram damage; built 2026-12-28, test/DamageCheck.tscn)
[ ] [Ryan] Play test collision, part and ram damage: collision_min_speed_mps 25, collision_damage_per_impulse 0.0015, ram armor 0.8, engine parts break early (data/damage_config.tres)
[ ] [Claude] Part damage on the client HUD: per-part HP view (part of the larger UI update)
[ ] [Claude] Guided weapon content and guidance modes track_cursor / click_lock (spec review D-10)

[ ] [Ryan] Interview with the user, then update the weapons spec for heat damage: `plasma` and `fusion` damage types, and heat that collects on the target (user, 2026-12-08; notes: docs/ideas/faction-sol.md)

## Sol Faction
User 2026-12-08. Faction data built: data/factions/sol.tres. Colours not judged in game yet.
[ ] [Ryan] Luminary: decide the glow line (rim of the front crescent, or a ring around the central sphere)
[ ] [Claude] Luminary: hitboxes and ship.tres (slower, more hull points and mass); needs the folder rework or a flat folder, the game does not find content/ships/sol/luminary/
[ ] [Ryan] Sol weapons: plasma cannon and fusion beam (after the weapons spec interview)
[ ] [Ryan] Sol standing: design interview (docs/ideas/faction-sol.md)

## Data Structure
[ ] [Ryan] Rework the content folder structure, soon: for example ships grouped in faction folders (content/ships/<faction>/<ship>/). ContentRegistry scans one level only; spec system-ship.md says a ship class is never a faction, so decide that too (user, 2026-12-08)
[ ] [Claude] Audit and research the data structure of ships, ship parts, weapons and projectiles. Consider separating weapons and projectiles. Check for triggers and events, build them in if missing (user, 2026-12-02)

## Fleet Command
[ ] [Claude] Order queue per ship: Shift+right-click appends an order behind the current ones (spec review B-8, 2026-11-28)

## UI
[ ] [Ryan] Tune the UI: slightly larger text, antialiasing (user, 2026-12-02)
[ ] [Claude] Larger UI update: fix panel overlap at 1280x720 (demand and docking panels cover other HUD panels) (user, 2026-12-28)
[x] [Claude] Build pilots and command, P1 to P4 (`docs/spec/system-ai/system-pilots.md`, built 2026-12-28, test/PilotCheck)
[ ] [Ryan] Play test pilot levels: is rookie / trained easy enough; tune `content/pilot_skills/` and the mix in `data/pilot_config.tres`
[ ] [Claude] Pilot transfer between a carrier and a docked ship (needs a carrier crew screen)
[ ] [Ryan] Which sensor modules mark the command ship (today: small sensor suite, 1500 m, proposal)
[x] Figma component library: communicate UI ideas to agents and keep the UI of every game system consistent (user, 2026-12-02). Built 2026-12-04: https://www.figma.com/design/CdR82mRLW4ISNrFBiZQ3FS (foundations, atoms, one page per module)
[x] UI code matches the Figma design system: general tokens in UITokens, one amber and one red, shared panel / button / field / menu styles (built 2026-12-04)
[ ] [Claude] Tactical HUD panels: fleet selection, sector info, fleet roster, order toolbar (spec review D-15, 2026-11-28)
[ ] [Claude] Corner-clip panel shape (spec review D-20)
[ ] [Claude] Target lock panel (spec review D-21)

## Galaxy Map
User 2026-12-02: the galaxy map is a mess and needs improvements.
[x] Reach: only 3 to 6 systems reachable at start (built S8: warp_range 1 400–1 600, start search requires 3 to 6; how reach grows is open) (was about 2 000 in one jump range); better ships unlock more, by radius (user, 2026-12-15; docs/ideas/galaxy-population-density.md). Update the galaxy map spec first
[ ] [Ryan] Design the ship jump range (loadout, escorts' minimum) that overrides the base jump range (system-galaxy_map.md §11, StarField.jump_range_for)
[x] Tune scale and camera (2026-12-05: drag follows the cursor at every zoom; scale feel not judged in game yet)
[x] Free the map camera rotation (2026-12-05: right drag yaws and pitches about screen centre)
[x] Redesign the map interface (2026-12-05: GalaxyMapUI, Figma GalaxyMapScreen v2; JUMP button)
[x] Redesign the selected star indicators (2026-12-05: screen-space brackets, rings, names)
[x] Indicate where the player can travel (2026-12-05: dashed range circle, out-of-range stars dimmed)
[x] List of nearby stars (2026-12-05: NEARBY, 6 nearest)
[x] List of recently visited stars (2026-12-05: RECENT, this session only)
[ ] [Claude] Star names overlap when two marked stars are close on screen
[ ] [Ryan] Start systems for multiplayer: spec first (docs/ideas/multiplayer-start-systems.md)

## Nebulae
Spec: docs/spec/system-nebula/system-nebula.md (draft; settle the open points in §9 first). User 2026-12-07. 2026-12-17: ion storms are events inside nebula clouds (system-sites_hazard.md); settle the nebula foreground (§7) with the events idea.
[ ] [Claude] Region data: every system has a region (colour) and a nebula strength 0–1
[ ] [Claude] Galaxy map: 3D nebula clouds in region colours
[ ] [Claude] System background: detailed, varied nebula sky (styles, movement, lightning), no parallax, weak light tint
[ ] [Ryan] System foreground (later, design first): thick cloud in gameplay that affects detection radius

## System Map
User 2026-12-02.
[x] Location names: show a name only on hover over its map location or its list item (today names always show and block each other)
[x] Travel with a button, not with a single click on a location
[x] Location list: a warp button appears on item hover, one click warps
[ ] [Claude] Location hover popover: location name and important discovered things there (for example stations)

## Discovery
[x] Design interview, then spec (docs/ideas/discovery.md)
[x] Build 10: contact / approach / scan tiers, basic scan, location pips, group share over PlayerRecord.group_id, manual share (built 2026-12-17, system-discovery.md)
[ ] [Ryan] Group system: form a group, set PlayerRecord.group_id, UI (system-discovery.md Not built 3)
[ ] [Claude] Share UI for request_share_discovery and request_share_gate_code; cost of manual sharing (open)
[ ] [Ryan] Scan upgrades by components, pip detail steps (kind, owner, size), separate long scan (needs ship systems design)
[ ] [Ryan] Scan display of wreck contents and trap warning (system-sites_derelict.md)
[ ] [Claude] Server check that a warp target is a known location or pip (today any location id is accepted)

## Visuals
[ ] [Claude] Asteroid belts and asteroid generation need work; improve visual fidelity (user, 2026-12-02) — spec: `docs/spec/system-asteroids/system-asteroids.md` (draft 2026-12-18)
[ ] [Claude] Galaxy resource density map (noise, like the inverse of population) feeds system and location richness: spec it in the galaxy generation spec (`docs/ideas/resource-density-and-asteroids.md`)
[ ] [Claude] Strange planet: machine-world surface mode, unique sites (crystal field, mote veil, crystal spire), remove the landmark cylinder (`system-exploration.md`)
[ ] [Ryan] Gas cloud fog is invisible above 2000 m: flat haze quad for high zoom (user to decide; `system-sites_hazard.md`)
[ ] [Claude] `PhysicsOnlyCheck` fails on `core/starfield/StarField.gd`: 4 motion writes, 3 reviewed (not from the hazard work)
[ ] [Claude] In-system stars look really bad: research star rendering and propose visual ideas, then fix (user, 2026-12-02)

## Tooling
User 2026-12-02.
[ ] [Claude] Celestial body authoring tool: planets, stars, black holes and other background objects (user, 2026-12-02)
[ ] [Claude] Research how an agent can model game assets (partly done 2026-12-05: the two items below are the plan)
[x] Blender MCP: live Blender control for the agent (user, 2026-12-05; connected the same day)
    Goal: the agent models WITH the user in the open Blender session, and it can see its own work. Today the agent only runs headless scripts (`Blender -b <file> --python <script>`): it cannot see the viewport, so it judges shape from numbers. A screenshot review loop is the largest expected quality gain.
    Approach:
    - Installed and working (2026-12-05): the official Blender Lab "MCP" extension in Blender 5.3 (`~/Library/Application Support/Blender/5.3/extensions/lab_blender_org/mcp`, port 9876, auto start). Claude Code client = the `blender-mcp` binary from the Claude Desktop Blender connector bundle: `claude mcp add --scope user blender -- "/Users/ryan/Library/Application Support/Claude/Claude Extensions/ant.dir.gh.blender.blender-mcp/.venv/bin/blender-mcp"`. The path can change when Claude Desktop updates the connector; re-add it then. Do NOT use `uvx mcp-for-blender` / `ahujasid/blender-mcp`: different socket protocol, it hangs on "waiting for response".
    - Tools: scene and object summaries, `execute_blender_code` (needs `import bpy`, returns the `result` variable), window and area screenshots, viewport and thumbnail renders, bundled API and manual docs search. No Poly Haven / Sketchfab download (that was the ahujasid add-on); get reference models by hand.
    - Only one client at a time (Claude Desktop or Claude Code). The extension runs generated Python with no real sandbox; save work before agent sessions.
    - Reference library for inspiration: 5–10 models the user likes in a folder such as `assets/reference/` (not under `content/`, never shipped). The agent studies silhouette, proportion and detail density; it does not copy geometry. Check each licence before anything enters the game (many Sketchfab models are non-commercial or need attribution); record source and licence next to each file.
    - Trial: one small part (a weapon or a station spine) with the MCP + the skill below; the user judges the result.
[ ] [Claude] Blender modelling skill: project rules and workflow for agent modelling (user, 2026-12-05)
    Goal: every agent session starts with the project's modelling rules and a tested workflow, so it does not re-read the README and specs each time and miss a rule. The MCP (above) gives the hands and eyes; the skill gives the knowledge. Hardpoints and vertex painting are project-specific and must be baked into the skill.
    Approach: a project skill, for example `.claude/skills/blender-modelling/SKILL.md`, plus a check script. Sources to condense (the specs stay authoritative; the skill links to them): `assets/blender/README.md`, `docs/spec/system-ship/system-ship.md` (§Faction colour scheme, §5 Parts GLB Structure, §Hardpoint Empties), `docs/spec/system-stations/system-stations.md` §6.1 model rules, the `new-ship` / `new-weapon` skills, and the existing generators in `tools/blender/` (examples of working code).
    Content:
    - Units and axes: 1 Blender unit = 1 m; Blender +Y = Godot −Z; play plane at Z = 0; export with `export_scene.gltf(export_format='GLB', export_yup=True)`.
    - Vertex colour codes, painted per face, exact 0 or 1 (never 0.5): primary FF0000, secondary 00FF00, glow FFFF00, engine 0000FF. Each blue island = one engine point (area-weighted centre, average normal = exhaust direction); nozzles as separate islands facing aft; no hand-made engine empties. Confirm the colour attribute exists and is exported.
    - Ship parts: one named top-level object per part; collision `<part>-hitbox-convcolonly`; hardpoints `HardpointEmpty_<part>_<location>_<size>` with the Godot −Z axis as the muzzle direction; hardpoints belong to the part that carries them.
    - Station parts: one folder per module `content/station_modules/<faction>/<part>-<x>x<z>/` (`.blend` + `.glb` + `station_module.tres`); object name keeps the faction prefix and has no `-`; footprint on the 50 m grid from origin (X 0..W, Y −D..0); sockets `SOCK_<part>_<face>_<n>` at cell centres (face from the name, not rotation); hitboxes `<part>-hitbox<n>-convcolonly`; spin child `<part>-spin`; 4 m edge rule at sockets; open from above for docks and bays; windows and lights use the glow code.
    - Style: the look the user wants per faction, recorded in `assets/blender/README.md` § Faction styles (Axum done 2026-12-05; Independent stations: curves joined with structural right angles, utilitarian and sleek). More input from the user is coming; add reference images when the reference library exists.
    - Check script (`tools/blender/check_parts.py`, run before every export): names follow the patterns, every face has an exact colour code, engine islands face aft, hardpoints exist and point along −Z, hitboxes exist per part, station footprints and sockets sit on the grid and match `station_module.tres`, no stray objects. A script catches what written rules miss.
    - Review loop: after each step take a top-down orthographic render (the game camera view) and one 3/4 view, compare with the reference, then change. Works headless (render to file) or through the MCP screenshot.
    - Finish steps: export the `.glb`, run the Godot import, run the matching test scene (StationLayoutCheck for stations, ShipFactoryTest for ships).

## Physics (core principle: only physics moves ships)
[ ] [Claude] Guided missiles fly by physics (thrust and torque); user rejected motion without force (docs/plan/motion_approvals.md D2). Spec first.
[x] Warp departure flown with thrust: fleet burns away on the travel heading before the cut to the streak view (spec review B-6 follow-up, 2026-11-28)
[x] Warp and fold arrival flown with physics: fleet enters at the entry point at warp exit speed on the travel heading, in its slots, then brakes to a stop in formation (no spawn at rest, no snapped heading)
[x] Transfer records: no saved-yaw snap on arrival (LocationManager ~216, 223, 591)
[ ] [Ryan] Middle base drag: speed halves in about 3-5 s after thrust stops (today fighter 0.8, corvette 1.2); retune AIPilot braking, arrival, formation, orbit, group speed (user decision B-6)
[x] PhysicsOnlyCheck: headless guard that fails on new writes to ship position/rotation/velocity outside an allow-list (spawn placement, position.y = 0, client replicas)
[ ] [Ryan] StressTest AI cost after the drag retune

## Stations
Spec: docs/spec/system-stations/system-stations.md. Built: S1 layout rules and data, S2 station entity, S3 builder. Research report: https://claude.ai/artifact/6riCxBM7kQTATxKasfr24c
Next (decided 2026-12-02): stations in the world generation (S6).
[x] S6 (built 2026-12-02): several stations per site (count_min/max on the `station` entry, cluster placement with site_gap_m / site_cluster_radius_m, `max_per_site` per role, bigger `entry_ring_m` for the station kind, golden rewrite, unique Station node names and the station key). Also roles and role-based generated stations (§13.7): StationRoleDefinition + role.tres files (outpost, mining, manufacturing, shipyard, trade hub, garrison), `functions` on modules, generator, `StationDefinition.role`, StationGenerationCheck
[x] New station modules for the roles (Independent kit, wave 2): built 2026-12-02. Next waves: more variety per role (a second dock type, a small habitat, a trade-hub market ring, mining drill rigs), module variants per faction
[ ] [Ryan] S8: docking, first iteration — spec ready: docs/spec/system-stations/system-docking.md (phases D1 server core, D2 AI and procession, D3 key G and approach HUD, D4 services screen, undock, hosted test). Owner decisions: dock anywhere, no combat lock, always autopilot (thrust interrupts), instances with stored ships of connected players are not freed, key G. Old summary: (§10.1, §10.2): request (smallest berth that fits), approach by thrust with HUD guidance, docked = the ship leaves the world and is stored in the station (ShipTransferRecord), escorts follow in a procession, services list from module functions, undock rebuilds the ship at the exit point. Berth `kind` landing / construction; `size_class` on ShipDefinition and `StationConfig.ship_size_order`; station key `<location id>#<n>`
[ ] [Claude] More faction module sets (each faction has its own modules)
[ ] [Claude] Planet-type weights on station roles (mining near belts, trade hubs near planets). `spawn_zone_max_offset` 3000 m is smaller than a station cluster (3.1 km): raise or place zones outside clusters before adding spawn zones to station locations
Deferred (later):
[ ] [Claude] S4: module damage (damaged = not working), core destroyed = derelict, persistent wreck clusters, salvage and repair
[ ] [Claude] S5: construction sites, build in place or tow and weld; only the weld snap may write position (PhysicsOnlyCheck allow-list, CLAUDE.md note)
[ ] [Claude] S7: growth and atrophy with system wealth and economy (needs an economy spec)
[ ] [Claude] Station energy: power output, distance to the star, brownouts (postponed by the user)
[ ] [Claude] Core upgrades by swapping the core module
[ ] [Claude] Builder: in-game entry with ownership, load a built station into a running location, undo; shared server clock for spin; derive a shared net_id for stations before station events are sent; try the builder with a real mouse (zoom, pan, right-click remove, keys)
[ ] [Ryan] Tactical and map display: station icon, selectable, dock order for escorts
[ ] [Claude] Replace the station and ship markers on the maps (local map, radar, pips) with custom icons that the user makes (user, 2026-12-04)

## Settings
[ ] [Claude] Game settings menu with key remapping (later; today the key map is fixed in project.godot)

## Project docs
[x] Rename the game from "All Space" (placeholder) to "Deep March" (user, 2026-12-02)
[ ] [Claude] Review CLAUDE.md scope: it should point to the spec index and state the working contract for agents. It should not hold spec details (architecture, directory map, hard constraints, test list, commands). Move details to the specs or docs/agent_brief.md. The weld-snap exception to the physics-only rule lives in the physics spec only (user, 2026-12-02)

## Cleanup
[ ] [Claude] Docking autopilot stops short on some station layouts: leader at rest 54 m from the hold point, never docks (seen 2026-12-08 with a pointer-order shipyard layout; berth holds near (75, -217) in sol_start/station_1). Reproduce (2026-12-15): remove `params.seed_id` from the `sol_start/planet_2` hub site; the new layout stops the leader about 180 m from the station centre
[ ] [Claude] PhysicsOnlyCheck fails on HEAD: core/starfield/StarField.gd has 4 motion writes, 3 reviewed
[x] [Claude] PhysicsMotionCheck position hits on FlightCheck (361 on HEAD) were the automatic centre of mass: a turning ship's origin moves by ω × r; the check now samples the centre of mass (FlightCheck PASS, 2026-12-28)
[ ] [Claude] Formation flight has no obstacle avoidance: an escort that undocks on the far side of a station cannot reach its slot (seen in DockingFlightCheck, corvette 914 m)
[ ] [Claude] StressTest AI time after docking D2 (not measured)
[x] EngineStreamer.gd:41 `is_visible_in_tree` on a null marker: seen 4× in one LocationWarpTest run (2026-12-02), not reproduced; probably a ship freed while its streamer still runs
[x] StanceCheck fails on HEAD: "hold fire" max slot error 34.3 m (limit 15 m). Found 2026-12-02 on a clean worktree; suspect commit f37514e (explicit inertia and braking-curve steering)
[x] PhysicsOnlyCheck fails on HEAD: LocationDirectory.gd (1 write, push_out) and SystemSky.gd (6 writes) from commit 9bb8828 need reviewed counts or removal
[ ] [Claude] Stations: shared server clock for the spin angle; derive a shared net_id for stations before S3 sends station events
[ ] [Claude] ProjectileManager `!is_inside_tree` errors at the end of a running battle: suspect GetWorld3D() in ProcessDumbCollisions / ProcessHitscanQueue (R2, 2026-11-28)
[x] SpaceBody.apply_impulse_at has no caller: delete or use
[ ] [Claude] Headless runs exit with signal 11 / code 134 at quit (engine crash, since before the polish series)
[x] Ship default loadouts name modules that do not exist (powerplant_standard, armor_light); only engine_standard and shield_standard exist (R3)
[ ] [Claude] Hardcoded values to data: SolarSystemGenerator star light_energy / light_range, Radar.radar_range 1000, GalaxyStar size/alpha, PilotHUD font sizes and separations (R3)
[x] GalaxyMapCameraConfig: delete unused free_flight_*, focus_*, cluster_view_*, pan_speed, camera_rotation_speed fields; delete empty GalaxyMap.crossfade_update metric pair (R3)
[ ] [Claude] WeaponComponent sends guidance "auto_lock" and balance missile values; use the weapon's own stats (R3, with guided weapon work)
[x] Stale doc refs: physics spec phase-physics_forces.md / ChunkStreamer; system-locations.md:5 supersedes chunk_streamer; GameCamera.gd:104 comment names system-solar_system.md §4 (R3)

## Ship Classes, Fleets and Identification
User 2026-12-09. Drafts: docs/spec/system-ship/system-faction_fleets.md, docs/spec/system-sensors/system-ship_identification.md. Variants are kit assemblies (system-shipgen.md, Kit assembly in the game).
[x] Class / variant terms: system-ship.md §1 stays; a variant is a combination of parts, assembled in Godot (user, 2026-12-14)
[ ] [Claude] Spawn kit ships in systems (variant id `kit`); nothing places them yet
[ ] [Claude] Fleet mix per system: classes and counts from faction strength and system needs (needs economy and war data)
[ ] [Claude] Ship identification: pips at far range (size by class), class icons at detailed radar range, class name on hover, variant details by ship scan
[ ] [Ryan] Ship capture: design interview (hard, not at game start; captured variant keeps its seed)
[ ] [Ryan] Codex of seen variants: design interview

[ ] [Claude] Sensor range as a ship stat that parts can change (first use: exploration cab) ([idea](ideas/detection-scanning-evasion.md); write the spec first)

- [x] Replace the `civic_shuttle` kit with the plot shuttle ([loadout spec](spec/system-loadout/system-loadout.md))

## Economy
[x] [Claude] Trade depth T1 to T5 (system-trade.md), built 2026-12-24
[ ] [Claude] Figma: add the RowCard and Scrollbar atoms and the new MARKET views (system-ui_design.md)
[ ] [Ryan] Play and tune trade: prices, pirate chance, shortage pay, contract reward
[ ] [Claude] Trade: show remembered prices on the system map; show system names in contracts, not ids
User 2026-12-11. Idea: docs/ideas/economy.md.
[x] Economy spec written 2026-12-11 (docs/spec/system-economy/system-economy.md)
[x] Economy E1 (2026-12-12): data and pure core (goods, config, role targets, module lines, Pricing, Trade, Repair) + checks
[x] Economy E2 (2026-12-12): EconomyService, wallet, tick, cargo + mass, router and DockingService wiring
[ ] [Claude] Economy: run HostedSessionTest with a trading client bot (spec §13), and send cargo_changed on peer join
[x] Economy E3 (2026-12-12): station screen header + MARKET tab
[x] Economy: trade live in the running game (2026-12-12, EconomyLiveTest); [ ] repair of a damaged ship live
[x] Economy E4 (2026-12-12): REPAIR tab
[ ] [Ryan] Economy E5: tuning pass in play (prices, targets, hold sizes, 2,000 starting credits; trader profit about 2,100 credits per hour)
[x] Agent decisions A1–A5 of the economy spec confirmed 2026-12-12 (A1 became the supply and demand model: recipes on modules, price from coverage; A5: cargo pods later with salvage and player death)
[ ] [Ryan] Cargo pods, wreck salvage and player death/insurance: one pickup entity (after the economy and quests)
[ ] [Claude] Quest spec (kill contract, haul goods): the main credit faucet, after E3
[x] Decide the 8 goods with the user (2026-12-11, docs/ideas/economy.md); [ ] the user gets the images
[x] Research economies in games and multiplayer games, first pass (2026-12-11, docs/ideas/economy.md § Research); deeper research only if the tick design needs it
[ ] [Ryan] Economy tick (server job, about every 10 minutes) and AI large scale trade: design interview, idea first
[ ] [Claude] Check the 2,000 starting credits when prices exist

## Station view
User 2026-12-12. Idea: docs/ideas/station-map.md. Spec: docs/spec/system-stations/system-docking.md §12.3, system-camera.md §Station View.
[x] Station view spec (2026-12-12)
[x] SV1: camera station view (enter blend, pan, zoom, limits, overview, exit blend) + PlayerState refuses Tactical while docked
[x] SV2: module outline shader, picking (cursor to station cell), hover name
[x] SV3: overview column (directory, status, UNDOCK) and module window (INFO + service tabs); flight HUD hidden while docked
[x] SV4: live test in Main.tscn with screenshots (dock, hover, overview F, module window, market buy, back, undock)
[ ] [Ryan] Station view play test by the user (pan feel, zoom limits, outline look, column width)
[ ] [Claude] Personnel per module (contracts, crew): after the quest spec

## Sites and location contents
User 2026-12-15. Spec: docs/spec/system-locations/system-sites.md (draft) and its sibling starter specs. Ideas: docs/ideas/location-contents.md. Branch: feat/sites.
Build slices (order):
[x] S1 Generation core: SiteDefinition, SiteWeight, SitesConfig, local population, generator, site tables for planet orbit / belt / deep space, placeholder natural sites and props
[x] S2 Arrival flag + `deep_space` kind; the `arrival` kind removed; system map shows only the arrival location on a first visit
[x] S3 Stations as sites: remove the `station` location kind; hubs and outposts; one-hub rule; migrate `sol_start`
[x] S4 Discovery: hidden sites, allied visible, discovered set per player, snapshots send visible sites only
[x] S5 Traffic and spawns: traffic paths, AI traders and patrols, the spawn table of system-sites.md §10 (placeholders; miners wait for a mining rig site)
[x] S6 Pirates (first scope, 2026-12-15): `pirate_hideout` kind (owner pirate, pirate station, black market and minefield markers), raiders at the hideout, owned belts no pirates. Raids not built (system-pirates.md)
[x] S7 Cruise (built 2026-12-15): autopilot to a known site (local map CRUISE button), thrust and speed scaled, interrupt hook only (rule open, system-cruise.md)
[x] S8 Population density map, start-system search, galaxy map reach of 3 to 6 systems (built 2026-12-15: system-sites.md §7, §8, system-start_systems.md, system-galaxy_map.md §11)
[x] S9 Gates: common jump gate pairs, ancient gates, ruins and codes (built 2026-12-15: system-sites_gate.md; open: gate models, jump cost, gates for dead ends)
[x] S10a Exploration kinds (built 2026-12-16: system-exploration.md; strange planet, rogue body, natural wonder, spatial rift; landmark marker sites)
[ ] [Ryan] S10b Experience and landing rewards, special marker after landing (needs the experience design; system-exploration.md Open)
[x] S11 Rename Site Plane / Site Band / Free Site to Location Plane / Location Band / Free Location in the sky spec and code
[x] S12 Site entities (natural, prop, derelict placeholders) (built 2026-12-16: system-sites.md §6.1; open: visibility of undiscovered bodies (§12 point 17), local map markers for non-gate sites, loot, mining, mines)
Flesh out the starter specs (user 2026-12-15, after the foundations are laid; each spec has an Open section):
[x] system-sites_natural.md (fleshed out 2026-12-16)
[x] Build 1: SiteStateStore and tick catch-up
[x] Build natural site repopulation: population and richness, tick catch-up, drops, `params.good` (system-sites_natural.md §4; built 2026-12-17; open: pickup of drops, harvesting)
[x] system-sites_derelict.md (fleshed out 2026-12-16; trap question and salvage details open)
[x] Build derelict war rate, technology ids and traps (built 2026-12-17: WreckRoll, WreckConfig; open: war husk record with ship class and cargo, scan display, towing, salvage, reverse engineering, trap on towing)
[x] system-sites_prop.md (fleshed out 2026-12-17; flotsam split out)
[x] system-sites_flotsam.md: build flotsam (built 2026-12-17: FlotsamDefinition, flotsam_table, count and tick catch-up, container and escape pod moved; open: pickup, scan pips, smuggler cache, cargo drop, war husks)
[x] system-sites_traffic.md (fleshed out 2026-12-17)
[x] Build traffic types and routes: trade, military, industry; stops at nodes; flotsam drop (built 2026-12-17, system-sites_traffic.md "Built so far")
[ ] [Claude] Traffic: standing cost of attacking ambient ships and the patrol call (needs a standing system; system-sites_traffic.md)
[x] system-sites_hazard.md (fleshed out 2026-12-17)
[x] Build hazards (2026-12-17): mines, radiation zone, gas cloud, site table entries (system-sites_hazard.md). Open: scan reveal, zone look, ion storm (events)
[x] system-sites_gate.md (common jump gates, fleshed out 2026-12-17)
[x] system-sites_ancient_gate.md (fleshed out 2026-12-17; mystery values and placement still open)
[x] Build ancient gate: coordinate-glyph codes, blind jump list, mystery sites, manual code sharing, fly-through (built 2026-12-17: system-sites_ancient_gate.md; open: show learned tech/lore/leads, a share UI, real mystery content, guarded place)
[x] Build common gate toll, fly-through prompt, auto-pay setting, galaxy map link lines (built 2026-12-17: system-sites_gate.md §6, §7; open: gate scene, toll values and receiver, escorts through the hole one by one)
[x] system-cruise.md (interrupt and fuel or heat closed for this series, 2026-12-17)
[x] Build escorts in cruise (built 2026-12-17): escorts cruise with the player (system-cruise.md)
[x] system-discovery.md (how a site and a location are found) (decisions 2026-12-16; scan, pips, sharing not built)
[ ] [Ryan] system-saving.md: fill the register and design the save file (starter 2026-12-16; other specs add rows when they decide saved state)
[x] system-start_systems.md (basic start, 2026-12-17)
[x] Build start: hub market and repair role, default start_mode search, several starts apart (system-start_systems.md) (9a)
[x] Authored test systems `test_hub` and `test_gates` and TestSystemCoverageCheck (9b, system-start_systems.md); 8 checks moved off sol_start
[x] Command-line start override `--start <system>` `--start-location <id>` for hand play in test_hub / test_gates (system-start_systems.md)
[ ] [Claude] Move the remaining tests off sol_start (docking, station view, Main live tests, golden and seed checks), then remove sol_start
[x] system-exploration.md (props allowed; experience later, 2026-12-17)
[x] Add props to the four exploration kinds' site tables (built 2026-12-17) (system-exploration.md)
[ ] [Claude] system-pirates.md (flesh out pirate presence: raids, cap, source systems, Corsair ship roles)
Open points: system-sites.md §12. Placeholders first, then play test the counts.

## Art to build or buy (user, 2026-12-17: remember this)
Everything in the sites build uses placeholder shapes. Each needs art, built in Blender (shipbuilding skill) or bought:
[x] [Claude] Site bodies: asteroids by size, ice pocket, very large asteroid, debris, wreck husks (by faction), derelict ships, graveyard, dead satellite
[x] [Claude] Props: container, escape pod, probes and buoys, research probe, salvage beacon later
[ ] [Claude] Hazards: ion storm effect and map markers (mine, radiation zone, gas cloud are built)
[x] Ancient gate mirror shows the galaxy, nebula and sun; collapsed gate replaces the stone ruin: folded shards, frozen battle scenery (built 2026-12-24: system-sites_ancient_gate.md §6.4)
[x] Ancient gates hum when a ship comes near: binaural, aesthetic only (built 2026-12-24: system-sites_ancient_gate.md §6.5)
[ ] [Claude] Traffic: more ship classes per type and faction (traders fly the civic shuttle; pirate station modules are built)
[x] [Claude] Exploration wonders: strange planet, rogue body, natural wonder, spatial rift (background and landmark scenes)
[ ] [Claude] UI icons: site and location pips on the maps, gate link lines, toll prompt, discovery tiers

[ ] [Claude] Rogue body: vapor vent, lower star energy, slow blue dust (`system-exploration.md`)

## Next phase after the sites build (user, 2026-12-18; do in this order)
[ ] [Ryan] 1. Play test the sites build (README: `--start test_hub`), then merge `feat/sites` to main (the user decides)
[x] 2. Upgrade Godot 4.7 to 4.8 on its own branch (ask the user before creating it, e.g. `chore/godot-4.8`): a sonnet agent reads https://docs.godotengine.org/en/4.8/tutorials/migrating/upgrading_to_godot_4.8.html in full, greps our code for each listed change (known: UI auto focus strategy default, MSDF text scaling fix, `Image.compress` argument, .NET 10 minimum, which we have), fixes, then runs the full check set including windowed live tests against today's baseline (PhysicsOnlyCheck StarField 4 vs 3, LocationWarpTest 4 arrival-brake fails, headless exit crashes). Opus only if physics, shaders, netcode or the C# ProjectileManager regress. Then update the engine version in CLAUDE.md and log it in decisions_log.md
    Done 2026-12-18 (migration notes deleted 2026-12-23, see decisions_log). Open: `StanceCheck` repeat-attack case flaky on 4.8 (no friendly-fire filter, so an escort shot on the player makes every escort re-attack). The VRAM jump was only a counter change.
[ ] [Ryan] 3. Audit the hand-built systems against Godot native features (effects, particles, shaders, UI, fog, decals and so on), against 4.8. Read-only research; results go to docs/ideas/godot-native-replacements.md (the effects the user saw: ask which). Decide per entry before building new visuals
[ ] [Ryan] 4. Visual pass for sites and ambience, using what the audit chose: docs/ideas/site-visuals.md first, then a spec after the user decides the looks; art list is in the section above

## Found in the sites tour (2026-12-18, docs/screens/sites_tour; `test/SitesTourTest.tscn`)
[ ] [Claude] Hazard zones draw nothing: radiation zone, gas cloud, and mines show only as far dots; a scan changes nothing on screen (system-sites_hazard.md 'zone look')
[x] [Claude] The four exploration landmarks (strange planet, rogue body, natural wonder, spatial rift) share one white cylinder; no kind look
[x] [Claude] Pirate hideout looks the same as the hub station; trapped and plain derelicts look the same; graveyard, ice pocket, dead satellite are tiny dots
[ ] [Claude] Map window title is overlapped by the tab buttons (system and local map)
[ ] [Claude] 9 `Condition "!is_inside_tree()" ... Returning: Transform3D()` errors per run in the tour log: trace the source
[ ] [Claude] Patrol checkpoint showed no ships in the tour (camera placement may explain it); check by hand with `--start test_hub`


## Found in the Godot 4.8 check (2026-12-18)
[ ] [Ryan] Friendly fire: an escort's shots can hit the player ship (no faction filter in `ProjectileManager` rays), and Defensive stance then makes every escort attack that escort. `StanceCheck` "repeat attack, same target" fails about 5 of 10 runs on 4.8 (0 of 10 on 4.7.2) because of it; decide the rule in a spec (system-weapons), then fix the code or the check

## Loadout and outfitting (2026-12-22; spec `docs/spec/system-loadout/system-loadout.md`, draft)
[ ] [Ryan] Review the draft and answer its open points (§12)
[x] Phase L1: part data, cores, fit rules, module stats at spawn (test/FitCheck.tscn)
[x] Phase L2: loadout per ship, station storage, server requests
[x] Phase L3: dock FLEET tab and loadout screen (test/FleetTabCheck.tscn)
[x] Add item inventory to ship holds, beside station storage; Sell list combines docked ships (system-loadout.md decision 1)
[x] [Claude] In-flight ship menu: module on/off and fire groups (system-loadout.md §9)
- [ ] Civic guards each jump gate outside pirate locations ([spec](spec/system-locations/system-sites_gate.md))
- [ ] Drone system, first use Maelstrom laser drones ([spec](spec/system-factions/faction-maelstrom_syndicate.md))
- [ ] Accurate kinetic rocket weapon, first use Maelstrom ([spec](spec/system-factions/faction-maelstrom_syndicate.md))
- [ ] New game: choose the start faction, Civic or Independent ([spec](spec/system-factions/system-factions.md))

## Combat arenas
[ ] [Ryan] Review `spec/system-arena/system-arena.md` and the Figma screens (page Loadout)
[x] [Claude] Build phase A1: death match and team death match with bots (`system-arena.md` §13, §14)
[x] [Claude] Build phase A2: setup, advanced options and presets
[x] [Claude] Build A3 to A5: loadout screen, join, asteroid haul, flagship, carrier war, last two arenas
[ ] [Claude] Bots: avoid the hollow asteroid shell; board a flagship
[ ] [Claude] Arena HUD: the weapon panel covers part of the radar
[ ] [Ryan] Play `test/Arena.tscn` and confirm the proposals in `system-arena.md` §14
[x] [Claude] A2: match setup screen (frame 8) and admin advanced options (frame 8b)
[x] [Claude] A3: loadout screen and saved loadouts; A4: join by a second player, score table on K
