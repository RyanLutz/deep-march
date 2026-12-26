extends Node
class_name MiningOrders

## Server, one per location instance (system-mining.md §6): the Mine, Ore transport and Unload orders.
## It decides the target, the hold point and the beam, and moves ore between holds and station storage.
## It moves no ship: the AIPilot flies the work goal (`request_work_goal`) by thrust.

const _BALANCE = preload("res://core/resources/default_balance.tres")

## Ship net_id -> job. Keys: kind (&"mine", &"transport", &"unload"), phase (&"load", &"haul", &"home"),
## point (INF = none yet), t (seconds to the next plan), part (fraction of a unit). Mine: body (net_id),
## cell, site_key (field rock), pos, type (ore type). Hauler: from (followed ship net_id, 0 = none),
## station (key), moved (units of this unload), home (start position).
var _jobs: Dictionary = {}
var _bus: LocationEventBus
var _registry: EntityRegistry
var _cfg: MiningConfig
var _perf: Node


func _ready() -> void:
	_perf = PerformanceMonitor
	_cfg = ContentRegistry.get_mining_config()
	_bus = LocationEventBus.of(self)
	_registry = EntityRegistry.of(self)
	_bus.request_tactical_mine.connect(_on_mine)
	_bus.request_tactical_transport.connect(_on_transport)
	_bus.request_tactical_unload.connect(_on_unload)
	# Every other order ends the job; the pilot has dropped the work goal by itself.
	_bus.request_tactical_stop.connect(_drop)
	_bus.request_tactical_move.connect(func(ids: Array, _d: Vector3, _m: String) -> void: _drop(ids))
	_bus.request_tactical_attack.connect(func(ids: Array, _t: int, _m: String) -> void: _drop(ids))
	_bus.request_cruise.connect(func(id: int, _d: Vector3) -> void: _drop([id]))
	_bus.request_cruise_interrupt.connect(func(id: int, _r: StringName) -> void: _drop([id]))
	_bus.request_gate_pass.connect(func(id: int, _p: Array) -> void: _drop([id]))
	_bus.request_dock_goal.connect(func(id: int, goal: Dictionary) -> void:
		if not goal.is_empty():
			_drop([id]))


## Hardpoints of `ship` with a mining beam.
static func beams(ship: Ship) -> Array:
	if ship == null:
		return []
	return ship.get_hardpoints().filter(func(hp: HardpointComponent) -> bool: return _beam_range(hp) > 0.0)


static func _beam_range(hp: HardpointComponent) -> float:
	var def: WeaponDefinition = ContentRegistry.get_weapon(hp.get_weapon().weapon_id)
	return float(def.stats.get("range", 0.0)) if def != null and float(def.stats.get("mine_units_per_sec", 0.0)) > 0.0 else 0.0


## Stations of an instance that refine ore, nearest first (also the context menu on a client).
static func refineries(reg: EntityRegistry, from: Vector3) -> Array:
	var shown := ContentRegistry.get_station_config().service_functions
	var out := reg.query(&"station").filter(func(s: Station) -> bool:
		return s.station_key != "" and s.services(shown).has(&"ore_processing"))
	out.sort_custom(func(a: Station, b: Station) -> bool:
		return a.nav_center().distance_squared_to(from) < b.nav_center().distance_squared_to(from))
	return out


## The job of a ship, for tests ({} = none).
func job_of(ship_id: int) -> Dictionary:
	return _jobs.get(ship_id, {})


# ─── Orders ──────────────────────────────────────────────────────────────────

func _on_mine(ids: Array, asteroid_id: int, _mode: String) -> void:
	var body := _registry.get_entity(asteroid_id) as SiteBody
	for id: int in ids:
		if body == null or body.is_queued_for_deletion() or not body.is_mineable():
			_refuse(id, &"no_ore")
			continue
		var job := _new_job(id, &"mine")
		_set_body(job, body)
		_status(id, &"mining")


func _on_transport(ids: Array, target_id: int) -> void:
	for id: int in ids:
		if _nearest_refinery(id) == null:
			_refuse(id, &"no_refinery")
			continue
		var job := _new_job(id, &"transport")
		job["from"] = target_id
		_status(id, &"transport")


func _on_unload(ids: Array, station_key: String) -> void:
	var st := Station.find_by_key(get_parent(), station_key)
	for id: int in ids:
		var rec := Session.record_of_ship(id)
		if rec == null or st == null or not _known(rec, st) or not st in refineries(_registry, Vector3.ZERO):
			_refuse(id, &"no_refinery")
			continue
		var from := int(job_of(id).get("from", 0))
		if from == 0:
			from = rec.controlled_id
		var job := _new_job(id, &"unload")
		job["from"] = from if from != id else 0
		job["station"] = station_key
		_status(id, &"unload")


