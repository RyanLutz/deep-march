extends Node

## Trader between a producer and a consumer (system-economy.md §5.4, §13). Headless. Uses an
## EconomyService node with two markets and a wallet, 24 ticks, a fixed hold.
## Godot --headless --path . res://test/EconomyArbitrageCheck.tscn

const TICKS := 48
const ACCOUNT := "org:trader"

var _fail: int = 0


func _ready() -> void:
	# A hold below the producer's output (40 ore per tick) settles at a steady profit: bounded, not falling.
	var small := await _run(20)
	_expect(small["last"] <= small["bound"] and absf(small["last"] - _mean(small["profits"].slice(TICKS - 12, TICKS - 6))) < 5.0,
			"hold 20: profit settles (%.1f per tick) below the bound %.0f" % [small["last"], small["bound"]])
	# A hold above it drains the producer and fills the consumer: profit per tick falls.
	var big := await _run(100)
	_expect(big["last"] < big["first"], "hold 100: profit per tick falls (%.1f -> %.1f)" % [big["first"], big["last"]])
	print("[EconomyArbitrageCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## One run of TICKS ticks with a hold of `hold_units` vu of ore. Returns {first, last, bound, profits}.
func _run(hold_units: int) -> Dictionary:
	ContentRegistry.get_economy_config().shortage_chance = 0.0   # this check measures the base prices; shortages pay above the bound
	var eco := EconomyService.new()
	add_child(eco)
	await get_tree().process_frame
	var mine := {"module": 0, "inputs": {}, "outputs": {"iron_ore": 10}, "cycles": 4}
	var mill := {"module": 0, "inputs": {"iron_ore": 4}, "outputs": {"steel_ingots": 2}, "cycles": 10}
	eco.set_station("test#mine", &"mining", [mine])
	eco.set_station("test#mill", &"manufacturing", [mill])
	eco.open_wallet(ACCOUNT)
	var start := eco.balance(ACCOUNT)
	var cargo: Dictionary = {}
	var profits: Array = []
	for t in TICKS:
		var before := eco.balance(ACCOUNT)
		# The trader moves the number of units that earns most (hold, stock and room permitting).
		var n_buy := _best_units(eco, hold_units - int(cargo.get("iron_ore", 0)))
		if n_buy > 0:
			cargo = eco.execute_trade("test#mine", ACCOUNT, cargo, float(hold_units), "iron_ore", &"buy", n_buy)["cargo"]
		var n_sell := int(cargo.get("iron_ore", 0))
		if n_sell > 0:
			var sell := eco.execute_trade("test#mill", ACCOUNT, cargo, float(hold_units), "iron_ore", &"sell", n_sell)
			if sell["ok"]:
				cargo = sell["cargo"]
		profits.append(eco.balance(ACCOUNT) - before)
		eco.tick()
	var first := _mean(profits.slice(0, 6))
	var last := _mean(profits.slice(TICKS - 6))
	var bound := float(hold_units) * 20.0 * (2.0 * 1.05 - 0.5 * 0.95)   # base price 20, from the lowest sell to the highest buy price
	print("[EconomyArbitrageCheck] hold %d: profit per tick %s" % [hold_units, profits])
	print("[EconomyArbitrageCheck] hold %d: mean first 6 ticks %.1f, last 6 %.1f, bound %.0f; wallet %d -> %d" % [hold_units, first, last, bound, start, eco.balance(ACCOUNT)])
	var net := 0
	for r in eco.ledger:
		net += int(eco.ledger[r])
	print("[EconomyArbitrageCheck] hold %d: ledger %s net %d" % [hold_units, eco.ledger, net])
	_expect(profits.max() <= bound, "hold %d: no tick beats the bound %.0f (max %d)" % [hold_units, bound, profits.max()])
	var stock_ok := true
	for k: String in eco.markets:
		for g: String in eco.markets[k]["stock"]:
			stock_ok = stock_ok and int(eco.markets[k]["stock"][g]) >= 0
	_expect(stock_ok and net == eco.balance(ACCOUNT), "hold %d: no stock below 0; ledger net equals the wallet" % hold_units)
	eco.queue_free()
	return {"first": first, "last": last, "bound": bound, "profits": profits}


## Units (0 .. max_units) of ore with the best profit: buy at the mine, sell at the mill.
func _best_units(eco: EconomyService, max_units: int) -> int:
	var cfg := ContentRegistry.get_economy_config()
	var ore := ContentRegistry.get_good(&"iron_ore")
	var mine: Dictionary = eco.markets["test#mine"]
	var mill: Dictionary = eco.markets["test#mill"]
	var best := 0
	var best_profit := 0
	for n in range(1, max_units + 1):
		var b := Pricing.quote(ore, int(mine["stock"]["iron_ore"]), int(EconomyService.limits(mine, "iron_ore", cfg)["ref"]), &"buy", n, cfg)
		var s := Pricing.quote(ore, int(mill["stock"]["iron_ore"]), int(EconomyService.limits(mill, "iron_ore", cfg)["ref"]), &"sell", n, cfg)
		if int(b["units"]) < n or int(s["units"]) < n:
			break
		if int(s["total"]) - int(b["total"]) > best_profit:
			best_profit = int(s["total"]) - int(b["total"])
			best = n
	return best


static func _mean(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += float(v)
	return s / maxf(a.size(), 1)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[EconomyArbitrageCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
