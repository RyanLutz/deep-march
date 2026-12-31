extends Node

## Pilots and command (system-ai/system-pilots.md §10). Headless, prints [PilotCheck] lines and quits.
## Godot --headless --fixed-fps 60 --path . res://test/PilotCheck.tscn
## `-- --measure [--enemy=class,variant,faction]` adds the hit rate and time-to-kill table per skill level ("none" = no pilot, which flies
## as the AI did before pilots).

const LEVELS := ["rookie", "trained", "veteran", "ace"]
const ENEMY := ["rust_scrapper", "rust_scrapper_a", "rust_warlords"]
const PLAYER_SHIP := ["civic_shuttle", "civic_shuttle_a", "civic_transit_union"]

var _fail := 0
var _factory: ShipFactory
var _n := 0
var _enemy: Array = ENEMY


func _ready() -> void:
	Session.discovery.set_process(false)
	seed(1)
	_factory = ShipFactory.new()
	add_child(_factory)
	_check_data()
	await _check_skill()
	await _check_command()
	await _check_roster()
	if "--measure" in OS.get_cmdline_user_args():
		await _measure()
	print("[PilotCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[PilotCheck] %s %s" % ["ok  " if ok else "FAIL", what])


func _instance(id: StringName) -> LocationInstance:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = id
	def.sites = [] as Array[Dictionary]
	def.spawn_tables = [] as Array[Dictionary]
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	inst.set_state(LocationInstance.State.ACTIVE)
	return inst


func _end(inst: LocationInstance) -> void:
	inst.viewport.queue_free()
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * Engine.physics_ticks_per_second):
		if cond.call():
			return true
		await get_tree().physics_frame
	return false


func _ship(inst: LocationInstance, spec: Array, pos: Vector3, yaw := 0.0, profile := "patrol") -> Ship:
	return _factory.spawn_ship(spec[0], spec[1], pos, spec[2], false, {}, profile, inst, 0, false, yaw) as Ship


func _tough(s: Ship) -> void:
	s.hull_max = 1.0e9
	s.hull_hp = 1.0e9
	s.parts = null


func _check_data() -> void:
	var ranks := LEVELS.map(func(l: String) -> int:
		var s := ContentRegistry.get_pilot_skill(l)
		return s.rank if s != null else -1)
	_expect(ranks == [1, 2, 3, 4], "four skill levels load, in rank order (%s)" % [ranks])
	var a: Array = []
	var b: Array = []
	for i in 200:
		a.append(Pilots.create(Pilots.roll(Pilots.mix_of("rust_warlords"), i), "rust_warlords", i))
		b.append(Pilots.create(Pilots.roll(Pilots.mix_of("rust_warlords"), i), "rust_warlords", i))
	var key := func(p: Dictionary) -> String: return "%s/%s" % [p.name, p.skill]
	_expect(a.map(key) == b.map(key), "same seed, same pilots")
	var seen := {}
	for p: Dictionary in a:
		seen[p.skill] = int(seen.get(p.skill, 0)) + 1
	_expect(seen.size() >= 3 and int(seen.get("rookie", 0)) + int(seen.get("trained", 0)) > 150,
		"a mix has several levels, most rookie or trained (%s)" % [seen])


