# GameEventBus Signal Catalog
*Reference document for `docs/spec/system-game_event_bus/system-game_event_bus.md`*

**Status:** Hand-maintained. When a signal changes, update the bus spec, this file, and the
bus script (`core/GameEventBus.gd` and/or `gameplay/world/LocationEventBus.gd`) together.
The signal lines match the code; the trailing comments may be longer here.

---

## Signal Definitions

Scopes come from **Bus Scope** in
`system-game_event_bus.md`. Tags: `[I]` instance only, `[I+M]` instance with client mirror,
`[I+M owner]` mirrored to the owning client only, `[G]` global, `[G→I]` client request routed
to an instance.

Block A is `core/GameEventBus.gd`, block B is
`gameplay/world/LocationEventBus.gd`. Signals tagged `[I+M]` / `[I+M owner]` are declared in
**both** blocks with identical signatures. The *Removed* signals are gone from the code.

### Block A — `core/GameEventBus.gd` (global + client mirror)

```gdscript
# core/GameEventBus.gd
extends Node

# ─── Client mirror of the shown instance (re-emitted by InstanceRelay) ────────
signal projectile_hit(position: Vector3, normal: Vector3, effect_id: String, overrides: Dictionary, sound: String) # [I+M]
signal projectile_loaded(ship: Node, hardpoint_id: String, projectile_id: String) # [I+M]
signal weapon_charge_changed(ship: Node, hardpoint_id: String, charging: bool)     # [I+M]
signal ship_destroyed(ship: Node, position: Vector3, faction: String, damage_type: String)   # [I+M] damage_type: the type that killed it (data/damage_types/), "" = none
signal weapon_fired(ship: Node, weapon_id: String, position: Vector3)             # [I+M]
signal hardpoint_state_changed(ship: Node, hardpoint_id: String, new_state: String) # [I+M]
signal hardpoint_destroyed(ship: Node, hardpoint_id: String)                      # [I+M]
signal part_destroyed(ship: Node, part: StringName)                               # [I+M] Ship (server): a part reached 0 HP and broke (phase-damage_resolution.md §Part damage) -> TetherPanel toast
signal shield_hit(ship: Node3D, hit_position_local: Vector3)                      # [I+M]
signal effect_requested(effect_id: String, position: Vector3, overrides: Dictionary) # [I+M]
signal ship_spawned(ship: Node)                                                   # [I+M]
signal field_changed(site_key: String, population: int, gone_cells: PackedInt32Array) # [I+M] AsteroidField; replica field applies
signal hollow_gate_changed(station_key: String, gate: int, state: StringName)     # [I+M] mirror; replica HollowGate follows the state
signal ore_mined(ship: Node, body: Node, good: StringName, units_left: int)        # [I+M] DamageResolver: one ore unit went into the hold of `ship`; units_left of the body (PlayerState keeps replica bodies up to date)
signal mining_hold_full(ship: Node)                                               # [I+M owner] DamageResolver: a mining beam hits ore and the hold has no room; at most once per second -> PilotHUD
signal mining_too_hard(ship: Node, hardness: int)                                 # [I+M owner] DamageResolver: `mine_tier` of the beam is below the hardness of the rock (the needed tier); at most once per second -> PilotHUD
signal work_order_changed(ship: Node, status: StringName, units: int)            # [I+M owner] MiningOrders: mining, transport, unload, unloaded, done, hold_full, no_ore, no_refinery, lost (system-mining.md §6) -> PilotHUD toast
signal shield_depleted(ship: Node)                                                # [I+M]
signal hull_critical(ship: Node, percent: float)                                  # [I+M]
signal explosion_triggered(position: Vector3, radius: float, intensity: float)    # [I+M]
signal hazard_zone_changed(zone: Dictionary, active: bool)                        # [I+M] HazardZone (server): a zone built (true) or freed (false): key, kind, center, radius_m, warn_factor, falloff samples, noise, look; also sent to a peer that enters the instance -> HazardFeel (client)
signal ship_damaged(victim: Node, attacker: Node, amount: float)                  # [I+M] amount = shield absorbed + hull damage of one impact; also for shield-only hits (F5)
signal warp_state_changed(ship: Node, old_state: String, new_state: String)       # [I+M]
signal warp_interrupted(ship: Node, reason: String)                               # [I+M]
signal warp_charge_started(ship: Node, charge_time: float, jump: bool)            # [I+M] Q5; WarpDrive.begin_charge → fold charge visual
signal warp_forming_changed(ship: Node, forming: bool)                           # [I+M] pre-merge; LocationManager: forming up before a warp starts / ends → PilotHUD warp panel
signal group_path_changed(ship: Node, path: Array)                               # [I+M owner] F4; group leader's remaining waypoints (last = destination), empty = order ended → ShipPips path line
signal loadout_changed(ship: Node, slot_id: String, item_id: String)              # [I+M owner]
signal location_boundary_warning(ship: Node, distance_outside: float)             # [I+M owner]
signal location_last_player_left(location_id: StringName)                        # [I] LocationManager (instance goes to sleep) → SiteStateStore.watch consumers (server; system-sites_natural.md §4)

# ─── Hazard look (client) ──────────────────────────────────────────────────────
signal hazard_dust_changed(weight: float, values: Dictionary)                      # [G] HazardFeel -> LocationBackdrop dust layers (client only): shader values blended from the layer's own by weight
signal mine_clicked(position: Vector3, params: Dictionary)                         # [G] Mine (client only): a flash within click range of the shown ship -> HazardFeel plays one click (pool of AudioStreamPlayer3D)

# ─── Game Mode / Maps ──────────────────────────────────────────────────────────
signal game_mode_changed(old_mode: String, new_mode: String)                      # [G]
signal galactic_map_toggled(open: bool)                                           # [G]
signal warp_destination_selected(system_id: StringName)                           # [G]
signal galaxy_select_requested(system_id: StringName)                            # [G]
signal system_map_toggled(open: bool)                                             # [G]

# ─── Warp transition (local player) ───────────────────────────────────────────
signal request_warp(location_id: StringName)                                      # [G→I]
signal warp_request_rejected(reason: String)                                      # [G]
signal warp_transition_started(to_location_id: StringName, travel_time: float)    # [G]
signal shown_location_changed(location_id: StringName)                            # [G]
signal cinematic_active_changed(active: bool)                                     # [G]
signal request_warp_retarget(location_id: StringName)                             # [G→I] Q4; owner changes an in-system transit's destination
signal warp_transit_changed(transit: Dictionary)                                  # [G all] Q4; server → every peer on transit start / retarget (WarpTransit.to_dict)
signal warp_transit_ended(net_id: int)                                            # [G all] Q4; server → every peer when the transit arrives

# ─── Tactical requests (client → server, routed by RequestRouter) ─────────────
signal request_tactical_move(ship_ids: Array, destination: Vector3, queue_mode: String) # [G→I]
signal request_tactical_attack(ship_ids: Array, target_id: int, queue_mode: String)    # [G→I]
signal request_tactical_mine(ship_ids: Array, asteroid_id: int, queue_mode: String)    # [G→I]
signal request_tactical_dock(ship_ids: Array, station_key: String)                     # [G→I]
signal request_tactical_transport(ship_ids: Array, target_id: int)                     # [G→I] ore transport role; RequestRouter checks both ships are own
signal request_tactical_unload(ship_ids: Array, station_key: String)                   # [G→I] one unload trip to a refinery station
signal request_tactical_stop(ship_ids: Array)                                          # [G→I]
signal request_gate_jump(code: String)                                                  # [G→I] S9, Step 7, 8; use the gate of the shown location: "" = common gate: the auto fly-through (dock key, map button); at an ancient gate "" uses the chosen code, a code first becomes the choice; both start the auto fly-through, the ring crossing starts the jump; RequestRouter checks ship, visible gate, use radius, code, toll funds (system-sites_gate.md §6, system-sites_ancient_gate.md §5)
signal request_gate_choose(code: String)                                               # [G→I] Step 8; choose a known ancient gate code for the next jump; RequestRouter checks it is known, sets PlayerRecord.gate_choice, tells the client (system-sites_ancient_gate.md §5)
signal request_share_gate_code(code: String, to_peer: int)                             # [G→I] Step 8; send one known code to a player in the same location; RequestRouter → DiscoveryService.share_code (system-sites_ancient_gate.md §5.2)
signal request_scan()                                                                  # [G→I] Build 10; scan from the controlled ship; RequestRouter → DiscoveryService.start_scan: no_ship, busy (system-discovery.md)
signal request_share_discovery(item: String, to_peer: int)                             # [G→I] Build 10; send one site key or location id to a player in the same location; RequestRouter shape check → DiscoveryService.share_discovery (system-discovery.md)
signal scan_started(duration_sec: float)                                               # [G owner] Build 10; server → the scanning peer; LocalMapView (SCANNING, scan ring)
signal scan_completed(site_count: int, pip_count: int)                                 # [G owner] Build 10; server → the scanning peer: new sites and pips; LocalMapView
signal request_cruise(site_key: String)                                                # [G→I] S7; sender's controlled ship cruises to a known site; RequestRouter checks owner, dock, warp, discovery (system-cruise.md)
signal request_cruise_toggle(on: bool)                                              # [G→I] manual cruise key (C); RequestRouter checks controlled ship, dock, warp charge / warp (system-cruise.md)
signal cruise_changed(ship: Node, active: bool)                                        # [I+M owner] S7; client mirror; PilotHUD shows the CRUISE toast
signal request_dock(station_key: String)                                               # [G→I] controlled ship + free escorts dock (autopilot)
signal request_undock(ship_ids: Array)                                                 # [G→I] empty = the sender's controlled ship
signal dock_state_changed(ship_id: int, state: StringName, info: Dictionary)           # [G owner] DockingService → owner (system-docking.md §8.3); carrier bays add info keys carrier, carrier_id (system-carrier_docking.md §9)
signal site_discovered(peer_id: int, location_id: StringName, site_key: String, discover_xp: int) # [G owner] S4; server DiscoveryService → discovering peer (system-sites.md §6)
signal station_overview_requested(view_rect: Rect2)                                    # [G] client: StationScreen → GameCamera (system-docking.md §12.3)
signal station_window_toggled(open: bool)                                              # [G] client: StationScreen → GameCamera; no pan/zoom while open
signal request_market(station_key: String)                                             # [G→I] docked sender; system-economy.md §9.1
signal request_refine(station_key: String, source: int, ore: StringName, units: int) # [G→I] source 0 = storage, else own docked ship (system-mining.md §7)
signal request_buy_ship(station_key: String, class_id: String)                    # [G→I] system-mining.md §8
signal request_pilot(station_key: String, pilot_id: int, ship_id: int, skill: StringName) # [G→I] CrewTab → RequestRouter → pilot_requested (system-pilots.md §12)
signal request_crew(station_key: String, ship_id: int, kind: StringName, delta: int) # [G→I] CrewTab → RequestRouter → crew_requested (system-crew_and_boarding.md §3)
signal request_trade(station_key: String, good: StringName, units: int, side: StringName) # [G→I] side = &"buy" | &"sell"
signal request_repair(station_key: String, ship_ids: Array)                            # [G→I]
signal request_repair_quote(station_key: String)                                       # [G→I] docked sender; system-economy.md §9.1
signal repair_quote(station_key: String, ships: Array)                                 # [G owner] ships: {id, name, hull, hull_max, cost}
signal wallet_changed(balance: int)                                                    # [G owner] EconomyService → owner; join and every change
signal market_snapshot(station_key: String, rows: Array, tick_in_sec: float)           # [G owner] rows: {good, stock, capacity, supply, demand, buy_price, sell_price}
signal cargo_changed(ship_id: int, cargo: Dictionary, used: float, capacity: float)    # [G owner]
signal economy_result(kind: StringName, ok: bool, reason: String, info: Dictionary)    # [G owner] kind: trade / repair / market
signal toast_requested(id: StringName, tone: StringName, text: String, held: bool)        # [G] client UI → ToastStack (system-ui_design.md, Toasts)
signal toast_cleared(id: StringName)                                                   # [G] client UI → ToastStack
signal request_tactical_set_stance(ship_id: int, stance: int)                          # [G→I]
signal request_tactical_set_escort_stance(stance: int)                                 # [G→I]
signal request_tactical_add_to_escort(ship_id: int)                                    # [G→I]
signal request_tactical_remove_from_escort(ship_id: int)                               # [G→I]

# ─── Tactical UI (client) ──────────────────────────────────────────────────────
signal tactical_selection_changed(ship_ids: Array)                                # [G]
signal context_menu_requested(ship_id: int, screen_pos: Vector2)                  # [G] screen-space
signal tactical_drag_box_changed(rect: Rect2, ship_ids: Array, additive: bool) # [G] Q6; screen-space; empty rect = drag ended

# ─── Player / Session ──────────────────────────────────────────────────────────
signal player_ship_changed(ship: Node)                                            # [G]
signal escort_queue_changed(ship_ids: Array)                                      # [G owner] P5; server PlayerRecord → owner
signal escort_stance_changed(stance: int)                                         # [G owner] P5; server PlayerRecord → owner
signal session_started(is_server: bool)                                           # [G] P5
signal session_ended(reason: String)                                              # [G] P5
signal peer_joined(peer_id: int)                                                  # [G] P6
signal peer_left(peer_id: int)                                                    # [G] P6

# ─── Server-only (P5) ──────────────────────────────────────────────────────────
signal instance_bus_ready(bus: Node)                                              # [G server] each LocationEventBus
signal gate_jump_requested(peer_id: int, ship: Node, location_id: StringName)     # [G server] S9; RequestRouter (after the gate checks; common gate: on the fly-through of the ring) → LocationManager (toll, jump flow, gate charge)
signal code_shared(from_peer: int, to_peer: int)                                       # [G client] Step 8; server → both players after a code share; carries no code (system-sites_ancient_gate.md §5.2)
signal discovery_shared(from_peer: int, to_peer: int, item: String)                    # [G client] Build 10; server → both players after a manual discovery share (system-discovery.md)
signal warp_requested(peer_id: int, ship: Node, location_id: StringName)          # [G server] RequestRouter → LocationManager
signal warp_retarget_requested(peer_id: int, location_id: StringName)             # [G server] Q4; RequestRouter → LocationManager

# ─── Debug ─────────────────────────────────────────────────────────────────────
signal debug_toggled(visible: bool)                                               # [G]
```

