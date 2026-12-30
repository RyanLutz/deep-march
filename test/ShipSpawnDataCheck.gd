extends Node
## Headless: every ship class has a faction, roles, size_class and a place in a spawn list; every faction with
## ships has a loadout table; every table draws a weapon of every size (system-weapon_data.md "Faction loadout tables").

var _failures := 0


func _ready() -> void:
	var listed := {}
	_scan("res://content/traffic_types", listed)
	_scan("res://content/locations", listed)
	_scan("res://content/location_kinds", listed)
	var economy: EconomyConfig = load("res://data/economy_config.tres")
	listed[economy.ambush_ship_class] = true

	var factions := {}
	for id: String in ContentRegistry.ships:
		var def: ShipDefinition = ContentRegistry.ships[id]
		var missing: Array[String] = []
		if ContentRegistry.get_faction(def.faction) == null:
			missing.append("faction")
		else:
			factions[def.faction] = true
		if def.roles.is_empty():
			missing.append("role")
		if def.size_class == &"":
			missing.append("size_class")
		if not listed.has(id):
			missing.append("spawn list")
		_check(missing.is_empty(), "ship %s%s" % [id, "" if missing.is_empty() else ": no " + ", ".join(missing)])

	var sizes := {}
	for w: WeaponDefinition in ContentRegistry.weapons.values():
		if not w.test_data and w.size != &"SX":
			sizes[w.size] = w.size
	for id: String in ContentRegistry.get_all_ids("factions"):
		var table: Dictionary = ContentRegistry.get_faction(id).loadout_table
		if factions.has(id):
			_check(table.has("default"), "faction %s has a loadout table" % id)
		if table.is_empty():
			continue
		var wrong: Array = []
		for row: Dictionary in table.values():
			for type: String in row:
				if ContentRegistry.get_weapon_type(StringName(type)) == null:
					wrong.append(type)
		_check(wrong.is_empty(), "faction %s: known weapon types %s" % [id, wrong])
		var roles: Array[StringName] = []
		var first := Fit.draw_weapons(table, roles, sizes, 7)
		_check(first.values().all(func(w: String) -> bool: return w != ""), "faction %s: the default row covers every size" % id)
		_check(first == Fit.draw_weapons(table, roles, sizes, 7), "faction %s: same seed, same loadout" % id)

	print("[ShipSpawnDataCheck] RESULT %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


## Every "ship_class" value in the resources under `path`.
func _scan(path: String, out: Dictionary) -> void:
	for name in ResourceLoader.list_directory(path):
		var full := path.path_join(name)
		if name.ends_with("/"):
			_scan(full.trim_suffix("/"), out)
		elif name.ends_with(".tres"):
			var res := load(full)
			for p: Dictionary in res.get_property_list():
				if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
					_walk(res.get(p["name"]), out)


func _walk(value: Variant, out: Dictionary) -> void:
	if value is Dictionary:
		if value.has("ship_class"):
			out[String(value["ship_class"])] = true
		for v in value.values():
			_walk(v, out)
	elif value is Array:
		for v in value:
			_walk(v, out)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
	print("[ShipSpawnDataCheck] %s %s" % ["PASS" if ok else "FAIL", what])
