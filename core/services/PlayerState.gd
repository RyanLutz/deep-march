extends Node

## Local player view (client, system-netcode.md §3.1). Holds the game mode (the one
## mode owner, audit N-13) and the controlled ship, resolved from the net_id the
## server sends. Identity and loadout live in the server PlayerRecord (Session).
## Camera, input and UI listen to player_ship_changed.

# ─── Controlled ship (resolved in the shown instance) ────────────────────────
var active_ship: RigidBody3D = null

# ─── Game mode (client; the one owner — audit N-13) ──────────────────────────
## "pilot" | "tactical" | "galaxy_map". Only this node emits game_mode_changed.
## InputManager, GameCamera, ModeSwitch and the HUDs listen only.
var game_mode: String = "pilot"

var _event_bus: Node
## net_id the server named; on a remote client the replica may arrive later (P6).
var _want_id: int = 0
## During a warp cinematic Tactical is locked; the maps stay open (Q4). A cinematic that
## left Tactical returns to it at its end (pre-merge fix: the player keeps their view).
var _cinematic: bool = false
## Station key while the controlled ship is stored (system-docking.md §9.3). Set from the owner event.
var docked_at: String = ""
var _cinematic_left_tactical: bool = false
## The map window is open (system_map_toggled, any tab): it holds the keys (system-galaxy_map.md §4.1).
var _map_open: bool = false
## Server-sent discovery state (system-sites.md §6): visited location ids (String) and the
## visible site keys of the shown location. The server owns both (PlayerRecord).
var visited_locations: Dictionary = {}   # String location id → true
var visible_sites: Dictionary = {}       # site key → true
## Server-sent ancient gate codes (system-sites_gate.md §4, S9): code → true.
var known_gate_codes: Dictionary = {}
## The ancient gate code chosen for the next jump (server tells: client_set_gate_choice).
var gate_choice: String = ""
## Server-sent woken ancient gates (system id → true) (system-sites_ancient_gate.md §6.3).
var woken_gates: Dictionary = {}
## True while the galaxy map shows the gate menu (set by SystemMap, read by GalaxyMapUI).
var gate_menu: bool = false
## Server-sent found common gates (system id → true) (system-sites_gate.md §3).
var found_gates: Dictionary = {}
## Server-sent scan state (system-discovery.md Build 10): location pips (String id → true) and
## hidden flotsam found by a scan in the shown instance (net id → true).
var location_pips: Dictionary = {}
var scanned_objects: Dictionary = {}
## Positions of the scans in this location: they mark ore bodies (SiteBody.is_scanned, system-mining.md §4.6).
var ore_scans: Array = []
## Jamming (system-jamming.md §7): the own ship's jammed level and the running jammers of the shown
## location (ship → radius). Client HUD only.
var jam_level: int = 0
var jammers: Dictionary = {}
var _decoys: Array = []      # world points of the decoy pips
var _decoy_at := -1.0e9      # msec of the last decoy roll
const _JAM_CFG: JammingConfig = preload("res://data/jamming_config.tres")

func _ready() -> void:
	_event_bus = GameEventBus
	_event_bus.ship_spawned.connect(func(ship: Node) -> void:
		if _want_id != 0 and ship != active_ship and EntityRegistry.id_of(ship) == _want_id:
			client_set_controlled(_want_id))
	_event_bus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if not info.get("controlled", false):
			return
		docked_at = String(info.get("station_key", "")) if state == &"docked" else ""
		if docked_at != "" and game_mode == "tactical":
			request_mode("pilot"))   # station view (system-docking.md §12.3): no Tactical while docked
	_event_bus.site_discovered.connect(func(_peer: int, _loc: StringName, key: String, _xp: int) -> void:
		visible_sites[key] = true)
	_event_bus.system_map_toggled.connect(func(open: bool) -> void: _map_open = open)
	_event_bus.ship_jam_level_changed.connect(func(ship: Node, level: int) -> void:
		if ship == active_ship:
			jam_level = level)
	_event_bus.jammer_switched.connect(func(ship: Node, on: bool, radius_m: float) -> void:
		if on:
			jammers[ship] = radius_m
		else:
			jammers.erase(ship))
	_event_bus.player_ship_changed.connect(func(_s: Node) -> void:
		jam_level = 0
		jammers.clear())
	_event_bus.ore_mined.connect(func(_ship: Node, body: Node, _good: StringName, left: int) -> void:
		if body is SiteBody and (body as SiteBody).is_replica():
			(body as SiteBody).look["units"] = left)
	_event_bus.cinematic_active_changed.connect(func(active: bool) -> void:
		_cinematic = active
		if active and game_mode == "tactical":
			_cinematic_left_tactical = true
			request_mode("pilot")
		elif not active and _cinematic_left_tactical:
			_cinematic_left_tactical = false
			if game_mode == "pilot":
				request_mode("tactical"))


## Tab toggles Pilot ↔ Tactical, not while the map window is open (it holds the keys;
## SystemMap owns the map keys and the galaxy_map mode requests). Client-side UI input (core_spec rule 13).
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mode") and not _map_open and game_mode != "galaxy_map":
		request_mode("tactical" if game_mode == "pilot" else "pilot")


## Change the game mode. Other systems call this instead of emitting
## game_mode_changed themselves.
func request_mode(mode: String) -> void:
	if mode == game_mode or (mode == "tactical" and (_cinematic or docked_at != "")):
		return
	var old_mode := game_mode
	game_mode = mode
	print("[PlayerState] Mode: %s → %s" % [old_mode, mode])
	if _event_bus:
		PerformanceMonitor.begin("FleetCommand.mode_switch")
		_event_bus.game_mode_changed.emit(old_mode, mode)
		PerformanceMonitor.end("FleetCommand.mode_switch")