### Block B — `LocationEventBus` (one per instance, from P4)

```gdscript
# gameplay/world/LocationEventBus.gd
extends Node

# ─── Combat ────────────────────────────────────────────────────────────────────
signal projectile_hit(position: Vector3, normal: Vector3, effect_id: String, overrides: Dictionary, sound: String) # [I+M] DamageResolver: an `effect` result; sound = resource path or ""
signal projectile_impact(position: Vector3, projectile_id: String, owner_id: int, target: Node, normal: Vector3, velocity: Vector3, scale: float, depth: int) # [I] pools: a hit; target null = another projectile; scale = physics tick of a continuous beam, else 1; depth = spawn depth
signal projectile_triggered(position: Vector3, projectile_id: String, trigger: int, owner_id: int, target: Node, velocity: Vector3, depth: int, scale: float) # [I] pools: a trigger that is not an impact (index in ProjectileDefinition.triggers) -> DamageResolver
signal missile_launched(missile: Node)                                            # [I] GuidedProjectilePool -> SnapshotServer (client_spawn)
signal projectile_loaded(ship: Node, hardpoint_id: String, projectile_id: String) # [I+M] WeaponComponent (server): the change of projectile is done -> replica WeaponComponent
signal weapon_charge_changed(ship: Node, hardpoint_id: String, charging: bool)     # [I+M] WeaponComponent (server): a charge began or ended -> replica WeaponComponent (glow)
signal ship_destroyed(ship: Node, position: Vector3, faction: String, damage_type: String)   # [I+M] damage_type: the type that killed it (data/damage_types/), "" = none
signal weapon_fired(ship: Node, weapon_id: String, position: Vector3)             # [I+M]
signal hardpoint_state_changed(ship: Node, hardpoint_id: String, new_state: String) # [I+M]
signal hardpoint_destroyed(ship: Node, hardpoint_id: String)                      # [I+M]
signal part_destroyed(ship: Node, part: StringName)                               # [I+M] Ship (server): a part reached 0 HP and broke (phase-damage_resolution.md §Part damage) -> TetherPanel toast
signal ship_collided(ship: Node, other: Node, part: StringName, closing_mps: float, reduced_mass: float) # [I] Ship (server): a contact above collision_min_speed_mps (phase-damage_resolution.md §Collision damage) -> DamageResolver
signal shield_hit(ship: Node3D, hit_position_local: Vector3)                      # [I+M]
signal effect_requested(effect_id: String, position: Vector3, overrides: Dictionary) # [I+M]
signal explosion_triggered(position: Vector3, radius: float, intensity: float)    # [I+M]
signal hazard_zone_changed(zone: Dictionary, active: bool)                        # [I+M] HazardZone (server): a zone built (true) or freed (false): key, kind, center, radius_m, warn_factor, falloff samples, noise, look
signal hazard_damage(target: Node, amount: float, bypass_shields: bool, source: StringName) # [I] Mine, HazardZone, trapped wreck (server) -> DamageResolver (system-sites_hazard.md); radiation bypasses shields

# ─── Requests ──────────────────────────────────────────────────────────────────
signal request_spawn_dumb(position: Vector3, velocity: Vector3, depth: int,
                          projectile_id: String, owner_id: int, scale: float)    # [I] `coast`; depth 0 = from a muzzle; scale = charge share, else 1
signal request_fire_hitscan(origin: Vector3, direction: Vector3, range_val: float,
                            projectile_id: String, owner_id: int, hardpoint_id: String,
                            scale: float, depth: int)                             # [I] `instant`
signal hitscan_resolved(origin: Vector3, end: Vector3, hit: bool,
                        projectile_id: String, owner_id: int, hardpoint_id: String,
                        scale: float)                                             # [I]
signal request_spawn_guided(position: Vector3, ship_velocity: Vector3, depth: int,
                            projectile_id: String, owner_id: int, heading: Vector3,
                            scale: float)                                         # [I] `thrust`
signal request_spawn_arc(position: Vector3, ship_velocity: Vector3, depth: int,
                         projectile_id: String, owner_id: int, heading: Vector3,
                         scale: float)                                            # [I] `arc` -> ArcProjectilePool

# ─── Ship State ────────────────────────────────────────────────────────────────
signal ship_spawned(ship: Node)                                                   # [I+M]
signal asteroid_spawned(asteroid: Node)                                           # [I] AsteroidField (body made on demand); SnapshotServer sends client_spawn to remote peers
signal field_changed(site_key: String, population: int, gone_cells: PackedInt32Array) # [I+M] AsteroidField; replica field applies
signal hollow_gate_changed(station_key: String, gate: int, state: StringName)     # [I+M] HollowGate (server): shut / open / destroyed; replica gate applies; SnapshotServer sends gates not shut to a joining peer
signal ore_mined(ship: Node, body: Node, good: StringName, units_left: int)        # [I+M] DamageResolver: one ore unit went into the hold of `ship`; units_left of the body (PlayerState keeps replica bodies up to date)
signal mining_hold_full(ship: Node)                                               # [I+M owner] DamageResolver: a mining beam hits ore and the hold has no room; at most once per second -> PilotHUD
signal mining_too_hard(ship: Node, hardness: int)                                 # [I+M owner] DamageResolver: `mine_tier` of the beam is below the hardness of the rock (the needed tier); at most once per second -> PilotHUD
signal work_order_changed(ship: Node, status: StringName, units: int)            # [I+M owner] MiningOrders: mining, transport, unload, unloaded, done, hold_full, no_ore, no_refinery, lost (system-mining.md §6) -> PilotHUD toast
signal shield_depleted(ship: Node)                                                # [I+M]
signal hull_critical(ship: Node, percent: float)                                  # [I+M]
signal ship_damaged(victim: Node, attacker: Node, amount: float)                  # [I+M] amount = shield absorbed + hull damage of one impact; also for shield-only hits (F5)
signal system_state_changed(ship: Node, system: StringName, state: StringName)    # [I+M owner] Ship (server): &"normal", &"sporadic", &"disabled", &"broken" (system-tethers_and_disruption.md §9)
signal request_tether(owner_id: int, hardpoint_id: String, projectile_id: String, origin: Vector3, velocity: Vector3) # [I] WeaponComponent: a grapple hook was fired → TetherService
signal request_tractor_toggle(ship_id: int)                                       # [G→I] InputManager → RequestRouter (ownership) → TetherService
signal request_tether_release(ship_id: int)                                       # [G→I] the same
signal tether_attached(ship: Node, hardpoint_id: String, body: Node, anchor: Vector3, point: Vector3, source_id: String) # [I+M] TetherService; anchor in body space, point in world; source_id = projectile id of the hook; a tractor beam sends "tractor" as hardpoint_id and source_id
signal request_select_target(ship_id: int, target_id: int)                       # [G→I] InputManager → RequestRouter (ownership) / Commander → TetherService; target_id 0 = nearest the aim point
signal target_selected(ship: Node, body: Node)                                    # [I+M owner] TetherService → TetherPanel; body null = no target
signal tether_ended(ship: Node, hardpoint_id: String, reason: StringName)         # [I+M] TetherService → TetherView, TetherPanel
signal tether_tension(ship: Node, hardpoint_id: String, ratio: float, length_m: float) # [I+M] TetherService → TetherView, TetherPanel; tension 0..1 and cable length
signal tether_hook(ship: Node, hardpoint_id: String, projectile_id: String, state: StringName, point: Vector3, velocity: Vector3) # [I+M] TetherService; &"fired", &"bounced" or &"retract"

# ─── Jamming (system-jamming.md §7) ─────────────────────────────────────────────
signal request_jammer_toggle(ship_id: int)                                        # [I] Commander → JammingService (no player key yet)
signal ship_jam_level_changed(ship: Node, level: int)                             # [I+M owner] JammingService → PlayerState (HUD), TetherPanel
signal jammer_switched(ship: Node, on: bool, radius_m: float)                     # [I+M] JammingService → PlayerState (HUD); late joiners get it from SnapshotServer

# ─── Ship interactions (system-ai/system-ship_interactions.md §3) ──────────────
signal request_interaction(group_id: int, sender_ids: Array, target_id: int, faction: String, interaction_id: StringName) # [I] Commander → InteractionService
signal interaction_offered(ship: Node, group_id: int, faction: String, interaction_id: StringName, terms: Dictionary, timeout_sec: float) # [I+M owner] InteractionService → InteractionPanel
signal interaction_resolved(ship: Node, group_id: int, interaction_id: StringName, result: StringName) # [I+M owner] InteractionService → Commander, InteractionPanel
signal request_answer_interaction(ship_id: int, choice_id: StringName)            # [G→I] InteractionPanel → RequestRouter (shape, ownership) → InteractionService
signal request_jettison(ship_id: int, goods: Dictionary)                          # [I] OutcomeJettison → TradeEncounters
signal request_fire_groups(ship_ids: Array, groups: Array)                        # [I] Commander → AIController (1-based fire groups, system-ai_commander.md §12)

# ─── Crew and boarding (system-crew/system-crew_and_boarding.md §4) ────────────
signal crew_changed(ship: Node, sailors: int, marines: int)                       # [I+M owner] Ship (server, set_crew) → BoardingPanel, owner replica crew
signal request_board(ship_id: int, sailors: int, marines: int)                    # [G→I] BoardingPanel / InputManager (key board) → RequestRouter (shape, owner) → BoardingService; also [I] from Commander (OrderBoard)
signal request_board_recall(ship_id: int)                                         # [G→I] the same; recall the boarders
signal boarding_started(ship: Node, target: Node, sailors: int, marines: int)     # [I+M] BoardingService → BoardingPanel, Commander, InputManager
signal boarding_round(ship: Node, target: Node, boarders: int, defenders: int)    # [I+M] BoardingService → BoardingPanel
signal boarding_ended(ship: Node, target: Node, result: StringName)               # [I+M] BoardingService → BoardingPanel, Commander, InputManager; results in the crew spec §4
signal request_boarding_outcome(ship_id: int, action: StringName)                 # [I] OutcomeBoarding (InteractionService) → BoardingService
signal ship_captured(ship: Node, by: Node, faction: String, owner_peer: int)      # [I+M] BoardingService → Commander, Ship replicas (side change)
signal command_lost(group_id: int, response: StringName)                          # [I] Commander: the command ship cannot command (system-pilots.md §7)
signal command_ship_spotted(viewer: Node, ship: Node, pilot_name: String, level: String) # [I+M owner] Commander → ShipPips: a scanner marks the command ship
signal pilot_requested(peer_id: int, station_key: String, pilot_id: int, ship_id: int, skill: StringName) # [I] RequestRouter → DockingService; answer economy_result kind &"pilot"
signal crew_requested(peer_id: int, station_key: String, ship_id: int, kind: StringName, delta: int) # [I] RequestRouter (request_crew, economy kind crew) → DockingService; answer economy_result kind &"crew"

# ─── AI ────────────────────────────────────────────────────────────────────────
signal ai_state_changed(ship_id: int, old_state: String, new_state: String)       # [I]
signal ai_target_acquired(ship_id: int, target_id: int)                           # [I]
signal ai_target_lost(ship_id: int)                                               # [I]
signal contact_changed(ship_id: int, target_id: int, seen: bool)                  # [I] AIController of a group ship → Commander
signal group_withdrew(group_id: int, ship_ids: Array)                             # [I] Commander: these ships left the location

# ─── Tactical orders (emitted here by RequestRouter after the ownership check, P5) ─
signal request_tactical_move(ship_ids: Array, destination: Vector3, queue_mode: String)
signal request_tactical_attack(ship_ids: Array, target_id: int, queue_mode: String)
signal request_tactical_mine(ship_ids: Array, asteroid_id: int, queue_mode: String)
signal request_tactical_dock(ship_ids: Array, station_key: String)
signal request_tactical_transport(ship_ids: Array, target_id: int)
signal request_tactical_unload(ship_ids: Array, station_key: String)
signal request_tactical_stop(ship_ids: Array)
signal ship_stance_changed(ship_id: int, stance: int)                             # [I] P5; owner's StanceController → AIController

# ─── Formation ─────────────────────────────────────────────────────────────────
signal request_formation_destination(ship_id: int, destination: Vector3, facing: Vector3)  # [I] P5; server FormationController (facing = leader heading, F3; ZERO = hold heading near the slot); WarpFormUp (facing = travel heading, pre-merge); heard by AIPilot
signal navigation_order_completed(ship_id: int)                                   # [I] P5; heard by the server fleet layer
signal request_group_move(group_id: int, ship_ids: Array, offsets: Array, speed: float, cruise: bool)  # [I] F4; server GroupMove after request_tactical_move: ship_ids[0] = leader, offsets = slot offsets (leader frame), speed = leader limit, cruise = auto cruise (path >= cruise_auto_distance_m); heard by AIPilot
signal group_path_changed(ship: Node, path: Array)                               # [I+M owner] F4; group leader AIPilot

# ─── Cruise (system-cruise.md, S7) ────────────────────────────────────────────
signal request_cruise(ship_id: int, destination: Vector3)                        # [I] RequestRouter (after the checks; destination = stop point) → AIPilot, DockingService, AIController
signal request_cruise_interrupt(ship_id: int, reason: StringName)               # [I] interrupt hook → AIPilot (end cruise, brake); no emitter by default (system-sites.md §12 point 2)
signal request_escort_cruise(ship_id: int, active: bool)                         # [I] FormationController (player ship cruise state, each tick) → escort AIPilot (set_cruise); system-cruise.md
signal request_manual_cruise(ship_id: int, on: bool)                              # [I] RequestRouter (after the checks) → AIPilot (manual cruise; system-cruise.md)
signal cruise_changed(ship: Node, active: bool)                                  # [I+M owner] AIPilot; cruise on / off
signal request_gate_pass(ship_id: int, points: Array)                            # [I] Step 7; RequestRouter (after the gate checks) → AIPilot, AIController: auto fly-through of a common gate ring, points = [approach, exit] (system-sites_gate.md §6)

# ─── Warp drive ────────────────────────────────────────────────────────────────
signal warp_state_changed(ship: Node, old_state: String, new_state: String)       # [I+M]
signal warp_interrupted(ship: Node, reason: String)                               # [I+M]
signal warp_charge_started(ship: Node, charge_time: float, jump: bool)            # [I+M] Q5
signal warp_forming_changed(ship: Node, forming: bool)                           # [I+M] pre-merge

# ─── Location ──────────────────────────────────────────────────────────────────
signal location_boundary_warning(ship: Node, distance_outside: float)             # [I+M owner]

# ─── Station / docking (system-docking.md §8.2) ────────────────────────────────
signal dock_requested(peer_id: int, ship_ids: Array, station_key: String)         # [I] RequestRouter → DockingService (key "ship:<net_id>" = a carrier, system-carrier_docking.md)
signal undock_requested(peer_id: int, ship_ids: Array)                            # [I] RequestRouter → DockingService
signal market_requested(peer_id: int, station_key: String)                        # [I] RequestRouter → DockingService
signal trade_requested(peer_id: int, station_key: String, good: StringName, units: int, side: StringName) # [I] RequestRouter → DockingService
signal repair_requested(peer_id: int, station_key: String, ship_ids: Array)       # [I] RequestRouter → DockingService
signal repair_quote_requested(peer_id: int, station_key: String)                  # [I] RequestRouter → DockingService
signal refine_requested(peer_id: int, station_key: String, source: int, ore: StringName, units: int) # [I] RequestRouter → DockingService; answer: economy_result kind &"refine"
signal ship_purchase_requested(peer_id: int, station_key: String, class_id: String) # [I] RequestRouter → DockingService; answer: economy_result kind &"buy_ship"
signal station_economy_changed(station_key: String, role: StringName, lines: Array) # [I] Station → EconomyService (server)
signal request_dock_goal(ship_id: int, goal: Dictionary)                          # [I] DockingService → AIPilot ({} = no goal; mode "bay" = carrier bay, CarrierDock)
signal request_work_goal(ship_id: int, goal: Dictionary)                          # [I] MiningOrders → AIPilot, AIController, DockingService: {point, aim}; {} = no goal
signal station_goods_changed(peer_id: int, station_key: String)                   # [I] MiningOrders (unload) → DockingService: resend the docked info
signal peer_ships_removed(peer_id: int)                                           # [I] Session (end of disconnect grace) → DockingService
signal site_discovered(peer_id: int, location_id: StringName, site_key: String, discover_xp: int) # [I] S4; DiscoveryService (server); discover_xp for experience (not built)
signal resource_dropped(position: Vector3, good: StringName, units: int, site_key: String) # [I] natural Build 2; SiteBody (server) on destruction; no listener yet
signal loadout_changed(ship: Node, slot_id: String, item_id: String)              # [I+M owner]
```