## One shooter against one weaving target. level "none" = no pilot. Returns [shots, hits, seconds to kill].
func _duel(level: String, attackers: int, victim: Array, kill: bool, sec: float, run: int) -> Array:
	_n += 1
	var inst := _instance(StringName("zz_pilot/duel_%d" % _n))
	var target := _factory.spawn_ship(victim[0], victim[1], Vector3.ZERO, victim[2], false, {}, "trader", inst) as Ship
	target.get_node("AIController").queue_free()
	target.get_node("AIPilot").queue_free()
	if not kill:
		_tough(target)
	var shooters: Array = []
	for i in attackers:
		var s := _ship(inst, _enemy, Vector3(-60.0 * i + 30.0 * (attackers - 1), 0, 350), 0.0)
		_tough(s)
		s.pilot = {} if level == "none" else Pilots.create(StringName(level), s.faction, hash([run, i]))
		shooters.append(s)
	var shots := [0]
	var hits := [0]
	inst.bus.weapon_fired.connect(func(from: Node, _w: String, _p: Vector3) -> void:
		if from != target:
			shots[0] += 1)
	inst.bus.ship_damaged.connect(func(v: Node, _a: Node, n: float) -> void:
		if v == target and n > 0.0:
			hits[0] += 1)
	await _frames(3)
	var ids: Array = shooters.map(func(s: Ship) -> int: return s.net_id)
	inst.bus.request_tactical_attack.emit(ids, target.net_id, "replace")
	var id := target.net_id
	var frames := 0
	while frames < int(sec * 60.0) and inst.registry.get_entity(id) != null and target.hull_hp > 0.0:
		var a := frames / 60.0 * 0.5   # weave: a ship that keeps turning under half thrust
		target.input_forward = 0.6
		target.input_aim_target = target.global_position + Vector3(sin(a + run), 0, cos(a + run)) * 100.0
		frames += 1
		await get_tree().physics_frame
	var out := [shots[0], hits[0], frames / 60.0]
	await _end(inst)
	return out


func _check_skill() -> void:
	var r := {}
	for level: String in ["rookie", "ace"]:
		var sum := [0, 0]
		for run in 3:
			var d: Array = await _duel(level, 1, PLAYER_SHIP, false, 30.0, run)
			sum[0] += d[0]
			sum[1] += d[1]
		r[level] = [float(sum[1]) / maxi(sum[0], 1), sum[1], sum[0]]
	_expect(r.rookie[1] > 0 and r.ace[1] > 0, "rookie and ace both hit (rookie %d/%d, ace %d/%d)" % [r.rookie[1], r.rookie[2], r.ace[1], r.ace[2]])
	_expect(r.ace[0] > r.rookie[0], "ace hits more than rookie (%.0f%% > %.0f%%)" % [r.ace[0] * 100.0, r.rookie[0] * 100.0])


func _group(inst: LocationInstance, doctrine: Doctrine, commander_skill := &"") -> Array:
	var ships: Array = [
		_ship(inst, ["civic_grand_tourer", "civic_grand_tourer_a", "civic_transit_union"], Vector3(0, 0, 0)),
		_ship(inst, ["civic_roadster", "civic_roadster_a", "civic_transit_union"], Vector3(80, 0, 0)),
		_ship(inst, ["civic_roadster", "civic_roadster_a", "civic_transit_union"], Vector3(-80, 0, 0))]
	var c := Commander.create(inst, "civic_transit_union", doctrine, ships, commander_skill)
	return [c, ships]


func _check_command() -> void:
	for response: StringName in Doctrine.RESPONSES:
		_n += 1
		var inst := _instance(StringName("zz_pilot/cmd_%d" % _n))
		var doctrine := (ContentRegistry.get_doctrine(&"ctu_patrol") as Doctrine).duplicate() as Doctrine
		doctrine.command_loss = {response: 1.0}
		doctrine.succession_s = 2.0
		doctrine.retreat = null
		var g := _group(inst, doctrine, &"ace")
		var c: Commander = g[0]
		var ships: Array = g[1]
		var raider := _ship(inst, ["axum-fighter-1", "axum_fighter_patrol", "rust_warlords"], Vector3(0, 0, -600))
		for s: Ship in ships + [raider]:
			_tough(s)
		await _frames(120)
		var boss := c.command_ship()
		_expect(boss == ships[0] and boss.skill().rank == 4, "%s: the largest ship commands, at the commander level" % response)
		var orders: Array = []
		inst.bus.request_tactical_attack.connect(func(ids: Array, t: int, _q: String) -> void: orders.append([ids.size(), t]))
		inst.bus.ship_damaged.emit(boss, raider, 0.0)
		boss.queue_free()
		await _frames(int(4.0 * 60))
		match response:
			&"succeed":
				_expect(c.command_lost == &"" and c.command_ship() != null and c.command_ship() != boss, "succeed: the next pilot commands")
			&"scatter":
				_expect(c.command_lost == &"scatter" and c.tactic == null and not c.retreating, "scatter: no commander, no tactic")
			&"flee":
				_expect(c.command_lost == &"flee" and c.retreating, "flee: all ships withdraw")
			&"rage":
				_expect(c.command_lost == &"rage" and orders.has([2, raider.net_id]), "rage: all attack the killer (%s)" % [orders])
		await _end(inst)

	# A disabled commander that recovers takes command back.
	var inst := _instance(&"zz_pilot/recover")
	var doctrine := (ContentRegistry.get_doctrine(&"ctu_patrol") as Doctrine).duplicate() as Doctrine
	doctrine.command_loss = {&"scatter": 1.0}
	var g := _group(inst, doctrine)
	var c: Commander = g[0]
	await _frames(90)
	var boss := c.command_ship()
	boss.jammed_level = 3
	await _frames(90)
	var lost := c.command_lost == &"scatter"
	boss.jammed_level = 0
	await _frames(90)
	_expect(lost and c.command_lost == &"" and c.command_ship() == boss, "a jammed commander recovers and takes command back")
	await _end(inst)


