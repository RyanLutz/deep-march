extends Node

## Headless check of the arena match loop (system-arena.md §14). Run with --fixed-fps 60.

var _fails := 0
var _world: ArenaWorld
var _team_hits := 0      # damage events between two ships of one side
var _cross_hits := 0


func _ready() -> void:
	Session.discovery.set_process(false)
	var cfg := (load(ArenaWorld.CONFIG) as ArenaConfig).duplicate() as ArenaConfig
	cfg.duration_s = 600.0
	cfg.respawn_s = 3.0
	cfg.players_per_team = 4
	cfg.players_total = 6
	cfg.friendly_fire = false
	cfg.autostart = true
	cfg.prematch_s = 0.0
	cfg.auto_spawn = true
	_world = ArenaWorld.new()
	_world.config = cfg
	add_child(_world)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ArenaCheck] %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _match() -> MatchService:
	return _world.match_service


func _sum(key: String) -> int:
	var n := 0
	for p in _match().pilots:
		n += int(p[key])
	return n


func _ship(i: int) -> Ship:
	var m := _match()
	return EntityRegistry.of(m).get_entity(m.pilots[i]["ship_id"]) as Ship


func _hit(victim: Ship, amount: float, owner_id: int) -> void:
	var resolver := _match().get_parent().find_children("*", "DamageResolver", false, false)[0]
	resolver._apply(victim, amount, 0.0, 1.0, "", Vector3.ZERO, owner_id, true, 0.0, false, 0.0, "")


func _all_in_space() -> bool:
	if _match() == null or _match().state != &"active":
		return false
	for i in _match().pilots.size():
		if _ship(i) == null:
			return false
	return true


func _watch_hits() -> void:
	var m := _match()
	LocationEventBus.of(m).ship_damaged.connect(func(v: Node, a: Node, n: float) -> void:
		var shooter: int = m._by_ship.get(EntityRegistry.id_of(a), -1) if a != null else -1   # collisions: no attacker
		var target: int = m._by_ship.get((v as Ship).net_id, -1)
		if n > 0.0 and shooter >= 0 and target >= 0 and shooter != target:
			if m.pilots[shooter]["faction"] == m.pilots[target]["faction"]:
				_team_hits += 1
			else:
				_cross_hits += 1)