func _new_job(id: int, kind: StringName) -> Dictionary:
	_drop([id])
	var ship := _ship(id)
	var job := {"kind": kind, "phase": &"load", "point": Vector3.INF, "t": 0.0, "part": 0.0, "moved": 0,
			"from": 0, "station": "", "home": _flat(ship.global_position) if ship != null else Vector3.ZERO}
	_jobs[id] = job
	return job


func _drop(ids: Array) -> void:
	for id in ids:
		if _jobs.erase(int(id)):
			_fire(_ship(int(id)), false)


func _refuse(id: int, why: StringName) -> void:
	_status(id, why)
	if not _jobs.has(id):
		_bus.navigation_order_completed.emit(id)   # an escort is not away for an order that did not start


## The job ends by itself: the ship brakes and holds, an escort goes back to its slot.
func _finish(id: int, why: StringName) -> void:
	_drop([id])
	_bus.request_work_goal.emit(id, {})
	_bus.navigation_order_completed.emit(id)
	_status(id, why)


func _status(id: int, status: StringName, units: int = 0) -> void:
	var ship := _ship(id)
	if ship != null:
		_bus.work_order_changed.emit(ship, status, units)


# ─── Tick ────────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if _jobs.is_empty():
		return
	_perf.begin("Mining.orders")
	for id: int in _jobs.keys():
		var ship := _ship(id)
		if ship == null:   # docked, destroyed or warped away
			_jobs.erase(id)
			continue
		if not _jobs.has(id):
			continue
		var job: Dictionary = _jobs[id]
		job["t"] -= delta
		if job["kind"] == &"mine":
			_mine(id, ship, job)
		else:
			_haul(id, ship, job, delta)
	_perf.end("Mining.orders")


func _mine(id: int, ship: Ship, job: Dictionary) -> void:
	var body := _body(job)
	if body == null and not _rock_waits(job):   # mined out or destroyed: the next one
		body = _next_body(id, ship, String(job["type"]))
		if body == null:
			_finish(id, &"no_ore")
			return
		_set_body(job, body)
	if body == null:
		_fire(ship, false)
		if job["point"] == Vector3.INF:
			_goal(id, job, job["pos"], null)   # the field makes the body again when the ship is near
		return
	if Mining.room(ship, String(body.ore_good())) < 1:
		_fire(ship, false)
		if not _has_hauler(id):
			_finish(id, &"hold_full")
		return
	var at := _flat(body.global_position)
	if job["t"] <= 0.0:
		job["t"] = _BALANCE.group_replan_sec
		var obs := _obstacles(id, body)
		var dist := body.nav_radius + _cfg.mine_standoff_m
		var point: Vector3 = job["point"]
		if point == Vector3.INF or absf(point.distance_to(at) - dist) > _cfg.work_clearance_m or not _clear(point, at, obs):
			point = _spot(at, dist, _flat(ship.global_position) - at, obs)
		_goal(id, job, point, at)
	_fire(ship, _pilot(ship).work_arrived(), at, body.nav_radius)


## Fires the mining beams (only these) that point at the body and reach it.
func _fire(ship: Ship, on: bool, at := Vector3.ZERO, radius := 0.0) -> void:
	for hp: HardpointComponent in beams(ship):
		var to := at - _flat(hp.get_weapon().get_muzzle_pos()) if on else Vector3.ZERO
		hp.order_fire = on and to.length() - radius < _beam_range(hp) \
				and hp.get_aim_direction().angle_to(to) < asin(clampf(radius * 0.8 / maxf(to.length(), 0.001), 0.0, 1.0))


func _haul(id: int, ship: Ship, job: Dictionary, delta: float) -> void:
	match job["phase"]:
		&"load":
			_load(id, ship, job, delta)
		&"haul":
			_unload(id, ship, job, delta)
		&"home":
			if _pilot(ship).work_arrived():
				_finish(id, &"done")


