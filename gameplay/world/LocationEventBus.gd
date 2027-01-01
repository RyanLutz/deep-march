extends Node
class_name LocationEventBus

## Instance-scoped signals, one bus per location instance (core_spec.md §5.1,
## system-instance_isolation.md §3). Signal block = SIGNAL_CATALOG.md Block B.
## Systems inside an instance use LocationEventBus.of(self). Requests reach it only
## through RequestRouter (ownership check, P5).

const META := &"location_event_bus"

## Registry of the instance this bus belongs to (set by install_services).
var registry: EntityRegistry = null

# ─── Combat ────────────────────────────────────────────────────────────────────
signal projectile_hit(position: Vector3, normal: Vector3, effect_id: String, overrides: Dictionary, sound: String) # [I+M] DamageResolver: an `effect` result; sound = resource path or ""
signal projectile_impact(position: Vector3, projectile_id: String, owner_id: int, target: Node, normal: Vector3, velocity: Vector3, scale: float, depth: int) # [I] pools: a hit; target null = another projectile; scale = physics tick of a continuous beam, else 1; depth = spawn depth
signal projectile_triggered(position: Vector3, projectile_id: String, trigger: int, owner_id: int, target: Node, velocity: Vector3, depth: int, scale: float) # [I] pools: a trigger that is not an impact (index in ProjectileDefinition.triggers) -> DamageResolver
signal missile_launched(missile: Node)                                            # [I] GuidedProjectilePool -> SnapshotServer (client_spawn)
signal projectile_loaded(ship: Node, hardpoint_id: String, projectile_id: String) # [I+M] WeaponComponent (server): the change of projectile is done -> replica WeaponComponent
signal weapon_charge_changed(ship: Node, hardpoint_id: String, charging: bool)     # [I+M] WeaponComponent (server): a charge began or ended -> replica WeaponComponent (glow)
signal resource_dropped(position: Vector3, good: StringName, units: int, site_key: String)  # [I] SiteBody (server), natural §3; no listener yet (pickup is not designed)
signal ship_destroyed(ship: Node, position: Vector3, faction: String, damage_type: String)   # [I+M] damage_type: the type that killed it (data/damage_types/), "" = none
signal weapon_fired(ship: Node, weapon_id: String, position: Vector3)             # [I+M]
signal hardpoint_state_changed(ship: Node, hardpoint_id: String, new_state: String) # [I+M]
signal hardpoint_destroyed(ship: Node, hardpoint_id: String)                      # [I+M]
signal part_destroyed(ship: Node, part: StringName)                               # [I+M] Ship (server): a part reached 0 HP and broke (phase-damage_resolution.md §Part damage) -> TetherPanel toast
signal ship_collided(ship: Node, other: Node, part: StringName, closing_mps: float, reduced_mass: float) # [I] Ship (server): a contact above collision_min_speed_mps (phase-damage_resolution.md §Collision damage) -> DamageResolver
signal shield_hit(ship: Node3D, hit_position_local: Vector3)                      # [I+M]
signal effect_requested(effect_id: String, position: Vector3, overrides: Dictionary) # [I+M]
signal explosion_triggered(position: Vector3, radius: float, intensity: float)    # [I+M]
signal hazard_damage(target: Node, amount: float, bypass_shields: bool, source: StringName) # [I] Mine, HazardZone (server) -> DamageResolver (sites_hazard §Built)

signal hazard_zone_changed(zone: Dictionary, active: bool)                        # [I+M] HazardZone (server): built (true) or freed (false); centre, radius, falloff samples, noise, look -> HazardFeel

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
signal shield_depleted(ship: Node)                                                # [I+M]
signal hull_critical(ship: Node, percent: float)                                  # [I+M]
signal ship_damaged(victim: Node, attacker: Node, amount: float)                  # [I+M]
signal system_state_changed(ship: Node, system: StringName, state: StringName)    # [I+M owner] Ship (server): normal, sporadic, disabled, broken (system-tethers_and_disruption.md §9)

