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

	_expect(Fit.power_used(def, load0) == 45.0, "default power use: %s" % Fit.power_used(def, load0))
	var st := factory._resolve_stats(def, "civic_shuttle_a")
	_expect(st["shield_max"] == 60, "shield module gives the shield: %s" % st.get("shield_max"))
	_expect(st["mass"] == 1200 + 1400 + 150 + 50, "mass sum: %s" % st["mass"])
	_expect(not st.has("power_draw") and not st.has("tier"), "part keys are not stats")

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

	# A second hull with no shield slot and a high power draw (test data only).
	def.kit["slots"][0]["ids"].append("Z99")
	def.part_stats["hull_Z99"] = {"hp": 1, "mass": 1, "power_draw": 4, "hardpoints": {"turret_hull_A01_1_hp_1": "small"}}
	r = Fit.check(def, load0, "part:hull", "Z99")
	_expect(r.ok and r.removed == {"module:hull_shield": "shield_standard"}, "part swap removes modules: %s" % r)
	def.part_stats["hull_Z99"]["power_draw"] = 40
	_expect(Fit.check(def, load0, "part:hull", "Z99").reason == "not_enough_power", "power budget")
	def.part_stats["hull_A01"]["module_slots"][0]["size"] = "small"
	_expect(Fit.check(def, load0, "module:hull_shield", "shield_standard").reason == "too_large", "module too large")

	print("[FitCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(1 if _fails else 0)
