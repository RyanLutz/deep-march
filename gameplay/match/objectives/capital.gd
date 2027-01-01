extends ArenaObjective

## Flagship and carrier war (system-arena.md §9): each team has one capital ship, flown by a bot.
## Every second bot attacks the enemy capital. Options: points to destroy or capture it, repair near the own
## capital, spawn at it, and whether its loss ends the respawns of the team.

var _capital: Array[int] = [0, 0]      # net id by team
var _lost: Array[bool] = [false, false]
var _gone_sec: Array[float] = [0.0, 0.0]
var _attackers: Array[int] = []        # roster indexes
var _think := 0.0


func begin() -> void:
	var bus := LocationEventBus.of(self)
	bus.ship_destroyed.connect(func(s: Node, _p: Vector3, _f: String, _d: String) -> void:
		_on_lost(EntityRegistry.id_of(s), int(opt("destroy_points"))))
	bus.ship_captured.connect(func(s: Node, _by: Node, _f: String, _peer: int) -> void:
		var id := EntityRegistry.id_of(s)
		if id in _capital:
			_on_lost(id, int(opt("capture_points")))
			s.queue_free())
	for team in 2:
		_spawn_capital(team)


func tick(delta: float) -> void:
	for team in 2:
		if not _lost[team] and ship(_capital[team]) == null:   # gone with no death event
			_on_lost(_capital[team], int(opt("destroy_points")))
		if _lost[team] and opt("loss_ends_respawn") <= 0.0:
			_gone_sec[team] -= delta
			if _gone_sec[team] <= 0.0:
				_spawn_capital(team)
	_think -= delta
	if _think > 0.0:
		return
	var step := 1.0
	_think = step
	var bus := LocationEventBus.of(self)
	for i in _attackers:
		var p := match_service.pilots[i]
		var target := ship(_capital[1 - int(p["team"])])
		if p["ship_id"] != 0 and target != null:
			bus.request_tactical_attack.emit([p["ship_id"]], target.net_id, "replace")
	for team in 2:   # repair near the own capital
		var home := ship(_capital[team])
		if home == null or opt("repair_hp_per_sec") <= 0.0:
			continue
		for p in match_service.pilots:
			var s := ship(p["ship_id"])
			if p["team"] == team and s != null and s.position.distance_to(home.position) <= opt("repair_radius"):
				s.hull_hp = minf(s.hull_hp + opt("repair_hp_per_sec") * step, s.hull_max)


func can_respawn(i: int) -> bool:
	return opt("loss_ends_respawn") <= 0.0 or not _lost[match_service.pilots[i]["team"]]


func spawn_at(i: int) -> Variant:
	var home := ship(_capital[match_service.pilots[i]["team"]])
	if opt("spawn_at_capital") <= 0.0 or home == null or not home.is_inside_tree():
		return null
	return home.position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * opt("spawn_radius")


func spawned(i: int, _s: Ship) -> bool:
	var p := match_service.pilots[i]
	var mates := match_service.pilots.slice(0, i).filter(func(o: Dictionary) -> bool:
		return o["team"] == p["team"] and o["peer"] == 0).size()
	if p["peer"] != 0 or mates % 2 != 0:
		return false
	if not i in _attackers:
		_attackers.append(i)
	return true


func _spawn_capital(team: int) -> void:
	var def := ContentRegistry.get_ship(match_service.mode.capital_ship)
	var points := match_service.arena.team_a_spawns if team == 0 else match_service.arena.team_b_spawns
	var at := Vector3.ZERO
	for point in points:
		at += point / points.size()
	at *= opt("capital_distance")   # behind the team spawn points
	var choice := ArenaLoadout.default_choice(def)
	var capital := match_service.factory.spawn_ship(def.ship_class, choice["variant"], at,
			match_service.cfg.team_factions[team].id, false, choice["loadout"], match_service.mode.capital_ai_profile,
			match_service.get_parent(), 0, false, atan2(at.x, at.z)) as Ship
	_capital[team] = capital.net_id
	_lost[team] = false
	if team == match_service.cfg.human_team:
		capital.add_to_group("team_ally")


func _on_lost(net_id: int, points: int) -> void:
	var team := _capital.find(net_id)
	if team < 0 or _lost[team] or match_service.state != &"active":
		return
	_lost[team] = true
	_capital[team] = 0
	_gone_sec[team] = opt("capital_respawn_sec")
	for p in match_service.pilots:   # the other team scores, on its first row
		if p["team"] != team:
			p["score"] += points
			break
	match_service.emit_score()
