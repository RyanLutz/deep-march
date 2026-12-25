extends Node

## Economy tick (system-economy.md §7, §4.6). Headless, pure (no Session): the static market maths.
## Godot --headless --path . res://test/EconomyTickCheck.tscn

var _fail: int = 0
var _cfg: EconomyConfig
var _plain: EconomyConfig   # no background trade: isolates the lines


func _ready() -> void:
	_cfg = ContentRegistry.get_economy_config()
	_plain = _cfg.duplicate() as EconomyConfig
	_plain.background_trade_fraction = 0.0
	var ore_steel := {"inputs": {"iron_ore": 4}, "outputs": {"steel_ingots": 2}, "cycles": 10}
	var steel_boards := {"inputs": {"steel_ingots": 2, "water_ice": 1}, "outputs": {"circuit_boards": 2}, "cycles": 2}

	# Inputs limit the line: 9 ore make 2 cycles.
	var m := _market({"iron_ore": 9, "steel_ingots": 0}, {"steel_ingots": 100}, [ore_steel])
	EconomyService.tick_market(m, _plain)
	_expect(m["stock"]["iron_ore"] == 1 and m["stock"]["steel_ingots"] == 4, "9 ore, 4 per cycle: 2 cycles, ore 1, steel 4 (%s)" % [m["stock"]])
	# Room limits the line: cap of steel is 200 (target 100 x 2.0).
	m = _market({"iron_ore": 400, "steel_ingots": 197}, {"steel_ingots": 100}, [ore_steel])
	EconomyService.tick_market(m, _plain)
	_expect(m["stock"]["steel_ingots"] == 199 and m["stock"]["iron_ore"] == 396, "room for 3 steel: 1 cycle (%s)" % [m["stock"]])
	# Cycles limit.
	m = _market({"iron_ore": 400, "steel_ingots": 0}, {"steel_ingots": 100}, [ore_steel])
	EconomyService.tick_market(m, _plain)
	_expect(m["stock"]["steel_ingots"] == 20 and m["stock"]["iron_ore"] == 360, "cycles 10: 20 steel from 40 ore")

	# Shortage cascades: no ore, no steel, no boards.
	var chain := [ore_steel, steel_boards]
	m = _market({"iron_ore": 0, "steel_ingots": 0, "water_ice": 10, "circuit_boards": 0}, {"circuit_boards": 50, "water_ice": 10}, chain)
	EconomyService.tick_market(m, _plain)
	_expect(m["stock"]["circuit_boards"] == 0 and m["stock"]["steel_ingots"] == 0, "no ore: no steel and no boards")
	# With ore, the later line uses what the earlier one made (fixed order).
	m = _market({"iron_ore": 8, "steel_ingots": 0, "water_ice": 10, "circuit_boards": 0}, {"circuit_boards": 50, "water_ice": 10}, chain)
	EconomyService.tick_market(m, _plain)
	_expect(m["stock"]["steel_ingots"] == 0 and m["stock"]["circuit_boards"] == 4 and m["stock"]["water_ice"] == 8,
			"ore -> steel -> boards in one tick in line order (%s)" % [m["stock"]])
	m = _market({"iron_ore": 8, "steel_ingots": 0, "water_ice": 10, "circuit_boards": 0}, {"circuit_boards": 50, "water_ice": 10}, [steel_boards, ore_steel])
	EconomyService.tick_market(m, _plain)
	_expect(m["stock"]["steel_ingots"] == 4 and m["stock"]["circuit_boards"] == 0, "reversed order: boards wait a tick (%s)" % [m["stock"]])

	# Background trade closes 10 % of the gap; at the target it holds.
	m = _market({"iron_ore": 50}, {"iron_ore": 100}, [])
	EconomyService.tick_market(m, _cfg)
	_expect(m["stock"]["iron_ore"] == 55, "stock 50, target 100: +5 (%d)" % m["stock"]["iron_ore"])
	m = _market({"iron_ore": 150}, {"iron_ore": 100}, [])
	EconomyService.tick_market(m, _cfg)
	_expect(m["stock"]["iron_ore"] == 145, "stock 150, target 100: -5")
	m = _market({"iron_ore": 100}, {"iron_ore": 100}, [])
	EconomyService.tick_market(m, _cfg)
	_expect(m["stock"]["iron_ore"] == 100, "at the target: no change")
	# Clamp 0 .. capacity.
	m = _market({"iron_ore": 900}, {"iron_ore": 100}, [])
	EconomyService.tick_market(m, _cfg)
	_expect(m["stock"]["iron_ore"] == 200, "stock above capacity falls to capacity 200 (%d)" % m["stock"]["iron_ore"])
	m = _market({"iron_ore": -50}, {"iron_ore": 0}, [])
	EconomyService.tick_market(m, _cfg)
	_expect(m["stock"]["iron_ore"] == 0, "negative stock is clamped to 0")

	# Determinism: the same market ticks to the same stock; the same key gives the same first stock.
	var lines := [ore_steel, steel_boards]
	var a := EconomyService.make_market("loc#1", &"manufacturing", lines, _cfg)
	var b := EconomyService.make_market("loc#1", &"manufacturing", lines, _cfg)
	var c := EconomyService.make_market("loc#2", &"manufacturing", lines, _cfg)
	_expect(a["stock"] == b["stock"], "same key, same initial stock")
	_expect(a["stock"] != c["stock"], "another key, another initial stock")
	var inside := not (a["stock"] as Dictionary).is_empty()
	for g: String in a["stock"]:
		var lim := EconomyService.limits(a, g, _cfg)
		inside = inside and int(a["stock"][g]) >= 0 and int(a["stock"][g]) <= int(lim["cap"]) \
				and absf(int(a["stock"][g]) - int(lim["ref"]) * float(a["rest"].get(g, 1.0))) <= int(lim["ref"]) * float(a["rest"].get(g, 1.0)) * 0.5 + 1.0
	_expect(inside, "initial stock is the resting stock x 0.5 .. 1.5 and within capacity")
	for _i in 5:
		EconomyService.tick_market(a, _cfg)
		EconomyService.tick_market(b, _cfg)
	_expect(a["stock"] == b["stock"], "5 ticks later the two copies still agree (deterministic)")

	# A damaged module (fewer lines) changes supply, demand and price.
	var drum := {"inputs": {"ration_packs": 3, "medical_kits": 1}, "outputs": {}, "cycles": 4}
	var forge := {"inputs": {}, "outputs": {"iron_ore": 10}, "cycles": 4}
	var whole := {"stock": {"ration_packs": 60}, "targets": {"ration_packs": 60}, "lines": [drum, forge]}
	var hurt := {"stock": {"ration_packs": 60}, "targets": {"ration_packs": 60}, "lines": []}
	var good := ContentRegistry.get_good(&"ration_packs")
	var ref_whole := int(EconomyService.limits(whole, "ration_packs", _cfg)["ref"])
	var ref_hurt := int(EconomyService.limits(hurt, "ration_packs", _cfg)["ref"])
	_expect(Pricing.flows(whole["lines"])["ration_packs"]["demand"] == 12 and not Pricing.flows(hurt["lines"]).has("ration_packs"),
			"drum lines: demand 12 whole, none when damaged")
	_expect(ref_whole == 72 and ref_hurt == 60, "reference stock falls with the demand (%d vs %d)" % [ref_whole, ref_hurt])
	_expect(Pricing.unit_price(good, 60, ref_whole, &"buy", _cfg) > Pricing.unit_price(good, 60, ref_hurt, &"buy", _cfg),
			"same stock, less demand: cheaper")
	var ore := _market({"iron_ore": 10}, {"iron_ore": 100}, [forge])
	var no_ore := _market({"iron_ore": 10}, {"iron_ore": 100}, [])
	EconomyService.tick_market(ore, _plain)
	EconomyService.tick_market(no_ore, _plain)
	_expect(ore["stock"]["iron_ore"] == 50 and no_ore["stock"]["iron_ore"] == 10, "a damaged producer adds no stock")

	print("[EconomyTickCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _market(stock: Dictionary, targets: Dictionary, lines: Array) -> Dictionary:
	return {"role": &"test", "stock": stock.duplicate(), "targets": targets.duplicate(), "lines": lines.duplicate(true)}


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[EconomyTickCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