func _run() -> void:
	var team: FactionData = _world.config.team_factions[1]
	var paint := FactionMaterial.build(team.id, {"primary": "#000000"}, 1.0)
	_check(paint.get_shader_parameter("color_primary") == Color.html(team.color_scheme["primary"]),
			"team colours replace the class colours")
	# ── team death match ──
	_check(await _wait(_all_in_space, 5.0), "TDM starts with 8 ships")
	var m := _match()
	_watch_hits()
	_check(m.pilots[0]["peer"] == Session.local_peer and m.pilots.filter(
			func(p: Dictionary) -> bool: return p["team"] == 0).size() == 4, "human in a team of 4")
	var first_ids := m.pilots.map(func(p: Dictionary) -> int: return p["ship_id"])

	var mate := _ship(1)
	var before := mate.hull_hp
	_hit(mate, 30.0, m.pilots[0]["ship_id"])
	_check(mate.hull_hp == before, "friendly fire off blocks a team hit")
	_hit(mate, 0.5, mate.net_id)
	_check(mate.hull_hp < before, "own explosion still damages")

	# human death by an enemy, through the damage path
	var enemy_i := 4
	var kills: int = m.pilots[enemy_i]["kills"]
	_hit(_ship(0), 1.0e9, m.pilots[enemy_i]["ship_id"])
	_check(await _wait(func() -> bool: return m.pilots[0]["ship_id"] == 0, 1.0), "human destroyed")
	_check(m.pilots[0]["deaths"] == 1 and m.pilots[enemy_i]["kills"] >= kills + 1
			and m.pilots[0]["killer"] == m.pilots[enemy_i]["name"], "death credited to the enemy")
	GameEventBus.request_match_spawn.emit({})
	_check(m.pilots[0]["ship_id"] == 0, "spawn refused during countdown")
	await _wait(func() -> bool: return false, 4.0)
	_check(m.pilots[0]["ship_id"] == 0, "human does not spawn by itself")
	GameEventBus.request_match_spawn.emit({})
	_check(await _wait(func() -> bool: return _ship(0) != null, 2.0), "human respawns on request")
	_check(await _wait(func() -> bool: return PlayerState.get_active_ship() == _ship(0), 1.0), "human controls the new ship")

	_check(await _wait(func() -> bool: return _sum("kills") >= 8 and _team_kills().min() > 0 and m.pilots.slice(1).any(
			func(p: Dictionary) -> bool: return p["deaths"] > 0 and p["ship_id"] != 0), 400.0),
			"bots kill and respawn (kills %d, deaths %d)" % [_sum("kills"), _sum("deaths")])
	var by_team := _team_kills()
	print("[ArenaCheck] kills %d deaths %d by team %s, hits cross %d team %d, t=%.0f s" % [
			_sum("kills"), _sum("deaths"), by_team, _cross_hits, _team_hits, 600.0 - m.time_left])
	_check(by_team[0] > 0 and by_team[1] > 0, "both teams get kills")
	_check(_sum("kills") <= _sum("deaths"), "no kill without a death")
	_check(_cross_hits > 0 and _team_hits == 0, "no team damage with friendly fire off")
	_check(m.pilots.map(func(p: Dictionary) -> int: return p["ship_id"]) != first_ids, "new ships after respawn")

	# ── game end ──
	m.time_left = 1.0
	_check(await _wait(func() -> bool: return m.state == &"score", 3.0), "timer ends the match")
	await _wait(func() -> bool: return false, 0.5)
	var inst := m.get_parent() as LocationInstance
	var old: WeakRef = weakref(inst)
	var old_match: WeakRef = weakref(m)
	_check(inst.state == LocationInstance.State.SLEEPING, "instance sleeps at the end")
	by_team = _team_kills()
	var expect := "" if by_team[0] == by_team[1] else m.cfg.team_factions[0 if by_team[0] > by_team[1] else 1].name
	_check(m.winner == expect, "winner '%s' matches team kills %s" % [m.winner, by_team])
	var score := [_sum("kills"), _sum("deaths")]
	var ships := EntityRegistry.of(m).query(&"ship")
	var where := ships.map(func(s: Ship) -> Vector3: return s.position)
	await _wait(func() -> bool: return false, 5.0)
	_check(ships.map(func(s: Ship) -> Vector3: return s.position) == where, "ships stand still")
	_hit(ships[0], 1.0e9, 0)
	await _wait(func() -> bool: return false, 0.5)
	_check([_sum("kills"), _sum("deaths")] == score, "no score after the end")
	var dead := m.pilots.filter(func(p: Dictionary) -> bool: return p["ship_id"] == 0).size()
	GameEventBus.request_match_spawn.emit({})
	_check(m.pilots.filter(func(p: Dictionary) -> bool: return p["ship_id"] == 0).size() == dead, "no spawn after the end")

	# ── rematch as death match in the belt ──
	_world.config.mode = "death_match"
	_world.config.arena = "asteroid_belt"
	_world.config.friendly_fire = true
	GameEventBus.request_match_rematch.emit()
	_check(await _wait(func() -> bool: return _match() != null and _match() != old_match.get_ref(), 3.0), "rematch builds a new match")
	_check(await _wait(_all_in_space, 5.0), "rematch: all 6 pilots in space")
	m = _match()
	_check(_sum("kills") == 0 and _sum("deaths") == 0 and m.time_left > 590.0, "rematch resets score and timer")
	_check(await _wait(func() -> bool: return old.get_ref() == null, 2.0), "old instance freed")
	_check(PlayerState.get_active_ship() == _ship(0), "human controls the ship after rematch")
	var sides := {}
	for p in m.pilots:
		sides[p["faction"]] = true
	_check(sides.size() == 6 and m.pilots.all(func(p: Dictionary) -> bool: return p["team"] == -1), "death match: 6 sides")
	_check(EntityRegistry.of(m).query(&"asteroid_field").size() > 0, "belt arena has an asteroid field")
	_check(await _wait(func() -> bool: return _sum("kills") >= 3, 400.0),
			"death match bots get kills (kills %d, deaths %d)" % [_sum("kills"), _sum("deaths")])
	m.time_left = 1.0
	await _wait(func() -> bool: return m.state == &"score", 3.0)
	var top := 0
	var leaders: Array = []
	for p in m.pilots:
		if p["kills"] > top:
			top = p["kills"]
			leaders = []
		if p["kills"] == top:
			leaders.append(p["name"])
	_check(m.winner == (leaders[0] if leaders.size() == 1 else ""), "death match winner '%s' (top %d %s)" % [m.winner, top, leaders])

	var hull_factory := ShipFactory.new()
	add_child(hull_factory)
	for d: ShipDefinition in MatchService.bot_hulls(_world.config):
		for v: String in (d.variants.keys() if not d.variants.is_empty() else ["kit"]):
			var s := hull_factory.spawn_ship(d.ship_class, v, Vector3(0, 0, 7000), "arena_blue", false, {}, "default",
					_match().get_parent()) as Ship
			await get_tree().physics_frame
			_check(s != null and not s.get_hardpoints().is_empty(), "bot hull armed: %s %s" % [d.ship_class, v])
			if s != null:
				s.queue_free()

	print("[ArenaCheck] RESULT %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _team_kills() -> Array:
	var out := [0, 0]
	for p in _match().pilots:
		out[p["team"]] += int(p["kills"])
	return out
