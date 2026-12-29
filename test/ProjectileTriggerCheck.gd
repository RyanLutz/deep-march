extends Node3D

## Weapon and projectile data (system-weapon_data.md, system-projectile_data.md): every trigger condition and result,
## fire modes, charge, spread, magazine, recharge, ammunition, projectile change, guidance, shoot-down, mining tier.
## Headless (--fixed-fps 60), with the test_ files in content/. Prints [ProjectileTriggerCheck], quits 0 on PASS.

const HP := "donut_hp_wing_port"
const PEER := 98

var _fails := 0
var _factory: ShipFactory
var _bus: LocationEventBus
var _impacts: Array = []     # [projectile id, target, position, depth, scale]
var _triggered: Array = []   # [projectile id, trigger index, position]
var _dumb: Array = []        # [projectile id, velocity, depth]
var _fired: Array = []       # physics frame of each weapon_fired
var _missiles: Array = []
var _x := 0.0                # each test has its own place


func _ready() -> void:
	_factory = ShipFactory.new()
	add_child(_factory)
	_bus = LocationEventBus.of(self)
	_bus.projectile_impact.connect(func(p: Vector3, id: String, _o: int, t: Node, _n: Vector3, _v: Vector3, s: float, d: int) -> void:
		_impacts.append([id, t, p, d, s]))
	_bus.projectile_triggered.connect(func(p: Vector3, id: String, i: int, _o: int, _t: Node, _v: Vector3, _d: int) -> void:
		_triggered.append([id, i, p]))
	_bus.request_spawn_dumb.connect(func(_p: Vector3, v: Vector3, d: int, id: String, _o: int) -> void: _dumb.append([id, v, d]))
	_bus.weapon_fired.connect(func(_s: Node, _w: String, _p: Vector3) -> void: _fired.append(Engine.get_physics_frames()))
	_bus.missile_launched.connect(func(m: Node) -> void: _missiles.append(m))
	_data()
	await _surfaces()
	await _pierce()
	await _flight_triggers()
	await _guidance()
	await _shoot_down()
	await _attach()
	await _fire_modes()
	await _supply()
	await _switching()
	await _mining()
	print("[ProjectileTriggerCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(1 if _fails else 0)


# ─── Data ────────────────────────────────────────────────────────────────────

func _data() -> void:
	var seen := {}
	for id: String in ContentRegistry.projectiles:
		var p := ContentRegistry.get_projectile(id)
		_expect(p.errors().is_empty(), "%s: %s" % [id, p.errors()])
		seen[p.movement] = true
		seen["guidance " + p.guidance] = true
		for t in p.triggers:
			seen[t.condition] = true
			for r in t.results:
				seen[r.kind] = true
	for id: String in ContentRegistry.weapons:
		var w := ContentRegistry.get_weapon(id)
		_expect(ResourceLoader.exists(w.model), "%s: model" % id)
		seen[w.fire_mode] = true
		seen[w.refill_type] = true
	for name: String in ["instant", "coast", "thrust", "guidance target", "guidance cursor", "impact", "time", "distance",
			"proximity", "interval", "destroyed", "damage", "explode", "spawn", "attach", "reflect", "pierce", "mine", "effect",
			"end", "single", "automatic", "burst", "continuous", "reload", "recharge"]:
		_expect(seen.has(name), "an example of '%s' in the data" % name)


# ─── Impacts ─────────────────────────────────────────────────────────────────

func _surfaces() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -200), "pirate")
	b.shield_max = 100.0
	b.shield_hp = 100.0
	var hull := b.hull_hp
	_shoot(a, "test_shell")
	await _frames(40)
	var dt := ContentRegistry.get_damage_type("ballistic")
	_expect(_impacts.size() == 1 and is_equal_approx(b.shield_hp, 100.0 - 4.0 * dt.vs_shields) and b.hull_hp == hull,
			"shield trigger: its own damage, shield %s" % b.shield_hp)
	# Reflected: the same shot goes back and still ends by its time trigger, at its own age.
	await _frames(100)
	_expect(_triggered.size() == 1 and _triggered[0][1] == 2 and _triggered[0][2].z > a.position.z + 500.0,
			"reflect: the shot flew back past the shooter: %s" % [_triggered])
	b.shield_hp = 0.0
	_clear_log()
	_shoot(a, "test_shell")
	await _frames(130)
	_expect(_impacts.size() == 1 and _triggered.is_empty() and b.hull_hp < hull, "hull: the `any` trigger ends the shot")
	await _done([a, b])


