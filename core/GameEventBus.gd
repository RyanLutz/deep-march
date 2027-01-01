extends Node

## Global bus (core_spec.md §5.1): session, UI, mode, maps, local player, G→I
## requests, and the client mirror of the shown instance (InstanceRelay).
## Instance signals live on LocationEventBus. Block A of SIGNAL_CATALOG.md.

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
signal shield_depleted(ship: Node)                                                # [I+M]
signal hull_critical(ship: Node, percent: float)                                  # [I+M]
signal explosion_triggered(position: Vector3, radius: float, intensity: float)    # [I+M]
signal hazard_zone_changed(zone: Dictionary, active: bool)                        # [I+M] HazardZone zones of the shown instance -> HazardFeel
signal ship_damaged(victim: Node, attacker: Node, amount: float)                  # [I+M]
signal warp_state_changed(ship: Node, old_state: String, new_state: String)       # [I+M]
signal warp_interrupted(ship: Node, reason: String)                               # [I+M]
signal warp_charge_started(ship: Node, charge_time: float, jump: bool)            # [I+M] Q5
signal warp_forming_changed(ship: Node, forming: bool)                           # [I+M] pre-merge; forming up before a warp
signal group_path_changed(ship: Node, path: Array)                               # [I+M owner] F4; own group leader's path → ShipPips
signal loadout_changed(ship: Node, slot_id: String, item_id: String)              # [I+M owner]
signal location_boundary_warning(ship: Node, distance_outside: float)             # [I+M owner]

# ─── Hazard look (client) ───
signal hazard_dust_changed(weight: float, values: Dictionary)                      # [G] HazardFeel -> LocationBackdrop dust layers: shader values, blended from the layer's own by weight
signal mine_clicked(position: Vector3, params: Dictionary)                         # [G] Mine (client picture) -> HazardFeel: a flash within click range of the shown ship; params = the mine's `click` data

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
signal request_gate_jump(code: String)                                                  # [G→I] S9; use the gate of the shown location: "" = common gate: auto fly-through (dock key / map button), else a known ancient gate code (system-sites_gate.md §6)
signal request_cruise(site_key: String)                                                # [G→I] S7; the sender's controlled ship cruises to a known site (system-cruise.md)
signal request_cruise_toggle(on: bool)                                              # [G→I] manual cruise key; RequestRouter checks ship, dock, warp (system-cruise.md)
signal cruise_changed(ship: Node, active: bool)                                        # [I+M owner] S7; mirror of the instance signal
signal cruise_spool_changed(ship: Node, seconds_left: int)   # [I+M owner] mirror; PilotHUD shows the CRUISE countdown toast
signal field_changed(site_key: String, population: int, gone_cells: PackedInt32Array)   # [I+M] mirror; the replica AsteroidField draws the rocks that exist
signal hollow_gate_changed(station_key: String, gate: int, state: StringName)         # [I+M] mirror; the replica HollowGate follows the state
signal ore_mined(ship: Node, body: Node, good: StringName, units_left: int)        # [I+M] DamageResolver: one ore unit went into the hold of `ship`; units_left of the body (PlayerState keeps replica bodies up to date)
signal mining_hold_full(ship: Node)                                               # [I+M owner] DamageResolver: a mining beam hits ore and the hold has no room; at most once per second -> PilotHUD
signal mining_too_hard(ship: Node, hardness: int)                                 # [I+M owner] DamageResolver: `mine_tier` of the beam is below the hardness of the rock (the needed tier); at most once per second -> PilotHUD
signal work_order_changed(ship: Node, status: StringName, units: int)            # [I+M owner] MiningOrders: mining, transport, unload, unloaded, done, hold_full, no_ore, no_refinery, lost (system-mining.md §6) -> PilotHUD toast

