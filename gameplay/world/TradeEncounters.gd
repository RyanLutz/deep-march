extends Node
class_name TradeEncounters

## Server, one per location instance (system-trade.md §6, §7): pirates come for valuable cargo,
## destroyed player ships drop cargo, player ships pick drops up, patrols scan for illegal goods.
## Also the cargo jettison of an interaction outcome (system-cargo_demand.md §3) and loot pickup by looting groups.
## Moves no ship: pirates are spawned once and fly themselves.

var _bus: LocationEventBus
var _cfg: EconomyConfig
var _factory: ShipFactory
var _scan_t: Dictionary = {}       # net_id -> seconds a patrol has been in range
var _cooldown: Dictionary = {}     # "<what>/<net_id>" -> msec when allowed again
var _check_left := 0.0
var _step := 0.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	_cfg = ContentRegistry.get_economy_config()
	_bus = LocationEventBus.of(self)
	_bus.ship_destroyed.connect(_on_ship_destroyed)
	_bus.request_jettison.connect(_on_jettison)
	_factory = ShipFactory.new()
	add_child(_factory)
	rng.randomize()
	_check_left = _cfg.ambush_check_s


func _physics_process(delta: float) -> void:
	_step += delta
	if _step < 0.25:
		return
	var dt := _step
	_step = 0.0
	for looter: Node in get_tree().get_nodes_in_group("looters"):
		if looter.get_parent() == get_parent() and not looter.is_queued_for_deletion():
			_pick_up(looter as Ship)
	var ships := _player_ships()
	if ships.is_empty():
		return
	for ship: Ship in ships:
		_pick_up(ship)
		_scan(ship, dt)
	_check_left -= dt
	if _check_left > 0.0:
		return
	_check_left = _cfg.ambush_check_s
	for ship: Ship in ships:
		var value := cargo_value(ship.cargo)
		if value >= _cfg.ambush_min_value and _ready_for("ambush", ship) \
				and rng.randf() < _cfg.ambush_chance * danger() * minf(float(value) / _cfg.ambush_ref_value, 2.0):
			ambush(ship)


## Ships of this instance that a player owns.
func _player_ships() -> Array:
	return get_tree().get_nodes_in_group("ships").filter(_is_player_ship)


func _is_player_ship(n: Node) -> bool:
	if not n is Ship or n.get_parent() != get_parent() or n.is_queued_for_deletion():
		return false
	return Session.record_of_ship((n as Ship).net_id) != null


static func cargo_value(cargo: Dictionary) -> int:
	var total := 0
	for key: String in cargo:
		var good := ContentRegistry.get_good(StringName(Cargo.good_of(key)))
		total += int(cargo[key]) * (good.base_price if good != null else Fit.price(key))
	return total


## 0.1 .. 1: pirate space is 1, else the emptier the system the higher.
func danger() -> float:
	var inst := get_parent() as LocationInstance
	if inst == null or inst.definition == null:
		return 0.5
	if SiteGenerator.is_hideout(inst.definition):
		return 1.0
	var system := String(LocationDirectory.system_of(inst.definition.id))
	return clampf(1.0 - SiteGenerator.population_density(system, StarField.get_galaxy_seed()), 0.1, 1.0)


## Pirates arrive around the ship: one, plus one per `ambush_value_per_extra` of cargo.
func ambush(ship: Ship) -> Array:
	var n := clampi(1 + cargo_value(ship.cargo) / _cfg.ambush_value_per_extra, 1, _cfg.ambush_max_ships)
	var out: Array = []
	var start := rng.randf() * TAU
	for i in n:
		var a := start + i * 0.4
		var pirate := _factory.spawn_ship(_cfg.ambush_ship_class, _cfg.ambush_variant,
				ship.global_position + Vector3(cos(a), 0.0, sin(a)) * _cfg.ambush_distance, _cfg.ambush_faction,
				false, ShipFactory.NPC_DRAW, "default", get_parent()) as Ship
		if pirate != null:
			pirate.add_to_group("enemies")
			out.append(pirate)
	if not out.is_empty():
		_wait("ambush", ship, _cfg.ambush_cooldown_s)
		_notice(ship, "PIRATES  %d SHIPS AFTER YOUR CARGO" % out.size())
	return out


