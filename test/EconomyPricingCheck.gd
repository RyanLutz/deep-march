extends Node

## Pricing (system-economy.md §5). Headless.
## Godot --headless --path . res://test/EconomyPricingCheck.tscn

var _fail: int = 0
var _cfg: EconomyConfig


func _ready() -> void:
	_cfg = ContentRegistry.get_economy_config()
	var ore := ContentRegistry.get_good(&"iron_ore")      # base 20, elasticity 1.0
	var kits := ContentRegistry.get_good(&"medical_kits") # base 120, elasticity 0.6

	# factor
	_expect(is_equal_approx(Pricing.factor(0, 100, 1.0, _cfg), 2.0), "stock 0: x2.0")
	_expect(is_equal_approx(Pricing.factor(100, 100, 1.0, _cfg), 1.0), "stock = reference: x1.0")
	_expect(is_equal_approx(Pricing.factor(150, 100, 1.0, _cfg), 0.5), "stock 1.5 x reference: x0.5")
	_expect(is_equal_approx(Pricing.factor(500, 100, 1.0, _cfg), 0.5), "huge stock: clamped at the minimum")
	_expect(is_equal_approx(Pricing.factor(0, 100, 0.6, _cfg), 1.6) and is_equal_approx(Pricing.factor(150, 100, 0.6, _cfg), 0.7), "elasticity 0.6: x1.6 / x0.7")
	_expect(Pricing.factor(50, 100, 1.0, _cfg) > Pricing.factor(80, 100, 1.0, _cfg), "less stock, higher price")

	# unit price: spread, rounding
	_expect(Pricing.unit_price(ore, 100, 100, &"buy", _cfg) == 21 and Pricing.unit_price(ore, 100, 100, &"sell", _cfg) == 19, "ore at reference: buy 21, sell 19")
	_expect(Pricing.unit_price(kits, 100, 100, &"buy", _cfg) == 126 and Pricing.unit_price(kits, 100, 100, &"sell", _cfg) == 114, "kits at reference: buy 126, sell 114")
	for stock in [0, 10, 50, 100, 150, 200]:
		_expect(Pricing.unit_price(ore, stock, 100, &"buy", _cfg) > Pricing.unit_price(ore, stock, 100, &"sell", _cfg), "buy > sell at stock %d" % stock)

	# reference, capacity
	_expect(Pricing.reference_stock(100, 0, _cfg) == 100, "reference: role target when demand is small")
	_expect(Pricing.reference_stock(10, 30, _cfg) == 180, "reference: demand x 6 ticks when larger (30 x 6)")
	_expect(Pricing.reference_stock(0, 0, _cfg) == 1, "reference: at least 1")
	_expect(Pricing.capacity(100, _cfg) == 200, "capacity = reference x 2")

	# quote
	var q := Pricing.quote(ore, 100, 100, &"buy", 3, _cfg)
	_expect(q["units"] == 3 and q["total"] == Pricing.unit_price(ore, 100, 100, &"buy", _cfg) + Pricing.unit_price(ore, 99, 100, &"buy", _cfg) + Pricing.unit_price(ore, 98, 100, &"buy", _cfg), "buy 3: sum of unit prices with the stock moving")
	_expect(Pricing.quote(ore, 5, 100, &"buy", 10, _cfg)["units"] == 5, "buy more than stock: only the stock fits")
	_expect(Pricing.quote(ore, 195, 100, &"sell", 10, _cfg)["units"] == 5, "sell above capacity: only the room fits")
	var big := Pricing.quote(ore, 100, 100, &"buy", 40, _cfg)
	_expect(big["total"] > 40 * Pricing.unit_price(ore, 100, 100, &"buy", _cfg), "a big buy costs more than n x the first price (price impact)")
	# round trip loses at least the spread
	var buy := Pricing.quote(ore, 100, 100, &"buy", 20, _cfg)
	var sell := Pricing.quote(ore, 100 - 20, 100, &"sell", 20, _cfg)
	_expect(sell["total"] < buy["total"], "buy 20 then sell 20 at one station loses credits (%d -> %d)" % [buy["total"], sell["total"]])
	_expect(float(sell["total"]) <= float(buy["total"]) * (1.0 - _cfg.spread / 2.0), "round trip loses at least half the spread")

	# flows and market goods
	var lines := [
		{"inputs": {"iron_ore": 4}, "outputs": {"steel_ingots": 2}, "cycles": 10},
		{"inputs": {"scrap_metal": 4}, "outputs": {"steel_ingots": 2}, "cycles": 5},
		{"inputs": {"steel_ingots": 1}, "outputs": {}, "cycles": 2},
	]
	var f := Pricing.flows(lines)
	_expect(f["iron_ore"] == {"demand": 40, "supply": 0}, "flows: ore demand 40")
	_expect(f["steel_ingots"] == {"demand": 2, "supply": 30}, "flows: ingots demand 2, supply 30")
	_expect(f["scrap_metal"]["demand"] == 20, "flows: scrap demand 20")
	_expect(Pricing.market_goods({"ration_packs": 40}, lines) == ["iron_ore", "ration_packs", "scrap_metal", "steel_ingots"], "market goods: targets + line goods, sorted")
	_expect(Pricing.flows([]).is_empty(), "no lines: no flows")

	print("[EconomyPricingCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
		print("[EconomyPricingCheck] FAIL: %s" % what)