func _pierce() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -200), "pirate")
	var c := await _ship(Vector3(0, 0, -400), "pirate")
	_shoot(a, "test_slug")
	await _frames(40)
	_expect(_impacts.map(func(i: Array) -> Node: return i[1]) == [b, c], "pierce: one hit on each of two hulls: %d" % _impacts.size())
	_clear_log()
	b.shield_max = 1000.0
	b.shield_hp = 1000.0
	_shoot(a, "test_slug")
	await _frames(40)
	_expect(_impacts.size() == 1 and _impacts[0][1] == b, "a shield stops the slug")
	await _done([a, b, c])


# ─── Proximity, distance, time, spawn, explode ───────────────────────────────

func _flight_triggers() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(28, 0, -300), "pirate")
	var before := b.hull_hp
	_shoot(a, "test_shell_flak")
	await _frames(40)
	_expect(_impacts.is_empty() and _triggered.size() == 1 and _triggered[0][1] == 0 and b.hull_hp < before,
			"proximity and explode: %s, hull %.1f of %.1f" % [_triggered, b.hull_hp, before])
	await _done([b])
	_clear_log()
	_shoot(a, "test_shell_cluster")
	await _frames(40)
	var parts := _dumb.filter(func(d: Array) -> bool: return d[0] == "test_fragment")
	_expect(parts.size() == 6 and parts.all(func(d: Array) -> bool: return d[2] == 1) and _triggered[0][1] == 0
			and absf(_triggered[0][2].distance_to(a.position) - 330.0) < 20.0, "distance and spawn: %d parts at %s" % [parts.size(), _triggered])
	_dumb.clear()
	_bus.projectile_triggered.emit(a.position, "test_shell_cluster", 0, a.net_id, null, Vector3.FORWARD, 3)
	_expect(_dumb.is_empty(), "spawn_depth_max stops a chain")
	await _frames(60)
	_clear_log()
	_shoot(a, "test_ion_bolt")
	var from := Engine.get_physics_frames()
	while _triggered.is_empty() and Engine.get_physics_frames() - from < 120:
		await _frames(1)
	_expect(absi(Engine.get_physics_frames() - from - 60) <= 2, "time: ends after 1 s (%d ticks)" % (Engine.get_physics_frames() - from))
	await _done([a])


# ─── Thrust ──────────────────────────────────────────────────────────────────

func _guidance() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	a.input_aim_target = a.position + Vector3(600, 0, -600)
	_shoot(a, "test_missile_cursor")
	await _frames(1)
	var m: Missile = _missiles[0]
	_expect(m.linear_velocity.length() < 20.0, "a missile starts at the speed of the ship")
	await _frames(75)
	var parts := _dumb.filter(func(d: Array) -> bool: return d[0] == "test_fragment").size()
	_expect(is_instance_valid(m) and m.linear_velocity.length() > 100.0 and m.linear_velocity.x > 0.0 and absf(m.position.y) < 0.001,
			"cursor: thrust and a turn to the aim point: %s" % (m.linear_velocity if is_instance_valid(m) else Vector3.ZERO))
	_expect(parts == 8, "interval: 4 parts every 0.5 s: %d" % parts)
	await _done([a])


