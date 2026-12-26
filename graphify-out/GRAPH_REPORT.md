# Graph Report - deep-march  (2026-12-25)

## Corpus Check
- 244 files · ~483,853 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 2249 file(s) not represented in the graph (top: .uid 732, .gd 698, .tres 258)
- WARNING: 2249 of 2846 files seen (79%) have no supported extractor and are missing from this graph entirely. It may look complete while representing only part of the codebase.

## Summary
- 4032 nodes · 5317 edges · 358 communities (243 shown, 115 thin omitted)
- Extraction: 92% EXTRACTED · 8% INFERRED · 0% AMBIGUOUS · INFERRED: 418 edges (avg confidence: 0.87)
- Token cost: 168,663 input · 20,233 output

## Graph Freshness
- Built from commit: `5d1206f6`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- System Spec — Local Map
- phase_plan-combat_vfx.md — Step 17 execution plan
- Orbitron OFL.txt — SIL Open Font License 1.1
- Weapons & Projectiles System Specification
- UI Design Specification
- Accent marking color (high-chroma red)
- AI Flight Refactor — Feature Specification
- Neutral dark gray base color field (~#444444)
- Fleet Command & Tactical Mode — Feature Specification
- Four Phases of Play (Personal Pilot → Fleet → Infrastructure → Galactic)
- Scaled path group: robot head, gear crown, blue face plate (#478cbf), white gear outline
- Uniform dark charcoal gray surface (~#444444 RGB)
- content/effects/ JSON effect definitions
- Core Philosophy: Complexity On Demand
- Y=0 play plane for positions and velocities
- Combat MVP — 3D Top-Down Space Combat Simulator
- 2026-04-16 pre-implementation spec audit & 3D cleanup
- Combat VFX System Specification
- Sim-Lite Physics — Mass, Momentum, Angular Inertia
- Observability From Day One — PerformanceMonitor
- Data-Driven Everything — JSON Configuration Files
- Modularity as Development Forcing Function — Agent Sessions Stay Focused
- Feature Spec — Galaxy Map
- Feature Spec — Solar System
- Physics & Movement System Specification
- AI & Patrol Behavior System Specification
- Chunk Streamer System Specification
- Camera System Specification
- GameEventBus — Signal Contract
- Ship Viewer — Feature Spec
- All Space — Project Skill
- All Space — Project Skill
- pull
- godot
- Ship System Specification
- Saving
- Sky Dome LOD 0 Refactor
- CLAUDE.md
- Archetype schemas
- spec-nav-controller.md
- 8. Key Algorithms
- spec-fleet-command.md
- session-end.md
- 3. Core Properties / Data Model
- 10. Blueprint and Discovery System
- 11. Colorization System
- Debug Grid Texture
- ServiceLocator singleton registry
- ContentRegistry JSON content loader
- ProjectileManager C# projectile pool
- No 2D nodes; Vector2 banned for world-space
- Ship.gd never writes velocity/position for motion — Jolt only
- plugin
- Deep March.csproj
- Session 1 Opus — VFX core, pools, GameBootstrap monitors
- new-ship.md
- 2. Architecture
- 6. JSON Data Format
- 7. Ship Naming
- All Space — Revision Plan: Instanced Locations + Integrated Server
- All Space — Agent Instructions
- All Space — Core Specification
- Star System — Tuning Guide
- 5. Parts GLB Structure
- 9. Ship Spawning Flow
- VFXManager combat visual effects (Step 17)
- Phase Plan — Combat VFX System
- Share Tech Mono OFL.txt — SIL OFL 1.1
- 2026-05-30 — Galaxy map opens into focused orbit on the current system
- Combat VFX System
- Locations System
- clear_godot_cache.sh
- All Space — Decisions Log
- Needs Decision
- All Space — Project Vision & Goals
- Netcode — Integrated Server and Hosted Sessions
- 2. Critical Issues (Fix in Order)
- ChunkStreamer System
- Warp Transition
- Instance Isolation
- Pre-merge polish — decisions and plan
- All Space — Agent Brief
- spec_review.md
- Command Input
- independent_station_wave2.py
- Tier 2 → Tier 3 Spec Breakdown Plan
- All Space — Development Guide
- cab_B
- ideas/README.md
- 2026-05-02 — Star System Phase 5: LOD Crossfade + Performance Validation
- math
- Docking (first iteration)
- Building Ship Parts in Blender
- System Spec — Nebulae and Regions
- civic_sovereign.py
- Stations System
- ProjectileManager
- 3. Data
- 11. AI and fleet flow
- 12. Player flow
- 16. Phase plan
- All Space — Agent Instructions
- 2026-04-19 — Phase 13: Tactical mode camera + input layer
- 2026-04-20 — Phase 14: Fleet Command — selection, orders, stance, escort queue
- 2026-05-10 — Main Scene Integration: GameOrchestrator + Warp Transitions
- 4. Geometry
- 6. Server logic
- 7. Server rules
- 8. Requests, signals and network
- 9. Undock procedure
- 2026-04-19 — Phase 10: GameCamera — Pilot mode
- 2026-04-19 — Phase 11: AIController + NavigationController integration
- 2026-04-29 — UI Session 1: Foundation Layer
- 2026-04-29 — UI Session 2: Pilot HUD
- 2026-05-05 — SolarSystem Session A: Generator + Flyable Test Scene
- 2026-05-05 — StarField S4: Galactic Map Nebula + Polish
- Q: Why does GameEventBus signal contract specification bridge agent workflow, combat VFX, and graphify?
- 2026-04-21 — Phase 15: ChunkStreamer + Asteroid + Debris
- 2026-04-21 — Phase 16: GameEventBus signal audit
- 2026-05-05 — StarField S2: Galactic Map UI Layer
- 13. Interaction with existing systems and the physics-only rule
- Null faction
- System Spec — Faction Ship Classes and Fleet Mix
- Autoloads (registered in project.godot / GameBootstrap.gd)
- System Spec — Ship Identification
- 2026-04-25 — Phase 17 Session 2: Local Effect Players
- os
- 5. Key Behaviors
- Player death and respawn
- Phase 2 — ServiceLocator → Godot Autoloads
- Effects System
- Economy (first iteration: credits, cargo, markets, repair)
- Fleet Command & Tactical Mode
- Weapons & Projectiles System
- Ship System
- Mining and refining (MVP: Civic Transit Union)
- Spec Deviations
- Sol "Zenith" class — build journal
- 1. Global Compliance Issues
- Physics & Movement System
- Economy
- 5. Hardpoints
- on-foot-station.md
- System Spec — Galaxy Map
- GameEventBus — Signal Contract
- Cross-Cutting Issues
- Variance 2 — Sol glow decorations (2026-12-10)
- 1. System Overview
- AI Behavior — System Specification
- System Spec — Parametric Ship and Station Generator
- PerformanceMonitor System Specification
- Camera System
- System Spec — Solar System
- UI, Tools, and Tests — System Review
- numpy
- Weapons — Heat, Power & Framerate Independence
- World Configuration
- Branch feat/blender-ships
- System Review: AI, Fleet Command, Camera
- zenith.py
- AI Pilot — System Specification
- halos
- quarter
- shapes
- partkit.py
- nose_shell
- Weapons — Damage Resolution Pipeline
- All Space — Master System Review Summary
- Weapons & VFX Systems — Code Review Report
- GameEventBus cross-system signal bus
- assets/shaders/shield_ripple.gdshader
- Authoritative Sources
- PerformanceMonitor — System Specification
- UI Design System
- code:block1 (godot-mono --headless --check-only --quit res://path/to/File)
- code:block2 (graphify update .)
- code:block3 (core/           GameEventBus, GameBootstrap, PerformanceMoni)
- code:block4 ([DEVIATION REQUIRED])
- Mandatory Protocols
- build_strange.py
- engine_width
- Asteroids: generated meshes, richness and types
- Sites System
- Ancient Gates
- 2026-04-29 UI Session 2 Pilot HUD + Radar
- code:block1 ([DEVIATION REQUIRED])
- Cross-system comms only via GameEventBus signals
- Step 17 Combat VFX — in progress
- Step 18 UI Foundation — implemented
- Step 19 Pilot HUD — implemented
- random_thrusters
- Shipbuilding (general method, any faction)
- bake_nose.py
- civic_roadster.py
- Weapon height and cant
- os
- Ray halos
- pod
- civic_atlas.py
- Start systems
- Location contents
- .V
- civic_variants.py
- Pirates
- Flotsam
- Follow camera (Pilot) and free camera with lock (Tactical)
- System Spec — Ship Viewer
- Parameters
- GameEventBus Signal Catalog
- Architecture Overhaul — Godot Anti-Pattern Fixes
- build_pirate_station.py
- Civilian faction style (civic shuttle)
- Pirate faction: Corsair kit
- Turrets
- Step 7 — Infill (2026-12-10)
- Built (S8)
- Deep March (All Space)
- Iron Accord
- As built (S7, 2026-12-15)
- Discovery of Locations and Sites
- code:block1 (## YYYY-MM-DD — Short title)
- Exploration Locations
- Derelict Sites
- Common Jump Gates
- Hazard Sites
- Decisions made
- Decisions made
- Decisions made
- Deviations
- 2026-04-18 — Phase 9: ShipFactory + Ship visual assembly implementation
- Feature Spec — Pilot ↔ Galaxy Map Transition
- Deviations
- Deviations
- Deviations
- Deviations
- Deviations
- Deviations
- Natural Sites
- Part
- Traffic and Patrol Sites
- Deviations
- Deviations
- Deviations
- Deviations
- Deviations
- Deviations
- Deviations
- Deviations
- Files created
- Files created
- Files created
- caps_rear.py
- Files created
- Files created
- Axum (techno cult; new name not decided)
- Galaxy population density and reach
- Mining
- Ship destruction, husks and salvage
- todo.md
- Files created
- Godot .NET MCP
- Files modified
- Technology and research
- Godot AI
- Files modified
- Files modified
- 2026-06-06 — Pilot ↔ Galaxy Map transition: implement modify-and-extend model
- Implementation notes
- Implementation notes
- Implementation notes
- Key decisions
- Key decisions
- Key decisions
- Key decisions
- Key decisions
- Key decisions
- Modified files
- Modified files
- Modified files
- New files
- New files
- New files
- Spec compliance
- Spec compliance
- Spec compliance
- What was built
- What was built
- What was built
- What was built
- What was built
- What was built
- Step 17 Combat VFX — feature_spec-combat_vfx.md
- code:json ("effects": {)
- code:block10 (| 17 | ✅ | Combat VFX System | spec/feature_spec-combat_vfx.)
- code:json ("effects": {)
- code:gdscript (# core/GameEventBus.gd — under "Ship State" category)
- code:json ({)
- code:json ({)
- code:json ({)
- code:json ("effects": {)
- Towing
- System events
- Waking an ancient gate
- Fuel and heat
- Off-screen fleet battles
- Traffic layers
- Jump gates and ancient gates
- weld
- Asteroid fields: density, grid placement, bodies on demand
- kit_engines_rear.py
- Sol faction style
- Engine streamer shaped like the nozzle
- Site visuals
- halos_melt.py
- Resource density and asteroids
- Loadout, inventory and outfitting
- Pirate faction style
- Spec Deviations
- build_ancient.py
- Item art
- Item art
- Trade depth: price differences, shortages, contracts, risk, black market
- recess
- recess
- Key Design Decisions
- ProjectileManager.cs
- loft
- engine
- Civic Transit Union
- decorate
- halos_rear.py
- .hull
- Spawning & Patrol Region
- hull_C
- .V
- build_gate.py
- hull_loft
- sitekit.py
- tube
- Site Kits and Natural Bodies
- State Machine
- Exploration Locations
- civic_kit_from_parts.py
- 3. Resource Definitions
- fantail_B
- loft
- 7. Key Behaviors
- civic_grand_tourer.py
- Key Design Decisions
- Projectile trails excluded from phase — deferred
- Proposed ship_spawned signal for explosion_id cache
- All Space — Top-Down 3D Space Simulation Vision
- Streaming Map — Chunk-Based Seamless World

## God Nodes (most connected - your core abstractions)
1. `Part` - 65 edges
2. `ProjectileManager` - 63 edges
3. `All Space — Decisions Log` - 61 edges
4. `Branch feat/blender-ships` - 35 edges
5. `Sol "Zenith" class — build journal` - 29 edges
6. `System Spec — Parametric Ship and Station Generator` - 29 edges
7. `GameEventBus — Signal Contract` - 24 edges
8. `Mesh` - 24 edges
9. `GameEventBus — Signal Contract` - 24 edges
10. `Mesh` - 23 edges

## Surprising Connections (you probably didn't know these)
- `Usage Rules` --references--> `end()`  [INFERRED]
  docs/spec/core_spec.md → assets/blender/shipgen/zenith.py
- `6. Boundary (N-02, revised 2026-11-24)` --references--> `ProjectileManager`  [INFERRED]
  docs/spec/system-locations/system-locations.md → gameplay/weapons/ProjectileManager.cs
- `Found in the Godot 4.8 check (2026-12-18)` --references--> `ProjectileManager`  [INFERRED]
  docs/todo.md → gameplay/weapons/ProjectileManager.cs
- `Background` --references--> `ProjectileManager`  [INFERRED]
  docs/architecture-overhaul-prompt.md → gameplay/weapons/ProjectileManager.cs
- `What to do` --references--> `ProjectileManager`  [INFERRED]
  docs/architecture-overhaul-prompt.md → gameplay/weapons/ProjectileManager.cs

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Stacked icon composition: panel, mascot fill, eye detail** — icon_rounded_panel, icon_mascot_vector_group, icon_ocular_detail_group [EXTRACTED 1.00]
- **Fighter hull: flat albedo + implied material stack** — assets_blender_textures_fighter_base_color_albedo_texture_file, assets_blender_textures_fighter_base_color_uniform_charcoal_surface, assets_blender_textures_fighter_base_color_neutral_pbr_foundation [INFERRED 0.72]
- **Red UV islands forming a coordinated accent graphic set on the fighter sheet** — assets_blender_fighter_base_color_vertical_stripe_island, assets_blender_fighter_base_color_chevron_trim_islands, assets_blender_fighter_base_color_arc_crescent_island, assets_blender_fighter_base_color_circular_solid_island, assets_blender_fighter_base_color_red_accent_paint [INFERRED 0.83]
- **Red livery graphic elements on hull texture** — content_ships_axum_fighter_1_model_fighter_base_color_vertical_stripe, content_ships_axum_fighter_1_model_fighter_base_color_circular_element, content_ships_axum_fighter_1_model_fighter_base_color_crescent_element, content_ships_axum_fighter_1_model_fighter_base_color_symmetrical_angled_pairs, content_ships_axum_fighter_1_model_fighter_base_color_bright_red_markings [INFERRED 0.84]
- **GameBootstrap autoload cluster — core services through VFX (AGENTS)** — agents_autoload_servicelocator, agents_autoload_gameeventbus, agents_autoload_contentregistry, agents_autoload_projectilemanager, agents_autoload_vfxmanager [INFERRED 1.00]

## Communities (358 total, 115 thin omitted)

### Community 0 - "System Spec — Local Map"
Cohesion: 0.17
Nodes (11): 1. Purpose, 2. Decisions (user, 2026-12-04), 3. Window, 4. View, 5. Selection and orders, 6. Performance and style, 7. Not in this version, 8. Check (+3 more)

### Community 1 - "phase_plan-combat_vfx.md — Step 17 execution plan"
Cohesion: 0.67
Nodes (3): 2026-04-25 Phase 17 Session 2 local effect players, phase_plan-combat_vfx.md — Step 17 execution plan, Phase plan cites feature_spec-combat_vfx.md

### Community 2 - "Orbitron OFL.txt — SIL Open Font License 1.1"
Cohesion: 0.67
Nodes (3): Orbitron OFL.txt — SIL Open Font License 1.1, Reserved Font Name: Orbitron, Orbitron README — variable font wght axis

### Community 3 - "Weapons & Projectiles System Specification"
Cohesion: 0.04
Nodes (47): 10. Damage Type Matrix, 11. JSON Data Formats, 12. Performance Instrumentation, 13. Files, 14. Dependencies, 15. Assumptions, 16. Success Criteria, 1. Overview (+39 more)

### Community 4 - "UI Design Specification"
Cohesion: 0.04
Nodes (45): Accent Colors — Mode Identity, Architecture, Assumptions, Attack Vectors, Background, Border, Dependencies, Design Tokens (+37 more)

### Community 5 - "Accent marking color (high-chroma red)"
Cohesion: 0.33
Nodes (10): Base color (albedo) texture map, Axum-class fighter surface livery, Accent marking color (high-chroma red), Solid circular red hull mark, Crescent or jagged-bottom red marking, Primary hull base color (matte dark gray field), Minimalist high-contrast industrial sci-fi look, Mirrored angled line pairs (lower layout) (+2 more)

### Community 6 - "AI Flight Refactor — Feature Specification"
Cohesion: 0.05
Nodes (40): 10. Success Criteria, 1. Overview, 2. Architecture, 3. Core Properties / Data Model, 4.1 Flight Update (called each physics frame, replaces NavigationController.update), 4.2 Rotation Toward Destination, 4.3 State Integration Example, 4.4 Tactical Order Mode (Player + AI) (+32 more)

### Community 7 - "Neutral dark gray base color field (~#444444)"
Cohesion: 0.53
Nodes (9): Small horizontal arc or crescent marking (irregular top edge), Symmetric angled chevron or open-diamond trim pair, Solid circular red island (upper-right), Fighter Base Color diffuse (albedo) texture map, Minimal high-contrast sci-fi vehicle livery (gray + red), Neutral dark gray base color field (~#444444), Bright red accent paint on hull markings, UV island layout on a single base-color sheet (+1 more)

### Community 8 - "Fleet Command & Tactical Mode — Feature Specification"
Cohesion: 0.05
Nodes (39): 10. Success Criteria, 1. Overview, 2. Architecture, 3.1 InputManager, 3.2 SelectionState, 3.3 EscortQueue, 3.4 StanceController, 3.5 FormationController (+31 more)

### Community 10 - "Scaled path group: robot head, gear crown, blue face plate (#478cbf), white gear outline"
Cohesion: 0.50
Nodes (5): Semantic association: standard Godot Engine editor / project joystick-robot logo, Scaled path group: robot head, gear crown, blue face plate (#478cbf), white gear outline, Eye layer: two dark gray circles (#414042) for pupils, Rounded rectangle frame (#363d52 fill, #212532 stroke, rx=14), SVG application icon 128×128 (Godot-style brand mark)

### Community 11 - "Uniform dark charcoal gray surface (~#444444 RGB)"
Cohesion: 0.50
Nodes (5): Fighter Base Color texture (Blender albedo map), Dark utilitarian / industrial hull color direction, Featureless albedo (no gradients, noise, or markings), Neutral base layer for PBR (detail likely in roughness/normal/metallic), Uniform dark charcoal gray surface (~#444444 RGB)

### Community 17 - "Combat VFX System Specification"
Cohesion: 0.07
Nodes (27): 10. Success Criteria, 1. Overview, 2. Architecture, 3. Core Properties / Data Model, 4. Key Algorithms, 5. JSON Data Format, 6. Performance Instrumentation, 7. Files (+19 more)

### Community 22 - "Feature Spec — Galaxy Map"
Cohesion: 0.07
Nodes (27): 10. Assumptions, 11. Success Criteria, 1. Overview, 2. Architecture, 3. Core Properties / Data Model, 4.1 Galaxy coordinate scaling, 4.2 MultiMesh population — once per galaxy map session, 4.3 Mode transition (+19 more)

### Community 23 - "Feature Spec — Solar System"
Cohesion: 0.07
Nodes (27): 10. Dependencies, 11. Assumptions, 12. Success Criteria, 1. Overview, 2. Architecture, 3. Core Properties / Data Model, 4.1 System generation pipeline, 4.2 Exclusion zone damage (+19 more)

### Community 24 - "Physics & Movement System Specification"
Cohesion: 0.07
Nodes (26): Angular Inertia by Ship Mass, Assisted Steering (Target Torque), Assumptions (Revisit During Balancing), Asteroids, Core Properties / Data Model, Debris, Debris and Asteroids, Dependencies (+18 more)

### Community 25 - "AI & Patrol Behavior System Specification"
Cohesion: 0.11
Nodes (18): AI & Patrol Behavior System Specification, Aim Prediction, Applying Nav Inputs, Architecture, Assumptions (Revisit During Balancing), Behavior Profile (JSON), Dependencies, Detection System (+10 more)

### Community 26 - "Chunk Streamer System Specification"
Cohesion: 0.08
Nodes (25): AI Spawn Point Population, Architecture, Assumptions, Asteroid, Asteroid Destruction and Debris Spawning, Asteroid Field Population, Asteroid Jolt Configuration, Chunk Coordinate ↔ World Position (+17 more)

### Community 27 - "Camera System Specification"
Cohesion: 0.08
Nodes (24): Architecture, Assumptions, Camera Geometry, Camera Orientation, Camera System Specification, Core Properties / Data Model, Critically Damped Spring Follow, Dependencies (+16 more)

### Community 28 - "GameEventBus — Signal Contract"
Cohesion: 0.08
Nodes (24): AI Signals, Audit Log, Cinematic Signals, Combat Signals, Damage Signals, Debug Signals, Dependencies, Escort & Formation Signals (+16 more)

### Community 29 - "Ship Viewer — Feature Spec"
Cohesion: 0.10
Nodes (20): 10. Success Criteria, 1. Overview, 2. Architecture, 3. Core Properties / Data Model, 4.1 Ship Discovery, 4.2 Ship Loading, 4.3 Vertex Color Material Application, 4.4 Ship Shader (canonical vertex color blending) (+12 more)

### Community 30 - "All Space — Project Skill"
Cohesion: 0.17
Nodes (11): Architecture Rules, Build Order, CLAUDE.md Template, Deep March — Project Skill, For More Detail, Hard Constraints — Never Violate, Project Structure, Project Summary (+3 more)

### Community 31 - "All Space — Project Skill"
Cohesion: 0.17
Nodes (11): Architecture Rules, Build Order, CLAUDE.md Template, Deep March — Project Skill, For More Detail, Hard Constraints — Never Violate, Project Structure, Project Summary (+3 more)

### Community 32 - "pull"
Cohesion: 0.23
Nodes (7): belt(), cowl(), fantail_C(), hull_C(), paint(), promenade_B(), pull()

### Community 33 - "godot"
Cohesion: 0.20
Nodes (9): GODOT_PATH, command, enabled, environment, type, mcp, godot, plugin (+1 more)

### Community 34 - "Ship System Specification"
Cohesion: 0.17
Nodes (11): 12. ContentRegistry, 13. PlayerState, 14. Ship Classes, 15. Performance Instrumentation, 16. Files, 17. Dependencies, 18. Assumptions, 19. Success Criteria (+3 more)

### Community 35 - "Saving"
Cohesion: 0.18
Nodes (6): 1. Purpose, 2. Rules (decided), 3. Register, 4. Open, 5. Routing (how other specs point here), Saving

### Community 36 - "Sky Dome LOD 0 Refactor"
Cohesion: 0.18
Nodes (10): 1. [`core/stars/StarRecord.gd`](core/stars/StarRecord.gd), 2. [`core/stars/StarRegistry.gd`](core/stars/StarRegistry.gd), 3. [`core/stars/star_screen_pass.gdshader`](core/stars/star_screen_pass.gdshader), 4. [`core/stars/star_point.gdshader`](core/stars/star_point.gdshader), Core idea, Files changed, Sky Dome LOD 0 Refactor, Star count budget (+2 more)

### Community 37 - "CLAUDE.md"
Cohesion: 0.22
Nodes (7): Architecture, Commands, First Actions Every Session, Hard Constraints, Key Docs, Protocols, Session End Checklist

### Community 38 - "Archetype schemas"
Cohesion: 0.22
Nodes (8): Archetype schemas, ballistic, energy_beam, energy_pulse, missile_dumb, missile_guided, Rules to follow, What to do

### Community 39 - "spec-nav-controller.md"
Cohesion: 0.25
Nodes (7): Algorithms to specify, Before you write anything, Constraints, Context, Interface (already established — do not change these), Spec format, What NavigationController does

### Community 40 - "8. Key Algorithms"
Cohesion: 0.25
Nodes (8): 8. Key Algorithms, Damage Resolution, Hardpoint Configuration, Hardpoint Discovery, Mouse-to-World (Pilot Mode), Part Assembly, Physics Update Loop, Stat Resolution

### Community 41 - "spec-fleet-command.md"
Cohesion: 0.29
Nodes (6): Before you write anything, Constraints, Context, Spec format, What Tactical mode is, What this spec must cover

### Community 42 - "session-end.md"
Cohesion: 0.33
Nodes (5): Step 1 — Report what happened, Step 2 — Update build status, Step 3 — Update Recent Decisions in agent_brief.md, Step 4 — Append to decisions log, Step 5 — Confirm

### Community 43 - "3. Core Properties / Data Model"
Cohesion: 0.33
Nodes (6): 3. Core Properties / Data Model, HardpointComponent.gd Properties, Module Slots, Ship.gd Properties, Unified Input Interface, Weapon Fire Groups

### Community 44 - "10. Blueprint and Discovery System"
Cohesion: 0.40
Nodes (5): 10. Blueprint and Discovery System, ContentRegistry Variant Query, No Starting Blueprints, Unlock Flow, What Gets Unlocked

### Community 45 - "11. Colorization System"
Cohesion: 0.40
Nodes (5): 11. Colorization System, Application, Color Resolution, Shader Logic (GLSL sketch), Vertex Color Channels

### Community 55 - "new-ship.md"
Cohesion: 0.50
Nodes (3): Rules to follow, ship.json schema, What to do

### Community 56 - "2. Architecture"
Cohesion: 0.50
Nodes (4): 2. Architecture, 3D Play Plane, No 2D Nodes, Physics Execution Model

### Community 57 - "6. JSON Data Format"
Cohesion: 0.50
Nodes (4): 6. JSON Data Format, factions.json, Key Concepts, ship.json

### Community 58 - "7. Ship Naming"
Cohesion: 0.50
Nodes (4): 7. Ship Naming, Effect in the World, Resolution Order, Vocabulary Fallback Algorithm

### Community 59 - "All Space — Revision Plan: Instanced Locations + Integrated Server"
Cohesion: 0.06
Nodes (32): 10. Out of Scope (this revision), 1. Locked Decisions, 2. Vocabulary, 3.1 Layers, 3.2 Node tree (server side), 3.3 Autoload audit, 3.4 GameEventBus scoping — **amends core_spec §5**, 3.5 Input → Command refactor (+24 more)

### Community 61 - "All Space — Core Specification"
Cohesion: 0.14
Nodes (13): 1. Tech Stack, 2. The 3D Play Plane Contract, 3. Architecture Rules, 4. Data Format, 5.1 Bus scoping (amended 2026-11-24, revision plan §3.4), 5. Cross-System Communication, 6. Project Structure, 7. PerformanceMonitor Contract (+5 more)

### Community 62 - "Star System — Tuning Guide"
Cohesion: 0.12
Nodes (15): Atmosphere layers, Close-Range Mesh (LOD 2), Corona halo, Dynamic light, Galaxy Layout, Glow Appearance (LOD 0 + LOD 1), LOD Distances and Crossfade, Per-Type Properties (+7 more)

### Community 63 - "5. Parts GLB Structure"
Cohesion: 0.67
Nodes (3): 5. Parts GLB Structure, Hardpoint Empties Live Inside Part Meshes, Weapon Model Scene Structure

### Community 64 - "9. Ship Spawning Flow"
Cohesion: 0.67
Nodes (3): 9. Ship Spawning Flow, Signature, Steps Inside spawn_ship

### Community 66 - "Phase Plan — Combat VFX System"
Cohesion: 0.07
Nodes (28): 0. Architecture Decisions, 1. Pre-Conditions, 2. Session Breakdown, 3. Complete File Inventory, 4. Signal Contract Changes, 5. Data Schema Quick Reference, 6. Test & Verification Plan, 7. Success Criteria Checklist (+20 more)

### Community 69 - "Combat VFX System"
Cohesion: 0.09
Nodes (21): 10. Assumptions, 11. Success Criteria, 1. Overview, 2. Architecture, 4. Effect Categories, 5. Key Behaviors, 6. Signals, 7. Performance Instrumentation (+13 more)

### Community 70 - "Locations System"
Cohesion: 0.07
Nodes (28): 10. Files, 11. Dependencies, 12. Assumptions, 13. Success Criteria, 1. Overview, 2. Vocabulary, 3.1 Implementation (P3 shared world, P4 isolation) — updated 2026-11-24, P4, 3. Architecture (+20 more)

### Community 72 - "All Space — Decisions Log"
Cohesion: 0.04
Nodes (44): 2026-04-16 — Pre-implementation spec audit and 3D cleanup, 2026-04-17 — Custom monitor registration moved to GameBootstrap, 2026-04-17 — DumbProjectile struct stores combat values directly, 2026-04-17 — Fire group indexing: 1-based in JSON, 0-based internally, 2026-04-17 — Hitscan requests queued for physics tick, 2026-04-17 — input_forward sign convention: positive = forward, 2026-04-17 — NavigationController monitor registration in PerformanceMonitor, 2026-04-17 — NavigationController tuning in base_stats (flat schema) (+36 more)

### Community 73 - "Needs Decision"
Cohesion: 0.08
Nodes (24): Audit Findings — Revision Plan Pass, Fixed, Found during P3 (2026-11-24), N-01 — Shield bleed-through formula (affects P1, combat balance), N-02 — Location size and boundary (affects P1, P3), N-03 — Warp travel time between locations (affects P3), N-04 — Empty location retention (affects P3, P4), N-05 — Planets: orbit or static (affects P3) (+16 more)

### Community 74 - "All Space — Project Vision & Goals"
Cohesion: 0.09
Nodes (21): All Space — Project Vision & Goals, Core Philosophy, Design Principles, For the Full Game, For the MVP, Observability From Day One, Phase 1 — Personal Pilot, Phase 2 — Small Fleet Commander (+13 more)

### Community 75 - "Netcode — Integrated Server and Hosted Sessions"
Cohesion: 0.08
Nodes (24): 10. Files, 11. Risks, 12. Success Criteria, 13. Budget Measurement (P7, 2026-11-25), 1. Overview, 2. Layers, 3.1.1 As built in P6 (2026-11-24), 3.1.2 Dedicated server (P7, 2026-11-25) (+16 more)

### Community 76 - "2. Critical Issues (Fix in Order)"
Cohesion: 0.09
Nodes (22): 1. Goal, 2. Critical Issues (Fix in Order), 3. Additional Godot Anti-Patterns to Fix, 4. Test Plan — Run the Game, 5. Build Order, 6. Definition of Done, Chunk Streamer Tests, Code Cleanup Spec — Critical Issues (+14 more)

### Community 77 - "ChunkStreamer System"
Cohesion: 0.09
Nodes (22): 10. Assumptions, 11. Future Extension Points, 12. Success Criteria, 1. Overview, 2. Architecture, 3. Resource Definitions, 4. Chunk Coordinate System, 5. Key Behaviors (+14 more)

### Community 78 - "Warp Transition"
Cohesion: 0.11
Nodes (17): 10. Success Criteria, 1. Overview, 2.1 In-system transit (Q4), 2.2 Streak view (client, owner), 2.3 System map during transit, 2.4 Fold (interstellar jump, Q5), 2.5 Forming up (pre-merge fix, user decision 2026-11-27), 2. Flow (+9 more)

### Community 79 - "Instance Isolation"
Cohesion: 0.13
Nodes (14): 1. Overview, 2.1 Rendering, 2.2 PROTOTYPE-VERIFY (first task of P4) — result 2026-11-24: PASS, 2. Node Tree (server), 3. `LocationEventBus`, 4.1 `net_id`, 4.2 `EntityRegistry`, 4. `net_id` and `EntityRegistry` (+6 more)

### Community 80 - "Pre-merge polish — decisions and plan"
Cohesion: 0.14
Nodes (13): 1. Star light and backgrounds, 2. Map transitions, 3. In-system warp, 4. Interstellar jump, 5. Start location and neutral faction, 6. Arrival banner, 7. Pips and selection, 8. Arrival rule (+5 more)

### Community 81 - "All Space — Agent Brief"
Cohesion: 0.09
Nodes (23): AGENTS.md — project structure notes, CLAUDE.md — Cursor project context, graphify-first recon: GRAPH_REPORT.md then graph.json, Read docs/agent_brief.md before other work, Session end: update agent_brief build status + decisions_log, 2026-04-21 Phase 16 GameEventBus spec reconciled with code, Agent Tiers, All Space — Agent Brief (+15 more)

### Community 82 - "spec_review.md"
Cohesion: 0.17
Nodes (11): Claude decisions (technical), R1a results (weapons, core, world, UI) — 2026-11-28, R1b results (AI, fleet, input) — 2026-11-28, R2 results (physics-only audit, reduced scope) — 2026-11-28, R3 results (spec drift, documentation only) — 2026-11-28, Review A (core, bus, perf) — 26 findings (0H 13M 13L). All 73 signals match catalog; no rule violations of 2D/JSON/velocity/bus., Review B (AI, ship, fleet, physics, input) — 32 findings (2H 16M 14L), Review C (world, net, camera) — 27 findings (3H 10M 14L), 0 ask user. Core rules match Q0-Q7/F1-F5. (+3 more)

### Community 83 - "Command Input"
Cohesion: 0.20
Nodes (9): 1. Overview, 2. `ShipCommand`, 3. Flow, 4. Other Input, 5. Data, 6. Performance Instrumentation, 7. Files, 8. Success Criteria (+1 more)

### Community 84 - "independent_station_wave2.py"
Cohesion: 0.06
Nodes (21): build(), circ(), core_citadel(), core_outpost(), factory(), finish(), fuel_depot(), landing_pad() (+13 more)

### Community 85 - "Tier 2 → Tier 3 Spec Breakdown Plan"
Cohesion: 0.22
Nodes (8): File Structure, How Tier 2 Specs Will Be Cleaned, Next Steps, Recommended Build Priority, Specs Requiring Breakdown, Tier 2 → Tier 3 Spec Breakdown Plan, Tier 3 Spec Template, Why This Is Needed

### Community 86 - "All Space — Development Guide"
Cohesion: 0.20
Nodes (9): All Space — Development Guide, Ordered build steps 1–17 with spec references, development_guide.md — build order & session workflow, How to Use This Document, Model Decision Rule (quick reference), Next Steps — SolarSystem (step 26 in project build order), Next Steps — StarField System (step 25 in project build order), Session Checklist (+1 more)

### Community 87 - "cab_B"
Cohesion: 0.16
Nodes (8): cab_B(), cab_C(), nose(), pull(), side_bays(), winglets(), add(), move()

### Community 88 - "ideas/README.md"
Cohesion: 0.16
Nodes (8): Discovery, Friendly, Pirate presence, Ideas, Open question (user), Station construction (RTS), Open question (user wants to develop it), Sub-location cruise

### Community 89 - "2026-05-02 — Star System Phase 5: LOD Crossfade + Performance Validation"
Cohesion: 0.25
Nodes (8): 2026-05-02 — Star System Phase 5: LOD Crossfade + Performance Validation, All four overlay metrics confirmed, Crossfade state machine (StarRegistry._update_lod), Crossfade weight routing, Frustum-cull stub, mix() in all four shaders, Performance optimisation, `StarRecord` additions

### Community 90 - "math"
Cohesion: 0.10
Nodes (20): baked_material(), cut(), cut_core(), cut_ports(), glow_distance(), image(), main(), make() (+12 more)

### Community 91 - "Docking (first iteration)"
Cohesion: 0.18
Nodes (10): 10. Edge cases, 14. Performance, 15. Tests, 17. Risks, 18. Owner decisions (2026-12-02), 19. Changes to other specs, 1. Overview and goals, 2. Vocabulary (+2 more)

### Community 92 - "Building Ship Parts in Blender"
Cohesion: 0.22
Nodes (8): Axum (user, 2026-12-05), Building Ship Parts in Blender, Engine points, Faction styles, Painting in Vertex Paint mode, Part file layout, Sol (user, 2026-12-08), Vertex colour codes

### Community 93 - "System Spec — Nebulae and Regions"
Cohesion: 0.18
Nodes (10): 1. Purpose, 2. Decisions (user, 2026-12-07), 3. Region data, 4. Galaxy map, 5. System background, 6. Warp, 7. System foreground (later), 8. Reference (+2 more)

### Community 94 - "civic_sovereign.py"
Cohesion: 0.16
Nodes (9): entry(), grow(), link(), mesh_of(), new_bm(), socket(), top_z(), turret() (+1 more)

### Community 95 - "Stations System"
Cohesion: 0.04
Nodes (47): 10.1 Docking, first iteration (not built), 10.2 Ship size classes, 10. Docks and yards, 11. Physics-only rule, 12. Moving parts (looks only), 13.1 Replication, 13.2 Signals (scope per `core_spec §5.1`), 13.3 PerformanceMonitor metrics (add to `core_spec §7` when built) (+39 more)

### Community 96 - "ProjectileManager"
Cohesion: 0.10
Nodes (6): DumbProjectile, HitscanRequest, ProjectileManager, WeaponCacheEntry, Code Quality / Maintainability, Weapons & Projectiles Spec

### Community 97 - "3. Data"
Cohesion: 0.29
Nodes (7): 3.1 `ShipDefinition.size_class` (new), 3.2 `StationConfig` — new group "Docking" (`data/station_config.tres`), 3.3 `BerthDefinition` — one new static helper (no new fields), 3.4 Berth runtime data (in `Station`, server and client), 3.5 Stored-ship record, 3.6 `PlayerRecord.docked_at` (new, server), 3. Data

### Community 98 - "11. AI and fleet flow"
Cohesion: 0.40
Nodes (5): 11.1 AIPilot dock goal (DOCK_APPROACH), 11.2 Escort procession, 11.3 Player ship autopilot and the command path, 11.4 Tactical, 11. AI and fleet flow

### Community 99 - "12. Player flow"
Cohesion: 0.29
Nodes (7): 12.1 Keys (`project.godot` InputMap, new actions), 12.2 HUD on approach (`ui/pilot/DockPanel.gd`, new, child of `PilotHUD`), 12.3 Station view (docked), 12.4 Undock, 12.5 Dock prompt, toasts, edge arrow (D5, user 2026-12-08; built 2026-12-08), 12.6 Dock lights (D6, user 2026-12-08; not built), 12. Player flow

### Community 100 - "16. Phase plan"
Cohesion: 0.29
Nodes (7): 16. Phase plan, D1 — Server core (no flight, no UI) — BUILT 2026-12-02, D2 — AI flight and procession — built 2026-12-03, D3 — Player input and approach HUD — built 2026-12-04, D4 — Services screen, undock, polish, hosted, D5 — Toasts and dock prompt (§12.5) — built 2026-12-08, D6 — Dock lights (§12.6)

### Community 102 - "2026-04-19 — Phase 13: Tactical mode camera + input layer"
Cohesion: 0.40
Nodes (5): 2026-04-19 — Phase 13: Tactical mode camera + input layer, Deviation, Modified files, New files, Not yet implemented (later phases)

### Community 103 - "2026-04-20 — Phase 14: Fleet Command — selection, orders, stance, escort queue"
Cohesion: 0.40
Nodes (5): 2026-04-20 — Phase 14: Fleet Command — selection, orders, stance, escort queue, Deviations, Key design decisions, Modified files, New files

### Community 104 - "2026-05-10 — Main Scene Integration: GameOrchestrator + Warp Transitions"
Cohesion: 0.40
Nodes (5): 2026-05-10 — Main Scene Integration: GameOrchestrator + Warp Transitions, Files created, Files modified, Key discoveries (deviations from brief assumptions), Success criteria verified

### Community 105 - "4. Geometry"
Cohesion: 0.33
Nodes (6): 4.1 Berth choice (server, at the request), 4.2 Speed band, 4.3 Lane mouth and reachability, 4.4 Column (wait points), 4.5 Docking ring (user 2026-12-08), 4. Geometry

### Community 106 - "6. Server logic"
Cohesion: 0.40
Nodes (5): 6.1 Where it runs, 6.2 State, 6.3 Ticks, 6.4 Performance metrics (add to `core_spec.md §7`), 6. Server logic

### Community 107 - "7. Server rules"
Cohesion: 0.33
Nodes (6): 7.1 Request, 7.2 Lane grant (single-ship-lane rule), 7.3 Hold test (dock), 7.4 Who ticks what, 7.5 Lane direction (user 2026-12-13), 7. Server rules

### Community 108 - "8. Requests, signals and network"
Cohesion: 0.40
Nodes (5): 8.1 Requests (client → server), 8.2 Instance signals (server), 8.3 Owner events (server → owning client), 8.4 What each peer sees, 8. Requests, signals and network

### Community 109 - "9. Undock procedure"
Cohesion: 0.40
Nodes (5): 9.1 Order, 9.2 Spawn (the only body write, spawn state), 9.3 Docked player view, 9.4 Exit blocked, 9. Undock procedure

### Community 110 - "2026-04-19 — Phase 10: GameCamera — Pilot mode"
Cohesion: 0.50
Nodes (4): 2026-04-19 — Phase 10: GameCamera — Pilot mode, Files created, Implementation notes, Spec compliance

### Community 111 - "2026-04-19 — Phase 11: AIController + NavigationController integration"
Cohesion: 0.50
Nodes (4): 2026-04-19 — Phase 11: AIController + NavigationController integration, Files touched / created, Implementation notes, Spec compliance

### Community 112 - "2026-04-29 — UI Session 1: Foundation Layer"
Cohesion: 0.50
Nodes (4): 2026-04-29 — UI Session 1: Foundation Layer, Decisions made, Deviations, What was built

### Community 113 - "2026-04-29 — UI Session 2: Pilot HUD"
Cohesion: 0.50
Nodes (4): 2026-04-29 — UI Session 2: Pilot HUD, Decisions made, Deviations, What was built

### Community 114 - "2026-05-05 — SolarSystem Session A: Generator + Flyable Test Scene"
Cohesion: 0.50
Nodes (4): 2026-05-05 — SolarSystem Session A: Generator + Flyable Test Scene, Files created, Key decisions, Prerequisites added

### Community 115 - "2026-05-05 — StarField S4: Galactic Map Nebula + Polish"
Cohesion: 0.50
Nodes (4): 2026-05-05 — StarField S4: Galactic Map Nebula + Polish, Files modified, Key decisions, Success criteria status

### Community 117 - "Q: Why does GameEventBus signal contract specification bridge agent workflow, combat VFX, and graphify?"
Cohesion: 0.50
Nodes (3): Answer, Q: Why does GameEventBus signal contract specification bridge agent workflow, combat VFX, and graphify?, Source Nodes

### Community 118 - "2026-04-21 — Phase 15: ChunkStreamer + Asteroid + Debris"
Cohesion: 0.67
Nodes (3): 2026-04-21 — Phase 15: ChunkStreamer + Asteroid + Debris, Deviations, What was built

### Community 119 - "2026-04-21 — Phase 16: GameEventBus signal audit"
Cohesion: 0.67
Nodes (3): 2026-04-21 — Phase 16: GameEventBus signal audit, Changes to spec, Deviations

### Community 120 - "2026-05-05 — StarField S2: Galactic Map UI Layer"
Cohesion: 0.67
Nodes (3): 2026-05-05 — StarField S2: Galactic Map UI Layer, Files created / modified, Key decisions

### Community 121 - "13. Interaction with existing systems and the physics-only rule"
Cohesion: 0.67
Nodes (3): 13.1 Every body write, 13.2 Existing systems, 13. Interaction with existing systems and the physics-only rule

### Community 122 - "Null faction"
Cohesion: 0.13
Nodes (14): Backstory, Behavior, Claude suggestions, Deception, Gameplay, Growth shell on hulls (Claude's suggestion from the asteroid talk, 2026-12-18; user: "maybe save this for null clusters on ships"), Lore, Nanite clouds and sanctuaries (+6 more)

### Community 123 - "System Spec — Faction Ship Classes and Fleet Mix"
Cohesion: 0.33
Nodes (5): 1. Purpose, 2. Terms, 3. Decisions (user, 2026-12-09), 4. Open points, System Spec — Faction Ship Classes and Fleet Mix

### Community 125 - "System Spec — Ship Identification"
Cohesion: 0.40
Nodes (4): 1. Purpose, 2. Decisions (user, 2026-12-09), 3. Open points, System Spec — Ship Identification

### Community 127 - "os"
Cohesion: 0.07
Nodes (11): nozzle(), parts(), parts(), at(), body(), collar(), parts(), main() (+3 more)

### Community 128 - "5. Key Behaviors"
Cohesion: 0.07
Nodes (23): barbette(), _bounds(), cone(), _dome(), dress(), _pipe(), _plate_rivets(), ring() (+15 more)

### Community 129 - "Player death and respawn"
Cohesion: 0.40
Nodes (4): Claude notes, Escorts after the owner dies, Player death and respawn, Respawn

### Community 130 - "Phase 2 — ServiceLocator → Godot Autoloads"
Cohesion: 0.33
Nodes (6): Acceptance criteria, Background, Goal, Phase 2 — ServiceLocator → Godot Autoloads, Spec updates needed, What to do

### Community 131 - "Effects System"
Cohesion: 0.08
Nodes (26): 10. Files, 11. Dependencies, 12. Assumptions, 13. Success Criteria, 1. Overview, 2. Architecture, 3. The Atom Model, 4. Resource Definitions (+18 more)

### Community 132 - "Economy (first iteration: credits, cargo, markets, repair)"
Cohesion: 0.06
Nodes (34): 10. UI (station screen tabs, `system-docking.md §12.3`), 11. Edge cases, 12. Files, 13. Tests, 14. Phase plan, 15. Open items, 1. Overview and goals, 2. Vocabulary (+26 more)

### Community 133 - "Fleet Command & Tactical Mode"
Cohesion: 0.05
Nodes (41): 10. Assumptions, 11. Success Criteria, 1. Overview, 2. Architecture, 3. Resource Definitions, 4. Data Model, 5.10 Group Move (F4, user decisions 2026-11-27), 5.1 Mode Transition (Tab Key) (+33 more)

### Community 134 - "Weapons & Projectiles System"
Cohesion: 0.06
Nodes (30): 10. Damage Resolution Pipeline, 11. Damage Type Matrix, 12. Signals, 13. Performance Instrumentation, 14. Files, 15. Dependencies, 16. Assumptions, 17. Success Criteria (+22 more)

### Community 135 - "Ship System"
Cohesion: 0.06
Nodes (32): 10. ContentRegistry, 11. PlayerState, 12. Signals, 13. Ship Classes, 14. Performance Instrumentation, 15. Files, 16. Dependencies, 17. Assumptions (+24 more)

### Community 136 - "Mining and refining (MVP: Civic Transit Union)"
Cohesion: 0.08
Nodes (23): 10. Data, 11. Server, signals, performance, 12. Build phases, 13. Open, 1. Goal, 2. Decisions (user, 2026-12-24 and 2026-12-25), 3.1 Ores (12), 3.2 Refined materials (21) (+15 more)

### Community 137 - "Spec Deviations"
Cohesion: 0.07
Nodes (29): 10. WarpDrive Attached to All Ships, 11. `_dominant_part_category` Heuristic Simplified, 12. Color Scheme Key Mapping Deviation, 13. `arrival_distance` / `brake_safety_margin` Absent from Ship JSON, 1. NavigationController.gd — File Missing, 2. Fire Group Indexing — Data/Code Mismatch (Bug), 3. `max_angular_accel` — Not Derived, 4. `velocity` / `yaw_rate` Getter Naming (+21 more)

### Community 138 - "Sol "Zenith" class — build journal"
Cohesion: 0.07
Nodes (29): Colour and variance, Correction: nose radius, Correction: thicker shell, Correction: what length and pointedness mean, Decoration system: dot + circle + lines, Engine, first proof, Engine shape finished, Faction rules (Sol) (+21 more)

### Community 139 - "1. Global Compliance Issues"
Cohesion: 0.06
Nodes (30): 1. Global Compliance Issues, 2. Spec-to-Implementation Matrix, 3. Inter-Spec Conflicts, 4. Architecture Violations, 5. Recommendations, C1. Ship System "One Ship.tscn" vs Ship Viewer Per-Ship Scenes, C2. Fleet Command Spec Stale NavigationController References, C3. Core "All JSON" Rule vs Camera `@export` Tunables (+22 more)

### Community 140 - "Physics & Movement System"
Cohesion: 0.10
Nodes (20): 10. Asteroids and Debris, 11. Signals, 12. Performance Instrumentation, 13. Files, 14. Dependencies, 15. Assumptions, 16. Success Criteria, 1. Overview (+12 more)

### Community 141 - "Economy"
Cohesion: 0.33
Nodes (6): Agent suggestions (not decided), Decided (user, 2026-12-11), Economy, Make trade exciting (user asked 2026-12-24; the suggestion is Claude's, the user wants it saved and built), Raw (not decided), Research (agent, 2026-12-11)

### Community 142 - "5. Hardpoints"
Cohesion: 0.18
Nodes (11): 5. Hardpoints, Built-in Turrets (decided 2026-12-14, built), Fire Groups, Fixed Cant (decided 2026-12-12, built), Hardpoint Damage States, Hardpoint Types and Fire Arcs, Heat Ownership, Muzzle Height (decided 2026-12-12, built for dumb projectiles) (+3 more)

### Community 143 - "on-foot-station.md"
Cohesion: 0.25
Nodes (6): Notes, On-foot station gameplay, What the user said, Interactive station map, Notes (mine, not decided), What the user said

### Community 144 - "System Spec — Galaxy Map"
Cohesion: 0.08
Nodes (25): 10. (Removed) Focused Orbit, 11.1 Map interface (user, 2026-12-05; Figma "Galaxy Map" page, `GalaxyMapScreen v2`), 11. Star Selection, 12. Signals, 13. Dependencies, 14. Performance Instrumentation, 15. Files, 16. Constraints and Invariants (+17 more)

### Community 145 - "GameEventBus — Signal Contract"
Cohesion: 0.08
Nodes (25): AI Signals, Audit Log, Bus Scope (added 2026-11-24 — revision plan §3.4, `core_spec.md §5.1`), Cinematic Signals, Combat Signals, Damage Signals, Debug Signals, Dependencies (+17 more)

### Community 146 - "Cross-Cutting Issues"
Cohesion: 0.10
Nodes (19): 1. ECS-Style Instance ID Tracking (Severity: **HIGH**), 2. Hardcoded Stance Enum (Severity: **HIGH**), 3. `Vector2` for World-Space (Severity: **CRITICAL**), 4. Direct Cross-System References (Severity: **CRITICAL**), 5. Hardcoded Tunables (Severity: MEDIUM), 6. `instance_from_id()` Node Resolution (Severity: **HIGH**), 7. Missing `is_instance_valid()` on Cached System References (Severity: LOW), 8. Magic Number `-1` for Stance Clear (Severity: MEDIUM) (+11 more)

### Community 147 - "Variance 2 — Sol glow decorations (2026-12-10)"
Cohesion: 0.22
Nodes (8): Correction: flatter glow, softer rim, Fewer polygons, Hard edges and the game look, Simpler shell, Style 1: the band, Style 2: ring, Variance 2 — Sol glow decorations (2026-12-10), render_game()

### Community 148 - "1. System Overview"
Cohesion: 0.08
Nodes (23): 1. System Overview, 2. Dead Code Analysis, 3.1 ChunkStreamer, 3.2 Solar System / Star Rendering, 3.3 WarpDrive, 3.4 GameEventBus Signals, 3. Spec Deviations, 4.1 Critical Bugs (+15 more)

### Community 149 - "AI Behavior — System Specification"
Cohesion: 0.09
Nodes (22): 10. Spawning and Patrol Regions, 11. Signals Emitted, 12. Signals Consumed, 13. Performance Instrumentation, 14. Files, 15. Dependencies, 16. Success Criteria, 1. Overview (+14 more)

### Community 150 - "System Spec — Parametric Ship and Station Generator"
Cohesion: 0.06
Nodes (30): 10. Open points, 11. Research summary (2026-12-09), 1. Purpose, 2. Decisions (user, 2026-12-09), 3. Three layers, 4. How to build a template, 5. Kernel operations (no 3D booleans), 6. Geometry nodes concepts to use (+22 more)

### Community 151 - "PerformanceMonitor System Specification"
Cohesion: 0.13
Nodes (14): API, Architecture, Canonical Metric Names, Counters (set each frame), Files, Godot Custom Monitors, Implementation, In-Game Debug Overlay (+6 more)

### Community 152 - "Camera System"
Cohesion: 0.08
Nodes (24): 10. Success Criteria, 1. Overview, 2. Architecture, 3. Tunables, 4. Key Behaviors, 5. Signals, 6. Performance Instrumentation, 7. Files (+16 more)

### Community 153 - "System Spec — Solar System"
Cohesion: 0.12
Nodes (15): 1. Overview, 2. Generation, 3.1 Bake, 3.2 Shading model, 3.2a Close-range detail (user decision 2026-11-30), 3.3 Atmosphere, 3. Planet Visuals, 4. Resources (+7 more)

### Community 154 - "UI, Tools, and Tests — System Review"
Cohesion: 0.10
Nodes (20): Architectural / Cross-System, Code Quality & Maintainability, Dead Code Analysis, Dead Variables / Nodes (in living files), Dev Tools, Entire Files, File Inventory, Missing Implementations (+12 more)

### Community 155 - "numpy"
Cohesion: 0.23
Nodes (11): normal_map(), rays(), blur(), box(), E(), F(), G(), Hm() (+3 more)

### Community 156 - "Weapons — Heat, Power & Framerate Independence"
Cohesion: 0.12
Nodes (15): Algorithm, Architecture, Assumptions, Beam Integration, Cooldown Integration, Dependencies, Files, Heat Integration (+7 more)

### Community 157 - "World Configuration"
Cohesion: 0.10
Nodes (20): AI Spawn Points, Asteroid Fields, Asteroid Stats, Chunk Streaming, Colors, Debris, File Layout, Galaxy Data (+12 more)

### Community 158 - "Branch feat/blender-ships"
Cohesion: 0.07
Nodes (30): 2026-12-23 Civic shuttle variants, Accord kit built (2026-12-14), Baked nose detail, Bar thrusters: no bulge (2026-12-11), Branch feat/blender-ships, Core: what shows, and sun rays (2026-12-11), Engine weapon face, First kit ship in Godot (2026-12-12) (+22 more)

### Community 159 - "System Review: AI, Fleet Command, Camera"
Cohesion: 0.11
Nodes (18): AI System (`AIController.gd`), AIController, Architectural Smells, Camera System (`GameCamera.gd` / `.tscn`), Code Quality, Dead Code Analysis, Error Handling, File Inventory (+10 more)

### Community 160 - "zenith.py"
Cohesion: 0.09
Nodes (15): Notch pocket becomes a long swoop, arm_tips(), build(), dot_max(), engine_block(), engine_shell(), filled_ring(), flare() (+7 more)

### Community 161 - "AI Pilot — System Specification"
Cohesion: 0.11
Nodes (17): 10. Performance Instrumentation, 11. Files, 12. Dependencies, 13. Success Criteria, 1. Overview, 2. Scene Tree, 3. Unified Ship Input Interface, 4.1 Group move (F4, 2026-11-27) (+9 more)

### Community 162 - "halos"
Cohesion: 0.15
Nodes (13): Kit: halos built as parts (user 2026-12-11), halo_arch(), halo_legs(), halo_tips(), halo_y(), halos(), end(), foot() (+5 more)

### Community 163 - "quarter"
Cohesion: 0.29
Nodes (7): fin(), move(), grow(), nozzle(), paint(), quarter(), scaled()

### Community 164 - "shapes"
Cohesion: 0.16
Nodes (14): circle_y(), contours(), glow(), field(), inside(), stand(), surface(), meridian() (+6 more)

### Community 165 - "partkit.py"
Cohesion: 0.09
Nodes (34): parts(), Detail rules (user, 2026-12-15: "a good aesthetic rule for this faction"), hull(), params(), prow(), run(), band(), box() (+26 more)

### Community 166 - "nose_shell"
Cohesion: 0.21
Nodes (8): nose_shell(), at(), inner_edge(), strays(), random_decoration(), length(), section(), shell_end()

### Community 167 - "Weapons — Damage Resolution Pipeline"
Cohesion: 0.17
Nodes (11): Algorithm, Architecture, Assumptions, Dependencies, Files, Overview, Performance Instrumentation, Resource Schema (+3 more)

### Community 168 - "All Space — Master System Review Summary"
Cohesion: 0.13
Nodes (14): All Space — Master System Review Summary, Architecture Violations, Conclusion, Critical Bugs (Fix Immediately), Dead Code Summary, Implementation Status Matrix, Major Missing Implementations, P0 — Fix Before Combat MVP Ships (+6 more)

### Community 169 - "Weapons & VFX Systems — Code Review Report"
Cohesion: 0.15
Nodes (12): Bugs / Functional Issues, Combat VFX, Combat VFX Spec, Dead Code Analysis, File Inventory, Missing Implementations, Opportunities for Improvement, Performance (+4 more)

### Community 174 - "PerformanceMonitor — System Specification"
Cohesion: 0.18
Nodes (10): Canonical Metric Names, Dependencies, Files, Godot Custom Monitors, In-Game Debug Overlay, Overview, PerformanceMonitor — System Specification, Public API (+2 more)

### Community 175 - "UI Design System"
Cohesion: 0.04
Nodes (45): Arrival Banner (both modes), Atoms, Attack Vectors, Buttons and fields, Constraints, Dependencies, Design Tokens, Dock panel (`ui/pilot/DockPanel.gd`, system-docking.md §12) (+37 more)

### Community 181 - "build_strange.py"
Cohesion: 0.16
Nodes (17): code_of(), crystal(), heart(), horn(), f(), rib(), f(), rib_pt() (+9 more)

### Community 184 - "engine_width"
Cohesion: 0.18
Nodes (6): arm_field(), arm_outline(), arm_ring(), engine_width(), mount_spots(), mounts()

### Community 185 - "Asteroids: generated meshes, richness and types"
Cohesion: 0.11
Nodes (18): Asteroids: generated meshes, richness and types, Build checks (`test/AsteroidMeshCheck.tscn`, headless), Built so far (2026-12-18), Data (`data/asteroid_gen.tres`), Decisions (user, 2026-12-18), Look: one shader, Measured (compare, 2026-12-18, this machine, 1280x720, display capped at 120 Hz so GPU time is the measure), Mesh generation (+10 more)

### Community 186 - "Sites System"
Cohesion: 0.09
Nodes (21): 10. Spawns around a location, 11. Changes to other specs (same commit as the code), 12. Open points, 1. Overview, 2. Vocabulary, 3. Rules, 4.1 `SiteDefinition` (`core/resources/SiteDefinition.gd`, `content/sites/<id>/site.tres`), 4.2 `LocationKind` additions (+13 more)

### Community 187 - "Ancient Gates"
Cohesion: 0.12
Nodes (16): 1. Scope, 2.1 Decisions (user, 2026-12-17), 2. Decided (user, 2026-12-15), 3. Galaxy pass (built S9), 4. Sites and codes, 5.1 Mystery sites (Step 8), 5.2 Sharing codes (Step 8), 5. Use (server authoritative; rebuilt in Step 8) (+8 more)

### Community 194 - "random_thrusters"
Cohesion: 0.29
Nodes (4): _arm(), _ends(), random_thrusters(), thrusters_fit()

### Community 195 - "Shipbuilding (general method, any faction)"
Cohesion: 0.33
Nodes (5): Part contract (details in `partkit.py`), Running scripts, Shipbuilding (general method, any faction), The method, Working with the user

### Community 196 - "bake_nose.py"
Cohesion: 0.24
Nodes (5): bake(), _glow_source(), _image_material(), unroll(), flat()

### Community 197 - "civic_roadster.py"
Cohesion: 0.05
Nodes (41): body(), drum(), end_face(), engine_A(), engine_B(), engine_C(), entry(), fin_loft() (+33 more)

### Community 198 - "Weapon height and cant"
Cohesion: 0.40
Nodes (4): Open (Claude, not decided), Weapon height and cant, What the user wants, Why

### Community 199 - "os"
Cohesion: 0.07
Nodes (13): build_kit(), append(), build(), build_accord(), build_sol(), core(), old_part_stats(), write_class_data() (+5 more)

### Community 200 - "Ray halos"
Cohesion: 0.29
Nodes (7): Bigger halos, Closer to the engine, Halo extremes, New halo numbers, One leg or two, Ray halos, Weapon solid (user edit)

### Community 201 - "pod"
Cohesion: 0.15
Nodes (7): nacelle_D(), plate(), pod(), rnd(), wing_B(), wing_C(), wing_D()

### Community 202 - "civic_atlas.py"
Cohesion: 0.07
Nodes (40): afthold(), arm_path(), body(), build(), cab(), across(), panes(), centre_of() (+32 more)

### Community 203 - "Start systems"
Cohesion: 0.40
Nodes (5): Hard start (user, 2026-12-15, idea only, not to be built yet), Open questions, Search by criteria (user, 2026-12-15), Start difficulty levels (user, 2026-12-17, idea only, not for now), Start systems

### Community 204 - "Location contents"
Cohesion: 0.13
Nodes (15): Discovery (user, 2026-12-15, decided), Location contents, Location kinds, More sites (user wants all of Claude's list), Natural and wreck sites, Pirates in the first spec (user, 2026-12-15, decided), Population, Props (+7 more)

### Community 205 - ".V"
Cohesion: 0.10
Nodes (24): between(), to(), circle(), fitted(), layouts(), main(), ring(), stations() (+16 more)

### Community 206 - "civic_variants.py"
Cohesion: 0.15
Nodes (3): mesh_of(), nacelle_C(), smooth_joint()

### Community 207 - "Pirates"
Cohesion: 0.33
Nodes (5): Decided and built (S6, placeholder values), Open (to flesh out), Pirates, Scope, To confirm: raider repopulation (user idea, 2026-12-16)

### Community 208 - "Flotsam"
Cohesion: 0.25
Nodes (7): 1. What flotsam is, 2. What is flotsam, 3. Data, 4. Rules, 5. Built so far, 6. Open, Flotsam

### Community 209 - "Follow camera (Pilot) and free camera with lock (Tactical)"
Cohesion: 0.29
Nodes (6): Conflicts with the specs (Claude's notes), Follow camera (Pilot) and free camera with lock (Tactical), Open questions (Claude's), Pilot mode: follow-behind camera, Tactical mode: free camera and camera lock, User's idea

### Community 210 - "System Spec — Ship Viewer"
Cohesion: 0.17
Nodes (11): 1. Purpose, 2. Scene, 3. Ship list and spawning, 3a. Light and background (user 2026-12-16), 4. Overlays (toggles), 5. Sample sheet, 6. Relation to existing tests, 7. Open points (+3 more)

### Community 211 - "Parameters"
Cohesion: 0.18
Nodes (10): Core (set by class), Engine shell, Nose decoration, Nose shape, Parameters, Ray halos, Sol parameters and rules (moved from the old HANDOFF.md, 2026-12-12), Sol rules (+2 more)

### Community 212 - "GameEventBus Signal Catalog"
Cohesion: 0.18
Nodes (10): AI State Values, Block A — `core/GameEventBus.gd` (global + client mirror), Block B — `LocationEventBus` (one per instance, from P4), GameEventBus Signal Catalog, Hardpoint State Values, Removed, Signal Definitions, Stance Enum Values (+2 more)

### Community 213 - "Architecture Overhaul — Godot Anti-Pattern Fixes"
Cohesion: 0.07
Nodes (29): Acceptance criteria, Acceptance criteria, Acceptance criteria, Acceptance criteria, Acceptance criteria (if approved), Architecture Overhaul — Godot Anti-Pattern Fixes, Context, Design decision required before starting (+21 more)

### Community 214 - "build_pirate_station.py"
Cohesion: 0.05
Nodes (21): S(), build(), check_bounds(), container(), core_outpost(), defense_mount(), empty(), end_cap() (+13 more)

### Community 215 - "Civilian faction style (civic shuttle)"
Cohesion: 0.40
Nodes (4): 2026-12-23 (user), Civilian faction style (civic shuttle), Mesh technique (user 2026-12-24: "well formed, continuous where possible, low poly meshes per part, and that the parts fit together"), Rules from the user (2026-12-23)

### Community 216 - "Pirate faction: Corsair kit"
Cohesion: 0.25
Nodes (8): Aesthetic, Concept prompts, Names (user, 2026-12-24), Pirate faction: Corsair kit, Questions and suggestions (Claude), Ship classes (user: nautical names, 7 classes, small annoying fighter to capital ship), Skiff thrusters (Blender shape sheet), Weapon mounts (for concept images)

### Community 217 - "Turrets"
Cohesion: 0.29
Nodes (6): Claude's answer to the user's questions (not decided), Claude's proposal (not decided), Now (as built, for reference), Open questions (Claude's), Turrets, User's idea

### Community 218 - "Step 7 — Infill (2026-12-10)"
Cohesion: 0.67
Nodes (3): Correction: flat infill face, Infill removed, Step 7 — Infill (2026-12-10)

### Community 219 - "Built (S8)"
Cohesion: 0.14
Nodes (13): Authored test systems (9b), Built (S8), Check, Decided, Not built yet (to build, in this order), Open (to flesh out), Population density map, Scope (+5 more)

### Community 220 - "Deep March (All Space)"
Cohesion: 0.50
Nodes (3): Deep March (All Space), Normal start, Play in the hand-authored test system

### Community 221 - "Iron Accord"
Cohesion: 0.33
Nodes (5): Colours (user 2026-12-14, to try out), Iron Accord, Links, Open questions (Claude's), User's idea

### Community 222 - "As built (S7, 2026-12-15)"
Cohesion: 0.12
Nodes (15): As built (S7, 2026-12-15), Boundary, Cruise, Decided, End of cruise, Escorts cruise (built 2026-12-17), HUD, Interrupt hook (+7 more)

### Community 223 - "Discovery of Locations and Sites"
Cohesion: 0.15
Nodes (12): Build 10 (2026-12-17, placeholder values), Decided, Decisions (user, 2026-12-16), Discovery of Locations and Sites, Finding a location, Finding a site: three tiers (both approach and scan), Large natural objects (user 2026-12-21), Multiplayer sharing (+4 more)

### Community 225 - "Exploration Locations"
Cohesion: 0.09
Nodes (22): cargo_cluster(), container(), container_a(), container_b(), container_tank(), dead_probe(), escape_pod(), memorial_buoy() (+14 more)

### Community 226 - "Derelict Sites"
Cohesion: 0.12
Nodes (15): Built: ancient ruin (S9), Built so far (Build 6, 2026-12-17), Decided, Decisions (user, 2026-12-16), Derelict Sites, Open after the interview, Open (to flesh out), Placeholder first (built S12, 2026-12-16) (+7 more)

### Community 227 - "Common Jump Gates"
Cohesion: 0.17
Nodes (11): 10. Open, 1. Scope, 2. Decided (user, 2026-12-15), 3. Decisions (user, 2026-12-17), 4. Galaxy pass (`gameplay/world/GateNetwork.gd`, built S9), 5. Sites, 6. Use (server authoritative; built S9, way in rebuilt in Step 7), 7. UI (placeholder; `UITokens` only) (+3 more)

### Community 228 - "Hazard Sites"
Cohesion: 0.15
Nodes (12): Built so far, Decided, Decisions (user, 2026-12-17), Gas cloud: density from noise, fog volume, wind (user, 2026-12-18), Hazard Sites, Mine: look, blink and sound (user, 2026-12-18), Mines (user, 2026-12-17), Not built yet (+4 more)

### Community 234 - "Feature Spec — Pilot ↔ Galaxy Map Transition"
Cohesion: 0.12
Nodes (17): 10. Phase 3 — Enter (instant, Q3), 11. Container Navigation (`MAP_FREE`), 12. Phase 5 — Exit (instant, Q3), 13. Removed, 14. Signals, 15. Files, 15a. Rendering layers (discovered in testing), 16. Constraints (+9 more)

### Community 241 - "Natural Sites"
Cohesion: 0.25
Nodes (7): 1. Scope, 2. Resources (user, 2026-12-16), 3. Destruction (user, 2026-12-16), 4. Population and repopulation (user, 2026-12-16), 5. Placeholder first, 6. Open (to flesh out), Natural Sites

### Community 242 - "Part"
Cohesion: 0.11
Nodes (22): bow_bridge(), bow_split(), bow_wedge(), crate(), _curl(), J(), loose_bell(), loose_chunk() (+14 more)

### Community 243 - "Traffic and Patrol Sites"
Cohesion: 0.15
Nodes (12): Built so far (Build 5, 2026-12-17), Decided, Decisions (user, 2026-12-17), Idle traffic, Interaction, Layers, Not built yet, Open (to flesh out) (+4 more)

### Community 255 - "caps_rear.py"
Cohesion: 0.15
Nodes (9): add(), cap(), main(), outline(), reach(), size(), build(), mirror() (+1 more)

### Community 258 - "Axum (techno cult; new name not decided)"
Cohesion: 0.40
Nodes (4): Axum (techno cult; new name not decided), Links, Open questions (Claude's), User's idea

### Community 259 - "Galaxy population density and reach"
Cohesion: 0.40
Nodes (5): Galaxy population density and reach, Links, Population density map, Questions (Claude), Reach

### Community 260 - "Mining"
Cohesion: 0.33
Nodes (5): Links, Mining, Open questions (Claude's), Ore and refining (user, 2026-12-24), User's idea

### Community 261 - "Ship destruction, husks and salvage"
Cohesion: 0.33
Nodes (6): Damage visuals (user 2026-12-13, tried as a preview, not built), Links, Open questions (Claude's), Salvage beacons (user, 2026-12-17), Ship destruction, husks and salvage, User's idea

### Community 262 - "todo.md"
Cohesion: 0.06
Nodes (30): Sol faction, Art to build or buy (user, 2026-12-17: remember this), Asteroid fields and backdrop (2026-12-20, built; spec `docs/spec/system-asteroids/system-asteroid_fields.md`), Busy world (user, 2026-12-25), Cleanup, Data Structure, Discovery, Economy (+22 more)

### Community 264 - "Godot .NET MCP"
Cohesion: 0.06
Nodes (30): 1. Start the local service, 2. Connect a client, 3. Verify the connection, 4. Read the latest project runtime state, Current Boundaries, Docs, Godot .NET MCP, Installation (+22 more)

### Community 266 - "Technology and research"
Cohesion: 0.40
Nodes (4): Links, Open questions (Claude's), Technology and research, User's idea

### Community 267 - "Godot AI"
Cohesion: 0.33
Nodes (5): Documentation, Godot AI, License, Quick Start, Requirements

### Community 270 - "2026-06-06 — Pilot ↔ Galaxy Map transition: implement modify-and-extend model"
Cohesion: 0.40
Nodes (5): 2026-06-06 (addendum 2) — World-pin abandoned; pilot = follow-camera + tilt, 2026-06-06 (addendum 3) — Anchor field on current system (camera-XZ) + transition tuning in config, 2026-06-06 (addendum 4) — Bind the skybox to the camera on all axes (incl. Y), 2026-06-06 (addendum) — Galaxy field must render on the backdrop layer (layer 2), 2026-06-06 — Pilot ↔ Galaxy Map transition: implement modify-and-extend model

### Community 304 - "Towing"
Cohesion: 0.40
Nodes (4): Conflicts with the specs (Claude's notes), Open questions (Claude's), Towing, User's idea

### Community 305 - "System events"
Cohesion: 0.33
Nodes (5): Claude's suggestions (not decided), Links, Open (Claude's questions), System events, User's idea

### Community 306 - "Waking an ancient gate"
Cohesion: 0.40
Nodes (4): Claude's suggestions (not decided), Open, User's idea, Waking an ancient gate

### Community 307 - "Fuel and heat"
Cohesion: 0.40
Nodes (4): Fuel and heat, Links, Open (Claude's questions), User's idea

### Community 308 - "Off-screen fleet battles"
Cohesion: 0.40
Nodes (4): Links, Off-screen fleet battles, Open (Claude's questions), User's idea

### Community 309 - "Traffic layers"
Cohesion: 0.40
Nodes (4): Claude's suggestions (not decided), Open, Traffic layers, User's idea

### Community 310 - "Jump gates and ancient gates"
Cohesion: 0.50
Nodes (4): Ancient gate codes as coordinates (user, 2026-12-17), Gate toll (user, 2026-12-17), Jump gates and ancient gates, Questions (Claude)

### Community 311 - "weld"
Cohesion: 0.22
Nodes (10): Luminary engine glows: first sheet (2026-12-14), Thrusters welded into the engine (2026-12-11), thrusters(), glow_at(), shell_y(), weld(), gap(), in_rim() (+2 more)

### Community 312 - "Asteroid fields: density, grid placement, bodies on demand"
Cohesion: 0.13
Nodes (14): 10. Performance, 11. Build checks (`test/AsteroidFieldCheck.tscn`, headless), 12. Open, 1. Why, 2. Decisions (user, 2026-12-20), 3. Site data, 4. Generation (pure, same on every peer), 5. Bodies on demand (server) (+6 more)

### Community 313 - "kit_engines_rear.py"
Cohesion: 0.22
Nodes (6): bake(), check(), main(), sheet(), directions(), hull()

### Community 314 - "Sol faction style"
Cohesion: 0.33
Nodes (5): Open for Sol, Parts and their rules, Sol faction style, The look, Using the kit

### Community 315 - "Engine streamer shaped like the nozzle"
Cohesion: 0.12
Nodes (14): Cost notes, Engine streamer shaped like the nozzle, Links, Open questions, Proposal (Claude's, not yet agreed), Today, What the user wants, Candidates found so far (+6 more)

### Community 316 - "Site visuals"
Cohesion: 0.40
Nodes (4): Decisions and proposals (2026-12-18), Open (Claude's questions, to ask in an interview), Site visuals, User's idea

### Community 317 - "halos_melt.py"
Cohesion: 0.13
Nodes (9): build(), melted(), outline(), test(), thin(), Halo melt test (2026-12-14), clearance(), engine_surface() (+1 more)

### Community 318 - "Resource density and asteroids"
Cohesion: 0.33
Nodes (5): Claude's notes (suggestions, not decided), Links, Open, Resource density and asteroids, What the user wants

### Community 319 - "Loadout, inventory and outfitting"
Cohesion: 0.14
Nodes (13): 10. Phases, 11. Saved state, 12. Open, 1. Overview, 2. Decisions (user, 2026-12-22), 3. Vocabulary, 4. Current state (read from code, 2026-12-22), 5. Data (+5 more)

### Community 320 - "Pirate faction style"
Cohesion: 0.33
Nodes (5): Known faults (2026-12-16), Look (user, 2026-12-15), Open (2026-12-16), Part vocabulary, Pirate faction style

### Community 321 - "Spec Deviations"
Cohesion: 0.06
Nodes (32): 1. ContentRegistry Directory Handle Leak, 1. PerformanceMonitor Custom Monitor Registration Location, 2. PerformanceMonitor API Extension, 2. PerformanceOverlay Missing Display Names, 3. GameEventBus Undocumented Signals, 3. PerformanceOverlay Not Instantiated at Runtime, 4. GameBootstrap Missing Null Guard for Custom Monitors, 4. GameEventBus `star_exclusion_entered` vs `exclusion_zone_entered` (+24 more)

### Community 322 - "build_ancient.py"
Cohesion: 0.17
Nodes (10): burst(), piece(), f(), relic(), shard(), f(), sheet(), shot() (+2 more)

### Community 323 - "Item art"
Cohesion: 0.33
Nodes (5): Check, Item art, Make a picture, Needs, Write the subject

### Community 324 - "Item art"
Cohesion: 0.50
Nodes (3): Claude notes, Item art, User (2026-12-22)

### Community 325 - "Trade depth: price differences, shortages, contracts, risk, black market"
Cohesion: 0.17
Nodes (11): 10. As built (2026-12-24), 1. Decisions (user, 2026-12-24), 2. Price differences (T1), 3. Price memory (T1), 4. Timed shortages (T2), 5. Delivery contracts (T3), 6. Pirate risk (T4), 7. Black market (T5) (+3 more)

### Community 326 - "recess"
Cohesion: 0.16
Nodes (8): bridge_A(), bridge_B(), bridge_C(), deck_loft(), dring(), promenade_A(), promenade_C(), recess()

### Community 327 - "recess"
Cohesion: 0.15
Nodes (12): blade_bm(), blade_ring(), deck(), panes(), deck_ring(), engine(), finish(), prong() (+4 more)

### Community 328 - "Key Design Decisions"
Cohesion: 0.29
Nodes (7): Content Architecture, Key Design Decisions, Mouse-to-World, NavigationController, Physics, Unified Ship Input Interface, Weapons

### Community 330 - "loft"
Cohesion: 0.20
Nodes (9): block(), engine(), engine_B(), engine_C(), engine_D(), loft(), nacelle_B(), section() (+1 more)

### Community 331 - "engine"
Cohesion: 0.18
Nodes (7): eng_ring(), engine(), engine_A(), engine_B(), engine_C(), hring(), lobe()

### Community 332 - "Civic Transit Union"
Cohesion: 0.50
Nodes (4): Civic Transit Union, Notes (Claude), Ship classes (user approved the names, 2026-12-24), User (2026-12-24)

### Community 334 - "halos_rear.py"
Cohesion: 0.13
Nodes (12): write_normal_map(), glow_shapes(), line(), tapered(), reach(), add(), direction(), halo() (+4 more)

### Community 336 - "Spawning & Patrol Region"
Cohesion: 0.67
Nodes (3): Future: Patrol Region Nodes (Post-MVP), MVP Approach, Spawning & Patrol Region

### Community 337 - "hull_C"
Cohesion: 0.19
Nodes (8): cab_D(), coach(), finish(), hull_B(), hull_C(), hull_D(), recess(), side_windows()

### Community 338 - ".V"
Cohesion: 0.18
Nodes (8): crystal(), geode_a(), geode_b(), monolith(), rock_r(), shell(), _splinter(), splinters()

### Community 339 - "build_gate.py"
Cohesion: 0.24
Nodes (9): arc(), frame(), gate_beacon(), gate_coil(), gate_emitter(), gate_plain(), gate_tower(), pol() (+1 more)

### Community 340 - "hull_loft"
Cohesion: 0.40
Nodes (3): hull_A(), hull_B(), hull_loft()

### Community 341 - "sitekit.py"
Cohesion: 0.16
Nodes (8): stern_drum(), export(), grid(), ngon(), reset(), run(), split(), view()

### Community 343 - "tube"
Cohesion: 0.25
Nodes (4): gallery_A(), gallery_B(), nozzle(), tube()

### Community 344 - "Site Kits and Natural Bodies"
Cohesion: 0.25
Nodes (7): 1. Who makes what, 2. Kit files, 3. `shape = "kit"`: keys in `params.entity`, 4. Ring assembly, 5. Fixed places, 6. Limits, Site Kits and Natural Bodies

### Community 345 - "State Machine"
Cohesion: 0.67
Nodes (3): State Machine, States, Transition Table

### Community 346 - "Exploration Locations"
Cohesion: 0.20
Nodes (9): Exploration Locations, Generation (built S10a), Not built yet, Open (S10b and later), Placeholder values (tuned in play), Rogue body: look and sites (Claude's design, user said "go with it", 2026-12-18), Scope, Spatial rift: look (Claude's design, 2026-12-24) (+1 more)

### Community 347 - "civic_kit_from_parts.py"
Cohesion: 0.36
Nodes (4): empty(), islands(), link(), part()

### Community 348 - "3. Resource Definitions"
Cohesion: 0.25
Nodes (8): 3. Resource Definitions, Additions to Weapon and Ship Resources, BeamEffectResource, EffectResource, ExplosionEffectResource, ExplosionLayerResource, ParticleBurstEffectResource, ShieldRippleEffectResource

### Community 349 - "fantail_B"
Cohesion: 0.33
Nodes (3): fantail_A(), fantail_B(), slab()

### Community 350 - "loft"
Cohesion: 0.25
Nodes (4): gallery_C(), Loft, loft(), tubex()

### Community 352 - "7. Key Behaviors"
Cohesion: 0.25
Nodes (8): 7. Key Behaviors, Assisted Steering, Heading and Heading Error, Linear Drag and Top Speed (as built; B-6), Mouse-to-World, Partial Alignment Drag, Per-Frame Pipeline, Thruster Budget Allocation

### Community 353 - "civic_grand_tourer.py"
Cohesion: 0.13
Nodes (14): add_turret(), entry(), hardpoints_of(), hull(), hull_ring(), hw_of(), lift_of(), link() (+6 more)

### Community 354 - "Key Design Decisions"
Cohesion: 0.29
Nodes (7): Content Architecture, Key Design Decisions, Mouse-to-World, NavigationController, Physics, Unified Ship Input Interface, Weapons

## Knowledge Gaps
- **118 isolated node(s):** `All Space — Agent Instructions`, `Autoloads (registered in project.godot / GameBootstrap.gd)`, `Authoritative Sources`, `code:block1 (godot-mono --headless --check-only --quit res://path/to/File)`, `code:block2 (graphify update .)` (+113 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 2748 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **115 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `ProjectileManager` connect `ProjectileManager` to `Phase 2 — ServiceLocator → Godot Autoloads`, `Weapons & Projectiles System Specification`, `Effects System`, `Weapons & Projectiles System`, `todo.md`, `Physics & Movement System`, `5. Hardpoints`, `Combat VFX System Specification`, `System Spec — Parametric Ship and Station Generator`, `Physics & Movement System Specification`, `All Space — Master System Review Summary`, `Weapons & VFX Systems — Code Review Report`, `Asteroids: generated meshes, richness and types`, `All Space — Revision Plan: Instanced Locations + Integrated Server`, `Spec Deviations`, `Combat VFX System`, `Locations System`, `ProjectileManager.cs`, `Netcode — Integrated Server and Hosted Sessions`, `Instance Isolation`?**
  _High betweenness centrality (0.194) - this node is a cross-community bridge._
- **Are the 48 inferred relationships involving `Part` (e.g. with `burst()` and `f()`) actually correct?**
  _`Part` has 48 INFERRED edges - model-reasoned connections that need verification._
- **What connects `All Space — Agent Instructions`, `Autoloads (registered in project.godot / GameBootstrap.gd)`, `Authoritative Sources` to the rest of the system?**
  _118 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Weapons & Projectiles System Specification` be split into smaller, more focused modules?**
  _Cohesion score 0.041666666666666664 - nodes in this community are weakly interconnected._
- **Why does `collar()` connect `partkit.py` to `System Spec — Parametric Ship and Station Generator`?**
  _High betweenness centrality (0.096) - this node is a cross-community bridge._
- **Are the 33 inferred relationships involving `ProjectileManager` (e.g. with `Background` and `What to do`) actually correct?**
  _`ProjectileManager` has 33 INFERRED edges - model-reasoned connections that need verification._
- **Should `UI Design Specification` be split into smaller, more focused modules?**
  _Cohesion score 0.043478260869565216 - nodes in this community are weakly interconnected._