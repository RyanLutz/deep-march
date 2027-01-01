extends ArenaObjective

## Asteroid haul (system-arena.md §9): tow asteroids into the own goal. The bigger the rock, the more points.
## Every ship gets the tractor beam. Each second bot of a team hauls; the others fight.

const TIERS: Array[String] = ["small", "medium", "large"]
const GOALS: Array[String] = ["goal_blue", "goal_red"]   # by team index

var _rocks: Array[int] = []        # net ids of the objective rocks
var _holder: Dictionary = {}       # rock net id -> roster index of the last pilot whose beam held it
var _job: Dictionary = {}          # roster index -> {rock, sent, wait}
var _bus: LocationEventBus
var _rng := RandomNumberGenerator.new()


func begin() -> void:
	_rng.randomize()
	_bus = LocationEventBus.of(self)
	_bus.tether_attached.connect(func(s: Node, _hp: String, body: Node, _a: Vector3, _p: Vector3, _src: String) -> void:
		var i := match_service.pilot_of(EntityRegistry.id_of(s))
		if i >= 0 and body is Asteroid:
			_holder[EntityRegistry.id_of(body)] = i)
	_bus.ship_damaged.connect(func(victim: Node, attacker: Node, _n: float) -> void:
		var id := EntityRegistry.id_of(victim)
		if opt("hit_breaks_beam") > 0.0 and attacker != null and match_service.pilot_of(id) >= 0 \
				and victim is Ship and attacker is Ship and (attacker as Ship).faction != (victim as Ship).faction:
			_bus.request_tether_release.emit(id))


func tick(delta: float) -> void:
	var registry := EntityRegistry.of(self)
	_rocks.assign(_rocks.filter(func(id: int) -> bool: return registry.get_entity(id) != null))
	while _rocks.size() < int(opt("asteroids")):
		_add_rock()
	for id in _rocks.duplicate():
		var rock := registry.get_entity(id) as Asteroid
		for team in GOALS.size():
			var goal := match_service.arena.point(GOALS[team])
			if rock.position.distance_to(goal["position"]) <= float(goal["radius"]):
				_deliver(rock, id, team)
				break
	for i: int in _job:
		_haul(i, delta)


func _add_rock() -> void:
	var tier: String = TIERS[_rng.randi_range(0, TIERS.size() - 1)]
	var at := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * opt("field_radius")
	var rock := LocationSpawner.spawn_asteroid(match_service.get_parent(), at, tier,
			load("res://data/world_config.tres"))
	_rocks.append(EntityRegistry.id_of(rock))
	_bus.asteroid_spawned.emit(rock)   # remote clients build it


## The team of the goal scores; its last holder gets the points on its row.
func _deliver(rock: Asteroid, id: int, team: int) -> void:
	var points := int(opt(rock.size_tier))
	var i: int = _holder.get(id, -1)
	if i < 0 or match_service.pilots[i]["team"] != team:   # pushed or stolen in: the team still scores
		var own := range(match_service.pilots.size()).filter(func(k: int) -> bool:
			return match_service.pilots[k]["team"] == team)
		i = own[0] if not own.is_empty() else -1
	if i >= 0:
		match_service.pilots[i]["score"] += points
	_rocks.erase(id)
	rock.queue_free()
	match_service.emit_score()


func died(_victim: int, _killer: int) -> void:
	pass


func spawned(i: int, s: Ship) -> bool:
	var beam: Dictionary = ContentRegistry.get_module("tractor_beam").stats
	for stat: String in beam:
		s.set(stat, beam[stat])
	var p := match_service.pilots[i]
	var mates := match_service.pilots.slice(0, i).filter(func(o: Dictionary) -> bool:
		return o["team"] == p["team"] and o["peer"] == 0).size()
	if p["peer"] != 0 or mates % 2 != 0:
		return false
	_job[i] = {"rock": 0, "sent": Vector3.INF, "wait": 0.0}
	return true


## One hauling bot: fly to a rock, lock the beam, fly past the middle of the own goal.
func _haul(i: int, delta: float) -> void:
	var p := match_service.pilots[i]
	var s := ship(p["ship_id"])
	if s == null or s.is_queued_for_deletion() or not s.is_inside_tree():
		return
	var job: Dictionary = _job[i]
	job["wait"] -= delta
	if job["wait"] > 0.0:
		return
	job["wait"] = 0.5   # think twice a second
	var registry := EntityRegistry.of(self)
	var rock := registry.get_entity(job["rock"]) as Asteroid if job["rock"] != 0 else null
	if rock == null:
		var best := INF
		job["rock"] = 0
		for id in _rocks:
			var other := registry.get_entity(id) as Asteroid
			var taken := _job.values().any(func(j: Dictionary) -> bool: return j["rock"] == id)
			if other != null and not taken and s.position.distance_to(other.position) < best:
				best = s.position.distance_to(other.position)
				rock = other
				job["rock"] = id
		if rock == null:
			return
	var holds: bool = _bus_holds(s, rock)
	var goal: Vector3 = match_service.arena.point(GOALS[p["team"]])["position"]
	var to: Vector3
	if holds:   # past the goal, so that the rock behind the ship crosses it
		to = goal + (goal - rock.position).normalized() * s.tractor_hold_distance * 3.0
	else:
		to = rock.position + (s.position - rock.position).normalized() * (rock.nav_radius + s.tractor_hold_distance)
		if s.position.distance_to(rock.position) < s.tractor_range - rock.nav_radius:
			s.target_id = job["rock"]
			_bus.request_tractor_toggle.emit(s.net_id)
	to.y = 0.0
	if to.distance_to(job["sent"]) > 100.0:
		job["sent"] = to
		_bus.request_tactical_move.emit([s.net_id], to, "replace")


func _bus_holds(s: Ship, rock: Asteroid) -> bool:
	var tethers := match_service.get_parent().find_children("*", "TetherService", true, false)
	return not tethers.is_empty() and (tethers[0] as TetherService).holds(s, rock)
