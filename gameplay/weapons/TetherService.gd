extends Node
class_name TetherService

## Grapple cables and tractor beams of one location instance (system-tethers_and_disruption.md §5-§7).
## Server only. Moves bodies with forces only, equal and opposite on both ends. Not saved.

const CFG: TetherConfig = preload("res://data/tether_config.tres")
const LASERS: Array[String] = ["energy_beam", "energy_pulse"]
## Spring and damping limits per unit of reduced mass, so a light rock stays stable.
const _K_LIMIT := 0.02
const _C_LIMIT := 0.25


class Tether:
	var owner: Ship
	var hp: HardpointComponent
	var body: PhysicsBody3D
	var def: WeaponDefinition
	var anchor: Vector3      # hook point in body space
	var length := 0.0        # cable only
	var line_hp := 0.0
	var tension := 0.0       # 0..1 of break_force
	var brake_left := 0.0    # cable only: the reel still pays out (§6 slack)

	func stat(key: String) -> float:
		return float(def.stats.get(key, 0.0))


var _bus: LocationEventBus
var _tethers: Dictionary = {}   # "ship net_id:hardpoint id" -> Tether
var _hooks: Array = []          # hooks in flight: {owner_id, hp, weapon_id, origin, velocity, t, life}
var _bounces: Array = []        # hooks glancing off: {hp, weapon_id, point, velocity, left (s)}
var _retracts: Array = []       # hooks reeling back: {hp, left (m), speed}
var _report := 0.0


func _ready() -> void:
	name = "TetherService"
	_bus = LocationEventBus.of(self)
	_bus.request_tether.connect(_on_request_tether)
	_bus.projectile_impact.connect(_on_impact)
	_bus.hitscan_resolved.connect(_on_hitscan)
	_bus.request_tractor_toggle.connect(_on_tractor_toggle)
	_bus.request_tether_release.connect(_on_release)


## The tether of this hardpoint, or null.
func tether_of(ship: Ship, hp_id: String) -> Tether:
	return _tethers.get("%d:%s" % [ship.net_id, hp_id])


## tether_attached arguments of every live tether (for a peer that enters the location).
func announcements() -> Array:
	return _tethers.values().filter(func(t: Tether) -> bool: return _end_reason(t) == &"").map(_args)


func _args(t: Tether) -> Array:
	return [t.owner, t.hp.hardpoint_id, t.body, t.anchor, t.body.global_transform * t.anchor, t.def.weapon_id]


# ─── Attach ──────────────────────────────────────────────────────────────────

func _on_request_tether(owner_id: int, hp_id: String, weapon_id: String, origin: Vector3, velocity: Vector3) -> void:
	var ship := _bus.registry.get_entity(owner_id) as Ship
	if ship == null:
		return
	for hp: HardpointComponent in ship.get_hardpoints():
		if hp.hardpoint_id == hp_id:
			hp.get_weapon().tethered = true   # busy until the hook holds and ends, or is back
			_hooks.append({"owner_id": owner_id, "hp": hp, "weapon_id": weapon_id, "origin": origin,
				"velocity": velocity, "t": 0.0, "life": hp.get_weapon().projectile_lifetime})
			_bus.tether_hook.emit(ship, hp_id, weapon_id, &"fired", origin, velocity)
			return


## The hook is a ProjectileManager shot: its impact is the attach point.
func _on_impact(point: Vector3, weapon_id: String, owner_id: int, target: Node) -> void:
	for i in _hooks.size():
		var h: Dictionary = _hooks[i]
		if h["owner_id"] != owner_id or h["weapon_id"] != weapon_id:
			continue
		_hooks.remove_at(i)
		var hp: HardpointComponent = h["hp"]
		if not is_instance_valid(hp) or not is_instance_valid(hp.owner_ship):
			return
		var ship: Ship = hp.owner_ship
		var body := target as PhysicsBody3D
		if body == null or body.is_queued_for_deletion() or tether_of(ship, hp.hardpoint_id) != null:
			_bounce(hp, weapon_id, point, h["velocity"], target)
		elif body is Ship and ((body as Ship).active_shield() > 0.0 or (body as Ship).faction == ship.faction):
			_bounce(hp, weapon_id, point, h["velocity"], target)
			_bus.tether_ended.emit(ship, hp.hardpoint_id, &"bounced")
		else:
			_attach(ship, hp, body, point, ContentRegistry.get_weapon(weapon_id))
		return


