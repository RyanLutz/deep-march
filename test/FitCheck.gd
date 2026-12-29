extends Node
## Headless check of the loadout fit rules, stat sums and part swap (system-loadout.md §6).

var _fails := 0


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("[FitCheck] FAIL: ", what)


func _ready() -> void:
	var def: ShipDefinition = ContentRegistry.get_ship("civic_shuttle").duplicate(true)
	var load0 := ShipFactory.resolve_loadout(def, {}, "civic_shuttle_a")
	var factory := ShipFactory.new()
	add_child(factory)

	var st := factory._resolve_stats(def, "civic_shuttle_a")
	_expect(st["power_draw"] == 39.0, "constant draw of parts and modules, none of weapons: %s" % st.get("power_draw"))
	_expect(st["power_regen"] == 55.0, "the core adds energy: %s" % st.get("power_regen"))
	_expect(st["shield_max"] == 60, "shield module gives the shield: %s" % st.get("shield_max"))
	_expect(st["mass"] == 1200 + 1400 + 150 + 50, "mass sum: %s" % st["mass"])
	_expect(not st.has("price") and not st.has("tier"), "part keys are not stats")
	var off := factory._resolve_stats(def, "civic_shuttle_a", load0.merged({"off": ["hull_shield"]}, true))
	_expect(off["power_draw"] == 31.0, "a module that is off draws nothing: %s" % off["power_draw"])

	var r := Fit.check(def, load0, "module:hull_shield", "")
	_expect(r.ok and r.removed == {"module:hull_shield": "shield_standard"}, "remove module")
	_expect(not factory._resolve_stats(def, "civic_shuttle_a", r.loadout).has("shield_max"), "no module, no shield")
	_expect(Fit.check(def, r.loadout, "module:hull_shield", "shield_standard").ok, "fit module again")
	_expect(Fit.check(def, load0, "module:hull_cargo", "shield_standard").reason == "wrong_category", "wrong category")
	_expect(Fit.check(def, load0, "module:nope", "shield_standard").reason == "unknown_place", "unknown slot")
	_expect(Fit.check(def, load0, "module:hull_shield", "nope").reason == "unknown_item", "unknown item")
	_expect(Fit.check(def, load0, "weapon:turret_hull_A01_1_hp_1", "").ok, "remove weapon")
	_expect(Fit.check(def, load0, "core", "").reason == "unknown_item", "core cannot be removed")
	_expect(Fit.check(def, load0, "part:hull", "Z99").reason == "wrong_part", "part of another kit")

	# A second hull with no shield slot (test data only).
	def.kit["slots"][0]["ids"].append("Z99")
	def.part_stats["hull_Z99"] = {"hp": 1, "mass": 1, "hardpoints": {"turret_hull_A01_1_hp_1": "OMF120"}}
	r = Fit.check(def, load0, "part:hull", "Z99")
	_expect(r.ok and r.removed == {"module:hull_shield": "shield_standard"}, "part swap removes modules: %s" % r)

	# The slot type restricts the fit: a large jammer needs its own type.
	def.part_stats["hull_A01"]["module_slots"][0]["categories"] = ["sensor"]
	_expect(Fit.check(def, load0, "module:hull_shield", "jammer-large").reason == "wrong_category", "no large jammer in a plain sensor slot")
	def.part_stats["hull_A01"]["module_slots"][0]["categories"] = ["jammer_large"]
	_expect(Fit.check(def, load0, "module:hull_shield", "jammer-large").ok, "a jammer_large slot takes it")

	await _sizes()
	_weapon_modules()
	print("[FitCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(1 if _fails else 0)


## Hardpoint sizes (system-weapon_data.md): own size only, legacy name suffixes, default loadouts, spinal mount.
func _sizes() -> void:
	var sizes := Fit.HARDPOINT_SIZES
	_expect(sizes.from_name("small") == &"OMF120" and sizes.from_name("large") == &"OMF320" and sizes.from_name("C0") == &"C0"
			and sizes.from_name("huge") == &"", "names and legacy suffixes")
	var def: ShipDefinition = ContentRegistry.get_ship("civic_shuttle")
	var lo := ShipFactory.resolve_loadout(def, {}, "civic_shuttle_a")
	var at := "weapon:turret_hull_A01_1_hp_1"
	_expect(Fit.check(def, lo, at, "autocannon-medium").reason == "wrong_size", "a larger weapon is refused")
	var big: ShipDefinition = def.duplicate(true)
	big.part_stats["hull_A01"]["hardpoints"]["turret_hull_A01_1_hp_1"] = "OMF200"
	_expect(Fit.check(big, lo, at, "pulse_laser-small").reason == "wrong_size", "a smaller weapon is refused")
	_expect(ShipFactory.resolve_loadout(big, {}, "civic_shuttle_a")["weapons"]["turret_hull_A01_1_hp_1"] == "pulse_laser-medium",
			"a default loadout takes the weapon of the mount size")
	# Every mount of a default ship takes its weapon (also the classes whose sizes come from the model).
	var factory := ShipFactory.new()
	add_child(factory)
	for class_id: String in ContentRegistry.ships:
		var ship_def: ShipDefinition = ContentRegistry.get_ship(class_id)
		var variants: Array = ship_def.variants.keys() if not ship_def.variants.is_empty() else [""]
		for variant: String in variants:
			var want: Dictionary = ShipFactory.resolve_loadout(ship_def, {}, variant).get("weapons", {})
			var ship := factory.spawn_ship(class_id, variant, Vector3.ZERO, "civic_transit_union") as Ship
			if ship == null:
				continue
			for hp: HardpointComponent in ship.find_children("*", "HardpointComponent", true, false):
				_expect(not want.has(hp.hardpoint_id) or hp.get_weapon() != null,
						"%s %s: %s (%s) does not take %s" % [class_id, variant, hp.hardpoint_id, hp.size, want.get(hp.hardpoint_id)])
			ship.queue_free()
			await get_tree().process_frame
	# Spinal mount: one per ship, fixed (test data only).
	var host := Node3D.new()
	var nodes: Array[Node3D] = []
	for name_ in ["HardpointEmpty_a_SX", "HardpointEmpty_b_SX", "HardpointEmpty_c_SX"]:
		var n := Node3D.new()
		n.name = name_
		host.add_child(n)
		nodes.append(n)
	var spinal_def := ShipDefinition.new()
	spinal_def.hardpoint_types = {"a": "gimbal"}
	var ship_node := Ship.new()
	factory._configure_hardpoints(ship_node, nodes, spinal_def, {})
	_expect(nodes.map(func(n: Node3D) -> int: return n.get_child_count()) == [0, 1, 0], "one fixed spinal mount")
	host.free()
	ship_node.free()


## Weapon modules (system-weapon_data.md §3): set, then add, then percent; off stops the changes.
func _weapon_modules() -> void:
	var def: ShipDefinition = ContentRegistry.get_ship("civic_shuttle")
	var hp := "turret_hull_A01_1_hp_1"
	var lo := ShipFactory.resolve_loadout(def, {}, "civic_shuttle_a")
	lo["weapons"][hp] = "test_railgun"
	var at := "wmod:%s/" % hp
	_expect(Fit.check(def, lo, at + "barrel", "test_burst_trigger").reason == "wrong_category", "a trigger is no barrel")
	_expect(Fit.check(def, lo, at + "nope", "test_burst_trigger").reason == "unknown_place", "unknown weapon slot")
	for pair: Array in [["trigger", "test_burst_trigger"], ["magazine", "test_drum_magazine"], ["barrel", "test_light_barrel"]]:
		lo = Fit.check(def, lo, at + pair[0], pair[1])["loadout"]
	var base := ContentRegistry.get_weapon("test_railgun")
	var w := Fit.modded(base, hp, lo)
	_expect(w.fire_mode == "burst" and w.burst_count == 3, "set, also a text value: %s %d" % [w.fire_mode, w.burst_count])
	_expect(w.magazine_size == base.magazine_size + 10, "add: %d" % w.magazine_size)
	_expect(is_equal_approx(w.reload_time, base.reload_time * 1.25 * 1.2), "percent after set: %s" % w.reload_time)
	_expect(is_equal_approx(w.shot_heat, base.shot_heat * 0.75) and is_equal_approx(w.spread, base.spread + 1.0), "add and percent")
	_expect(base.fire_mode == "single", "the weapon file is not changed")
	var drum := ContentRegistry.get_module("test_drum_magazine")
	drum.changes.append({"value": "magazine_size", "operation": "set", "amount": 4})
	_expect(Fit.modded(base, hp, lo).magazine_size == 14, "set runs before add")
	drum.changes.pop_back()
	var off := {"weapon_modules": lo["weapon_modules"], "off": [hp + "/trigger"]}
	_expect(Fit.modded(base, hp, off).fire_mode == "single", "a module that is off changes nothing")

	var factory := ShipFactory.new()
	add_child(factory)
	var with := factory._resolve_stats(def, "civic_shuttle_a", lo)
	var bare := factory._resolve_stats(def, "civic_shuttle_a", lo.merged({"weapon_modules": {}}, true))
	_expect(is_equal_approx(with["mass"] - bare["mass"], 15.0), "module mass, one negative: %s" % (with["mass"] - bare["mass"]))
	_expect(is_equal_approx(with["power_draw"] - bare["power_draw"], 1.0), "module draw")
	var r := Fit.check(def, lo, "weapon:" + hp, "")
	_expect(r.ok and r.removed.size() == 4 and r.loadout["weapon_modules"].is_empty(), "modules leave with the weapon: %s" % r.removed)

	_energy()


## One supply: constant draw empties the capacitor; empty stops weapons and modules until the restart level.
func _energy() -> void:
	var s := Ship.new()
	s.power_capacity = 100.0
	s.power_current = 5.0
	s.power_regen = 0.0
	s.power_draw = 10.0
	s.shield_hp = 20.0
	s._update_power(0.25)
	_expect(is_equal_approx(s.power_current, 2.5) and s.has_power() and s.active_shield() == 20.0, "draw: %s" % s.power_current)
	s._update_power(1.0)
	_expect(s.power_current == 0.0 and not s.has_power() and not s.draw_power(0.0) and s.active_shield() == 0.0, "empty stops all")
	s.power_regen = 8.0
	s._update_power(1.0)
	_expect(is_equal_approx(s.power_current, 8.0) and not s.has_power(), "no draw while stopped, below the restart level")
	s._update_power(1.0)
	_expect(s.has_power() and s.draw_power(1.0), "back at the restart level")
	s.free()