Integer entity IDs (`owner_id`, `ship_id`, `target_id`, `asteroid_id`, `station_id`,
`ship_ids`) carry `net_id` values.

### Arena match (`system-arena.md` §8)

```gdscript
signal match_state_changed(info: Dictionary)                                 # [I+M] MatchService: state, time_left, duration, mode, arena, teams, team_names, winner, admin
signal match_score_changed(rows: Array)                                      # [I+M] rows: name, team, peer, kills, deaths, score
signal match_respawn_started(peer_id: int, delay_sec: float, killer: String) # [I+M] a player pilot died; the UI takes its own peer
signal request_match_spawn(choice: Dictionary)                                                 # [G] ArenaUI → RequestRouter
signal request_match_rematch()                                               # [G] ArenaUI → RequestRouter
signal match_request(peer_id: int, what: StringName, args: Array)            # [I] RequestRouter → MatchService
signal match_restart_requested(next: ArenaConfig)                            # [I] MatchService → ArenaWorld
signal request_match_start(setup: Dictionary)                                # [G] ArenaSetup → RequestRouter
signal request_match_team(team: int)                                        # [G] ArenaHangar → RequestRouter
signal match_loadouts_changed(info: Dictionary)                              # [I+M] MatchService → ArenaHangar
signal request_match_loadout_save(loadout_name: String, choice: Dictionary)  # [G] ArenaHangar → RequestRouter
signal request_match_loadout_delete(loadout_name: String)                    # [G] ArenaHangar → RequestRouter
signal request_match_setup()                                                 # [G] ArenaUI → RequestRouter
signal request_match_preset_save(preset_name: String, setup: Dictionary)     # [G] ArenaSetup → RequestRouter
signal request_match_preset_delete(preset_name: String)                      # [G] ArenaSetup → RequestRouter
```