## The hook hit `target` at `point` and does not hold: it glances off at the reflected angle, coasts
## `bounce_sec` with slack cable, then reels back (§6 bounce). Timing only: no body, no force.
func _bounce(hp: HardpointComponent, weapon_id: String, point: Vector3, velocity: Vector3, target: Node) -> void:
	var v := _flat(velocity)
	var n := _flat(point - (target as Node3D).global_position).normalized() if target is Node3D else Vector3.ZERO
	if n.dot(v) >= 0.0:   # no usable normal: straight back
		n = -v.normalized()
	var glance := (v - 2.0 * v.dot(n) * n) * CFG.bounce_speed_ratio
	_bus.tether_hook.emit(hp.owner_ship, hp.hardpoint_id, weapon_id, &"bounced", point, glance)
	if CFG.bounce_sec <= 0.0:
		_retract(hp, weapon_id, point)
	else:
		_bounces.append({"hp": hp, "weapon_id": weapon_id, "point": point, "velocity": glance, "left": CFG.bounce_sec})


## The hook stopped at `point` without a hold: it reels back; the launcher is busy until it is back (§6).
func _retract(hp: HardpointComponent, weapon_id: String, point: Vector3) -> void:
	var w := hp.get_weapon()
	_bus.tether_hook.emit(hp.owner_ship, hp.hardpoint_id, weapon_id, &"retract", point, Vector3.ZERO)
	var speed := float(ContentRegistry.get_weapon(weapon_id).stats.get("retract_speed_mps", 0.0))
	var left := _flat(point - w.get_muzzle_pos()).length()
	if speed <= 0.0 or left <= 0.0:
		w.tethered = false
		return
	_retracts.append({"hp": hp, "left": left, "speed": speed})


func _attach(ship: Ship, hp: HardpointComponent, body: PhysicsBody3D, point: Vector3, def: WeaponDefinition) -> void:
	var t := Tether.new()
	t.owner = ship
	t.hp = hp
	t.body = body
	t.def = def
	t.anchor = body.global_transform.affine_inverse() * point
	if def.archetype == "grapple":
		t.line_hp = t.stat("line_hp")
		t.length = clampf(_flat(point - hp.get_weapon().get_muzzle_pos()).length(), CFG.reel_min_m, _max_length(t))
		t.brake_left = t.stat("brake_sec")
	hp.get_weapon().tethered = true
	_tethers["%d:%s" % [ship.net_id, hp.hardpoint_id]] = t
	_bus.tether_attached.emit.callv(_args(t))
	if body is Ship:
		_bus.ship_damaged.emit(body, ship, 0.0)   # a hook or lock counts as an attack


func _on_tractor_toggle(ship_id: int) -> void:
	var ship := _bus.registry.get_entity(ship_id) as Ship
	if ship == null:
		return
	var held := false
	for key: String in _tethers.keys():
		var t: Tether = _tethers[key]
		if t.owner == ship and t.def.archetype == "tractor":
			_end(key, &"released")
			held = true
	if held:
		return
	var mounts := ship.get_hardpoints().filter(func(hp: HardpointComponent) -> bool:
		return hp.get_weapon().archetype == "tractor" and hp.damage_state != "destroyed")
	if mounts.is_empty():
		return
	var why := &"sensors"
	if ship.has_lock() and ship.system_on(&"weapons"):
		why = &"no_target"
		var body := _pick(ship)
		if body != null:
			for hp: HardpointComponent in mounts:
				var to := _flat(body.global_position - ship.global_position)
				if to.length() > float(ContentRegistry.get_weapon(hp.get_weapon().weapon_id).stats.get("range", 0.0)):
					why = &"out_of_range"
				elif not _in_arc(hp, body.global_position):
					why = &"out_of_arc"
				else:
					_attach(ship, hp, body, body.global_position, ContentRegistry.get_weapon(hp.get_weapon().weapon_id))
					return
	_bus.tether_ended.emit(ship, "", why)


