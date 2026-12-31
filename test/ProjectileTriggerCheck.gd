extends Node3D

## Weapon and projectile data (system-weapon_data.md, system-projectile_data.md): every trigger condition and result,
## fire modes, charge, partial charge, timed beam, arc, weapon heat, spread, magazine, recharge, ammunition, projectile change, guidance, shoot-down, mining tier.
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
	_bus.projectile_triggered.connect(func(p: Vector3, id: String, i: int, _o: int, _t: Node, _v: Vector3, _d: int, _s: float) -> void:
		_triggered.append([id, i, p]))
	_bus.request_spawn_dumb.connect(func(_p: Vector3, v: Vector3, d: int, id: String, _o: int, _s: float) -> void: _dumb.append([id, v, d]))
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
	await _partial_charge()
	await _arc()
	await _heat()
	await _replica()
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
	for name: String in ["instant", "coast", "thrust", "arc", "guidance target", "guidance cursor", "impact", "time", "distance",
			"proximity", "interval", "destroyed", "damage", "explode", "spawn", "attach", "reflect", "pierce", "mine", "effect",
			"end", "single", "automatic", "burst", "continuous", "reload", "recharge"]:
		_expect(seen.has(name), "an example of '%s' in the data" % name)


# ─── Impacts ─────────────────────────────────────────────────────────────────

func _surfaces() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -200), "rust_warlords")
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
	var b := await _ship(Vector3(0, 0, -200), "rust_warlords")
	var c := await _ship(Vector3(0, 0, -400), "rust_warlords")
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
	var b := await _ship(Vector3(28, 0, -300), "rust_warlords")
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
	_bus.projectile_triggered.emit(a.position, "test_shell_cluster", 0, a.net_id, null, Vector3.FORWARD, 3, 1.0)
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
	var enemy := await _ship(Vector3(0, 0, -900), "rust_warlords")
	_bus.request_spawn_guided.emit(enemy.position + Vector3(0, 0, 30), Vector3.ZERO, 0, "test_missile_seeker", enemy.net_id, Vector3.BACK, 1.0)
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
	_bus.request_spawn_guided.emit(enemy.position + Vector3(0, 0, 30), Vector3.ZERO, 0, "test_missile_seeker", enemy.net_id, Vector3.BACK, 1.0)
	await _frames(5)
	m = _missiles[1]
	_beam(enemy, m.position, "test_defense_beam", 1.0)
	await _frames(2)
	_expect(is_instance_valid(m) and m.hit_points == 20.0, "a beam of the launcher does not hit its missile")
	# Flak near it.
	_clear_log()
	_bus.request_spawn_dumb.emit(m.position + Vector3(12, 0, 200), Vector3(0, 0, -700), 0, "test_shell_flak", a.net_id, 1.0)
	await _frames(30)
	_expect(not is_instance_valid(m) and _triggered.any(func(t: Array) -> bool: return t[0] == "test_shell_flak" and t[1] == 0),
			"flak shoots a missile down: %s" % [_triggered])
	await _done([a, enemy])


func _attach() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -300), "rust_warlords")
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
	var b := await _ship(Vector3(0, 0, -200), "rust_warlords")
	var hull := b.hull_hp
	a.input_fire[0] = true
	await _frames(62)
	a.input_fire[0] = false
	await _frames(5)
	var want := 40.0 * ContentRegistry.get_damage_type("energy").vs_hull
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


# ─── Partial charge, timed beam, arc, weapon heat ────────────────────────────