# ─── Docking (system-docking.md §8) ────────────────────────────────────────────
signal request_dock(station_key: String)                                          # [G→I] controlled ship + escorts dock (autopilot)
signal request_undock(ship_ids: Array)                                            # [G→I] empty = the sender's controlled ship
signal station_overview_requested(view_rect: Rect2)                                # [G] client: StationScreen → GameCamera (system-docking.md §12.3)
signal station_window_toggled(open: bool)                                          # [G] client: StationScreen → GameCamera; no pan/zoom while open
signal dock_state_changed(ship_id: int, state: StringName, info: Dictionary)      # [G owner] server DockingService → owner of the ship
signal tether_attached(ship: Node, hardpoint_id: String, body: Node, anchor: Vector3, point: Vector3, source_id: String) # [mirror]
signal tether_ended(ship: Node, hardpoint_id: String, reason: StringName)         # [mirror]
signal tether_tension(ship: Node, hardpoint_id: String, ratio: float, length_m: float) # [mirror]
signal tether_hook(ship: Node, hardpoint_id: String, projectile_id: String, state: StringName, point: Vector3, velocity: Vector3) # [mirror]
signal system_state_changed(ship: Node, system: StringName, state: StringName)    # [mirror owner]
signal request_tractor_toggle(ship_id: int)                                       # [G→I] InputManager → RequestRouter
signal request_select_target(ship_id: int, target_id: int)                       # [G→I] InputManager → RequestRouter; target_id 0 = nearest the aim point
signal target_selected(ship: Node, body: Node)                                     # [mirror] owner only; body null = no target
signal request_tether_release(ship_id: int)                                       # [G→I] InputManager → RequestRouter
signal ship_jam_level_changed(ship: Node, level: int)                             # [mirror owner] system-jamming.md §7
signal jammer_switched(ship: Node, on: bool, radius_m: float)                     # [mirror]
signal interaction_offered(ship: Node, group_id: int, faction: String, interaction_id: StringName, terms: Dictionary, timeout_sec: float) # [mirror owner] system-ship_interactions.md §3
signal interaction_resolved(ship: Node, group_id: int, interaction_id: StringName, result: StringName) # [mirror owner]
signal request_answer_interaction(ship_id: int, choice_id: StringName)            # [G→I] InteractionPanel → RequestRouter
signal crew_changed(ship: Node, sailors: int, marines: int)                       # [mirror owner] system-crew_and_boarding.md §4
signal boarding_started(ship: Node, target: Node, sailors: int, marines: int)     # [mirror]
signal boarding_round(ship: Node, target: Node, boarders: int, defenders: int)    # [mirror]
signal boarding_ended(ship: Node, target: Node, result: StringName)               # [mirror]
signal ship_captured(ship: Node, by: Node, faction: String, owner_peer: int)      # [mirror] Ship replicas take the new side
signal request_board(ship_id: int, sailors: int, marines: int)                    # [G→I] BoardingPanel → RequestRouter
signal request_board_recall(ship_id: int)                                         # [G→I] BoardingPanel → RequestRouter
signal command_ship_spotted(viewer: Node, ship: Node, pilot_name: String, level: String) # [mirror owner] → ShipPips
signal request_pilot(station_key: String, pilot_id: int, ship_id: int, skill: StringName) # [G→I] CrewTab → RequestRouter (economy kind pilot)
signal request_crew(station_key: String, ship_id: int, kind: StringName, delta: int) # [G→I] CrewTab → RequestRouter (economy kind crew)
signal toast_requested(id: StringName, tone: StringName, text: String, held: bool) # [G] client UI → ToastStack
signal toast_cleared(id: StringName)                                              # [G] client UI → ToastStack
# ─── Economy (system-economy.md §9) ────────────────────────────────────────────
signal request_market(station_key: String)                                        # [G→I] docked player asks for the market rows
signal request_trade(station_key: String, good: StringName, units: int, side: StringName) # [G→I] side = &"buy" | &"sell"
signal request_repair(station_key: String, ship_ids: Array)                       # [G→I]
## place "" = read only; "module:<slot>" with a bool; "weapon:<hardpoint>" with an Array of groups 1..3.
signal request_ship_setting(place: String, value: Variant)                         # [G→I]
signal ship_setup_received(info: Dictionary)                                      # [G owner]
signal request_outfit_buy(station_key: String, item_id: String, n: int)           # [G→I] system-loadout.md §8
signal request_outfit_sell(station_key: String, source: int, item_id: String, n: int) # [G→I] source 0 = storage, else own docked ship
signal request_item_move(station_key: String, from: int, to: int, item_id: String, n: int) # [G→I] 0 = storage
signal request_fit(station_key: String, ship_id: int, place: String, item_id: String) # [G→I]
signal request_refine(station_key: String, source: int, ore: StringName, units: int) # [G→I] source 0 = storage, else own docked ship (system-mining.md §7)
signal request_buy_ship(station_key: String, class_id: String)                    # [G→I] system-mining.md §8
signal request_contract(station_key: String, contract_id: String)                # [G→I] system-trade.md §5
signal trade_board(station_key: String, offers: Array, accepted: Array, prices: Array) # [G owner]
signal trade_notice(text: String)                                                 # [G owner] pirates, pickups, scans
signal storage_changed(station_key: String, items: Dictionary)                    # [G owner] {item id: count}
signal request_repair_quote(station_key: String)                                  # [G→I] docked player asks which stored ships need repair
signal repair_quote(station_key: String, ships: Array)                            # [G owner] ships: {id, name, hull, hull_max, cost}
signal wallet_changed(balance: int)                                               # [G owner] server EconomyService → owner; on join and every change
signal market_snapshot(station_key: String, rows: Array, tick_in_sec: float)      # [G owner]
signal cargo_changed(ship_id: int, cargo: Dictionary, used: float, capacity: float) # [G owner]
signal economy_result(kind: StringName, ok: bool, reason: String, info: Dictionary) # [G owner]
# ─── Discovery (system-sites.md §6, S4) ────────────────────────────────────────
signal site_discovered(peer_id: int, location_id: StringName, site_key: String, discover_xp: int) # [G owner] server DiscoveryService → discovering peer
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
# ─── Arena match (system-arena.md §8) ───
signal match_state_changed(info: Dictionary)                                       # [mirror] MatchService: state, time_left, mode, winner, admin
signal match_loadouts_changed(info: Dictionary)                                   # [I+M] see LocationEventBus
signal match_score_changed(rows: Array)                                            # [mirror] rows: name, team, peer, kills, deaths, score
signal match_respawn_started(peer_id: int, delay_sec: float, killer: String)       # [mirror] a player pilot died
signal request_match_team(team: int)                                               # [G→I] ArenaHangar
signal request_match_spawn(choice: Dictionary)                                     # [G→I] ArenaHangar; {} = last choice
signal request_match_loadout_save(loadout_name: String, choice: Dictionary)        # [G→I]
signal request_match_loadout_delete(loadout_name: String)                          # [G→I]
signal request_match_rematch()                                                     # [G→I] ArenaUI → RequestRouter
signal request_match_start(setup: Dictionary)                                      # [G→I] ArenaSetup → RequestRouter
signal request_match_setup()                                                       # [G→I] ArenaUI → RequestRouter
signal request_match_preset_save(preset_name: String, setup: Dictionary)           # [G→I]
signal request_match_preset_delete(preset_name: String)                            # [G→I]