func _load(id: int, ship: Ship, job: Dictionary, delta: float) -> void:
	var from := _ship(int(job["from"]))
	var one_trip: bool = job["kind"] == &"unload"
	var rec := Session.record_of_ship(id)
	if from == null and not one_trip and (rec == null or not rec.owns(int(job["from"]))):
		_finish(id, &"lost")
		return
	var has := not Mining.ores(ship.cargo).is_empty()
	var full := _full(ship)
	if full or (one_trip and (from == null or Mining.ores(from.cargo).is_empty())):
		if not has:
			_finish(id, &"hold_full" if full else &"no_ore")
			return
		var st := _nearest_refinery(id) if job["station"] == "" else Station.find_by_key(get_parent(), job["station"])
		if st == null:
			_finish(id, &"no_refinery")
			return
		job.merge({"phase": &"haul", "point": Vector3.INF, "t": 0.0, "part": 0.0, "to": st.station_key, "moved": 0}, true)
		return
	if from == null:
		return   # the followed ship is docked: wait here
	var gap := _flat(ship.global_position).distance_to(_flat(from.global_position))
	if gap <= _cfg.transport_take_range_m:
		var n := _whole(job, delta)
		if n > 0:
			_take(from, ship, n)
	if job["t"] <= 0.0:
		job["t"] = _BALANCE.group_replan_sec
		var at := _flat(from.global_position)
		var point: Vector3 = job["point"]
		if point == Vector3.INF or point.distance_to(at) > _cfg.transport_take_range_m * 0.9:
			# Behind the followed ship: out of its beam.
			_goal(id, job, _spot(at, _cfg.follow_distance_m, _flat(from.global_transform.basis.z), _obstacles(id)), null)


func _unload(id: int, ship: Ship, job: Dictionary, delta: float) -> void:
	var st := Station.find_by_key(get_parent(), job["to"])
	var rec := Session.record_of_ship(id)
	if st == null or rec == null:
		_finish(id, &"no_refinery")
		return
	var at := st.nav_center()
	var p := _flat(ship.global_position)
	if job["point"] == Vector3.INF:
		_goal(id, job, _spot(at, st.nav_radius + _cfg.unload_range_m * 0.5, p - at, _obstacles(id, st)), null)
	if p.distance_to(at) <= st.nav_radius + _cfg.unload_range_m:
		var hold := ship.cargo.duplicate()
		var left := _whole(job, delta)
		for g: String in Mining.ores(hold):
			var n := mini(left, int(hold[g]))
			if n <= 0:
				break
			left -= n
			job["moved"] += n
			_add(hold, g, -n)
			rec.store_goods(st.station_key, g, n)
		if hold != ship.cargo:
			_set_cargo(ship, hold)
	if not Mining.ores(ship.cargo).is_empty():
		return
	_status(id, &"unloaded", int(job["moved"]))
	_bus.station_goods_changed.emit(rec.peer_id, st.station_key)
	job.merge({"phase": &"load", "point": Vector3.INF, "t": 0.0, "part": 0.0}, true)
	if job["kind"] == &"unload":
		job["phase"] = &"home"
		var from := _ship(int(job["from"]))
		var home: Vector3 = _flat(from.global_position) if from != null else job["home"]
		_goal(id, job, _spot(home, _cfg.follow_distance_m, p - home, _obstacles(id)), null)


# ─── Ore ─────────────────────────────────────────────────────────────────────

## Whole units of this tick at the transfer rate.
func _whole(job: Dictionary, delta: float) -> int:
	job["part"] = float(job["part"]) + _cfg.transfer_units_per_sec * delta
	var n := floori(job["part"])
	job["part"] -= n
	return n


func _take(from: Ship, to: Ship, n: int) -> void:
	var a := from.cargo.duplicate()
	var moved := false
	for g: String in Mining.ores(a):
		var k := mini(mini(n, int(a[g])), Mining.room(to, g))
		if k <= 0:
			continue
		n -= k
		moved = true
		_add(a, g, -k)
		var b := to.cargo.duplicate()
		_add(b, g, k)
		_set_cargo(to, b)
	if moved:
		_set_cargo(from, a)


static func _add(cargo: Dictionary, good: String, n: int) -> void:
	cargo[good] = int(cargo.get(good, 0)) + n
	if int(cargo[good]) <= 0:
		cargo.erase(good)


func _set_cargo(ship: Ship, cargo: Dictionary) -> void:
	ship.set_cargo(cargo)
	var rec := Session.record_of_ship(ship.net_id)
	if rec != null and rec.controlled_id == ship.net_id:
		Session.economy.send_cargo(rec.peer_id, ship.net_id, ship.cargo, ship.cargo_volume)


## No room for one more unit of any ore.
static func _full(ship: Ship) -> bool:
	for g: String in ContentRegistry.goods:
		if Mining.is_ore(g) and Mining.room(ship, g) > 0:
			return false
	return true


func _has_hauler(id: int) -> bool:
	return _jobs.values().any(func(j: Dictionary) -> bool: return j["kind"] == &"transport" and int(j["from"]) == id)


# ─── Bodies and stations ─────────────────────────────────────────────────────