# ─── Tethers (system-tethers_and_disruption.md §5-§9) ──────────────────────────
signal request_tether(owner_id: int, hardpoint_id: String, projectile_id: String, origin: Vector3, velocity: Vector3) # [I] WeaponComponent: a grapple hook was fired → TetherService
signal request_tractor_toggle(ship_id: int)                                       # [I] RequestRouter (after the ownership check) → TetherService
signal request_select_target(ship_id: int, target_id: int)                       # [I] RequestRouter / Commander → TetherService; target_id 0 = nearest the aim point
signal target_selected(ship: Node, body: Node)                                     # [I+M owner] TetherService; body null = no target
signal request_tether_release(ship_id: int)                                       # [I] RequestRouter (after the ownership check) → TetherService
signal tether_attached(ship: Node, hardpoint_id: String, body: Node, anchor: Vector3, point: Vector3, source_id: String) # [I+M] TetherService; anchor in body space, point in world; source_id = projectile id of the hook or weapon id of a tractor beam (TetherService.is_tractor)
signal tether_ended(ship: Node, hardpoint_id: String, reason: StringName)         # [I+M] TetherService; also a bounce or a refused lock
signal tether_tension(ship: Node, hardpoint_id: String, ratio: float, length_m: float) # [I+M] TetherService; cable tension 0..1 of break_force and cable length
signal tether_hook(ship: Node, hardpoint_id: String, projectile_id: String, state: StringName, point: Vector3, velocity: Vector3) # [I+M] TetherService; &"fired", &"bounced" or &"retract"

# ─── Jamming (system-jamming.md §7) ─────────────────────────────────────────────
signal request_jammer_toggle(ship_id: int)                                        # [I] Commander → JammingService
signal ship_jam_level_changed(ship: Node, level: int)                             # [I+M owner] JammingService: the ship's jammed level
signal jammer_switched(ship: Node, on: bool, radius_m: float)                     # [I+M] JammingService: a jammer runs or stops (source bearing)

# ─── Ship interactions (system-ship_interactions.md §3) ─────────────────────────
signal request_interaction(group_id: int, sender_ids: Array, target_id: int, faction: String, interaction_id: StringName) # [I] Commander → InteractionService
signal interaction_offered(ship: Node, group_id: int, faction: String, interaction_id: StringName, terms: Dictionary, timeout_sec: float) # [I+M owner] InteractionService → InteractionPanel
signal interaction_resolved(ship: Node, group_id: int, interaction_id: StringName, result: StringName) # [I+M owner] InteractionService → Commander, InteractionPanel
signal request_answer_interaction(ship_id: int, choice_id: StringName)            # [I] RequestRouter (after the ownership check) → InteractionService
signal request_jettison(ship_id: int, goods: Dictionary)                          # [I] OutcomeJettison → TradeEncounters (system-cargo_demand.md §3)
signal request_fire_groups(ship_ids: Array, groups: Array)                        # [I] Commander → AIController: 1-based fire groups under attack orders