## The detected ship or asteroid nearest the aim point of `ship`, or null.
func _pick(ship: Ship) -> PhysicsBody3D:
	var best: PhysicsBody3D = null
	var best_d := INF
	for kind: StringName in [&"ship", &"asteroid"]:
		for e: Node3D in _bus.registry.query(kind):
			var body := e as PhysicsBody3D
			if body == null or body == ship or not body.is_inside_tree() or body.is_queued_for_deletion() or not _detected(ship, body):
				continue
			var d := _flat(body.global_position - ship.input_aim_target).length()
			var radius := float(body.get(&"nav_radius")) if body is Asteroid else 0.0
			if d <= CFG.pick_radius_m + radius and d < best_d:
				best = body
				best_d = d
	return best


## False for a hidden object that the owner has not found by a scan.
func _detected(ship: Ship, body: PhysicsBody3D) -> bool:
	var site := body as SiteBody
	if site == null or not bool(site.look.get("hidden_until_scanned", false)):
		return true
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	if rec == null:
		return false
	var key := String(site.look.get("site_key", ""))
	return rec.scanned_objects.has(site.net_id) if key == "" else rec.discovered_sites.has(key)


func _in_arc(hp: HardpointComponent, at: Vector3) -> bool:
	var base := hp.turret._base_forward() if hp.turret != null else hp._base_forward()
	var arc := hp.turret.fire_arc_degrees if hp.turret != null else hp.fire_arc_degrees
	var from := (hp.get_parent() as Node3D).global_position
	return arc >= 360.0 or base.angle_to(_flat(at - from)) <= deg_to_rad(arc * 0.5)


# ─── End ─────────────────────────────────────────────────────────────────────

func _on_release(ship_id: int) -> void:
	for key: String in _tethers.keys():
		if is_instance_valid(_tethers[key].owner) and (_tethers[key] as Tether).owner.net_id == ship_id:
			_end(key, &"released")


func _end_reason(t: Tether) -> StringName:
	for end in [t.owner, t.body]:
		if not is_instance_valid(end) or not end.is_inside_tree() or end.is_queued_for_deletion():
			return &"lost"
		if end is Ship and (end as Ship).warp_state == "IN_TRANSIT":
			return &"warp"
	if not is_instance_valid(t.hp) or t.hp.damage_state == "destroyed":
		return &"lost"
	return &""


func _end(key: String, why: StringName) -> void:
	var t: Tether = _tethers[key]
	_tethers.erase(key)
	if is_instance_valid(t.hp) and t.hp.get_weapon() != null:
		t.hp.get_weapon().tethered = false
		t.hp.get_weapon().reload(t.stat("reload_sec"))
	if is_instance_valid(t.owner):
		_bus.tether_ended.emit(t.owner, t.hp.hardpoint_id if is_instance_valid(t.hp) else "", why)


