extends Node

## Mining, playable (system-mining.md §12, M6): the normal new game with full mining gear.
## By hand: a Civic shuttle with a mining beam, an Atlas hauler, 50 000 credits, a refinery and an asteroid field
## in the start location. How to play: `_HELP`.
##   Godot --path . res://test/MiningLiveTest.tscn
## Automated whole loop: no gear, credits only; dock, buy and fit the beam, buy the Atlas, undock, mine by order,
## ore transport, dock, refine from storage, sell.
##   Godot --path . --fixed-fps 60 res://test/MiningLiveTest.tscn --resolution 1280x720 -- --auto [--shots <dir>]
## The same without the Atlas and with the credits of a normal new game (proof that Main.tscn reaches the loop):
##   Godot --headless --path . --fixed-fps 60 res://test/MiningLiveTest.tscn -- --auto --new-game

const _MAIN := preload("res://Main.tscn")
const BEAM := "mining_beam-small"
const HP := "spine_full"
const CREDITS := 50000
const _HELP := """[MiningLive] Hands-on mining test:
  - Fly to the asteroid field (local map: L). Aim at a rock and hold fire to mine it.
  - TAB: Tactical. Select your shuttle, right-click a rock: Mine order.
  - Right-click the Atlas > Ore transport > your ship. Or Unload at station for one trip.
  - Dock at the station: REFINE tab, then MARKET tab to sell the materials."""

var _auto := false
var _new_game := false
var _shots := ""
var _fail := 0
var _status: Array = []
var _dock := &""
var _results: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_auto = "--auto" in args
	_new_game = "--new-game" in args
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	var world := load("res://data/world_config.tres") as WorldConfig   # changed in memory only
	# the Civic shuttle takes no mining beam: this test starts in a roadster, which has a turret for it
	world.orchestrator["player_ship_class"] = "civic_roadster"
	world.orchestrator["player_ship_variant"] = "civic_roadster_a"
	if not _auto:
		world.orchestrator["player_starting_loadout"] = {"weapons": {HP: BEAM}, "fire_groups": {HP: [1]}}
		world.orchestrator["player_starting_escorts"] = [{"ai_profile": "fleet_default", "offset": [0.0, 150.0],
				"ship_class": "civic_atlas", "variant": "civic_atlas_a"}]
	set_meta(&"world", world)   # keeps the changed resource in the cache
	add_child(_MAIN.instantiate())
	GameEventBus.work_order_changed.connect(func(s: Node, w: StringName, n: int) -> void:
		_status.append([(s as Ship).net_id, w, n])
		print("[MiningLive] order: %s %s %d" % [(s as Ship).display_name, w, n]))
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false):
			_dock = state
			if info.has("reason"):
				print("[MiningLive] dock: %s %s" % [state, info["reason"]]))
	GameEventBus.economy_result.connect(func(kind: StringName, ok: bool, why: String, info: Dictionary) -> void:
		_results.append([kind, ok, why, info]))
	_run()