func _check_roster() -> void:
	var rec: PlayerRecord = Session.records[Session.records.keys()[0]] if not Session.records.is_empty() else null
	if rec == null:
		_expect(false, "a local player record exists")
		return
	var key := "zz_pilot_habitat"
	var inst := _instance(&"zz_pilot/roster")
	await _frames(2)
	_station(inst, key, &"independent_habitat_drum", Vector3(3000, 0, 0))
	_station(inst, key + "_no", &"independent_market_hub", Vector3(-3000, 0, 0))
	await _frames(3)
	var svc := inst.get_node("DockingService") as DockingService
	var base := {"owner_peer": rec.peer_id, "faction": "civic_transit_union", "class_id": "civic_shuttle",
		"variant_id": "civic_shuttle_a", "station_key": key, "leader_id": 0, "loadout": {}, "pilot": {}, "is_player": false}
	var a := base.merged({"net_id": 901}, true)
	var b := base.merged({"net_id": 902}, true)
	var mine := base.merged({"net_id": rec.controlled_id, "is_player": true}, true)
	if rec.controlled_id == 0:
		rec.controlled_id = 900
		mine["net_id"] = 900
	var recs: Array = [mine, a, b]
	svc._stored[key] = recs
	var money := func() -> int: return Session.economy.balance(EconomyService.account_of(rec.peer_id))
	var change := func(pilot_id: int, ship_id: int, skill: String) -> String:
		return svc._pilot_change(rec.peer_id, key, recs, pilot_id, ship_id, skill, {})

	_expect(svc._pilot_change(rec.peer_id, key + "_no", recs, 0, 901, "rookie", {}) == "no_service", "refused: no habitat at this place")
	Session.economy.credit(EconomyService.account_of(rec.peer_id), 10000, &"test")
	var before: int = money.call()
	_expect(change.call(0, 901, "trained") == "" and a.pilot.get("skill", "") == "trained" and before - money.call() == 2000, "hire onto a ship, price paid")
	_expect(change.call(0, 0, "rookie") == "" and rec.pilots.size() == 1, "hire into the spare pool")
	_expect(change.call(0, 901, "nobody") == "not_hireable", "refused: unknown level")
	_expect(change.call(0, rec.controlled_id, "rookie") == "you_fly", "refused: the ship you fly")
	_expect(change.call(0, 12345, "rookie") == "not_stored", "refused: not stored here")
	_expect(change.call(99999, 902, "") == "not_found", "refused: no such pilot")
	var id_a: int = a.pilot.id
	_expect(change.call(id_a, 902, "") == "" and b.pilot.get("id", 0) == id_a and a.pilot.is_empty(), "transfer to another ship")
	_expect(change.call(int(rec.pilots[0].id), 901, "") == "" and rec.pilots.is_empty(), "a spare pilot takes a ship")
	var id_new: int = a.pilot.id
	_expect(change.call(id_new, 902, "") == "" and b.pilot.id == id_new and a.pilot.id == id_a, "two pilots swap")
	_expect(change.call(id_a, 0, "") == "" and a.pilot.is_empty() and rec.pilots.size() == 1, "send to the spare pool")
	_expect(svc._crew_change(rec.peer_id, key, b, "sailors", -int(svc._crew_of(b).sailors), {}) == "pilot_aboard", "the pilot stays aboard when crew is dismissed")
	a["crew"] = {"sailors": 0, "marines": 0}
	_expect(change.call(0, 901, "rookie") == "no_crew", "refused: no crew aboard")
	svc._marked.clear()
	svc._launch(a)
	svc._launch(b)
	_expect(not svc._marked.has(a) and svc._marked.has(b), "a fleet ship with no pilot stays docked")
	svc._stored.erase(key)
	svc._marked.clear()

	var tab := CrewTab.new()
	add_child(tab)
	var rows: Array = [a, b].map(func(r: Dictionary) -> Dictionary:
		return {"ship_id": r.net_id, "class_id": r.class_id, "controlled": false, "crew": svc._crew_of(r),
			"crew_limits": svc._crew_limits_of(r), "pilot": r.pilot})
	tab.set_info({"station_key": key, "ships": rows, "pilots": rec.pilots})
	var menus := tab.find_children("*", "MenuButton", true, false)
	_expect(menus.size() == 2 and (menus[0] as MenuButton).get_popup().item_count >= 5, "CREW tab: a pilot menu per ship")
	tab.queue_free()

	# Scanner mark, and a fleet ship with no pilot does not fly.
	var s := _ship(inst, PLAYER_SHIP, Vector3.ZERO)
	s.add_to_group("player_fleet")
	await _frames(3)
	s.pilot = {}
	_expect(not s.ai_can_fly(), "a fleet ship with no pilot: the AI cannot fly it")
	s.pilot = Pilots.create(&"rookie", s.faction, 1)
	_expect(s.ai_can_fly(), "with a pilot it can")
	await _end(inst)


