extends Node3D

## Headless check of the grapple, electrified grapple and tractor beam
## (system-tethers_and_disruption.md §5-§7). Prints [TetherCheck] and quits 0 on PASS.

const MOUNT := "donut_hp_wing_port"
const TRACTOR_SHIP := "tractor"   # _ship: the tractor beam module values, no weapon

var _fails := 0
var _ended: Array = []      # [ship, reason]
var _attached: Array = []   # [ship, body]
var _hooks: Array = []      # [ship, state, point, velocity]
var _requests := 0          # request_tether count
var _factory: ShipFactory
var _bus: LocationEventBus
var _service: TetherService


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("[TetherCheck] FAIL: ", what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


## A fighter at `at`, AI off, no flight assist, no drag, no shield regen.
func _ship(at: Vector3, weapon := "") -> Ship:
	var tractor := weapon == TRACTOR_SHIP
	if tractor:
		weapon = ""
	var loadout := {} if weapon == "" else {"weapons": {MOUNT: weapon}, "fire_groups": {MOUNT: [2]}}
	var s: Ship = _factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", at, "independent" if weapon != "" or tractor else "civic_transit_union", false, loadout, "default", self)
	await _frames(3)
	if tractor:   # this class has no module slot: the module's ship stats, set directly
		var module: Dictionary = ContentRegistry.get_module("tractor_beam").stats
		for stat: String in module:
			s.set(stat, module[stat])
	for c in s.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	s.input_forward = 0.0   # the AI may have written inputs before it was stopped
	s.input_strafe = 0.0
	s.input_fire.fill(false)
	s.alignment_drag_base = 0.0
	s.alignment_drag_current = 0.0
	s.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	s.linear_damp = 0.0
	s.shield_regen_rate = 0.0
	s.shield_hp = 0.0
	s.input_aim_target = at + Vector3(0, 0, -1000)
	return s


func _gun(s: Ship) -> HardpointComponent:
	for hp: HardpointComponent in s.get_hardpoints():
		if hp.hardpoint_id == MOUNT:
			return hp
	return null


## Fires the grapple of `s` at `at` and waits for the hook to hit or bounce.
func _fire(s: Ship, at: Vector3) -> void:
	await _until(func() -> bool: return not _gun(s).get_weapon().tethered, 600)   # a missed hook reels back first
	_attached.clear()
	_ended.clear()
	_hooks.clear()
	_gun(s).get_weapon()._fire_cooldown = 0.0
	s.power_current = s.power_capacity
	s.input_aim_target = at
	await _frames(20)   # the gimbal turns
	s.input_fire[1] = true
	await _frames(2)
	s.input_fire[1] = false
	await _until(func() -> bool: return not _attached.is_empty() or not _ended.is_empty(), 60)


func _tether(s: Ship) -> TetherService.Tether:
	var t := _service.tether_of(s, MOUNT)
	return t if t != null else _service.tether_of(s, TetherService.TRACTOR)


## Selects the body at `at` as the target of `s` (the aim point moves only for the selection).
func _select(s: Ship, at: Vector3) -> void:
	var aim := s.input_aim_target
	s.input_aim_target = at
	_bus.request_select_target.emit(s.net_id, 0)
	s.input_aim_target = aim


## Cable slack of `s` (m): length minus the muzzle-to-hook distance.
func _slack(s: Ship) -> float:
	var t := _tether(s)
	var a := _gun(s).get_weapon().get_muzzle_pos()
	var b := t.body.global_transform * t.anchor
	return t.length - Vector2(a.x - b.x, a.z - b.z).length()


## Holds fire until the cable of `s` is taut. True when it got there.
func _take_slack(s: Ship) -> bool:
	s.input_fire[1] = true
	var ok := await _until(func() -> bool: return _tether(s) != null and _slack(s) <= 0.0, 600)
	s.input_fire[1] = false
	return ok


func _clear(ships: Array) -> void:
	for s: Node in ships:
		s.queue_free()
	await _frames(5)


func _ready() -> void:
	_factory = ShipFactory.new()
	add_child(_factory)
	_bus = LocationEventBus.of(self)
	_bus.tether_ended.connect(func(ship: Node, _hp: String, why: StringName) -> void: _ended.append([ship, why]))
	_bus.tether_attached.connect(func(ship: Node, _hp: String, body: Node, _a: Vector3, _p: Vector3, _w: String) -> void: _attached.append([ship, body]))
	_bus.tether_hook.connect(func(ship: Node, _hp: String, _w: String, state: StringName, at: Vector3, v: Vector3) -> void: _hooks.append([ship, state, at, v]))
	_bus.request_tether.connect(func(_o: int, _hp: String, _w: String, _at: Vector3, _v: Vector3) -> void: _requests += 1)
	await _frames(3)
	_service = find_children("*", "TetherService", true, false)[0]

	await _grapple()
	await _miss()
	await _cut()
	await _electric()
	await _tractor()
	await _bodies()
	await _ownership()

	print("[TetherCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(1 if _fails else 0)


func _grapple() -> void:
	var a := await _ship(Vector3.ZERO, "grapple-small")
	var b := await _ship(Vector3(0, 0, -120))

	b.shield_hp = 50.0
	await _fire(a, b.position)
	_expect(_ended.size() == 1 and _ended[0][1] == &"bounced" and _tether(a) == null, "shield bounces the hook: %s" % [_ended])
	await _bounce(a)
	b.shield_hp = 0.0

	await _fire(a, b.global_position)
	_expect(_tether(a) != null and _attached[0][1] == b, "hook attaches without a shield")
	_expect(_gun(a).get_weapon().tethered, "launcher is busy")

	# Slack: the reel brakes after the hit, so the cable keeps paying out, never past range.
	var at_hit := _tether(a).length
	await _frames(int(ceilf(ContentRegistry.get_projectile("grapple_hook-small").cable().brake_sec * Engine.physics_ticks_per_second)) + 2)
	_expect(_tether(a).length > at_hit + 5.0 and _slack(a) > 5.0 and _tether(a).tension == 0.0,
			"the reel pays out after the hit: slack %.1f m (%.1f -> %.1f m)" % [_slack(a), at_hit, _tether(a).length])
	_expect(_tether(a).length <= ContentRegistry.get_projectile("grapple_hook-small").cable().max_length, "cable length within range")
	var slack_len := _tether(a).length
	await _frames(30)
	_expect(_tether(a).length == slack_len, "the slack stays until the owner reels")
	_expect(await _take_slack(a), "hold fire takes the slack in: %.1f m" % _slack(a))

	# Equal and opposite: the total momentum stays while the cable pulls.
	b.apply_central_impulse(Vector3(0, 0, -8) * b.mass)
	await _frames(2)
	var p0 := a.linear_velocity * a.mass + b.linear_velocity * b.mass
	var pulled := await _until(func() -> bool: return a.linear_velocity.z < -1.0, 180)
	_expect(pulled, "the cable drags the owner: %s" % a.linear_velocity)
	await _frames(30)
	var p1 := a.linear_velocity * a.mass + b.linear_velocity * b.mass
	_expect(p0.distance_to(p1) < p0.length() * 0.02, "equal and opposite forces: %s -> %s" % [p0, p1])
	_expect(a.position.y == 0.0 and b.position.y == 0.0, "Y stays 0")

	# Reel: hold fire.
	var length := _tether(a).length
	a.input_fire[1] = true
	await _frames(30)
	a.input_fire[1] = false
	_expect(_tether(a) != null and _tether(a).length < length, "hold fire reels in")

	# Break.
	_ended.clear()
	b.apply_central_impulse((b.position - a.position).normalized() * 200.0 * b.mass)
	await _until(func() -> bool: return not _ended.is_empty(), 180)
	_expect(_ended.size() == 1 and _ended[0][1] == &"broken", "a hard pull breaks the cable: %s" % [_ended])
	_expect(not _gun(a).get_weapon().tethered and _gun(a).get_weapon()._fire_cooldown > 3.0, "reload after a break")

	# Release and power.
	var c := await _ship(Vector3(0, 0, 2000), "grapple-small")
	var d := await _ship(Vector3(0, 0, 1880))
	await _fire(c, d.position)
	_bus.request_tether_release.emit(c.net_id)
	_expect(_tether(c) == null and _ended.back()[1] == &"released", "release")
	await _fire(c, d.position)
	c.power_current = 0.0
	c.power_regen = 0.0
	await _frames(3)
	_expect(_tether(c) == null and _ended.back()[1] == &"no_power", "no power releases: %s" % [_ended])
	c.power_regen = 40.0
	await _fire(c, d.position)
	d.queue_free()
	await _frames(3)
	_expect(_tether(c) == null and _ended.back()[1] == &"lost", "target gone")
	await _clear([a, b, c])


## The hook of `a` just bounced: it glances off at the reflected angle, coasts `bounce_sec`, then reels back;
## the launcher is busy until it is back and the hook stays within range (§6 bounce).
func _bounce(a: Ship) -> void:
	var cable := ContentRegistry.get_projectile("grapple_hook-small").cable()
	var cfg: TetherConfig = TetherService.CFG
	var fired: Vector3 = _hooks[0][3] if _hooks.size() > 0 else Vector3.ZERO
	var ok: bool = _hooks.size() == 2 and _hooks[0][1] == &"fired" and _hooks[1][1] == &"bounced"
	var glance: Vector3 = _hooks[1][3] if ok else Vector3.ZERO
	_expect(ok and glance.dot(fired) < 0.0 and absf(glance.length() - fired.length() * cfg.bounce_speed_ratio) < 1.0,
			"the hook glances back at bounce_speed_ratio: %s" % [_hooks])
	var frames := 0
	while _hooks.size() < 3 and frames < 300:
		await get_tree().physics_frame
		frames += 1
	var coast := frames / float(Engine.physics_ticks_per_second)
	_expect(_hooks.size() == 3 and _hooks[2][1] == &"retract" and absf(coast - cfg.bounce_sec) < 0.05 and _gun(a).get_weapon().tethered,
			"it coasts bounce_sec (%.2f s), then reels back, launcher busy: %s" % [coast, _hooks])
	if _hooks.size() < 3:
		return
	var muzzle := _gun(a).get_weapon().get_muzzle_pos()
	var stop: Vector3 = _hooks[2][2]
	var dist := Vector2(stop.x - muzzle.x, stop.z - muzzle.z).length()
	_expect(dist <= cable.max_length and stop.distance_to(_hooks[1][2]) > 5.0,
			"it coasted %.1f m, %.1f m from the muzzle (range %s)" % [stop.distance_to(_hooks[1][2]), dist, cable.max_length])
	frames = 0
	while _gun(a).get_weapon().tethered and frames < 600:
		await get_tree().physics_frame
		frames += 1
	var back := frames / float(Engine.physics_ticks_per_second)
	var want := dist / cable.retract_speed
	_expect(not _gun(a).get_weapon().tethered and absf(back - want) < 0.1,
			"the launcher is free when the hook is back: %.2f s (want %.2f s)" % [back, want])
	print("[TetherCheck] bounce: glance %.0f m/s, coast %.2f s, retract %.2f s" % [glance.length(), coast, back])


## A hook that hits nothing stops at range and reels back; the launcher cannot fire until it is back.
func _miss() -> void:
	var a := await _ship(Vector3(-4000, 0, 0), "grapple-small")
	var cable := ContentRegistry.get_projectile("grapple_hook-small").cable()
	await _fire(a, a.position + Vector3(0, 0, -1000))
	var flew := await _until(func() -> bool: return _hooks.size() == 2, 120)
	var muzzle := _gun(a).get_weapon().get_muzzle_pos()
	var reach: float = Vector2(_hooks.back()[2].x - muzzle.x, _hooks.back()[2].z - muzzle.z).length() if flew else 0.0
	_expect(flew and _hooks[0][1] == &"fired" and _hooks[1][1] == &"retract" and absf(reach - cable.max_length) < 10.0,
			"a miss stops at max range and reels back: %s, %.1f m" % [_hooks, reach])
	_expect(_ended.is_empty() and _tether(a) == null, "a miss is not a tether")
	# Refire is blocked while it reels back, even with no cooldown.
	var requests := _requests
	_gun(a).get_weapon()._fire_cooldown = 0.0
	a.input_fire[1] = true
	await _frames(10)
	_expect(_requests == requests and _gun(a).get_weapon().tethered, "no refire while the hook reels back")
	var back_frames := cable.max_length / cable.retract_speed * Engine.physics_ticks_per_second
	var back := await _until(func() -> bool: return _requests > requests, int(back_frames) + 30)
	a.input_fire[1] = false
	_expect(back, "it fires again once the hook is back")
	await _frames(5)
	await _clear([a])


func _cut() -> void:
	var a := await _ship(Vector3(4000, 0, 0), "grapple-small")
	var b := await _ship(Vector3(4000, 0, -150))
	var other := await _ship(Vector3(4100, 0, -75))
	await _fire(a, b.position)
	var mid := (a.position + b.position) * 0.5
	var from := mid + Vector3(60, 0, 0)
	var to := mid - Vector3(60, 0, 0)
	var shooter := other.net_id
	var hp := _tether(a).line_hp
	for weapon: String in ["autocannon_shell-small", "emp_pulse-small", "rocket-small"]:
		_bus.hitscan_resolved.emit(from, to, false, weapon, shooter, "", 1.0)
	_bus.hitscan_resolved.emit(from, to, false, "laser_pulse-small", a.net_id, "", 1.0)
	_bus.hitscan_resolved.emit(from + Vector3(0, 0, 500), to + Vector3(0, 0, 500), false, "laser_pulse-small", shooter, "", 1.0)
	_expect(_tether(a) != null and _tether(a).line_hp == hp, "bullets, EMP, own lasers and misses do not damage the cable")
	for i in 3:
		_bus.hitscan_resolved.emit(from, to, false, "laser_pulse-small", shooter, "", 1.0)
	_expect(_tether(a) != null and _tether(a).line_hp < hp, "a laser damages the cable")
	_bus.hitscan_resolved.emit(from, to, false, "laser_pulse-small", shooter, "", 1.0)
	_expect(_tether(a) == null and _ended.back()[1] == &"cut", "lasers cut the cable: %s" % [_ended])
	await _clear([a, b, other])


func _electric() -> void:
	var a := await _ship(Vector3(8000, 0, 0), "grapple_electric-small")
	var b := await _ship(Vector3(8000, 0, -120))
	await _fire(a, b.position)
	var hull := b.hull_hp
	await _frames(180)
	_expect(_tether(a) != null and b.systems.is_disrupted() and b.systems.state(&"engines") != &"normal",
			"the electrified grapple disrupts: %s" % b.systems.level(&"engines"))
	_expect(b.hull_hp == hull and not a.systems.is_disrupted(), "no hull damage, owner not disrupted")
	await _clear([a, b])


func _tractor() -> void:
	var a := await _ship(Vector3(12000, 0, 0), TRACTOR_SHIP)
	var b := await _ship(Vector3(12000, 0, -180))
	b.shield_hp = 40.0
	_select(a, b.position + Vector3(400, 0, 0))
	_ended.clear()
	_bus.request_tractor_toggle.emit(a.net_id)
	_expect(_tether(a) == null and _ended.back()[1] == &"no_target", "no selected target: %s" % [_ended])
	_select(a, b.global_position)
	a.input_aim_target = a.global_position + Vector3(0, 0, 500)   # aim away: the beam has no cursor aim
	_bus.request_tractor_toggle.emit(a.net_id)
	_expect(_tether(a) != null, "the tractor locks on the selected target, through a shield: %s" % [_ended])
	await _frames(1200)
	var d := a.global_position.distance_to(b.global_position)
	_expect(_tether(a) != null and absf(d - 40.0) < 8.0 and (a.linear_velocity - b.linear_velocity).length() < 3.0,
			"pulls and holds at 40 m: %.1f m, %.1f m/s" % [d, (a.linear_velocity - b.linear_velocity).length()])

	_bus.request_tractor_toggle.emit(a.net_id)
	_expect(_tether(a) == null and _ended.back()[1] == &"released", "toggle releases")
	_bus.request_tractor_toggle.emit(a.net_id)
	# Escape by thrust: the target turns away and burns.
	_ended.clear()
	b.input_aim_target = b.global_position + (b.global_position - a.global_position).normalized() * 10000.0
	await _frames(90)
	b.input_forward = 1.0
	await _until(func() -> bool: return not _ended.is_empty(), 1800)
	_expect(not _ended.is_empty() and _ended[0][1] == &"out_of_range", "more thrust escapes: %s at %.0f m" % [
			_ended, a.global_position.distance_to(b.global_position)])

	b.input_forward = 0.0
	_bus.request_tractor_toggle.emit(a.net_id)
	_expect(_tether(a) == null and _ended.back()[1] == &"out_of_range", "no lock beyond range")
	await _clear([a, b])
	a = await _ship(Vector3(12000, 0, 3000), TRACTOR_SHIP)
	b = await _ship(Vector3(12000, 0, 2850))
	_select(a, b.global_position)
	_bus.request_tractor_toggle.emit(a.net_id)
	_expect(_tether(a) != null, "locks again: %s" % [_ended.back()])
	a.power_current = 0.0
	a.power_regen = 0.0
	await _frames(2)
	_expect(_tether(a) == null and _ended.back()[1] == &"no_power", "an empty capacitor drops the beam")
	a.power_current = a.power_capacity
	_bus.request_tractor_toggle.emit(a.net_id)
	a.disrupt(&"sensors", 1.0)
	await _frames(2)
	_expect(_tether(a) == null and _ended.back()[1] == &"sensors", "sensors off drops the lock")
	_bus.request_tractor_toggle.emit(a.net_id)
	_expect(_tether(a) == null and _ended.back()[1] == &"sensors", "no lock with sensors off")
	await _clear([a, b])


## A static body and an asteroid.
func _bodies() -> void:
	var a := await _ship(Vector3(16000, 0, 0), "grapple-small")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 20, 20)
	wall.add_child(shape)
	wall.position = Vector3(16000, 0, -120)
	add_child(wall)
	await _frames(3)
	await _fire(a, wall.position)
	_expect(_tether(a) != null, "hook on a static body")
	await _frames(15)
	_expect(await _take_slack(a), "reel on a static body takes the slack")
	a.apply_central_impulse(Vector3(0, 0, 10) * a.mass)
	var back := await _until(func() -> bool: return a.linear_velocity.z < 0.0, 300)
	_expect(back and wall.position == Vector3(16000, 0, -120) and _tether(a) != null, "only the ship moves on a static body: %s" % [_ended])
	await _clear([a, wall])

	a = await _ship(Vector3(20000, 0, 0), TRACTOR_SHIP)
	var rock := Asteroid.new()
	rock.spin_enabled = false
	rock.position = Vector3(20000, 0, -150)
	rock.setup_mesh(1.0)
	add_child(rock)
	await _frames(3)
	_select(a, rock.position)
	_bus.request_tractor_toggle.emit(a.net_id)
	await _frames(900)
	var d := a.global_position.distance_to(rock.global_position)
	_expect(_tether(a) != null and absf(d - 40.0 - rock.nav_radius) < 8.0, "tractor holds an asteroid: %.1f m" % d)
	await _clear([a, rock])


func _ownership() -> void:
	var a := await _ship(Vector3(24000, 0, 0), TRACTOR_SHIP)
	var b := await _ship(Vector3(24000, 0, -150))
	var router: RequestRouter = Session.find_children("*", "RequestRouter", true, false)[0]
	var rec := PlayerRecord.new()
	rec.setup(99, {})
	Session.records[99] = rec
	_select(a, b.global_position)
	router.server_route(99, &"request_tractor_toggle", [a.net_id])
	router.server_route(99, &"request_tractor_toggle", ["x"])
	_expect(_tether(a) == null, "a toggle for a not-owned ship is refused")
	rec.owned[a.net_id] = true
	a.target_id = 0
	a.input_aim_target = b.global_position
	router.server_route(99, &"request_select_target", [a.net_id, 0])
	_expect(a.target_id == b.net_id, "the owner selects the ship at its aim")
	router.server_route(99, &"request_tractor_toggle", [a.net_id])
	_expect(_tether(a) != null, "the owner's toggle works")
	rec.owned.clear()
	router.server_route(99, &"request_tether_release", [a.net_id])
	_expect(_tether(a) != null, "a release for a not-owned ship is refused")
	rec.owned[a.net_id] = true
	router.server_route(99, &"request_tether_release", [a.net_id])
	_expect(_tether(a) == null, "the owner's release works")
	Session.records.erase(99)
	rec.free()