# ─── Drops and pickup ────────────────────────────────────────────────────────

func _on_ship_destroyed(ship: Node, pos: Vector3, _faction: String, _damage_type: String) -> void:
	# owner_peer, not the record: Session drops the ownership on this same signal first.
	if not ship is Ship or String(ship.get_meta(&"death_cause", "")) == "lost" or (ship as Ship).owner_peer == 0:
		return
	var drops: Array = []
	for key: String in (ship as Ship).cargo:
		var units := ceili(int(ship.cargo[key]) * _cfg.drop_share)
		if units > 0 and drops.size() < _cfg.drop_max_bodies:
			drops.append({"good": key, "units": units})
	if not drops.is_empty():
		_drop.call_deferred(pos, drops)   # ship_destroyed can come from a physics callback


func _drop(pos: Vector3, drops: Array, by: int = 0) -> void:
	var fd: FlotsamDefinition = ContentRegistry.flotsam.get("cargo_drop")
	if fd == null:
		return
	for i in drops.size():
		var look := LocationSpawner._flotsam_look(fd, rng)
		look["loot"] = drops[i]
		if by != 0:
			look["dropped_by"] = by
		var at := pos + Vector3(cos(i * 2.4), 0.0, sin(i * 2.4)) * 8.0 * i
		var body := LocationSpawner.spawn_asteroid(get_parent(), at, "medium",
				ResourceLoader.load("res://data/world_config.tres"), 0, look, rng.randf() * TAU)
		_bus.asteroid_spawned.emit(body)


## A player ship close to a drop takes what fits.
func _pick_up(ship: Ship) -> void:
	for body in get_parent().get_children():
		if not body is SiteBody or body.is_queued_for_deletion():
			continue
		var loot: Dictionary = (body as SiteBody).look.get("loot", {})
		if not loot.has("good") or ship.global_position.distance_to((body as Node3D).global_position) > _cfg.pickup_range \
				or int((body as SiteBody).look.get("dropped_by", 0)) == ship.net_id:
			continue
		var key := String(loot["good"])
		var good := ContentRegistry.get_good(StringName(Cargo.good_of(key)))
		var each: float = good.volume if good != null else Fit.volume(key)
		var room := ship.cargo_volume - Cargo.volume(ship.cargo, ContentRegistry.goods)
		var take := mini(int(loot["units"]), int(floor(room / maxf(each, 0.001) + 0.001)))
		if take <= 0:
			continue
		var cargo := ship.cargo.duplicate()
		cargo[key] = int(cargo.get(key, 0)) + take
		ship.set_cargo(cargo)
		loot["units"] = int(loot["units"]) - take
		if int(loot["units"]) <= 0:
			body.queue_free()   # ponytail: remote clients keep the model until they leave the location
		_send_cargo(ship)
		_notice(ship, "PICKED UP %d %s" % [take, (good.display_name if good != null else Fit.item_name(key)).to_upper()])


# ─── Cargo demand: jettison (system-cargo_demand.md §3) ─────────────────────

## Cargo value a group can ask of a ship: its hold, else a set value for a trade ship with a cargo drop.
static func ship_cargo_value(ship: Ship) -> int:
	var v := cargo_value(ship.cargo)
	if v <= 0 and ship.has_meta(&"cargo_drop"):
		v = ContentRegistry.get_economy_config().demand_ai_cargo_value
	return v


## The goods leave the hold as flotsam behind the ship (an AI trade ship with no hold: its cargo drop).
## Request from OutcomeJettison (InteractionService); the outcome checked the units.
func _on_jettison(ship_id: int, goods: Dictionary) -> void:
	var ship := _bus.registry.get_entity(ship_id) as Ship
	if ship == null:
		return
	if goods.is_empty():
		if ship.has_meta(&"cargo_drop"):
			LocationSpawner._drop_cargo(ship, ship.global_position, ship.faction, "", get_parent())
		return
	var cargo := ship.cargo.duplicate()
	var drops: Array = []
	for key: String in goods:
		var units := mini(int(goods[key]), int(cargo.get(key, 0)))
		if units <= 0:
			continue
		cargo[key] = int(cargo[key]) - units
		if cargo[key] <= 0:
			cargo.erase(key)
		drops.append({"good": key, "units": units})
	ship.set_cargo(cargo)
	_send_cargo(ship)
	_drop(ship.global_position + ship.global_transform.basis.z * _cfg.jettison_offset_m, drops, ship_id)