# ─── Forces ──────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	for i in range(_hooks.size() - 1, -1, -1):
		var h: Dictionary = _hooks[i]
		h["t"] += delta
		if not is_instance_valid(h["hp"]) or not is_instance_valid((h["hp"] as HardpointComponent).owner_ship):
			_hooks.remove_at(i)
		elif h["t"] > h["life"] + CFG.hook_miss_grace_sec:
			_hooks.remove_at(i)   # missed: it stopped at max range
			_retract(h["hp"], h["weapon_id"], h["origin"] + h["velocity"] * h["life"])
	for i in range(_bounces.size() - 1, -1, -1):
		var g: Dictionary = _bounces[i]
		var ghp: HardpointComponent = g["hp"]
		if not is_instance_valid(ghp) or not is_instance_valid(ghp.owner_ship):
			_bounces.remove_at(i)
			continue
		# Speed falls linearly to 0; never past range from the muzzle.
		var m := ghp.get_weapon().get_muzzle_pos()
		var p: Vector3 = g["point"] + g["velocity"] * (g["left"] / CFG.bounce_sec) * delta
		var reach := float(ContentRegistry.get_weapon(g["weapon_id"]).stats.get("range", 0.0))
		g["point"] = Vector3(m.x, p.y, m.z) + _flat(p - m).limit_length(reach)
		g["left"] -= delta
		if g["left"] <= 0.0:
			_bounces.remove_at(i)
			_retract(ghp, g["weapon_id"], g["point"])
	for i in range(_retracts.size() - 1, -1, -1):
		var r: Dictionary = _retracts[i]
		r["left"] -= r["speed"] * delta
		if not is_instance_valid(r["hp"]):
			_retracts.remove_at(i)
		elif r["left"] <= 0.0:
			_retracts.remove_at(i)
			(r["hp"] as HardpointComponent).get_weapon().tethered = false
	if _tethers.is_empty():
		return
	PerformanceMonitor.begin("Physics.tethers")
	_report -= delta
	var report := _report <= 0.0
	if report:
		_report = 1.0 / CFG.tension_report_hz
	for key: String in _tethers.keys():
		var t: Tether = _tethers[key]
		var why := _end_reason(t)
		if why == &"" and not t.owner.drain_power(t.stat("power_draw_per_sec"), delta):
			why = &"no_power"
		if why == &"" and t.def.archetype == "tractor" and not t.owner.has_lock():
			why = &"sensors"   # §3: sensors off (or jammed, system-jamming.md §7) drops the lock
		if why == &"":
			if t.body is Ship and t.stat("disruption_per_sec") > 0.0:
				var target := t.body as Ship
				target.disrupt_all(t.stat("disruption_per_sec") * target.disruption_scale() * delta)
			why = _pull(t, delta) if t.def.archetype == "tractor" else _cable(t, delta)
		if why != &"":
			_end(key, why)
		elif report and t.def.archetype == "grapple":
			_bus.tether_tension.emit(t.owner, t.hp.hardpoint_id, t.tension, t.length)
	PerformanceMonitor.end("Physics.tethers")


## Slack up to its length, then a stiff damped spring at the hook point. Returns an end reason.
func _cable(t: Tether, delta: float) -> StringName:
	var a := _flat(t.hp.get_weapon().get_muzzle_pos())
	var b := _flat(t.body.global_transform * t.anchor)
	var d := a.distance_to(b)
	var n := (b - a) / maxf(d, 0.001)
	var break_force := t.stat("break_force")
	if t.brake_left > 0.0:   # §6: the reel still pays out after the hit, from muzzle speed down to 0
		t.length = minf(_max_length(t), t.length + t.stat("muzzle_speed") * t.brake_left / t.stat("brake_sec") * delta)
		t.brake_left -= delta
	elif t.owner.system_on(&"weapons") and t.tension * break_force < t.stat("reel_force") and t.hp.should_fire(t.owner.input_fire):
		t.length = maxf(CFG.reel_min_m, t.length - t.stat("reel_speed_mps") * delta)
	var force := 0.0
	if d > t.length:
		var m := _reduced_mass(t.owner, t.body)
		var k := minf(t.stat("stiffness"), m * _K_LIMIT / (delta * delta))
		var c := minf(t.stat("damping"), m * _C_LIMIT / delta)
		force = maxf(0.0, k * (d - t.length) + c * (_velocity_at(t.body, b) - _velocity_at(t.owner, a)).dot(n))
	t.tension = force / break_force
	if force > break_force:
		return &"broken"
	if force > 0.0:
		_push(t.owner, n * force, a)
		_push(t.body, -n * force, b)
	return &""