func _run() -> void:
	await _until(func() -> bool: return PlayerState.get_active_ship() != null, 60.0)
	await _sec(3.0)
	var rec := Session.local_record()
	if not _new_game:
		Session.economy.credit(EconomyService.account_of(rec.peer_id), CREDITS, &"start")
	if not _auto:
		print(_HELP)
		return

	var ship := PlayerState.get_active_ship() as Ship
	var reg := EntityRegistry.of(ship)
	var inst := ship.get_parent() as LocationInstance
	var fields := inst.find_children("*", "AsteroidField", true, false)
	var hubs := MiningOrders.refineries(reg, ship.global_position)
	print("[MiningLive] %s in %s, %d credits, %d fields, %d refineries" % [ship.display_name, inst.definition.id, _credits(), fields.size(), hubs.size()])
	_expect(not fields.is_empty() and not hubs.is_empty(), "the start location has an asteroid field and a refinery")
	_expect(MiningOrders.beams(ship).is_empty(), "the new ship has no mining beam")
	var st := hubs[0] as Station
	var key := st.station_key

	# 1. Dock, buy and fit the beam (and the Atlas).
	await _dock_at(key)
	await _shot("1_docked")
	GameEventBus.request_outfit_buy.emit(key, BEAM, 1)
	await _sec(1.0)
	GameEventBus.request_fit.emit(key, rec.controlled_id, "weapon:" + HP, BEAM)
	await _sec(1.0)
	_expect(_results.all(func(r: Array) -> bool: return r[1]) and _results.size() >= 2, "beam bought and fitted %s, %d credits" % [_results, _credits()])
	if not _new_game:
		_screen().open_service(&"construction")
		await _sec(1.0)
		await _shot("2_shipyard")
		GameEventBus.request_buy_ship.emit(key, "civic_atlas")
		await _sec(1.0)
		_expect(_results[-1][0] == &"buy_ship" and _results[-1][1], "Atlas bought, %d credits" % _credits())

	# 2. Undock, fly to the field, scan, mine by order.
	GameEventBus.request_undock.emit([])
	await _until(func() -> bool: return _dock == &"free", 120.0)
	await _until(func() -> bool: return PlayerState.get_active_ship() != null, 30.0)
	ship = PlayerState.get_active_ship() as Ship
	var atlas: Ship = null
	if not _new_game:
		await _until(func() -> bool: return _atlas(reg) != null, 60.0)
		atlas = _atlas(reg)
		_expect(atlas != null and rec.owns(atlas.net_id) and atlas.is_in_group("player_fleet"), "the Atlas leaves the bay as an own fleet ship")
	await _sec(8.0)
	fields.sort_custom(func(a: AsteroidField, b: AsteroidField) -> bool: return a._center.distance_to(ship.global_position) < b._center.distance_to(ship.global_position))
	var centre: Vector3 = fields[0]._center
	print("[MiningLive] field %.1f km from the ship" % (centre.distance_to(ship.global_position) / 1000.0))
	GameEventBus.request_tactical_move.emit([ship.net_id], centre, "replace")
	await _sec(1.0)
	var ok := await _until(func() -> bool: return not (ship.get_node("AIPilot") as AIPilot).has_tactical_order() and ship.linear_velocity.length() < 5.0 \
			and not _rocks(reg, ship, 1500.0).is_empty(), 900.0)
	_expect(ok, "the ship reaches the field")
	PlayerState.request_mode("tactical")   # here: the Tactical camera stays where it is
	GameEventBus.request_scan.emit()
	await _sec(SiteGenerator.config().scan_time_sec + 2.0)
	var rocks := _rocks(reg, ship, 1500.0)
	if rocks.is_empty():
		_end("no rock in range")
		return
	var rock: SiteBody = rocks[0]
	print("[MiningLive] rock: %s" % rock.ore_text())
	GameEventBus.request_tactical_mine.emit([ship.net_id], rock.net_id, "replace")
	ok = await _until(func() -> bool: return _ore(ship.cargo) >= 2, 300.0)
	_expect(ok, "ore in the hold: %s" % [ship.cargo])
	await _follow_shot("3_mining", 350.0)

	# 3. Transport by the Atlas, or carry it with the shuttle.
	if atlas != null:
		_menu(atlas)
		await _sec(0.5)
		await _shot("4_menu")
		_menu(null)
		GameEventBus.request_tactical_transport.emit([atlas.net_id], ship.net_id)
		ok = await _until(func() -> bool: return _ore(atlas.cargo) >= 10, 900.0)
		_expect(ok, "the Atlas takes ore: %s" % [atlas.cargo])
		await _follow_shot("5_transport", 450.0)
		GameEventBus.request_tactical_unload.emit([atlas.net_id], key)   # one trip, so the test need not fill the hold
		ok = await _until(func() -> bool: return _status.any(func(s: Array) -> bool: return s[0] == atlas.net_id and s[1] == &"unloaded"), 1200.0)
		_expect(ok, "ore in station storage: %s" % [rec.goods_storage])
		await _shot("6_unloaded")
	else:
		ok = await _until(func() -> bool: return _ore(ship.cargo) >= 10, 600.0)
		_expect(ok, "a hold of ore: %s" % [ship.cargo])

	# 4. Dock, refine all ore, sell all materials.
	GameEventBus.request_tactical_stop.emit([ship.net_id])
	await _sec(1.0)
	PlayerState.request_mode("pilot")
	await _dock_at(key)
	var source := 0 if atlas != null else rec.controlled_id
	var stock: Dictionary = rec.goods_storage.get(key, {}) if source == 0 else ship_cargo(key, rec)
	stock = Mining.ores(stock)
	var before := _credits()
	_screen().open_service(&"ore_processing")
	await _sec(1.0)
	await _shot("7_refine")
	_results.clear()
	for ore: String in stock:
		GameEventBus.request_refine.emit(key, source, StringName(ore), int(stock[ore]))
		await _sec(1.0)
	_expect(not _results.is_empty() and _results.all(func(r: Array) -> bool: return r[0] == &"refine" and r[1]), "refined %s: %s" % [stock, _results])
	await _shot("8_refined")
	var goods := ship_cargo(key, rec).duplicate()   # SELL takes the holds first, then station storage
	for g: String in rec.goods_storage.get(key, {}):
		goods[g] = int(goods.get(g, 0)) + rec.stored_goods(key, g)
	_expect(goods.keys().any(func(g: String) -> bool: return not Mining.is_ore(g)), "materials: %s" % [goods])
	GameEventBus.request_market.emit(key)
	_results.clear()
	for g: String in goods:
		if not Mining.is_ore(g):
			GameEventBus.request_trade.emit(key, StringName(g), int(goods[g]), &"sell")
			await _sec(0.5)
	_screen().open_service(&"market")
	await _sec(1.0)
	await _shot("9_sold")
	_expect(_results.any(func(r: Array) -> bool: return r[1]) and _credits() > before, "sold: %d -> %d credits %s" % [before, _credits(),
			_results.map(func(r: Array) -> String: return "ok" if r[1] else String(r[2]))])
	_end("")