### Removed

| Signal | Removed in | Reason |
|---|---|---|
| `beam_fired` | P4 | N-06: no emitter, no listener |
| `projectile_spawned` | P4 | N-06; fire events (`request_spawn_*`, `hitscan_resolved`) replace it |
| `power_depleted` | P4 | N-06 |
| `star_exclusion_entered` | P4 | N-06; duplicate |
| `system_transition_started` | P4 | N-06 |
| `chunk_loaded`, `chunk_unloaded` | P3 | No chunk streaming (D2) |
| `origin_shifted` | P3 | No origin shifting (D2) |
| `system_loaded`, `system_unloaded` | P3 | Replaced by `shown_location_changed` |
| `system_transition_complete` | P3 | Replaced by `shown_location_changed` |
| `exclusion_zone_entered`, `exclusion_zone_exited` | P3 | Stars are backdrop only |
| `warp_destination_plotted` | P3 | Replaced by `request_warp` |
| `ship_hull_changed`, `ship_shield_changed`, `ship_power_changed` | R1a | A-2: emitted every frame, no listener (HUD polls, N-10) |

---

## Stance Enum Values

| Value | Name | Description |
|---|---|---|
| `0` | `HOLD_FIRE` | Ship never engages (B-1) |
| `1` | `DEFENSIVE` | Ship engages only an attacker of its group or of the player ship (escort fan-out) |
| `2` | `AGGRESSIVE` | Ship engages enemies within detection range, also en route and in formation |
| `-1` | *(clear)* | Clear per-ship stance (used when joining escort queue) |