# ─── Patrol scan ─────────────────────────────────────────────────────────────

## Units of illegal goods a ship carries, minus what hidden holds cover.
static func found_by_scan(cargo: Dictionary, hidden: float) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = cargo.keys()
	keys.sort()
	for key: String in keys:
		var good := ContentRegistry.get_good(StringName(Cargo.good_of(key)))
		if good == null or not good.illegal:
			continue
		var covered := mini(int(cargo[key]), int(floor(hidden / maxf(good.volume, 0.001) + 0.001)))
		hidden -= covered * good.volume
		if int(cargo[key]) - covered > 0:
			out[key] = int(cargo[key]) - covered
	return out


func _hidden_volume(ship: Ship) -> float:
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	var total := 0.0
	if rec != null and rec.controlled_id == ship.net_id:
		for id: String in (rec.loadout.get("modules", {}) as Dictionary).values():
			var module: ModuleDefinition = ContentRegistry.modules.get(id)
			if module != null:
				total += float(module.stats.get("smuggle_volume", 0.0))
	return total


func _patrol_near(ship: Ship) -> bool:
	for other in get_tree().get_nodes_in_group("ships"):
		if other.get_parent() == get_parent() and other.get_meta(&"traffic_type", "") == "military" \
				and (other as Node3D).global_position.distance_to(ship.global_position) <= _cfg.scan_range:
			return true
	return false


func _scan(ship: Ship, dt: float) -> void:
	if ship.cargo.is_empty() or not _ready_for("scan", ship) or not _patrol_near(ship):
		_scan_t.erase(ship.net_id)
		return
	if not _scan_t.has(ship.net_id):
		_notice(ship, "PATROL IS SCANNING YOU")
	_scan_t[ship.net_id] = float(_scan_t.get(ship.net_id, 0.0)) + dt
	if _scan_t[ship.net_id] < _cfg.scan_seconds:
		return
	_scan_t.erase(ship.net_id)
	_wait("scan", ship, _cfg.scan_cooldown_s)
	seize(ship)


## Takes the illegal goods a scan finds and fines half their value (as far as the wallet goes).
func seize(ship: Ship) -> void:
	var found := found_by_scan(ship.cargo, _hidden_volume(ship))
	if found.is_empty():
		_notice(ship, "SCAN CLEAR")
		return
	var cargo := ship.cargo.duplicate()
	var value := 0
	for key: String in found:
		value += int(found[key]) * ContentRegistry.get_good(StringName(Cargo.good_of(key))).base_price
		cargo[key] = int(cargo[key]) - int(found[key])
		if cargo[key] <= 0:
			cargo.erase(key)
	ship.set_cargo(cargo)
	var account := EconomyService.account_of(Session.record_of_ship(ship.net_id).peer_id)
	var fine := mini(roundi(value * _cfg.smuggle_fine_rate), Session.economy.balance(account))
	Session.economy.debit(account, fine, &"fine")
	_send_cargo(ship)
	_notice(ship, "CONTRABAND SEIZED  FINE %d CR" % fine)


# ─── Helpers ─────────────────────────────────────────────────────────────────

func _ready_for(what: String, ship: Ship) -> bool:
	return Time.get_ticks_msec() >= int(_cooldown.get("%s/%d" % [what, ship.net_id], 0))


func _wait(what: String, ship: Ship, seconds: float) -> void:
	_cooldown["%s/%d" % [what, ship.net_id]] = Time.get_ticks_msec() + int(seconds * 1000.0)


func _send_cargo(ship: Ship) -> void:
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	if rec != null and rec.controlled_id == ship.net_id:
		Session.economy.send_cargo(rec.peer_id, ship.net_id, ship.cargo, ship.cargo_volume)


func _notice(ship: Ship, text: String) -> void:
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	if rec != null:
		Session.to_peer(rec.peer_id, Session.client_emit, [&"trade_notice", [text]], true, 48)