func _set_body(job: Dictionary, body: SiteBody) -> void:
	job.merge({"body": body.net_id, "cell": int(body.look.get("field_cell", -1)) if body.look.has("field_cell") else null,
			"site_key": String(body.look.get("site_key", "")), "pos": _flat(body.global_position),
			"type": String(body.look["ore_type"]), "point": Vector3.INF, "t": 0.0}, true)


## The body of the job now. A field frees and remakes the bodies of its rocks, so a field rock is found by cell.
func _body(job: Dictionary) -> SiteBody:
	var b := _registry.get_entity(int(job["body"])) as SiteBody
	if (b == null or b.is_queued_for_deletion()) and _rock_waits(job):
		b = AsteroidField.of(self, job["site_key"]).body_of(job["cell"])
		if b != null:
			job["body"] = b.net_id
	return b if b != null and not b.is_queued_for_deletion() and b.is_mineable() else null


## The rock still exists in its field, with or without a body.
func _rock_waits(job: Dictionary) -> bool:
	if job["cell"] == null:
		return false
	var fld := AsteroidField.of(self, job["site_key"])
	return fld != null and fld.rock_exists(job["cell"])


## The nearest scanned body of `type` in range that no other ship of a Mine order works on; else a shared one.
func _next_body(id: int, ship: Ship, type: String) -> SiteBody:
	var rec := Session.record_of_ship(id)
	if rec == null:
		return null
	var taken := _jobs.keys().filter(func(k: int) -> bool: return k != id).map(func(k: int) -> int: return int(_jobs[k].get("body", 0)))
	var best: SiteBody = null
	var best_d := INF
	for a: Node in _registry.query(&"asteroid"):
		var b := a as SiteBody
		if b == null or b.is_queued_for_deletion() or String(b.look.get("ore_type", "")) != type or not b.is_scanned(rec.ore_scans):
			continue
		var d := _flat(b.global_position).distance_to(_flat(ship.global_position))
		if d > _cfg.mine_retarget_range_m:
			continue
		if b.net_id in taken:
			d += _cfg.mine_retarget_range_m
		if d < best_d:
			best = b
			best_d = d
	return best


func _nearest_refinery(id: int) -> Station:
	var ship := _ship(id)
	var rec := Session.record_of_ship(id)
	if ship == null or rec == null:
		return null
	for st: Station in refineries(_registry, _flat(ship.global_position)):
		if _known(rec, st):
			return st
	return null


## A station that is not from a site is always known (system-sites.md §6).
func _known(rec: PlayerRecord, st: Station) -> bool:
	var inst := get_parent() as LocationInstance
	return st.site_key == "" or inst == null or st.site_key in DiscoveryService.visible_keys(rec, inst.definition)


# ─── Hold points ─────────────────────────────────────────────────────────────

## Rocks and stations without `target`, and the hold points of the other jobs.
func _obstacles(id: int, target: Node = null) -> Array:
	var out := GroupPath.obstacles(_registry, 0.0)
	if target != null:
		var c: Vector3 = target.nav_center() if target is Station else _flat(target.global_position)
		out = out.filter(func(o: Array) -> bool: return (o[0] as Vector3).distance_squared_to(c) > 1.0)
	for k: int in _jobs:
		if k != id and _jobs[k]["point"] != Vector3.INF:
			out.append([_jobs[k]["point"], _cfg.work_clearance_m])
	return out


## The first free point at `dist` from `at`, from the direction `dir` outwards in steps of 15°. A free point has
## the clearance and a clear line to `at`. All blocked: the point in the direction `dir`.
func _spot(at: Vector3, dist: float, dir: Vector3, obs: Array) -> Vector3:
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.BACK
	for k in 24:
		var p := at + dir.rotated(Vector3.UP, deg_to_rad(15.0 * ceilf(k * 0.5) * (1.0 if k % 2 == 0 else -1.0))) * dist
		if _clear(p, at, obs):
			return p
	return at + dir * dist


func _clear(p: Vector3, at: Vector3, obs: Array) -> bool:
	return GroupPath.push_out(p, obs, _cfg.work_clearance_m).is_equal_approx(p) \
			and GroupPath.first_block(p, at, obs, 0.0) < 0


func _goal(id: int, job: Dictionary, point: Vector3, aim: Variant) -> void:
	job["point"] = point
	_bus.request_work_goal.emit(id, {"point": point, "aim": aim})


func _pilot(ship: Ship) -> AIPilot:
	return ship.get_node("AIPilot") as AIPilot


func _ship(id: int) -> Ship:
	var s := _registry.get_entity(id) as Ship
	return s if s != null and not s.is_queued_for_deletion() and s.is_inside_tree() else null


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