# ─── Crew and boarding (system-crew/system-crew_and_boarding.md §4) ────────────
signal crew_changed(ship: Node, sailors: int, marines: int)                       # [I+M owner] Ship (server, set_crew) → BoardingPanel
signal request_board(ship_id: int, sailors: int, marines: int)                    # [I] RequestRouter (after the checks), Commander → BoardingService
signal request_board_recall(ship_id: int)                                         # [I] RequestRouter (after the checks), Commander → BoardingService
signal boarding_started(ship: Node, target: Node, sailors: int, marines: int)     # [I+M] BoardingService → BoardingPanel, Commander
signal boarding_round(ship: Node, target: Node, boarders: int, defenders: int)    # [I+M] BoardingService → BoardingPanel
signal boarding_ended(ship: Node, target: Node, result: StringName)               # [I+M] BoardingService → BoardingPanel, Commander (results: crew spec §4)
signal request_boarding_outcome(ship_id: int, action: StringName)                 # [I] OutcomeBoarding (InteractionService) → BoardingService
signal ship_captured(ship: Node, by: Node, faction: String, owner_peer: int)      # [I+M] BoardingService → Commander, Ship replicas
signal match_state_changed(info: Dictionary)                                     # [I+M] MatchService (system-arena.md §8)
signal match_loadouts_changed(info: Dictionary)   # [I+M] MatchService: {peer, saved: {name: choice}, choice, dropped, reason}
signal match_score_changed(rows: Array)                                          # [I+M]
signal match_respawn_started(peer_id: int, delay_sec: float, killer: String)     # [I+M]
signal match_request(peer_id: int, what: StringName, args: Array)                             # [I] RequestRouter → MatchService
signal match_restart_requested(next: ArenaConfig)                                # [I] MatchService → ArenaWorld
signal command_lost(group_id: int, response: StringName)                           # [I] Commander: the command ship cannot command (system-pilots.md §7)
signal command_ship_spotted(viewer: Node, ship: Node, pilot_name: String, level: String) # [I+M owner] Commander: the viewer's scanner marks the command ship
signal pilot_requested(peer_id: int, station_key: String, pilot_id: int, ship_id: int, skill: StringName) # [I] RequestRouter → DockingService; answer economy_result kind &"pilot"
signal crew_requested(peer_id: int, station_key: String, ship_id: int, kind: StringName, delta: int) # [I] RequestRouter → DockingService; answer economy_result kind &"crew"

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
signal request_formation_destination(ship_id: int, destination: Vector3, facing: Vector3)  # [I] P5; FormationController (facing ZERO); WarpFormUp (travel heading)
signal navigation_order_completed(ship_id: int)                                   # [I] P5; heard by the server fleet layer
signal request_group_move(group_id: int, ship_ids: Array, offsets: Array, speed: float, cruise: bool)  # [I] F4; server GroupMove after request_tactical_move (ship_ids[0] = leader; cruise = auto cruise for a long path) → AIPilot
signal group_path_changed(ship: Node, path: Array)                               # [I+M owner] F4; group leader's remaining waypoints, empty = order ended

# ─── Cruise (system-cruise.md, S7) ────────────────────────────────────────────
signal request_cruise(ship_id: int, destination: Vector3)                        # [I] RequestRouter (after the checks) → AIPilot, DockingService, AIController
signal request_cruise_interrupt(ship_id: int, reason: StringName)               # [I] interrupt hook → AIPilot; no emitter by default (system-sites.md §12 point 2)
signal request_escort_cruise(ship_id: int, active: bool)                          # [I] FormationController (leader cruise state, each tick) → escort AIPilot (set_cruise)
signal request_manual_cruise(ship_id: int, on: bool)                              # [I] RequestRouter (after the checks) → AIPilot (manual cruise, system-cruise.md)
signal cruise_changed(ship: Node, active: bool)                                  # [I+M owner] AIPilot; cruise on / off
signal cruise_spool_changed(ship: Node, seconds_left: int)   # [I+M owner] AIPilot; seconds left of the manual cruise countdown, 0 = off
signal asteroid_spawned(asteroid: Node)                                   # [I] AsteroidField: a rock body made on demand; SnapshotServer sends client_spawn to remote peers
signal field_changed(site_key: String, population: int, gone_cells: PackedInt32Array)   # [I+M] AsteroidField: repopulation count and destroyed rocks; the replica field applies
signal hollow_gate_changed(station_key: String, gate: int, state: StringName)         # [I+M] HollowGate (server): shut / open / destroyed; the replica gate applies
signal ore_mined(ship: Node, body: Node, good: StringName, units_left: int)        # [I+M] DamageResolver: one ore unit went into the hold of `ship`; units_left of the body (PlayerState keeps replica bodies up to date)
signal mining_hold_full(ship: Node)                                               # [I+M owner] DamageResolver: a mining beam hits ore and the hold has no room; at most once per second -> PilotHUD
signal mining_too_hard(ship: Node, hardness: int)                                 # [I+M owner] DamageResolver: `mine_tier` of the beam is below the hardness of the rock (the needed tier); at most once per second -> PilotHUD
signal work_order_changed(ship: Node, status: StringName, units: int)            # [I+M owner] MiningOrders: mining, transport, unload, unloaded, done, hold_full, no_ore, no_refinery, lost (system-mining.md §6) -> PilotHUD toast
signal request_gate_pass(ship_id: int, points: Array)                            # [I] Step 7; RequestRouter (after the gate checks) → AIPilot: auto fly-through, [approach, exit] (system-sites_gate.md §6)

