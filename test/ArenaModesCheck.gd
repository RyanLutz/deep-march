extends Node

## Check of the objective modes with bots only (system-arena.md §9): asteroid haul delivers, flagship and
## carrier war spawn their capitals and score them. Headless.

var _fails := 0
var _world: ArenaWorld


func _ready() -> void:
	Session.discovery.set_process(false)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ArenaModesCheck] %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _start(mode: String, arena: String = "open_space") -> MatchService:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	var cfg := (load(ArenaWorld.CONFIG) as ArenaConfig).duplicate() as ArenaConfig
	cfg.autostart = true
	cfg.prematch_s = 0.0
	cfg.auto_spawn = true
	cfg.mode = mode
	cfg.arena = arena
	cfg.players_per_team = 4
	cfg.duration_s = 600.0
	_world = ArenaWorld.new()
	_world.config = cfg
	add_child(_world)
	await _wait(func() -> bool: return _world.match_service != null and _world.match_service.objective != null, 5.0)
	for i in 30:
		await get_tree().physics_frame
	return _world.match_service


func _score(m: MatchService) -> int:
	return m.pilots.reduce(func(sum: int, p: Dictionary) -> int: return sum + int(p["score"]), 0)


func _capitals(m: MatchService) -> Array:
	return m.objective._capital.map(func(id: int) -> Ship: return m.objective.ship(id))


func _run() -> void:
	var m := await _start("asteroid_haul")
	_check(m.mode.objective == &"haul" and m.objective._rocks.size() == 12, "haul: the rocks are out")
	_check(m.objective._job.size() == 4, "haul: half of the bots haul")
	var held := {}
	LocationEventBus.of(m).tether_attached.connect(func(s: Node, _h: String, body: Node, _a: Vector3, _p: Vector3, _w: String) -> void:
		if body is Asteroid:
			held[EntityRegistry.id_of(s)] = true)
	_check(await _wait(func() -> bool: return not held.is_empty(), 90.0), "haul: a bot locks its beam on a rock")
	_check(await _wait(func() -> bool: return _score(m) > 0, 300.0), "haul: a bot delivers a rock (score %d)" % _score(m))

	for mode: String in ["flagship", "carrier_war"]:
		m = await _start(mode)
		var capitals := _capitals(m)
		_check(capitals[0] != null and capitals[1] != null, mode + ": both capitals are in space")
		if capitals[0] == null or capitals[1] == null:
			continue
		var before := _score(m)
		capitals[1].apply_damage(1.0e9)
		_check(await _wait(func() -> bool: return m.objective._lost[1], 3.0), mode + ": the loss is seen")
		_check(_score(m) >= before + int(m.objective.opt("destroy_points")), mode + ": the other team scores")
		var red := range(m.pilots.size()).filter(func(i: int) -> bool: return m.pilots[i]["team"] == 1)[0] as int
		_check(m.objective.can_respawn(red) == (mode == "flagship"), mode + ": respawn rule")
	for arena: String in ["asteroid_belt", "station_ruins", "hollow_asteroid"]:
		m = await _start("team_death_match", arena)
		var dead := func() -> int: return m.pilots.reduce(func(n: int, p: Dictionary) -> int: return n + int(p["deaths"]), 0)
		for i in 600:
			await get_tree().physics_frame
		var alive := m.pilots.filter(func(p: Dictionary) -> bool: return p["ship_id"] != 0).size()
		_check(alive >= 6, "%s: ships fly (%d alive, %d deaths after 10 s)" % [arena, alive, dead.call()])
		var solid := _world.find_children("*", "Station", true, false).size() + \
				EntityRegistry.of(m).query(&"asteroid").size() + _world.find_children("*", "AsteroidField", true, false).size()
		_check(solid > 0, "%s: has cover (%d)" % [arena, solid])
	print("[ArenaModesCheck] RESULT %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)