# ─── Server → client ─────────────────────────────────────────────────────────

## The server names the controlled ship (0 = none).
func client_set_controlled(net_id: int) -> void:
	_want_id = net_id
	var ship := EntityRegistry.of(self).get_entity(net_id) as RigidBody3D if net_id != 0 else null
	if ship != null and not ship.is_inside_tree():
		ship = null   # replica not in the tree yet: ship_spawned resolves it
	if ship == active_ship:
		return
	if ship == null:
		clear_active_ship()
	else:
		set_active_ship(ship)


# ─── Jamming view (system-jamming.md §7) ─────────────────────────────────────

## True when the HUD must draw `ship` as an unknown pip: the own ship is jammed and `ship` (not own)
## is inside the radius of a running jammer.
func jam_masked(ship: Node3D) -> bool:
	if jam_level < 1 or ship == active_ship or ship.is_in_group("player_fleet"):
		return false
	for j in jammers.keys():
		if is_instance_valid(j) and (j as Node3D).global_position.distance_to(ship.global_position) <= float(jammers[j]):
			return true
	return false


## Decoy pips (world points) while the own ship is jammed: decoy_count per running jammer inside
## its radius, rolled again every decoy_shift_sec.
func jam_decoys() -> Array:
	if jam_level < 1:
		return []
	var now := Time.get_ticks_msec()
	if now - _decoy_at >= _JAM_CFG.decoy_shift_sec * 1000.0:
		_decoy_at = now
		_decoys.clear()
		for j in jammers.keys():
			if not is_instance_valid(j):
				continue
			for i in _JAM_CFG.decoy_count:
				var a := randf() * TAU
				_decoys.append((j as Node3D).global_position + Vector3(cos(a), 0.0, sin(a)) * sqrt(randf()) * float(jammers[j]))
	return _decoys


## Running jammers whose source the own ship can see as a bearing: [Node3D, ...].
func jam_sources() -> Array:
	var own := active_ship
	if own == null:
		return []
	return jammers.keys().filter(func(j: Variant) -> bool:
		return is_instance_valid(j) and j != own and not (j as Node).is_in_group("player_fleet") \
			and (j as Node3D).global_position.distance_to(own.global_position) <= _JAM_CFG.source_factor * float(jammers[j]))


# ─── Ship reference ──────────────────────────────────────────────────────────

func set_active_ship(ship: RigidBody3D) -> void:
	active_ship = ship
	# A destroyed or lost ship must not stay referenced after it is freed.
	if ship:
		ship.tree_exiting.connect(func() -> void:
			if active_ship == ship:
				clear_active_ship(), CONNECT_ONE_SHOT)
	if _event_bus:
		_event_bus.player_ship_changed.emit(ship)
	print("[PlayerState] Active ship set: %s" % (ship.display_name if ship else "null"))


## The system map shows a location only when it is the arrival or visited (system-discovery.md).
## Gates (S9): a jump gate location is public; an ancient gate location shows once its code is known.
func knows_location(d: LocationDefinition) -> bool:
	if d.is_arrival or visited_locations.has(String(d.id)):
		return true
	var sd := ContentRegistry.systems.get(String(d.system_id)) as SystemData
	if SiteGenerator.manual_start and sd != null and sd.test_only:
		return true   # --start (manual testing): a test system lists every location
	var k: LocationKind = ContentRegistry.get_location_kind(d.kind)
	if k != null and k.always_known:
		return true
	if k == null or k.galaxy_pass == "none":
		return false
	return k.galaxy_pass == "jump_gate" \
		or known_gate_codes.has(GateNetwork.code_of(d.system_id, StarField.get_galaxy_seed()))


## A pip (long scan): a position on the system map with no name or kind, until entered.
func is_pip(d: LocationDefinition) -> bool:
	return location_pips.has(String(d.id)) and not knows_location(d)


## A site the player may see; "" (a station from a spawn table, not a site) is always known.
func knows_site(key: String) -> bool:
	return key == "" or visible_sites.has(key)


## Server → client on each location entry (system-sites.md §6), before client_enter.
func client_set_discovery(visited: Array, sites: Array, pips: Array = []) -> void:
	scanned_objects.clear()   # net ids of the instance left
	ore_scans = []
	_set_keys(location_pips, pips)
	visited_locations.clear()
	for id in visited:
		visited_locations[String(id)] = true
	visible_sites.clear()
	for k in sites:
		visible_sites[String(k)] = true


## Server → client after a scan or a share (system-discovery.md Build 10).
func client_set_scan(pips: Array, objects: Array, scans: Array = []) -> void:
	ore_scans = scans.duplicate()
	_set_keys(location_pips, pips)
	scanned_objects.clear()
	for id in objects:
		scanned_objects[int(id)] = true


static func _set_keys(d: Dictionary, keys: Array) -> void:
	d.clear()
	for k in keys:
		d[String(k)] = true


## Server → client: every ancient gate code the player knows, the found common gates
## (on entry, when one is found).
func client_set_gate_codes(codes: Array, gates: Array = [], woken: Array = []) -> void:
	woken_gates.clear()
	for w in woken:
		woken_gates[StringName(w)] = true
	known_gate_codes.clear()
	for c in codes:
		known_gate_codes[String(c)] = true
	found_gates.clear()
	for g in gates:
		found_gates[StringName(g)] = true


## Server → client: the chosen ancient gate code ("" = none).
func client_set_gate_choice(code: String) -> void:
	gate_choice = code


func get_active_ship() -> RigidBody3D:
	return active_ship if is_instance_valid(active_ship) else null


func clear_active_ship() -> void:
	active_ship = null
	if _event_bus:
		_event_bus.player_ship_changed.emit(null)