## Warp State Values

| State | Description |
|---|---|
| `"IDLE"` | No warp activity |
| `"CHARGING"` | Charging after an accepted `request_warp`; interruptible |
| `"IN_TRANSIT"` | Ship has left the source instance; warp effect plays on the owner's client. In-system (Q4): a `WarpTransit` (flip-and-burn legs) gives its map position, shared with every peer through `warp_transit_changed` |

See `system-locations/system-warp_transition.md §3`.

## AI State Values

| State | Description |
|---|---|
| `"IDLE"` | No target, no orders |
| `"PURSUE"` | Moving toward detected target |
| `"ENGAGE"` | Within weapon range, attacking |
| `"FLEE"` | Retreating |
| `"REGROUP"` | Returning to formation |
| `"SEARCH"` | Looking for lost target |
| `"ORBIT"` | Orbiting a point |
| `"TACTICAL_ATTACK"` | Executing a tactical attack order |

## Hardpoint State Values

| State | Description |
|---|---|
| `"nominal"` | Full performance |
| `"damaged"` | Reduced performance |
| `"critical"` | Severely degraded |
| `"destroyed"` | Non-functional |

## Surface Type Values

| Value | Description |
|---|---|
| `"hull"` | Projectile hit ship hull |
| `"shield"` | Projectile hit active shield |
