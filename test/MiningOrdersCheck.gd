extends Node

## Mining orders (system-mining.md §6, M5): Mine, Ore transport, Unload at station, through the real request path.
## Headless, prints [MiningOrdersCheck] lines and RESULT PASS/FAIL. Runs also under PhysicsMotionCheck.
## Godot --headless --path . --fixed-fps 60 res://test/MiningOrdersCheck.tscn

const BEAM := "mining_beam-small"
const HP := "spine_full"

var _fail: int = 0
var _status: Array = []   # [ship id, status, units]
var _inst: LocationInstance
var _orders: MiningOrders
var _shuttle: Ship
var _atlas: Ship
var _station: Station


func _ready() -> void:
	Session.discovery.set_process(false)
	var rec := Session.local_record()
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_orders"
	def.spawn_tables.assign([])
	def.sites.assign([{"site_id": &"asteroid_field", "position": Vector3(5000, 0, 0), "heading_deg": 0.0, "owner": &"",
			"params": {"field": {"radius": 400.0, "density": 1.0}}}])
	_inst = LocationInstance.create(self, def, LocationDirectory.config())
	_inst.set_state(LocationInstance.State.ACTIVE)
	LocationSpawner.run(_inst, LocationSpawner.fields_of(def), RandomNumberGenerator.new(), null, 1000, 0)
	_station = _build_station()
	GameEventBus.work_order_changed.connect(func(s: Node, w: StringName, n: int) -> void: _status.append([(s as Ship).net_id, w, n]))
	get_tree().current_scene.set_meta(EntityRegistry.INSTANCE_META, _inst.registry)   # the shown instance, for the mirror

	var factory := ShipFactory.new()
	add_child(factory)
	_shuttle = factory.spawn_ship("civic_roadster", "civic_roadster_a", Vector3(5000, 0, 700), rec.faction, true,
			{"weapons": {HP: BEAM}, "fire_groups": {HP: [1]}}, "default", _inst) as Ship
	_shuttle.cargo_volume = 40.0   # the roadster has a turret for the beam, but a small hold
	_atlas = factory.spawn_ship("civic_atlas", "civic_atlas_a", Vector3(4400, 0, 1100), rec.faction, false, {}, "fleet_default", _inst) as Ship
	_atlas.owner_peer = rec.peer_id
	_atlas.add_to_group("player_fleet")
	await _sec(1.0)
	_orders = _inst.get_node("MiningOrders") as MiningOrders
	Session.discovery.scan(rec)
	_expect(rec.owns(_shuttle.net_id) and rec.owns(_atlas.net_id) and rec.controlled_id == _shuttle.net_id, "both ships are own")

	# An idle hauler holds its place.
	var idle := _atlas.global_position
	await _sec(5.0)
	_expect(_atlas.global_position.distance_to(idle) < 5.0, "the idle Atlas holds its place (%.1f m)" % _atlas.global_position.distance_to(idle))

	# Mine: only ships with a beam.
	var rock := _rock()
	var fired: Array = []
	_inst.bus.weapon_fired.connect(func(s: Node, w: String, _p: Vector3) -> void: fired.append([s, w]))
	GameEventBus.request_tactical_mine.emit([_shuttle.net_id, _atlas.net_id], rock.net_id, "replace")
	_expect(_orders.job_of(_atlas.net_id).is_empty() and not _orders.job_of(_shuttle.net_id).is_empty(), "a ship without a beam gets no Mine order")
	var before := rock.units_left()
	var type := String(rock.look["ore_type"])
	var ok := await _until(func() -> bool: return _ore(_shuttle) >= mini(2, before), 90.0)
	_expect(ok, "the shuttle flies to the rock and mines it: %s" % [_shuttle.cargo])
	_expect(fired.all(func(f: Array) -> bool: return f[1] == BEAM) and _shuttle.input_fire == [false, false, false],
			"only the mining beam fires (%s)" % [fired.map(func(f: Array) -> String: return f[1])])
	ok = await _until(func() -> bool: return _ore(_shuttle) >= before + 1, 150.0)
	_expect(ok and _shuttle.cargo.keys().all(func(g: String) -> bool: return g.begins_with(type)),
			"mined out, then the next rock of the same type: %s" % [_shuttle.cargo])

	# Ore transport: takes the ore, unloads without a berth, returns, and again.
	_atlas.cargo_volume = 6.0   # test: a small hold makes the trips short
	GameEventBus.request_tactical_transport.emit([_atlas.net_id], _atlas.net_id)
	_expect(_orders.job_of(_atlas.net_id).is_empty(), "a hauler cannot follow itself")
	GameEventBus.request_tactical_transport.emit([_atlas.net_id], _shuttle.net_id)
	ok = await _until(func() -> bool: return _stored() >= 6, 300.0)
	_expect(ok, "first load in station storage: %s" % [rec.goods_storage])
	_expect(_status.has([_atlas.net_id, &"unloaded", 6]), "the owner is told about the unload")
	_expect(_station.landing_berths().all(func(b: Dictionary) -> bool: return int(b["rank"]) < ContentRegistry.get_station_config().ship_size_order.find(&"frigate")),
			"the refinery has no frigate berth")
	ok = await _until(func() -> bool: return _stored() >= 12, 400.0)
	_expect(ok, "the role repeats: %d ore stored" % _stored())
	_expect(not _orders.job_of(_shuttle.net_id).is_empty(), "the miner still works %s" % [_status])

	# The miner waits with a full hold while a hauler serves it; without the hauler the order ends.
	_atlas.set_cargo({"metallic_ore_low": 6})   # full: it leaves for the station
	_status.clear()
	_shuttle.cargo_volume = float(maxi(1, _ore(_shuttle)))
	await _until(func() -> bool: return _ore(_shuttle) >= 1, 60.0)
	await _sec(2.0)
	_expect(_status.is_empty() or not _status.has([_shuttle.net_id, &"hold_full", 0]), "hauler on the way: the full miner waits %s" % [_status])
	_expect(not _orders.job_of(_shuttle.net_id).is_empty(), "the Mine order stays")
	GameEventBus.request_tactical_stop.emit([_atlas.net_id])
	_expect(_orders.job_of(_atlas.net_id).is_empty(), "Stop ends the role")
	ok = await _until(func() -> bool: return _status.has([_shuttle.net_id, &"hold_full", 0]), 30.0)
	_expect(ok and _orders.job_of(_shuttle.net_id).is_empty() and _ore(_shuttle) >= 1, "no hauler: a full hold ends the Mine order %s" % [_shuttle.cargo])

	# Unload trip of the hauler from the player's ship.
	_atlas.cargo_volume = 100.0
	var had := _stored()
	var load := _ore(_shuttle) + _ore(_atlas)
	GameEventBus.request_tactical_unload.emit([_atlas.net_id], "s#1")
	ok = await _until(func() -> bool: return _status.has([_atlas.net_id, &"done", 0]), 400.0)
	_expect(ok and _stored() == had + load and _ore(_shuttle) == 0, "one trip: %d + %d = %d" % [had, load, _stored()])
	_expect(_atlas.global_position.distance_to(_shuttle.global_position) < 300.0, "the hauler returns (%.0f m)" % _atlas.global_position.distance_to(_shuttle.global_position))
	await _sec(3.0)
	_status.clear()
	GameEventBus.request_tactical_unload.emit([_atlas.net_id], "s#1")
	await _sec(0.2)
	_expect(_status.has([_atlas.net_id, &"no_ore", 0]), "nothing to unload: refused %s" % [_status])

	# A move order replaces the role; a location without a refinery refuses it.
	GameEventBus.request_tactical_transport.emit([_atlas.net_id], _shuttle.net_id)
	GameEventBus.request_tactical_move.emit([_atlas.net_id], _atlas.global_position + Vector3(0, 0, 300), "replace")
	_expect(_orders.job_of(_atlas.net_id).is_empty() and (_atlas.get_node("AIPilot") as AIPilot).has_tactical_order(), "a move order replaces the role")

	# Location sleep: an instance with a ship of a connected player is not freed.
	_expect(LocationManager._holds_player_ship(_inst), "an instance with the idle Atlas is kept")
	var other := LocationInstance.create(self, _inst.definition, LocationDirectory.config())
	_expect(not LocationManager._holds_player_ship(other), "an instance without a player ship is freed")
	other.queue_free()

	_station.free()
	_status.clear()
	GameEventBus.request_tactical_transport.emit([_atlas.net_id], _shuttle.net_id)
	_expect(_status == [[_atlas.net_id, &"no_refinery", 0]] and _orders.job_of(_atlas.net_id).is_empty(), "no refinery: refused")

	print("[MiningOrdersCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## An ordinary refinery station (role mining).
func _build_station() -> Station:
	var modules: Array[StationModuleDefinition] = []
	for m in ContentRegistry.station_modules.values():
		modules.append(m)
	var cfg := ContentRegistry.get_station_config()
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var st := Station.build(_inst, StationGenerator.generate_station(rng, ContentRegistry.station_roles[&"mining"], &"independent", cfg, modules)["definition"],
				Vector3(1500, 0, 0), "Station_0")
		if st.services(cfg.service_functions).has(&"ore_processing"):
			st.station_key = "s#1"
			return st
		st.free()
	return null


## A small rock of the most common ore type, so the retarget comes soon and the type does not run out.
func _rock() -> SiteBody:
	var list := _inst.registry.query(&"asteroid").filter(func(b: Node) -> bool: return b is SiteBody and (b as SiteBody).is_mineable() and (b as SiteBody).units_left() >= 2)
	var count: Dictionary = {}
	for b: SiteBody in list:
		count[b.look["ore_type"]] = int(count.get(b.look["ore_type"], 0)) + 1
	print("[MiningOrdersCheck] rocks: %s" % count)
	list.sort_custom(func(a: SiteBody, b: SiteBody) -> bool:
		var ca: int = count[a.look["ore_type"]]
		var cb: int = count[b.look["ore_type"]]
		return ca > cb if ca != cb else a.units_left() < b.units_left())
	return list[0]


func _ore(ship: Ship) -> int:
	var n := 0
	for v in Mining.ores(ship.cargo).values():
		n += int(v)
	return n


func _stored() -> int:
	var n := 0
	for v in Session.local_record().goods_storage.get("s#1", {}).values():
		n += int(v)
	return n


func _sec(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _until(cond: Callable, max_sec: float) -> bool:
	for i in int(max_sec * Engine.physics_ticks_per_second):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[MiningOrdersCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