# ─── Warp drive ────────────────────────────────────────────────────────────────
signal warp_state_changed(ship: Node, old_state: String, new_state: String)       # [I+M]
signal warp_interrupted(ship: Node, reason: String)                               # [I+M]
signal warp_charge_started(ship: Node, charge_time: float, jump: bool)            # [I+M] Q5
signal warp_forming_changed(ship: Node, forming: bool)                           # [I+M] pre-merge; forming up before a warp

# ─── Location ──────────────────────────────────────────────────────────────────
signal location_boundary_warning(ship: Node, distance_outside: float)             # [I+M owner]
signal location_last_player_left(location_id: StringName)                        # [I] LocationManager (sleep) → SiteStateStore.watch consumers (server)

# ─── Station / docking (system-docking.md §8.2) ────────────────────────────────
signal dock_requested(peer_id: int, ship_ids: Array, station_key: String)         # [I] RequestRouter → DockingService
signal undock_requested(peer_id: int, ship_ids: Array)                            # [I] RequestRouter → DockingService
signal market_requested(peer_id: int, station_key: String)                        # [I] RequestRouter → DockingService
signal trade_requested(peer_id: int, station_key: String, good: StringName, units: int, side: StringName) # [I] RequestRouter → DockingService
signal repair_requested(peer_id: int, station_key: String, ship_ids: Array)       # [I] RequestRouter → DockingService
signal outfit_requested(peer_id: int, station_key: String, request: StringName, args: Array) # [I] RequestRouter → DockingService
signal repair_quote_requested(peer_id: int, station_key: String)                  # [I] RequestRouter → DockingService
signal refine_requested(peer_id: int, station_key: String, source: int, ore: StringName, units: int) # [I] RequestRouter → DockingService
signal ship_purchase_requested(peer_id: int, station_key: String, class_id: String) # [I] RequestRouter → DockingService
signal contract_requested(peer_id: int, station_key: String, contract_id: String) # [I] RequestRouter → DockingService
signal station_economy_changed(station_key: String, role: StringName, lines: Array) # [I] Station → EconomyService (server)
signal request_dock_goal(ship_id: int, goal: Dictionary)                          # [I] DockingService → AIPilot ({} = no goal)
signal request_work_goal(ship_id: int, goal: Dictionary)                          # [I] MiningOrders → AIPilot, AIController, DockingService: {point, aim}; {} = no goal
signal station_goods_changed(peer_id: int, station_key: String)                   # [I] MiningOrders (unload) → DockingService: resend the docked info
signal peer_ships_removed(peer_id: int)                                           # [I] Session (end of disconnect grace) → DockingService

# ─── Discovery (system-sites.md §6, S4) ────────────────────────────────────────
signal site_discovered(peer_id: int, location_id: StringName, site_key: String, discover_xp: int) # [I] DiscoveryService (server); no listener yet
signal loadout_changed(ship: Node, slot_id: String, item_id: String)              # [I+M owner]


## The bus of the instance that holds `context`. With no instance root above it,
## the current scene is the instance (single-scene test scenes): its services are
## installed on first use.
static func of(context: Node) -> LocationEventBus:
	var n: Node = context
	while n != null:
		if n.has_meta(META):
			return n.get_meta(META)
		n = n.get_parent()
	var root: Node = context.get_tree().current_scene if context.is_inside_tree() else null
	if root == null:
		push_error("LocationEventBus.of(): no instance root for %s" % context)
		return null
	if root.has_meta(META):
		return root.get_meta(META)   # context lives outside the instance (autoloads)
	return LocationInstance.install_services(root, EntityRegistry.of(root), 0.0)


func _ready() -> void:
	# Server systems outside instances (Session, RequestRouter, SnapshotServer) connect
	# here (system-netcode.md §3.1). G→I request routing moved to RequestRouter (P5).
	get_node("/root/GameEventBus").instance_bus_ready.emit(self)