func _end(why: String) -> void:
	if why != "":
		_expect(false, why)
	print("[MiningLive] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _dock_at(key: String) -> void:
	_dock = &""
	var ship := PlayerState.get_active_ship() as Ship
	var st := Station.find_by_key(ship.get_parent(), key)
	var from := ship.global_position - st.nav_center()
	var limit := st.nav_radius + ContentRegistry.get_station_config().dock_request_range_m * 0.8
	print("[MiningLive] station %.1f km from the ship" % (from.length() / 1000.0))
	if from.length() > limit:
		GameEventBus.request_tactical_move.emit([ship.net_id], st.nav_center() + from.normalized() * limit, "replace")
		await _until(func() -> bool: return ship.global_position.distance_to(st.nav_center()) < limit + 100.0, 900.0)
	GameEventBus.request_dock.emit(key)
	var ok := await _until(func() -> bool: return _dock == &"docked", 900.0)
	_expect(ok, "docked at %s" % key)
	await _sec(3.0)


func _screen() -> StationScreen:
	return get_tree().root.find_children("*", "StationScreen", true, false)[0] as StationScreen


## The cargo of the player's docked ship.
func ship_cargo(key: String, rec: PlayerRecord) -> Dictionary:
	for d: Node in get_tree().root.find_children("*", "DockingService", true, false):
		var r: Dictionary = (d as DockingService)._stored_rec(key, rec.controlled_id)
		if not r.is_empty():
			return r.get("cargo", {})
	return {}


## Opens the context menu of `ship`, null closes it.
func _menu(ship: Ship) -> void:
	var menu := get_tree().root.find_children("*", "TacticalContextMenu", true, false)[0] as PopupMenu
	if ship == null:
		menu.hide()
		return
	GameEventBus.context_menu_requested.emit(ship.net_id, Vector2(500, 250))
	print("[MiningLive] menu: transport %s, unload %s" % [_items(menu.get_node("TransportMenu")), _items(menu.get_node("UnloadMenu"))])


func _items(menu: PopupMenu) -> Array:
	return range(menu.item_count).map(func(i: int) -> String: return menu.get_item_text(i))


func _atlas(reg: EntityRegistry) -> Ship:
	for s: Ship in reg.query(&"ship"):
		if s.class_id == "civic_atlas" and Session.local_record().owns(s.net_id):
			return s
	return null


## Mineable bodies in range, the richest first.
func _rocks(reg: EntityRegistry, ship: Ship, r: float) -> Array:
	var out := reg.query_radius(&"asteroid", ship.global_position, r).filter(func(b: Node) -> bool: return b is SiteBody and (b as SiteBody).is_mineable())
	out.sort_custom(func(a: SiteBody, b: SiteBody) -> bool: return a.units_left() > b.units_left())
	return out


func _ore(cargo: Dictionary) -> int:
	var n := 0
	for v in Mining.ores(cargo).values():
		n += int(v)
	return n


func _credits() -> int:
	return Session.economy.balance(EconomyService.account_of(Session.local_record().peer_id))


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
	print("[MiningLive] %s: t %.0f s, %s" % ["ok  " if ok else "FAIL", Engine.get_physics_frames() / float(Engine.physics_ticks_per_second), what])


## Pilot mode, so the camera follows the ship; the order goes on (no pilot input). Ends in Tactical, over the ship.
func _follow_shot(what: String, height: float) -> void:
	PlayerState.request_mode("pilot")
	await _sec(1.0)
	get_viewport().get_camera_3d().set("_target_height", height)
	await _sec(4.0)
	await _shot(what)
	PlayerState.request_mode("tactical")
	await _sec(1.0)


func _shot(what: String) -> void:
	if _shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, what])