func _measure() -> void:
	var victims: Array = [PLAYER_SHIP, ["civic_roadster", "civic_roadster_a", "civic_transit_union"]]
	var levels: Array = ["none"] + LEVELS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--enemy="):   # class,variant,faction: player ship only, up to trained
			_enemy = a.trim_prefix("--enemy=").split(",")
			victims = [PLAYER_SHIP]
			levels = ["none", "rookie", "trained"]
	print("[PilotCheck] %s against a weaving ship, 5 runs; 'none' = the AI before pilots" % _enemy[0])
	for victim: Array in victims:
		for level: String in levels:
			var shots := 0
			var hits := 0
			for run in 5:
				var d: Array = await _duel(level, 1, victim, false, 30.0, run)
				shots += d[0]
				hits += d[1]
			var line := "%-14s %-8s hit rate %3.0f%%  hits/s %.1f" % [victim[0], level, 100.0 * hits / maxi(shots, 1), hits / 150.0]
			for count: int in [1, 4]:
				var t: Array = []
				for run in 5:
					t.append((await _duel(level, count, victim, true, 90.0, run))[2])
				t.sort()
				line += "  | TTK x%d median %.1f s" % [count, t[2]]
			print("[PilotCheck] ", line)


func _station(parent: Node, key: String, third: StringName, pos: Vector3) -> void:
	var sdef := StationDefinition.new()
	sdef.id = StringName(key)
	sdef.faction = &"independent"
	sdef.modules.assign([{"module_id": &"independent_core_hub", "cell": Vector3i.ZERO, "rotation": 0, "stage": 0},
			{"module_id": &"independent_dock_capital", "cell": Vector3i(0, 0, -5), "rotation": 0, "stage": 0},
			{"module_id": third, "cell": Vector3i(0, 0, 3), "rotation": 0, "stage": 0}])
	var st := Station.build(parent, sdef, pos, key)
	st.station_key = key
