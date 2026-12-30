extends Node3D
class_name GuidedProjectilePool

## Runs the `thrust` projectiles (Missile bodies) of one location instance, server only: forces, hit rays and
## triggers in one loop (system-guided_missiles.md §7, §9). A missile is made at launch and freed at its end.

const _BALANCE = preload("res://core/resources/default_balance.tres")
const _MAX_PIERCE := 8   # bodies one missile passes in one physics step
## XZ distance from the location centre past which missiles are removed (radius + lost_margin).
## 0 = off. Set by LocationInstance.install_services.
var lost_radius: float = 0.0

var _missiles: Array[Missile] = []
var _reported_count: int = 0   # this pool's share of ProjectileManager.guided_active_count
var _full_warned := false
var _event_bus: LocationEventBus = null
var _perf: Node = null


func _ready() -> void:
	_event_bus = LocationEventBus.of(self)
	_perf = PerformanceMonitor
	_event_bus.request_spawn_guided.connect(_on_request_spawn_guided)


func _exit_tree() -> void:
	_perf.add_count("ProjectileManager.guided_active_count", -_reported_count)
	_reported_count = 0


func _physics_process(delta: float) -> void:
	if not _missiles.is_empty():
		_perf.begin("ProjectileManager.collision_checks")
		for m: Missile in _missiles.duplicate():
			if _live(m):
				_sweep(m, delta)
		_perf.end("ProjectileManager.collision_checks")
		_perf.begin("ProjectileManager.guided_update")
		var jammers := _event_bus.registry.query(&"ship").filter(func(s: Node) -> bool: return s is Ship and (s as Ship).jammer_on)
		for m: Missile in _missiles.duplicate():
			if _live(m):
				_step(m, delta, jammers)
		_missiles = _missiles.filter(_live)
		_perf.end("ProjectileManager.guided_update")
	_perf.add_count("ProjectileManager.guided_active_count", _missiles.size() - _reported_count)
	_reported_count = _missiles.size()


static func _live(m: Variant) -> bool:
	return is_instance_valid(m) and not (m as Missile).is_queued_for_deletion()


func get_active_count() -> int:
	return _missiles.filter(_live).size()


# ─── Launch and end ──────────────────────────────────────────────────────────

func _on_request_spawn_guided(from: Vector3, ship_velocity: Vector3, depth: int, projectile_id: String, owner_id: int,
		heading: Vector3, scale := 1.0) -> void:
	var def := ContentRegistry.get_projectile(projectile_id)
	if def == null:
		return
	if _missiles.size() >= _BALANCE.missile_max_live:
		if not _full_warned:
			push_warning("[GuidedProjectilePool] %d missiles live: launches dropped" % _missiles.size())
		_full_warned = true
		return
	var m := Missile.new()
	m.name = "Missile"
	m.owner_id = owner_id
	m.depth = depth
	m.scale_by = scale
	var launcher := _event_bus.registry.get_entity(owner_id) as Ship
	if launcher != null:
		m.faction = launcher.faction
		m.exclude = [launcher.get_rid()]
	m.setup(def, from, atan2(-heading.x, -heading.z), ship_velocity)
	_event_bus.registry.register(m, &"missile")
	get_parent().add_child(m, true)
	_missiles.append(m)
	_event_bus.missile_launched.emit(m)


## Shot down: its `destroyed` triggers run, then it is gone. Also `lost_target` self-destruct.
func destroy(m: Missile) -> void:
	_remove(m)
	for i in m.def.triggers.size():
		if m.def.triggers[i].condition == "destroyed":
			_fire(m, i, null)


func _remove(m: Missile) -> void:
	m.hit_points = 0.0   # its own blast does not find it
	m.queue_free()


# ─── Triggers ────────────────────────────────────────────────────────────────

func _step(m: Missile, delta: float, jammers: Array) -> void:
	if lost_radius > 0.0 and m.global_position.length_squared() > lost_radius * lost_radius:
		_remove(m)
		return
	var before := m.age
	m.age += delta
	for i in m.def.triggers.size():
		var t := m.def.triggers[i]
		if (t.condition == "time" and before < t.value and m.age >= t.value) \
				or (t.condition == "interval" and t.value > 0.0 and floorf(m.age / t.value) > floorf(before / t.value)):
			if t.has_result("end"):
				_remove(m)
			_fire(m, i, null)
			if not _live(m):
				return
	if not m.fly(delta, jammers):
		destroy(m)


## Runs one trigger that is not an impact. `target`: the ship that is near, or null.
func _fire(m: Missile, index: int, target: Node) -> void:
	m.busy = true
	_event_bus.projectile_triggered.emit(m.global_position, m.projectile_id, index, m.owner_id, target, m.velocity_xz, m.depth, m.scale_by)
	m.busy = false


## Hits, distance and proximity on the way since the last tick.
func _sweep(m: Missile, delta: float) -> void:
	var from := m.swept_from
	var to := m.global_position * Vector3(1, 0, 1)
	m.swept_from = to
	var step := from.distance_to(to)
	var before := m.travelled
	m.travelled += step
	var pool := get_parent().get_node("ProjectileManager")
	if step >= 0.01 and not _hits(m, from, to, delta, pool):
		return
	for i in m.def.triggers.size():
		var t := m.def.triggers[i]
		var near: Node = null
		if t.condition == "distance":
			if before >= t.value or m.travelled < t.value:
				continue
		elif t.condition == "proximity" and not m.proximity_fired.has(i):
			near = pool.call(&"ShipNearMissile", to, t.value, m.faction, m.exclude[0] if not m.exclude.is_empty() else RID())
			if near == null and not (m.def.hits_projectiles and pool.call(&"ProjectileNear", from, to, m.owner_id, m.faction, t.value)):
				continue
			m.proximity_fired[i] = true
		else:
			continue
		if t.has_result("end"):
			_remove(m)
		_fire(m, i, near)
		if not _live(m):
			return


## False when the missile ended.
func _hits(m: Missile, from: Vector3, to: Vector3, delta: float, pool: Node) -> bool:
	var space := get_world_3d().direct_space_state
	for n in _MAX_PIERCE:
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = m.exclude
		var hit := space.intersect_ray(query)
		var end: Vector3 = hit["position"] * Vector3(1, 0, 1) if not hit.is_empty() else to
		if m.def.hits_projectiles:
			var meet: Variant = pool.call(&"MissileHitsProjectile", from, end, m.owner_id, m.faction, m.projectile_id, m.scale_by)
			if meet != null:
				var goes_on := m.def.fate("projectile") == "pierce"
				_impact(m, null, meet, -m.velocity_xz.normalized(), not goes_on)
				if not goes_on or not _live(m):
					return false
		if hit.is_empty():
			return true
		var body := hit["collider"] as Node
		var fate := m.def.fate(SurfaceData.of(body))
		_impact(m, body, end, hit["normal"], not fate in ["pierce", "reflect"])
		if not _live(m):
			return false
		if fate == "reflect":
			m.bounce(hit["normal"], delta)
			return true
		m.exclude.append(hit["rid"])
	return true


func _impact(m: Missile, body: Node, at: Vector3, normal: Vector3, ends: bool) -> void:
	var velocity := m.velocity_xz
	if ends:
		_remove(m)
	m.busy = true
	_event_bus.projectile_impact.emit(at, m.projectile_id, m.owner_id, body, normal, velocity, m.scale_by, m.depth)
	m.busy = false
