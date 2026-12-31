extends Node3D

## Headless check of system disruption and the EMP gun (system-tethers_and_disruption.md §3, §4).
## Prints [DisruptionCheck] and quits 0 on PASS.

var _fails := 0
var _states: Array = []   # [system, state] of ship A
var _fired := 0


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("[DisruptionCheck] FAIL: ", what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _freeze_ai(ship: Ship) -> void:
	for c in ship.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED


func _ready() -> void:
	var factory := ShipFactory.new()
	add_child(factory)
	var a: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3.ZERO, "rust_warlords",
		false, {}, "default", self)
	var b: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, 3000), "independent",
		false, {}, "default", self)
	await _frames(5)
	_freeze_ai(a)
	_freeze_ai(b)
	var bus := LocationEventBus.of(self)
	bus.system_state_changed.connect(func(ship: Node, system: StringName, state: StringName) -> void:
		if ship == a:
			_states.append([system, state]))
	bus.weapon_fired.connect(func(ship: Node, _w: String, _p: Vector3) -> void:
		if ship == a:
			_fired += 1)
	var cfg := a.systems.cfg

	# ─── States, hysteresis, recovery (component alone) ──────────────────────
	var d := SystemDisruption.new(cfg)
	d.add(&"engines", 0.2)
	_expect(d.state(&"engines") == &"normal" and d.is_on(&"engines"), "below sporadic_from is normal")
	d.add(&"engines", 0.2)
	_expect(d.state(&"engines") == &"sporadic", "0.4 is sporadic")
	d.add(&"engines", 0.2)
	var off := 0
	for i in 20000:
		d.tick(1.0 / 60.0, 0.0)
		if not d.is_on(&"engines"):
			off += 1
	_expect(off > 9000 and off < 15000, "sporadic 0.6 is off about 60%% of the time: %d / 20000" % off)
	d.add(&"engines", 1.0)
	_expect(d.state(&"engines") == &"disabled" and not d.is_on(&"engines"), "1.0 is disabled")
	d.tick(4.0, 0.1)   # 0.6
	_expect(d.state(&"engines") == &"disabled", "stays disabled above restart_below")
	d.tick(2.0, 0.1)   # 0.4
	_expect(d.state(&"engines") == &"sporadic", "restarts below restart_below")
	d.tick(2.0, 0.1)   # 0.2
	_expect(d.state(&"engines") == &"normal" and d.is_on(&"engines"), "recovers to normal")
	d.tick(10.0, 0.1)
	_expect(not d.is_disrupted(), "recovers to zero")

	# ─── Signal and power ────────────────────────────────────────────────────
	a.disrupt(&"power", 1.0)
	a.power_current = 0.0
	await _frames(10)
	_expect(_states == [[&"power", &"disabled"]], "system_state_changed: %s" % [_states])
	_expect(a.power_current == 0.0, "power off: no regen")
	a.systems = SystemDisruption.new(cfg)
	await _frames(10)
	_expect(a.power_current > 0.0, "power on: regen")

	# ─── shields ─────────────────────────────────────────────────────────────
	b.shield_max = 100.0
	b.shield_hp = 50.0
	b.shield_regen_delay = 0.0
	b.shield_regen_rate = 10.0
	b.shield_regen_power_draw = 0.0
	b.disrupt(&"shields", 1.0)
	var hull := b.hull_hp
	bus.projectile_impact.emit(b.position, "autocannon_shell-small", EntityRegistry.id_of(a), b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	await _frames(10)
	_expect(b.shield_hp == 50.0, "shields off: value kept, no regen: %s" % b.shield_hp)
	_expect(b.hull_hp < hull, "shields off: the hit reaches the hull")
	b.systems = SystemDisruption.new(cfg)
	await _frames(10)
	_expect(b.shield_hp > 50.0, "shields on: regen")

	# ─── engines and steering ────────────────────────────────────────────────
	var still: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(3000, 0, 0), "rust_warlords",
		false, {}, "default", self)   # a ship at rest
	_freeze_ai(still)
	still.input_aim_target = still.position + Vector3(0, 0, -1000)
	await _frames(5)
	var yaw := still.rotation.y
	still.input_forward = 1.0
	still.input_aim_target = still.global_position + Vector3(1000, 0, 0)
	still.disrupt(&"engines", 1.0)
	still.disrupt(&"steering", 1.0)
	await _frames(30)
	_expect(still.linear_velocity.length() < 0.01 and still.throttle == 0.0, "engines off: no thrust")
	_expect(absf(angle_difference(yaw, still.rotation.y)) < 0.001, "steering off: no torque")
	still.systems = SystemDisruption.new(cfg)
	await _frames(30)
	_expect(still.linear_velocity.length() > 1.0, "engines on: thrust")
	_expect(absf(angle_difference(yaw, still.rotation.y)) > 0.01, "steering on: torque")
	still.disrupt(&"engines", 1.0)
	await _frames(2)
	var v := still.linear_velocity.length()
	await _frames(30)
	_expect(absf(still.linear_velocity.length() - v) < v * 0.06, "dead engines keep momentum: %.1f -> %.1f" % [
		v, still.linear_velocity.length()])
	still.systems = SystemDisruption.new(cfg)
	still.input_forward = 0.0

	# ─── weapons ─────────────────────────────────────────────────────────────
	var hp: HardpointComponent = a.get_hardpoints()[0]
	a.disrupt(&"weapons", 1.0)
	await _frames(2)
	a.input_aim_target = a.global_position + Vector3(1000, 0, 0)
	var aim := hp.aim_yaw
	a.power_current = a.power_capacity
	a.input_fire.fill(true)
	await _frames(30)
	_expect(_fired == 0, "weapons off: no fire")
	_expect(hp.aim_yaw == aim, "weapons off: no aim")
	a.systems = SystemDisruption.new(cfg)
	await _frames(30)
	_expect(_fired > 0, "weapons on: fire")
	a.input_fire.fill(false)

	# ─── turrets ─────────────────────────────────────────────────────────────
	var ts: Ship = factory.spawn_ship("civic_roadster", "civic_roadster_a", Vector3(-3000, 0, 0),
		"independent", false, {}, "default", self)
	await _frames(5)
	_freeze_ai(ts)
	var tc: TurretComponent = ts.get_turrets()[0]
	ts.disrupt(&"weapons", 1.0)
	var turret_yaw := tc.yaw
	ts.input_aim_target = ts.global_position + Vector3(500, 0, 100)
	await _frames(5)
	_expect(tc.yaw == turret_yaw, "weapons off: turret does not turn")
	ts.systems = SystemDisruption.new(cfg)
	await _frames(5)
	_expect(tc.yaw != turret_yaw, "weapons on: turret turns")

	# ─── sensors ─────────────────────────────────────────────────────────────
	var scout: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(9000, 0, 0), "rust_warlords",
		false, {}, "default", self)
	var seen: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(9000, 0, 480), "independent",
		false, {}, "default", self)
	await _frames(5)
	_freeze_ai(seen)
	var ai: AIController = scout.find_children("*", "AIController", false, false)[0]
	ai.join_group(7)
	await _frames(60)
	_expect(seen in ai._contacts, "sensors on: contact")
	scout.disrupt(&"sensors", 1.0)
	await _frames(10)
	_expect(not seen in ai._contacts and ai._current_state == AIController.State.IDLE, "sensors off: contact %s, state %s, range %s" % [
		seen in ai._contacts, ai._current_state, ai.profile.detection_range])
	_freeze_ai(scout)

	# A ship with no group uses its DetectionVolume.
	var lone: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(12000, 0, 0), "rust_warlords",
		false, {}, "default", self)
	await _frames(5)
	var volume := lone.get_node("DetectionVolume") as Area3D
	var sphere := (volume.get_child(0) as CollisionShape3D).shape as SphereShape3D
	var full := sphere.radius
	lone.disrupt(&"sensors", 1.0)
	await _frames(3)
	_expect(is_equal_approx(sphere.radius, full * cfg.sensor_range_fraction), "sensors off: volume radius")
	lone.systems = SystemDisruption.new(cfg)
	await _frames(3)
	_expect(is_equal_approx(sphere.radius, full), "sensors on: volume radius")

	# ─── EMP: drains the shield first, then disrupts ─────────────────────────
	b.shield_max = 50.0
	b.shield_hp = 50.0
	b.shield_regen_rate = 0.0
	hull = b.hull_hp
	var shooter := EntityRegistry.id_of(a)
	bus.projectile_impact.emit(b.position, "emp_pulse-small", shooter, b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(b.shield_hp < 50.0 and not b.systems.is_disrupted(), "EMP on a shield only drains it")
	bus.projectile_impact.emit(b.position, "emp_pulse-small", shooter, b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(b.shield_hp == 0.0 and not b.systems.is_disrupted(), "the hit that strips the shield does not disrupt")
	bus.projectile_impact.emit(b.position, "emp_pulse-small", shooter, b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	var emp := ContentRegistry.get_damage_type("emp")
	var per_hit := ContentRegistry.get_projectile("emp_pulse-small").impact_damage("hull", func(_type: String) -> float: return emp.vs_systems)
	for system in SystemDisruption.SYSTEMS:
		_expect(is_equal_approx(b.systems.level(system), per_hit * b.disruption_scale()),
			"EMP disrupts %s: %s" % [system, b.systems.level(system)])
	for i in 20:
		bus.projectile_impact.emit(b.position, "emp_pulse-small", shooter, b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(b.hull_hp == hull, "EMP never damages the hull")
	_expect(ts.disruption_scale() == float(cfg.hit_scale[&"shuttle"]) \
		and float(cfg.hit_scale[&"frigate"]) < float(cfg.hit_scale[&"fighter"]), "larger ships take less")

	# ─── The gun itself fires like a pulse laser ─────────────────────────────
	for id: String in ["emp_pulse-small", "emp_pulse-medium"]:
		var w := ContentRegistry.get_weapon(id)
		_expect(w != null and w.price > 0 and ResourceLoader.exists(w.model),
			"price and model of " + id)
	var gun: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, -3000), "rust_warlords",
		false, {"weapons": {"donut_hp_wing_port": "emp_pulse-small", "donut_hp_wing_stbd": "emp_pulse-small"}}, "default", self)
	var prey: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, -3120), "independent",
		false, {}, "default", self)
	await _frames(5)
	_freeze_ai(gun)
	_freeze_ai(prey)
	for h: HardpointComponent in gun.get_hardpoints():   # only the EMP guns fire
		if h.get_weapon().weapon_id != "emp_pulse-small":
			h.get_weapon().process_mode = Node.PROCESS_MODE_DISABLED
	prey.shield_max = 30.0
	prey.shield_hp = 30.0
	prey.shield_regen_rate = 0.0
	hull = prey.hull_hp
	gun.input_fire.fill(true)
	for i in 120:
		gun.input_aim_target = prey.global_position
		await get_tree().physics_frame
	_expect(prey.shield_hp == 0.0 and prey.systems.is_disrupted() and prey.hull_hp == hull,
		"fired EMP drains and disrupts: shield %s, hull %s" % [prey.shield_hp, prey.hull_hp])

	print("[DisruptionCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(1 if _fails else 0)