func _partial_charge() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -300), "rust_warlords")
	var gun := _mount(a, "fusion_beam-omf320")
	var full: float = gun.projectile.impact_damage("hull", func(_t: String) -> float: return 1.0) * gun.def.fire_duration
	var dealt := func() -> float: return full / gun.def.fire_duration * _impacts.reduce(func(sum: float, i: Array) -> float: return sum + i[4], 0.0)
	b.hull_hp = 1.0e6
	b.hull_max = 1.0e6
	a.power_capacity = 1000.0
	a.power_current = 1000.0
	var charges: Array = []
	_bus.weapon_charge_changed.connect(func(_s: Node, _h: String, on: bool) -> void: charges.append(on))
	await _press(a, 20)   # 0.33 s of 2 s: below min_charge
	await _frames(30)
	_expect(_fired.is_empty() and _impacts.is_empty() and charges == [true, false], "below min_charge a release cancels: %s" % [charges])
	var power := a.power_current
	await _press(a, 60)
	await _frames(240)
	var ticks := roundi(gun.def.fire_duration * 60.0)
	_expect(_fired.size() == 1 and absi(_impacts.size() - ticks) <= 1 and absf(dealt.call() / full - 0.5) < 0.02,
			"half charge: %d ticks of %d, damage share %.3f" % [_impacts.size(), ticks, dealt.call() / full])
	_expect(_impacts.all(func(i: Array) -> bool: return i[1] == b) and power - a.power_current <= gun.def.shot_power * gun.def.fire_duration, "the wide beam hits the ship")
	_clear_log()
	await _press(a, 122)   # full, then released
	await _frames(240)
	_expect(_fired.size() == 1 and absi(_impacts.size() - ticks) <= 1 and absf(dealt.call() / full - 1.0) < 0.02,
			"full charge: the beam runs %d ticks after the release, damage share %.3f" % [_impacts.size(), dealt.call() / full])
	# The width counts: the edge of the beam touches the hull where a line passes beside it.
	_clear_log()
	var reach := 0.0
	for x in range(0, 40):
		_impacts.clear()
		_bus.request_fire_hitscan.emit(b.position + Vector3(x * 0.5, 0, 100), Vector3.FORWARD, 200.0, "test_defense_beam", 0, "", 0.0, 0)
		await _frames(2)
		if _impacts.is_empty():
			reach = x * 0.5
			break
	_impacts.clear()
	_bus.request_fire_hitscan.emit(b.position + Vector3(reach + 0.5, 0, 100), Vector3.FORWARD, 200.0, "fusion_beam-omf320", 0, "", 0.0, 0)
	await _frames(2)
	_expect(reach > 0.0 and _impacts.size() == 1 and _impacts[0][1] == b, "beam_width: hit %.1f m beside the centre, where a line misses" % (reach + 0.5))
	# An AI ship keeps the trigger while the weapon charges, also when the aim is lost.
	_clear_log()
	gun.hardpoint.heat_current = 0.0
	var ai: AIController = a.get_children().filter(func(c: Node) -> bool: return c is AIController)[0]
	ai._fire_groups.assign([0])
	ai._set_fire(true, 300.0, true)
	await _frames(10)
	for i in 130:
		ai._set_fire(false, 300.0, true)
		await _frames(1)
	_expect(_fired.size() == 1 and not a.input_fire[0] and is_equal_approx(gun._share, 1.0), "AI: holds to full charge, then lets go")
	await _done([a, b])

	# Any other weapon can use it: a shell carries its share.
	a = await _ship(Vector3.ZERO, "independent", "test_railgun")
	b = await _ship(Vector3(0, 0, -200), "rust_warlords")
	gun = _gun(a)
	gun.def = gun.def.duplicate()
	gun.def.partial_charge = true
	await _press(a, 24)   # 0.4 s of 0.8 s
	await _frames(40)
	_expect(_fired.size() == 1 and _impacts.size() == 1 and absf(_impacts[0][4] - 0.5) < 0.03, "partial charge of a coast shot: scale %s" % [_impacts.map(func(i: Array) -> float: return i[4])])
	await _done([a, b])