func _shoot_down() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var enemy := await _ship(Vector3(0, 0, -900), "pirate")
	_bus.request_spawn_guided.emit(enemy.position + Vector3(0, 0, 30), Vector3.ZERO, 0, "test_missile_seeker", enemy.net_id, Vector3.BACK)
	await _frames(20)
	var m: Missile = _missiles[0]
	for i in 3:   # 40 per second: half a second for 20 hit points
		_beam(a, m.position, "test_defense_beam", 0.1)
		await _frames(1)
	_expect(is_instance_valid(m) and m.hit_points < 20.0 and _impacts.size() == 3 and _impacts[0][1] == null, "a defense beam damages a missile")
	_beam(a, m.position, "test_defense_beam", 0.5)
	await _frames(2)
	_expect(not is_instance_valid(m) and _triggered.size() == 1 and _triggered[0][1] == 1, "destroyed trigger: %s" % [_triggered])
	# Its own side does not shoot it down.
	_bus.request_spawn_guided.emit(enemy.position + Vector3(0, 0, 30), Vector3.ZERO, 0, "test_missile_seeker", enemy.net_id, Vector3.BACK)
	await _frames(5)
	m = _missiles[1]
	_beam(enemy, m.position, "test_defense_beam", 1.0)
	await _frames(2)
	_expect(is_instance_valid(m) and m.hit_points == 20.0, "a beam of the launcher does not hit its missile")
	# Flak near it.
	_clear_log()
	_bus.request_spawn_dumb.emit(m.position + Vector3(12, 0, 200), Vector3(0, 0, -700), 0, "test_shell_flak", a.net_id)
	await _frames(30)
	_expect(not is_instance_valid(m) and _triggered.any(func(t: Array) -> bool: return t[0] == "test_shell_flak" and t[1] == 0),
			"flak shoots a missile down: %s" % [_triggered])
	await _done([a, enemy])


func _attach() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -300), "pirate")
	var hull := b.hull_hp
	_shoot(a, "test_nanites")
	await _until(func() -> bool: return not _impacts.is_empty(), 300)
	await _frames(2)
	_expect(_impacts.size() == 1 and _impacts[0][1] == b and not is_instance_valid(_missiles[0]) and not b.systems.is_disrupted(),
			"attach: the flight ends on the hull")
	await _frames(200)
	var emp := ContentRegistry.get_damage_type("emp")
	_expect(b.systems.level(&"weapons") > 0.0 and b.hull_hp == hull and emp.vs_systems > 0.0,
			"interval on the hull: disruption by damage type %.3f, no hull damage" % b.systems.level(&"weapons"))
	await _frames(500)
	var resolver: DamageResolver = find_children("*", "DamageResolver", true, false)[0]
	_expect(resolver._attached.is_empty(), "the attached projectile ends by its time trigger")
	await _done([a, b])


# ─── Weapons ─────────────────────────────────────────────────────────────────

func _fire_modes() -> void:
	var a := await _ship(Vector3.ZERO, "independent", "test_railgun")
	var start := Engine.get_physics_frames()
	a.input_fire[0] = true
	await _frames(180)
	_expect(_fired.size() == 1 and _fired[0] - start >= 47, "single and charge: one shot after 0.8 s: %s" % [_fired.map(func(f: int) -> int: return f - start)])
	a.input_fire[0] = false
	await _frames(2)
	a.input_fire[0] = true
	await _frames(20)
	a.input_fire[0] = false
	await _frames(60)
	_expect(_fired.size() == 1, "a release cancels the charge")
	await _done([a])

	a = await _ship(Vector3.ZERO, "independent", "test_burst_rifle")
	a.input_fire[0] = true
	await _frames(2)
	a.input_fire[0] = false
	await _frames(60)
	_expect(_fired.size() == 3 and _fired[2] - _fired[0] in [9, 10, 11], "burst: 3 shots, 0.08 s apart: %s" % [_fired])
	await _done([a])

	a = await _ship(Vector3.ZERO, "independent", "test_shotgun")
	a.input_fire[0] = true
	a.add_cargo("test_pellets", 2)
	await _frames(120)
	var off := _dumb.map(func(d: Array) -> float: return absf(rad_to_deg(Vector3.FORWARD.angle_to(d[1]))))
	_expect(_fired.size() == 2 and _dumb.size() == 16 and off.max() <= 5.5 and off.max() > 0.5, "8 pellets per shot, inside 10 deg: %.2f" % off.max())
	_expect(not a.cargo.has("test_pellets"), "no magazine: each shot takes one round from the hold")
	await _done([a])

	a = await _ship(Vector3.ZERO, "independent", "test_defense_laser")
	var b := await _ship(Vector3(0, 0, -200), "pirate")
	var hull := b.hull_hp
	a.input_fire[0] = true
	await _frames(62)
	a.input_fire[0] = false
	await _frames(5)
	var want := 40.0 * ContentRegistry.get_damage_type("energy_beam").vs_hull
	_expect(_fired.size() == 1 and absf(hull - b.hull_hp - want) < want * 0.1, "continuous: %.1f damage in 1 s, want %.1f" % [hull - b.hull_hp, want])
	await _done([a, b])


