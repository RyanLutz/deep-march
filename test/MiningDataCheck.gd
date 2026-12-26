extends Node

## Mining data (system-mining.md §3, §4, §7). Headless: goods, config, body type and grade, refine roll.
## Godot --headless --path . res://test/MiningDataCheck.tscn

const ROLLS := 100000

var _fail: int = 0
var _cfg: MiningConfig


func _ready() -> void:
	_cfg = ContentRegistry.get_mining_config()
	_check_goods()
	_check_grade_and_type()
	_check_bodies()
	_check_refine()
	print("[MiningDataCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _check_goods() -> void:
	var ores := 0
	var mats: Dictionary = {}
	for type: String in ["metallic", "crystalline", "volatile", "exotic"]:
		for grade: String in ["low", "medium", "high"]:
			var g := ContentRegistry.get_good(Mining.ore_good(type, grade))
			ores += 1
			_expect(g != null and g.id == Mining.ore_good(type, grade) and g.category == &"raw" and g.volume == 1.0 and g.base_price > 0, "ore %s %s" % [type, grade])
		for rarity: String in _cfg.materials[type]:
			for id: String in _cfg.materials[type][rarity]:
				mats[id] = true
				var m := ContentRegistry.get_good(StringName(id))
				var price: int = {"common": 25, "uncommon": 80, "rare": 250}[rarity] * (4 if type == "exotic" else 1)
				_expect(m != null and m.id == StringName(id) and m.category == &"processed" and m.volume == 0.5 and m.mass > 0.0 and m.base_price == price, "material %s" % id)
	_expect(ores == 12 and mats.size() == 21, "12 ores and 21 materials (%d, %d)" % [ores, mats.size()])
	_expect(ContentRegistry.get_good(&"iron_ore") == null and ContentRegistry.get_good(&"water_ice") == null, "iron_ore and water_ice are gone")


func _check_grade_and_type() -> void:
	for c: Array in [[0.0, "low"], [0.449, "low"], [0.45, "medium"], [0.749, "medium"], [0.75, "high"], [1.0, "high"]]:
		_expect(Mining.grade_of(c[0], _cfg) == c[1], "grade of %s is %s" % c)
	var count: Dictionary = {}
	for i in 20000:
		var look := {"site_key": "s", "obj_index": i, "asteroid_type": "rock", "richness": 0.5}
		var again := look.duplicate()
		Mining.stamp(look)
		Mining.stamp(again)
		_expect(look == again, "same key and index, same ore (%d)" % i)
		count[look["ore_type"]] = int(count.get(look["ore_type"], 0)) + 1
	_expect(absf(count.get("metallic", 0) / 20000.0 - 0.65) < 0.02 and count.get("metallic", 0) + count.get("crystalline", 0) == 20000, "rock type weights %s" % [count])
	for c: Array in [["ice", "volatile"], ["strange", "exotic"]]:
		var look := {"site_key": "s", "obj_index": 1, "asteroid_type": c[0], "richness": 0.9}
		Mining.stamp(look)
		_expect(look.get("ore_type") == c[1] and look.get("grade") == "high", "%s body gives %s" % c)
	var piece := {"site_key": "s", "obj_index": 1, "shape": "kit"}
	Mining.stamp(piece)
	_expect(not piece.has("ore_type") and not piece.has("grade"), "a debris piece gives no ore")


## The looks the location builds: field rocks and site objects, twice.
func _check_bodies() -> void:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_mining"
	def.spawn_tables.clear()
	var sites: Array = []
	for id: StringName in [&"asteroid_field", &"ice_pocket", &"very_large_asteroid", &"debris_field"]:
		sites.append({"site_id": id, "position": Vector3(20000 + 6000 * sites.size(), 0, 0), "heading_deg": 0.0, "owner": &"",
				"params": {"field": {"radius": 400.0, "density": 1.0}} if id in [&"asteroid_field", &"ice_pocket"] else {}})
	def.sites.assign(sites)
	var runs: Array = []
	for run in 2:
		var looks: Array = []
		for e: Dictionary in LocationSpawner.fields_of(def):
			var field := AsteroidField.new()
			field.setup(e, load("res://data/world_config.tres"), true)
			looks.append_array(field._rocks.map(func(r: Dictionary) -> Dictionary: return field._look_of(r)))
			field.free()
		for e: Dictionary in LocationSpawner.site_objects_of(def):
			looks.append_array((e["objects"] as Array).map(func(o: Dictionary) -> Dictionary: return o["look"]))
		runs.append(looks)
	_expect(runs[0] == runs[1], "two builds give the same looks")
	var types: Dictionary = {}
	for look: Dictionary in runs[0]:
		var rock := look.has("asteroid_type")
		_expect(rock == look.has("ore_type") and rock == look.has("grade"), "only asteroid bodies carry ore: %s" % look.get("site_key"))
		if rock:
			_expect(look["grade"] == Mining.grade_of(look["richness"], _cfg), "grade follows richness")
			types[look["ore_type"]] = true
	_expect(types.has("metallic") and types.has("crystalline") and types.has("volatile"), "types in the location: %s" % [types.keys()])


func _check_refine() -> void:
	var rng := RandomNumberGenerator.new()
	for grade: String in ["low", "medium", "high"]:
		var want: Dictionary = _cfg.rarity_chances[grade]
		for type: String in _cfg.materials:
			rng.seed = hash([type, grade])
			var out := Mining.refine(Mining.ore_good(type, grade), ROLLS, rng, _cfg)
			var total := 0
			for rarity: String in want:
				var list: Array = _cfg.materials[type][rarity]
				var n := 0
				for id: String in list:
					n += int(out.get(id, 0))
					var share: float = float(want[rarity]) / 100.0 / list.size()
					_expect(absf(int(out.get(id, 0)) / float(ROLLS) - share) < 0.01, "%s %s %s share %s" % [type, grade, id, share])
				_expect(float(want[rarity]) > 0.0 or n == 0, "%s %s: no %s" % [type, grade, rarity])
				total += n
			_expect(total == ROLLS, "%s %s: one material per unit (%d)" % [type, grade, total])
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 7
	b.seed = 7
	_expect(Mining.refine(&"metallic_ore_high", 50, a, _cfg) == Mining.refine(&"metallic_ore_high", 50, b, _cfg), "same seed, same result")
	_expect(Mining.refine(&"iron", 5, a, _cfg).is_empty() and Mining.refine(&"metallic_ore_low", 0, a, _cfg).is_empty(), "no ore, no result")


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
		print("[MiningDataCheck] FAIL: %s" % what)