signal instance_bus_ready(bus: Node)                                              # [G server] each LocationEventBus
signal request_gate_choose(code: String)                                               # [G→I] Step 8; choose a known ancient gate code for the next jump; RequestRouter checks it is known, sets PlayerRecord.gate_choice (system-sites_ancient_gate.md §5)
signal request_gate_wake()                                                            # [G→I] ancient gate: wake it for this player (system-sites_ancient_gate.md §6.3); RequestRouter checks, sets PlayerRecord.woken_gates
signal gate_menu_requested()                                                          # [G] the dock key at a woken ancient gate: open the galaxy map in gate mode (SystemMap)
signal request_share_gate_code(code: String, to_peer: int)                             # [G→I] Step 8; send one known code to a player in the same location (system-sites_ancient_gate.md §5.2)
signal code_shared(from_peer: int, to_peer: int)                                       # [G client] Step 8; server → both players after a share; no code in it
signal request_scan()                                                                  # [G→I] Build 10; scan from the controlled ship; RequestRouter → DiscoveryService.start_scan (system-discovery.md)
signal scan_started(duration_sec: float)                                               # [G owner] Build 10; server → the scanning peer
signal scan_completed(site_count: int, pip_count: int)                                 # [G owner] Build 10; server → the scanning peer: new sites and pips
signal request_share_discovery(item: String, to_peer: int)                             # [G→I] Build 10; send one site key or location id to a player in the same location
signal discovery_shared(from_peer: int, to_peer: int, item: String)                    # [G client] Build 10; server → both players after a manual share
signal gate_jump_requested(peer_id: int, ship: Node, location_id: StringName)     # [G server] S9; RequestRouter (after the gate checks) → LocationManager
signal warp_requested(peer_id: int, ship: Node, location_id: StringName)          # [G server] RequestRouter → LocationManager
signal warp_retarget_requested(peer_id: int, location_id: StringName)             # [G server] Q4; RequestRouter → LocationManager

# ─── Debug ─────────────────────────────────────────────────────────────────────
signal debug_toggled(visible: bool)                                               # [G]
