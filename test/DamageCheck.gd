extends Node3D

## Headless check of collision, part and ram damage (phase-damage_resolution.md §Collision, part and ram damage).
## Prints [DamageCheck] and quits 0 on PASS. Ships move only by their spawn velocity (physics).

var _fails := 0
var _collided: Array = []    # [ship, part, closing, mu]
var _broken_parts: Array = []
var _states: Array = []      # [ship, system, state]
var _factory: ShipFactory


func _expect(ok: bool, what: String) -> void:
	print("[DamageCheck] %s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _spawn(class_id: String, pos: Vector3, yaw: float = 0.0, vel: Vector3 = Vector3.ZERO) -> Ship:
	var s := _factory.spawn_ship(class_id, "kit", pos, "rust_warlords", false, {}, "default", self, 0, false, yaw, vel) as Ship
	return s


func _calm(s: Ship) -> void:
	for c in s.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	s.input_forward = 0.0   # the AI may have set thrust before it was stopped
	s.input_strafe = 0.0
	s.shield_hp = 0.0
	s.shield_regen_rate = 0.0
	s.hull_max = 1.0e6
	s.hull_hp = 1.0e6


## A hit point on the outer surface of the part (where a shot lands): its outline point farthest from the
## ship centre, 0.2 m inside.
func _part_world(s: Ship, category: StringName) -> Vector3:
	var c := (s.parts.parts[category]["box"] as AABB).get_center()
	var far := c
	for v: Vector3 in s.parts.parts[category]["outline"]:
		if v.length() > far.length():
			far = v
	var p := s.global_transform * (far + (Vector3(c.x, 0, c.z) - far).normalized() * 0.2)
	return Vector3(p.x, 0.0, p.z)


func _ready() -> void:
	_factory = ShipFactory.new()
	add_child(_factory)
	var bus := LocationEventBus.of(self)
	bus.ship_collided.connect(func(s: Node, _o: Node, part: StringName, closing: float, mu: float) -> void:
		_collided.append([s, part, closing, mu]))
	bus.part_destroyed.connect(func(s: Node, part: StringName) -> void: _broken_parts.append([s, part]))
	bus.system_state_changed.connect(func(s: Node, system: StringName, state: StringName) -> void:
		_states.append([s, system, state]))
	var cfg := ShipParts.CFG

	# ─── Part data ───────────────────────────────────────────────────────────
	var b := _spawn("draugr_berserker", Vector3(0, 0, 5000))
	var l := _spawn("draugr_longship", Vector3(5000, 0, 5000))
	await _frames(3)
	_calm(b)
	_calm(l)
	var bp := b.parts.parts
	_expect(bp.has(&"ram") and is_equal_approx(bp[&"ram"]["armor"], 0.8) and bp[&"ram"]["max"] == 200.0,
			"Berserker ram: armor 0.8 from the prefix, HP 200 from part_stats")
	_expect(b.has_ram() and not l.has_ram(), "has_ram: Berserker yes, Longship no")
	_expect(bp[&"engine"]["systems"].has(&"engines") and bp[&"hull"]["systems"].has(&"shields")
			and bp[&"house"]["systems"].has(&"sensors"), "systems from stats and module slots: %s / %s / %s" % [
			bp[&"engine"]["systems"], bp[&"hull"]["systems"], bp[&"house"]["systems"]])
	var jarl := ContentRegistry.get_ship("draugr_jarl")
	_expect(is_equal_approx(ShipParts.armor_of("prow", jarl.part_stats["prow_A01"]), 0.8)
			and is_equal_approx(ShipParts.armor_of("prow", {}), cfg.part_armor_default), "per-part armor override (Jarl prow)")
	var stats := _factory.stats_of("draugr_berserker", b.variant_id)
	_expect(not stats.has("armor") and not stats.has("systems"), "armor and systems never sum into ship stats")

	# ─── Weapon hit on a part ────────────────────────────────────────────────
	var shell := ContentRegistry.get_projectile("autocannon_shell-small")
	var dt := ContentRegistry.get_damage_type("ballistic")
	var raw := shell.impact_damage("hull", func(_type: String) -> float: return dt.vs_hull)
	_expect(b.parts.at(b.to_local(_part_world(b, &"ram"))) == &"ram", "a hit point on the ram box finds the ram")
	var hull0 := b.hull_hp
	bus.projectile_impact.emit(_part_world(b, &"ram"), "autocannon_shell-small", 0, b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(is_equal_approx(hull0 - b.hull_hp, raw * 0.2) and is_equal_approx(200.0 - bp[&"ram"]["hp"], raw * 0.2),
			"ram hit: hull and part lose raw x (1 - 0.8): %.2f / %.2f (raw %.2f)" % [hull0 - b.hull_hp, 200.0 - bp[&"ram"]["hp"], raw])
	hull0 = b.hull_hp
	var sp_max: float = bp[&"sponson_l"]["max"]
	_expect(b.parts.at(b.to_local(_part_world(b, &"sponson_l"))) == &"sponson_l", "a hit point on the port sponson finds it")
	bus.projectile_impact.emit(_part_world(b, &"sponson_l"), "autocannon_shell-small", 0, b, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(is_equal_approx(hull0 - b.hull_hp, raw) and is_equal_approx(sp_max - bp[&"sponson_l"]["hp"], raw),
			"sponson hit (armor 0): full damage to hull and part")

	# ─── Broken part: systems and hardpoints ─────────────────────────────────
	var hps: Array = l.parts.parts[&"hull"]["hardpoints"]
	_expect(not hps.is_empty(), "Longship hull carries hardpoints: %d" % hps.size())
	_states.clear()
	bus.hazard_damage.emit(l, 1.0, true, &"test")   # a hit with no part: hull only
	_expect(l.parts.missing().is_empty(), "hazard damage hits no part")
	bus.ship_collided.emit(l, null, &"engine", cfg.collision_min_speed_mps + 1.0e4, 1.0e4)   # far past the engine HP
	await _frames(1)
	_expect(l.parts.is_broken(&"engine") and l.systems.state(&"engines") == SystemDisruption.BROKEN
			and not l.system_on(&"engines"), "engine part at 0 HP: engines broken")
	_expect(_broken_parts.has([l, &"engine"]) and _states.has([l, &"engines", SystemDisruption.BROKEN]),
			"part_destroyed and system_state_changed (broken) emitted")
	l.systems.tick(100.0, 1.0)
	_expect(l.systems.state(&"engines") == SystemDisruption.BROKEN, "broken does not recover over time")
	l.disrupt(&"engines", 0.3)
	l.systems.tick(100.0, 1.0)
	_expect(not l.system_on(&"engines"), "disruption does not turn a broken system on")
	bus.ship_collided.emit(l, null, &"hull", cfg.collision_min_speed_mps + 1.0e4, 1.0e4)
	await _frames(1)
	var all_dead := true
	var fire: Array[bool] = [true, true, true]
	for hp: HardpointComponent in hps:
		all_dead = all_dead and hp.damage_state == "destroyed" and not hp.should_fire(fire)
	_expect(all_dead, "hull part broken: its hardpoints are destroyed and do not fire")
	_expect(l.systems.state(&"shields") == SystemDisruption.BROKEN or not l.parts.parts[&"hull"]["systems"].has(&"shields"),
			"hull part broken: shields broken when it carries them")

	# ─── Record, rebuild and repair ──────────────────────────────────────────
	var rec := ShipTransfer.capture(l, l)
	_expect((rec["parts"] as Dictionary).has("engine") and is_equal_approx(rec["parts"]["engine"], l.parts.parts[&"engine"]["max"]),
			"transfer record keeps the missing part HP: %s" % [rec["parts"]])
	rec.erase("node")
	var l2 := ShipTransfer.rebuild(_factory, rec, self, Vector3(-5000, 0, 5000), 0.0, Vector3.ZERO)
	await _frames(3)
	_expect(l2.parts.is_broken(&"engine") and l2.systems.state(&"engines") == SystemDisruption.BROKEN,
			"rebuilt ship: engine still broken")
	rec.erase("parts")   # what a station repair and a finished carrier repair do
	var l3 := ShipTransfer.rebuild(_factory, rec, self, Vector3(-5000, 0, -5000), 0.0, Vector3.ZERO)
	await _frames(3)
	_expect(l3.parts.missing().is_empty() and l3.system_on(&"engines"), "repaired record: every part whole, engines on")
	for s in [b, l, l2, l3]:
		s.queue_free()
	await _frames(2)

	# ─── Collision: light bump does nothing ──────────────────────────────────
	var slow_a := _spawn("draugr_longship", Vector3(0, 0, 40), 0.0, Vector3(0, 0, -12))
	var slow_b := _spawn("draugr_longship", Vector3(0, 0, 0), PI * 0.5)
	await _frames(2)
	_calm(slow_a)
	_calm(slow_b)
	_collided.clear()
	await _frames(240)
	_expect(slow_a.hull_hp == slow_a.hull_max and slow_b.hull_hp == slow_b.hull_max and _collided.is_empty(),
			"a 12 m/s bump: no ship_collided, no damage (%s, hull %.1f / %.1f)" % [_collided, slow_a.hull_max - slow_a.hull_hp, slow_b.hull_max - slow_b.hull_hp])
	slow_a.queue_free()
	slow_b.queue_free()
	await _frames(2)

	# ─── Collision: ram into a broadside target ──────────────────────────────
	var ram := _spawn("draugr_berserker", Vector3(2000, 0, 120), 0.0, Vector3(0, 0, -150))
	var tgt := _spawn("draugr_longship", Vector3(2000, 0, 0), PI * 0.5)
	await _frames(2)
	_calm(ram)
	_calm(tgt)
	_collided.clear()
	await _frames(180)
	var r_ev := _collided.filter(func(e: Array) -> bool: return e[0] == ram)
	var t_ev := _collided.filter(func(e: Array) -> bool: return e[0] == tgt)
	_expect(not r_ev.is_empty() and not t_ev.is_empty(), "the ram contact reports ship_collided on both ships (%d / %d)" % [r_ev.size(), t_ev.size()])
	if not r_ev.is_empty() and not t_ev.is_empty():
		var first_r: Array = r_ev[0]
		var first_t: Array = t_ev[0]
		_expect(first_r[1] == &"ram", "the rammer's touching part is the ram: %s" % first_r[1])
		_expect(absf(first_r[2] - first_t[2]) < 1.0 and is_equal_approx(first_r[3], first_t[3]),
				"both sides: same closing speed and reduced mass (%.1f / %.1f m/s)" % [first_r[2], first_t[2]])
		var r_loss := ram.hull_max - ram.hull_hp
		var t_loss := tgt.hull_max - tgt.hull_hp
		_expect(t_loss > 0.0 and r_loss > 0.0 and r_loss < t_loss * 0.35,
				"the target takes the impact, the ram much less: target %.1f, rammer %.1f" % [t_loss, r_loss])
		print("[DamageCheck] ram events rammer %s target %s" % [r_ev, t_ev])

	ram.queue_free()
	tgt.queue_free()
	await _ram_charge()

	await _kill_types(bus)
	print("[DamageCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(0 if _fails == 0 else 1)


## ship_destroyed carries the damage type of the kill; a hazard has none.
func _kill_types(bus: LocationEventBus) -> void:
	var seen: Array = []
	bus.ship_destroyed.connect(func(_s: Node, _p: Vector3, _f: String, type: String) -> void: seen.append(type))
	var resolver := get_node("DamageResolver") as DamageResolver
	for type: String in ["energy", "heat", "emp", "collision", ""]:
		var s := _spawn("draugr_longship", Vector3(-9000, 0, 9000))
		await _frames(2)
		s.shield_hp = 0.0
		if type == "":
			bus.hazard_damage.emit(s, 1.0e9, true, &"test")
		else:
			resolver._typed_damage(s, 1.0e9, type, &"", Vector3.ZERO, 0)
		_expect(s.is_queued_for_deletion() == (type != "emp"), "kill by '%s' (EMP does no hull damage)" % type)
		s.queue_free()
		await _frames(2)
	_expect(seen == ["energy", "heat", "collision", ""], "ship_destroyed has the damage type: %s" % [seen])


## Draugr spearhead with `ram` on: a striker with a ram charges into the target (§Ramming) and hits it.
func _ram_charge() -> void:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"zz_dmg/ram"
	def.sites = [] as Array[Dictionary]
	def.spawn_tables = [] as Array[Dictionary]
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	inst.set_state(LocationInstance.State.ACTIVE)
	var striker := _factory.spawn_ship("draugr_berserker", "kit", Vector3.ZERO, "draugr_raiders", false, {}, "warband", inst) as Ship
	var target := _factory.spawn_ship("civic_roadster", "civic_roadster_a", Vector3(0, 0, -1500),
			Session.local_record().faction, false, {}, "patrol", inst) as Ship
	await _frames(3)
	for s: Ship in [striker, target]:
		s.hull_max = 1.0e6
		s.hull_hp = 1.0e6
	_calm(target)   # a target that holds still: the check is about the charge, not a chase
	var hits := {"n": 0}
	LocationEventBus.of(striker).ship_collided.connect(func(s: Node, o: Node, _p: StringName, _c: float, _m: float) -> void:
		if s == target and o == striker:
			hits.n += 1)
	var c := Commander.create(inst, "draugr_raiders", ContentRegistry.get_doctrine(&"draugr_raiders"), [striker])
	var charging := false
	var near := INF
	for i in 40 * 60:
		charging = charging or c.charges.has(&"striker_ram")
		near = minf(near, striker.global_position.distance_to(target.global_position))
		if i % 120 == 0:
			print("[DamageCheck] t=%d phase=%s d=%.0f v=%.0f goal=%s tpos=%s" % [i / 60, c.phase.id if c.phase else &"-",
				striker.global_position.distance_to(target.global_position), striker.linear_velocity.length(),
				c.charges.get(&"striker_ram", "-"), target.global_position])
		if hits.n > 0:
			break
		await get_tree().physics_frame
	_expect(charging and not c.charges.has(&"striker"), "the striker with a ram gets a ram charge, not the pass point")
	_expect(hits.n > 0 and target.hull_hp < target.hull_max, "the ram charge hits the target (%d contacts, target lost %.0f, nearest %.0f m)" % [hits.n, target.hull_max - target.hull_hp, near])
	inst.viewport.queue_free()
	await _frames(2)