func _arc() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var def := ContentRegistry.get_projectile("solar_flare-omf250")
	var pool: ArcProjectilePool = find_children("*", "ArcProjectilePool", true, false)[0]
	var ahead := def.arc_point(0.0, def.life())
	var end := def.arc_point(1.0, def.life())
	_expect(ahead.length() >= def.range and end.length() < ahead.length() * 0.5, "arc: middle %.0f m ahead, ends %.0f m behind it" % [ahead.length(), end.z - ahead.z])
	var b := await _ship(Vector3(0, 0, -100), "rust_warlords")
	var side := await _ship(end + Vector3(end.x * 1.0, 0, 0), "rust_warlords")   # beside the end of the arc
	var behind := await _ship(Vector3(0, 0, -def.range * 2.0), "rust_warlords")
	for s: Ship in [b, side]:
		s.hull_hp = 1.0e6
		s.hull_max = 1.0e6
	_mount(a, "solar_flare-omf250")
	await _press(a, 2)
	_expect(pool._arcs.size() == 1, "one arc")
	await _frames(100)
	_expect(_fired.size() == 1 and _impacts.size() == 1 and _impacts[0][1] == b, "arc: one hit on the ship in its way, none beside or beyond: %s" % [_impacts.map(func(i: Array) -> Node: return i[1])])
	_expect(pool._arcs.is_empty() and b.systems.level(&"weapons") > 0.0 and b.hull_hp < b.hull_max and side.hull_hp == side.hull_max and behind.hull_hp > 0.0,
			"arc: EMP disrupts, heat hits the hull, then the arc is gone")
	await _done([a, b, side, behind])


func _heat() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -200), "rust_warlords", "test_railgun")
	var dt := ContentRegistry.get_damage_type("heat")
	var hp := _gun(b).hardpoint
	b.hull_hp = 1.0e6
	b.shield_max = 1.0e6
	b.shield_hp = 1.0e6
	_tick_beam(a, b, "fusion_beam-omf320", 0.1)
	_expect(hp.heat_current == 0.0 and b.shield_hp < b.shield_max, "a shield keeps the heat away from the weapons")
	b.shield_max = 0.0
	b.shield_hp = 0.0
	_tick_beam(a, b, "fusion_beam-omf320", 0.1)
	_expect(is_equal_approx(hp.heat_current, 20.0 * dt.weapon_heat * b.disruption_scale()), "no shield: %.2f heat on the weapon" % hp.heat_current)
	_tick_beam(a, b, "fusion_beam-omf320", 5.0)
	_expect(hp.is_overheated and not hp.can_fire(), "enough heat stops the weapon")
	await _done([a, b])


## A client draws the server's charge and arcs, and tests no hits (system-netcode.md §5.3).
func _replica() -> void:
	var a := await _ship(Vector3.ZERO, "independent")
	var b := await _ship(Vector3(0, 0, -100), "rust_warlords")
	a.replica = true
	var gun := _mount(a, "fusion_beam-omf320")
	await _frames(2)
	GameEventBus.weapon_charge_changed.emit(a, HP, true)
	await _frames(30)
	_expect(gun.is_charging() and gun._glow.visible and absf(gun._glow.scale.x - 0.25) < 0.03, "replica: the glow grows with the charge")
	GameEventBus.weapon_charge_changed.emit(a, HP, false)
	await _frames(2)
	_expect(not gun._glow.visible, "replica: the glow ends")
	var pool: ArcProjectilePool = find_children("*", "ArcProjectilePool", true, false)[0]
	pool.draw_only = true
	_bus.request_spawn_arc.emit(a.position, Vector3.ZERO, 0, "solar_flare-omf250", a.net_id, Vector3.FORWARD, 1.0)
	await _frames(40)
	_expect(pool._arcs.size() == 1 and _impacts.is_empty(), "replica: the arc flies, no hits")
	pool.draw_only = false
	await _done([a, b])
	_expect(&"request_spawn_arc" in SnapshotServer.FIRE and &"weapon_charge_changed" in InstanceRelay.MIRRORED, "the server sends both to clients")


## Holds the trigger for `frames` ticks.
func _press(s: Ship, frames: int) -> void:
	s.input_fire[0] = true
	await _frames(frames)
	s.input_fire[0] = false


## Puts any weapon on the test mount, whatever its size (as the weapon lab does).
func _mount(s: Ship, weapon: String) -> WeaponComponent:
	for hp: HardpointComponent in s.find_children("*", "HardpointComponent", true, false):
		if hp.hardpoint_id == HP:
			hp.size = ContentRegistry.get_weapon(weapon).size
			_factory._attach_weapon(hp.get_parent(), hp, weapon, {})
			s._hardpoints.clear()
			return hp.get_weapon()
	return null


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
