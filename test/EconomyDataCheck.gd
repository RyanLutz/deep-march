extends Node

## Economy data (system-economy.md §4). Headless: goods, config, role targets, module lines.
## Godot --headless --path . res://test/EconomyDataCheck.tscn

const GOODS := ["iron_ore", "water_ice", "steel_ingots", "circuit_boards", "medical_kits", "missile_warheads", "ration_packs", "scrap_metal"]   # and strange_crystal: found, never made or used
var _fail: int = 0


func _ready() -> void:
	_expect(ContentRegistry.goods.size() == 11, "11 goods loaded (%d)" % ContentRegistry.goods.size())
	for id in GOODS:
		var g := ContentRegistry.get_good(StringName(id))
		_expect(g != null and g.id == StringName(id) and g.volume > 0.0 and g.mass > 0.0 and g.base_price > 0 and g.elasticity > 0.0, "good %s valid" % id)
	var cfg := ContentRegistry.get_economy_config()
	_expect(cfg != null and cfg.starting_credits == 2000 and is_equal_approx(cfg.tick_sec, 600.0), "economy config: 2000 credits, 600 s tick")
	_expect(cfg.price_min_factor < 1.0 and cfg.price_max_factor > 1.0 and cfg.spread > 0.0 and cfg.capacity_factor > 1.0, "economy config ranges sane")
	for role: StationRoleDefinition in ContentRegistry.station_roles.values():
		_expect(not role.economy.is_empty(), "role %s has targets" % role.id)
		for e: Dictionary in role.economy:
			_expect(ContentRegistry.goods.has(String(e["good"])) and int(e["target"]) > 0, "role %s target %s" % [role.id, e["good"]])
	var lines := 0
	var made: Dictionary = {}
	var used: Dictionary = {}
	for m: StationModuleDefinition in ContentRegistry.station_modules.values():
		for line: Dictionary in m.production:
			lines += 1
			_expect(int(line.get("cycles", 0)) > 0 and (not (line.get("outputs", {}) as Dictionary).is_empty() or not (line.get("inputs", {}) as Dictionary).is_empty()), "module %s line has cycles and goods" % m.id)
			for side in ["inputs", "outputs"]:
				for g in (line.get(side, {}) as Dictionary):
					_expect(ContentRegistry.goods.has(String(g)) and int(line[side][g]) > 0, "module %s line good %s" % [m.id, g])
					(made if side == "outputs" else used)[String(g)] = true
	_expect(lines == 17, "17 lines on modules (%d)" % lines)
	for g in GOODS:
		_expect(made.has(g) or g == "scrap_metal", "good %s has a producer (scrap needs salvage, later)" % g)
		_expect(used.has(g), "good %s has a user" % g)
	for id in ["axum-fighter-1", "corvette_patrol"]:
		_expect(ContentRegistry.get_ship(id).base_value > 0, "ship %s has base_value" % id)
	print("[EconomyDataCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
		print("[EconomyDataCheck] FAIL: %s" % what)
