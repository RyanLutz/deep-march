extends Node

## Repair cost (system-economy.md §8). Headless.
## Godot --headless --path . res://test/EconomyRepairCheck.tscn

var _fail: int = 0


func _ready() -> void:
	var cfg := ContentRegistry.get_economy_config()   # repair_value_fraction 0.25
	_expect(Repair.cost(120.0, 120.0, 1500, cfg) == 0, "full hull: free")
	_expect(Repair.cost(130.0, 120.0, 1500, cfg) == 0, "hull above max: free")
	_expect(Repair.cost(0.0, 120.0, 1500, cfg) == 375, "hull 0: 25 % of 1500 = 375")
	_expect(Repair.cost(60.0, 120.0, 1500, cfg) == 188, "half hull: ceil(187.5) = 188")
	_expect(Repair.cost(-10.0, 120.0, 1500, cfg) == 375, "negative hull counts as 0")
	_expect(Repair.cost(119.0, 120.0, 1500, cfg) == 4, "1 hp missing: ceil(3.125) = 4")
	_expect(Repair.cost(50.0, 0.0, 1500, cfg) == 0, "no hull_max: free")
	_expect(Repair.cost(0.0, 120.0, 6000, cfg) > Repair.cost(0.0, 120.0, 1500, cfg), "a dearer ship costs more")
	var ships := [{"hull": 60.0, "hull_max": 120.0, "base_value": 1500}, {"hull": 100.0, "hull_max": 100.0, "base_value": 6000}, {"hull": 0.0, "hull_max": 120.0, "base_value": 1500}]
	_expect(Repair.total(ships, cfg) == 188 + 0 + 375, "total of a list (full hull ship adds 0)")
	print("[EconomyRepairCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
		print("[EconomyRepairCheck] FAIL: %s" % what)