func _supply() -> void:
	var a := await _ship(Vector3.ZERO, "independent", "test_burst_rifle")
	var gun := _gun(a)
	a.input_fire[0] = true
	await _until(func() -> bool: return gun.rounds == 0, 200)
	await _frames(100)
	_expect(_fired.size() == 12 and gun.rounds == 0 and not gun.is_reloading(), "an empty hold stops the gun after the magazine: %d" % _fired.size())
	_expect(gun._spread > 1.0 - 0.001 and gun._spread <= 6.0, "spread stays inside its limits: %.2f" % gun._spread)
	a.input_fire[0] = false
	a.add_cargo("test_shell", 20)
	var from := Engine.get_physics_frames()
	await _until(func() -> bool: return gun.rounds == 12, 200)
	_expect(absi(Engine.get_physics_frames() - from - 90) <= 3 and int(a.cargo["test_shell"]) == 8, "reload: 1.5 s, 12 rounds from the hold")
	await _done([a])

	a = await _ship(Vector3.ZERO, "independent", "test_ion_repeater")
	gun = _gun(a)
	a.input_fire[0] = true
	await _until(func() -> bool: return gun.rounds == 0, 400)
	a.input_fire[0] = false
	await _frames(62)
	_expect(gun.rounds in [3, 4] and gun.rounds_shown() == gun.rounds, "recharge: 3 rounds in 1 s, no ammunition: %d" % gun.rounds)
	await _done([a])


func _switching() -> void:
	var a := await _ship(Vector3.ZERO, "independent", "test_burst_rifle")
	var gun := _gun(a)
	var router: RequestRouter = Session.find_children("*", "RequestRouter", true, false)[0]
	var rec := PlayerRecord.new()
	rec.setup(PEER, {})
	Session.records[PEER] = rec
	rec.loadout = {"weapons": {HP: "test_burst_rifle"}}
	rec.owned[a.net_id] = true
	rec.set_controlled(a)
	a.set_cargo({"test_shell_flak": 30})
	router.server_route(PEER, &"request_ship_setting", ["projectile:" + HP, "rocket-small"])
	router.server_route(PEER, &"request_ship_setting", ["projectile:" + HP, 5])
	router.server_route(PEER, &"request_ship_setting", ["projectile:nowhere", "test_shell_flak"])
	_expect(gun.projectile.id == "test_shell" and not gun.is_reloading() and not rec.loadout.has("projectiles"), "wrong projectiles are refused")
	router.server_route(PEER, &"request_ship_setting", ["projectile:" + HP, "test_shell_flak"])
	_expect(gun.is_reloading() and int(a.cargo.get("test_shell", 0)) == 12 and rec.loadout["projectiles"][HP] == "test_shell_flak",
			"the change starts a reload, the rounds go back to the hold: %s" % a.cargo)
	await _frames(95)
	_expect(gun.projectile.id == "test_shell_flak" and gun.rounds == 12 and int(a.cargo["test_shell_flak"]) == 18, "the new projectile is loaded")
	var state := gun.supply()
	gun.rounds = 0
	gun.restore_supply(state)
	_expect(gun.rounds == 12, "rounds are saved and restored")
	Session.records.erase(PEER)
	rec.free()
	await _done([a])