static func _max_length(t: Tether) -> float:
	return maxf(t.stat("range"), CFG.reel_min_m)


## Constant force toward the hold distance, damped near it. Returns an end reason.
func _pull(t: Tether, delta: float) -> StringName:
	var a := _flat(t.owner.global_position)
	var b := _flat(t.body.global_position)
	var d := a.distance_to(b)
	if d > t.stat("range"):
		return &"out_of_range"
	var n := (b - a) / maxf(d, 0.001)
	var m := _reduced_mass(t.owner, t.body)
	var pull := t.stat("pull_force")
	var response := maxf(CFG.tractor_settle_sec, delta * 4.0)
	var err := d - t.stat("hold_distance_m") - (float(t.body.get(&"nav_radius")) if t.body is Asteroid else 0.0)
	var rel := _velocity_at(t.body, b) - _velocity_at(t.owner, a)
	# Closing speed wanted: the braking curve far out, linear near the hold point.
	var want := signf(err) * minf(sqrt(pull / m * absf(err)), absf(err) * CFG.tractor_settle_gain)
	var radial := clampf((want + rel.dot(n)) * m / response, -pull, pull)
	var force := -n * radial
	if absf(err) < t.stat("hold_distance_m"):
		force -= (rel - n * rel.dot(n)) * m / response   # no orbit at the hold point
	force = force.limit_length(pull)
	_push(t.body, force, b)
	_push(t.owner, -force, a)
	t.tension = force.length() / pull
	return &""


static func _dynamic(body: PhysicsBody3D) -> RigidBody3D:
	var r := body as RigidBody3D
	return null if r == null or r.freeze else r


static func _reduced_mass(a: PhysicsBody3D, b: PhysicsBody3D) -> float:
	var inv := 0.0
	for body: PhysicsBody3D in [a, b]:
		var r := _dynamic(body)
		if r != null:
			inv += 1.0 / r.mass
	return 1.0 / maxf(inv, 1e-9)


static func _velocity_at(body: PhysicsBody3D, point: Vector3) -> Vector3:
	var r := _dynamic(body)
	return Vector3.ZERO if r == null else _flat(r.linear_velocity + r.angular_velocity.cross(_flat(point - r.global_position)))


## A static body takes no force: only the other end moves.
static func _push(body: PhysicsBody3D, force: Vector3, point: Vector3) -> void:
	var r := _dynamic(body)
	if r != null:
		r.apply_force(force, _flat(point - r.global_position))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# ─── Cable cutting ───────────────────────────────────────────────────────────

## Only lasers damage a cable. The owner of the cable does not cut it with its own guns.
func _on_hitscan(origin: Vector3, end: Vector3, _hit: bool, weapon_id: String, owner_id: int, _hp_id: String) -> void:
	if _tethers.is_empty():
		return
	var def := ContentRegistry.get_weapon(weapon_id)
	if def == null or not def.archetype in LASERS or def.damage_type == "emp":
		return
	var damage := float(def.stats.get("damage", 0.0))
	if damage <= 0.0:
		damage = float(def.stats.get("damage_per_second", 0.0)) * get_physics_process_delta_time()
	for key: String in _tethers.keys():
		var t: Tether = _tethers[key]
		if t.def.archetype != "grapple" or _end_reason(t) != &"" or t.owner.net_id == owner_id:
			continue
		var a := _flat(t.hp.get_weapon().get_muzzle_pos())
		var b := _flat(t.body.global_transform * t.anchor)
		var near := Geometry3D.get_closest_points_between_segments(_flat(origin), _flat(end), a, b)
		if near[0].distance_to(near[1]) > CFG.cut_radius_m \
				or minf(near[1].distance_to(a), near[1].distance_to(b)) < CFG.cut_end_margin_m:
			continue
		t.line_hp -= damage
		if t.line_hp <= 0.0:
			_end(key, &"cut")
