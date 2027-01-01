extends Node

## Two-process check of an arena join (system-arena.md §5): run it twice, `-- --host` and `-- --join 127.0.0.1`.
## The client takes a bot's place, picks a team, spawns, sees the score screen and the rematch, then leaves.

var _fails := 0
var _world: ArenaWorld
var _state := ""
var _info: Dictionary = {}
var _rows: Array = []
var _tag := "HST"


func _ready() -> void:
	Session.discovery.set_process(false)
	_tag = "CLI" if Session.is_client() else "HST"
	var cfg := (load(ArenaWorld.CONFIG) as ArenaConfig).duplicate() as ArenaConfig
	cfg.autostart = true
	cfg.prematch_s = 0.0
	cfg.players_per_team = 3
	cfg.loadout_file = "user://arena_loadouts_check.cfg"
	GameEventBus.match_state_changed.connect(func(i: Dictionary) -> void: _state = i["state"])
	GameEventBus.match_loadouts_changed.connect(func(i: Dictionary) -> void:
		if i["peer"] == Session.local_peer:
			_info = i)
	GameEventBus.match_score_changed.connect(func(rows: Array) -> void: _rows = rows)
	_world = ArenaWorld.new()
	_world.config = cfg
	add_child(_world)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ArenaUI.new())
	if Session.is_client():
		_client.call_deferred()
	else:
		_host.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ArenaNetCheck %s] %s %s" % [_tag, "PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, sec: float) -> bool:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)   # real time: two processes
	while Time.get_ticks_msec() < until:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _peer_pilot() -> Dictionary:
	for p in _world.match_service.pilots:
		if p["peer"] != 0 and p["peer"] != Session.local_peer:
			return p
	return {}


func _end() -> void:
	print("[ArenaNetCheck %s] RESULT %s (%d failed)" % [_tag, "PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _host() -> void:
	_check(await _wait(func() -> bool: return _world.match_service != null and not _peer_pilot().is_empty(), 60.0),
			"the client has a slot")
	_check(await _wait(func() -> bool: return int(_peer_pilot().get("ship_id", 0)) != 0, 30.0), "the client spawned")
	_check(_peer_pilot().get("team", -1) == _world.config.human_team, "the client is on the team it picked")
	await _wait(func() -> bool: return false, 2.0)
	_world.match_service.time_left = 0.2
	_check(await _wait(func() -> bool: return _state == "score", 5.0), "the match ends")
	await _wait(func() -> bool: return false, 2.0)
	GameEventBus.request_match_rematch.emit()
	_check(await _wait(func() -> bool: return _state == "active", 10.0), "rematch")
	_check(await _wait(func() -> bool: return int(_peer_pilot().get("ship_id", 0)) != 0, 30.0), "the client spawned again")
	_check(await _wait(func() -> bool: return _peer_pilot().is_empty(), 60.0), "a bot takes the place of the leaver")
	_end()


func _client() -> void:
	_check(await _wait(func() -> bool: return _state == "active" and not _info.is_empty(), 60.0), "match and loadouts arrive")
	_check(await _wait(func() -> bool: return _rows.size() == 6, 10.0), "score rows arrive")
	var other := 1 - int(_info["team"])
	GameEventBus.request_match_team.emit(other)
	_check(await _wait(func() -> bool: return int(_info["team"]) == other, 10.0), "team changed")
	GameEventBus.request_match_spawn.emit(_info["choice"])
	_check(await _wait(func() -> bool: return PlayerState.get_active_ship() != null, 20.0), "own ship arrives")
	_check(await _wait(func() -> bool: return _state == "score", 30.0), "score screen")
	_check(await _wait(func() -> bool: return _state == "active", 20.0), "rematch arrives")
	await _wait(func() -> bool: return false, 2.0)
	GameEventBus.request_match_spawn.emit({})
	_check(await _wait(func() -> bool: return PlayerState.get_active_ship() != null, 20.0), "own ship after the rematch")
	await _wait(func() -> bool: return false, 2.0)
	_end()