# ─── Mining ──────────────────────────────────────────────────────────────────

func _mining() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	a.cargo_volume = 1000.0
	var hard: Array = []
	var ore: Array = []
	_bus.mining_too_hard.connect(func(_s: Node, tier: int) -> void: hard.append(tier))
	_bus.ore_mined.connect(func(_s: Node, _b: Node, good: StringName, _l: int) -> void: ore.append(good))
	var rock := SiteBody.new()
	rock.look = {"asteroid_type": "rock", "ore_type": "metallic", "grade": "low", "units": 50, "shape": "sphere", "site_key": "", "obj_index": 1, "hardness": 2}
	rock.freeze = true
	rock.position = a.position + Vector3(0, 0, -100)
	add_child(rock)
	await _frames(2)
	for i in 60:
		_tick_beam(a, rock, "mining_beam-small", 0.1)
	_expect(rock.is_mineable() and ore.is_empty() and hard == [2], "mine_tier 1 on hardness 2: no ore, one message with the tier: %s" % [hard])
	for i in 60:
		_tick_beam(a, rock, "test_drill_beam", 0.1)
	_expect(ore.size() in [5, 6], "mine_tier 2 gets ore: %d" % ore.size())
	rock.queue_free()
	await _done([a])


func _tick_beam(from: Ship, rock: Node3D, id: String, scale_by: float) -> void:
	_bus.projectile_impact.emit(rock.global_position, id, from.net_id, rock, Vector3.BACK, Vector3.FORWARD, scale_by, 0)


# ─── Helpers ─────────────────────────────────────────────────────────────────

func _ship(at: Vector3, faction: String, weapon := "") -> Ship:
	var loadout := {"weapons": {"sharps_hp_wing_port": "", "sharps_hp_wing_stbd": "", "donut_hp_wing_stbd": "", HP: weapon}}
	var s := _factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", at + Vector3(_x, 0, 0), faction, false, loadout, "default", self)
	for c in s.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(5)
	s.freeze = true
	s.shield_max = 0.0
	s.shield_hp = 0.0
	s.shield_regen_rate = 0.0
	s.cargo_volume = 100.0
	s.input_fire.fill(false)
	s.input_aim_target = s.position + Vector3(0, 0, -1000)
	await _frames(2)
	_clear_log()
	return s


func _gun(s: Ship) -> WeaponComponent:
	return s.get_hardpoints().filter(func(h: HardpointComponent) -> bool: return h.hardpoint_id == HP)[0].get_weapon()


## One projectile from the nose of `s`, forward.
func _shoot(s: Ship, id: String) -> void:
	DamageResolver.launch(_bus, ContentRegistry.get_projectile(id), s.position + Vector3(0, 0, -30), Vector3.FORWARD,
			Vector3.ZERO, s.net_id, 0, "", 1.0)


func _beam(s: Ship, at: Vector3, id: String, scale_by: float) -> void:
	var p := ContentRegistry.get_projectile(id)
	_bus.request_fire_hitscan.emit(at + (s.position - at).normalized() * 200.0, (at - s.position).normalized(), p.range, id, s.net_id, "", scale_by, 0)


func _clear_log() -> void:
	for list: Array in [_impacts, _triggered, _dumb, _fired, _missiles]:
		list.clear()


func _done(ships: Array) -> void:
	for s: Ship in ships:
		s.queue_free()
	for m: Variant in _missiles:
		if is_instance_valid(m):
			m.queue_free()
	_x += 6000.0
	await _frames(130)   # shots in flight end
	_clear_log()


func _until(done: Callable, frames: int) -> bool:
	for i in frames:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("[ProjectileTriggerCheck] %s: %s" % ["ok" if ok else "FAIL", what])
