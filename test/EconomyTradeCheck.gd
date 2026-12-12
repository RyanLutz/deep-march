extends Node

## Trade and Cargo (system-economy.md §6.1, §4.7). Headless.
## Godot --headless --path . res://test/EconomyTradeCheck.tscn

var _fail: int = 0
var _cfg: EconomyConfig
var _goods: Dictionary


func _ready() -> void:
	_cfg = ContentRegistry.get_economy_config()
	_goods = ContentRegistry.goods
	var ore := ContentRegistry.get_good(&"iron_ore")           # vol 1.0, mass 3.0
	var boards := ContentRegistry.get_good(&"circuit_boards")  # vol 0.2
	var market := {"stock": {"iron_ore": 100, "circuit_boards": 10}, "targets": {"iron_ore": 100, "circuit_boards": 10}, "lines": []}

	# Cargo
	var cargo := {"iron_ore": 4, "circuit_boards": 5}
	_expect(is_equal_approx(Cargo.volume(cargo, _goods), 5.0) and is_equal_approx(Cargo.mass(cargo, _goods), 14.0), "Cargo: volume 5.0, mass 14.0")
	_expect(Cargo.volume({}, _goods) == 0.0, "Cargo: empty hold")

	# good buy
	var r := Trade.execute(market, 2000, {}, 20.0, ore, &"buy", 10, _goods, _cfg)
	_expect(r["ok"] and r["stock"] == 90 and r["cargo"] == {"iron_ore": 10} and r["balance"] == 2000 - int(r["total"]) and r["ledger"] == &"trade_buy" and r["total"] > 0, "buy 10: stock, cargo, balance, ledger (%s)" % [r])
	_expect(market["stock"]["iron_ore"] == 100, "inputs are not changed in place")
	# good sell
	var s := Trade.execute({"stock": {"iron_ore": 90}, "targets": {"iron_ore": 100}, "lines": []}, 500, {"iron_ore": 10}, 20.0, ore, &"sell", 4, _goods, _cfg)
	_expect(s["ok"] and s["stock"] == 94 and s["cargo"] == {"iron_ore": 6} and s["balance"] == 500 + int(s["total"]) and s["ledger"] == &"trade_sell", "sell 4: stock, cargo, balance, ledger")
	var all := Trade.execute({"stock": {"iron_ore": 90}, "targets": {"iron_ore": 100}, "lines": []}, 500, {"iron_ore": 4}, 20.0, ore, &"sell", 4, _goods, _cfg)
	_expect(all["ok"] and not (all["cargo"] as Dictionary).has("iron_ore"), "selling all removes the cargo entry")

	# refusals change nothing
	_refuse(market, 2000, {}, 20.0, ore, &"buy", 0, "bad_amount")
	_refuse(market, 2000, {}, 20.0, ore, &"buy", _cfg.max_trade_units + 1, "bad_amount")
	_refuse(market, 2000, {}, 20.0, ore, &"swap", 1, "bad_amount")
	_refuse(market, 2000, {}, 20.0, ContentRegistry.get_good(&"missile_warheads"), &"buy", 1, "no_market")
	_refuse(market, 2000, {}, 200.0, ore, &"buy", 101, "no_stock")
	_refuse(market, 2000, {"iron_ore": 15}, 20.0, ore, &"buy", 6, "hold_full")
	_refuse(market, 10, {}, 20.0, ore, &"buy", 5, "no_credits")
	_refuse(market, 2000, {"iron_ore": 2}, 20.0, ore, &"sell", 3, "no_cargo")
	_refuse({"stock": {"iron_ore": 199}, "targets": {"iron_ore": 100}, "lines": []}, 2000, {"iron_ore": 5}, 20.0, ore, &"sell", 5, "station_full")
	# hold exactly full is allowed
	var exact := Trade.execute(market, 2000, {}, 10.0, ore, &"buy", 10, _goods, _cfg)
	_expect(exact["ok"], "buy up to exactly the hold capacity works")
	# boards are dense: more fit
	var dense := Trade.execute(market, 5000, {}, 2.0, boards, &"buy", 10, _goods, _cfg)
	_expect(dense["ok"], "10 boards (2.0 vu) fit a 2.0 vu hold")

	# reference from demand: a consumer line raises the reference and so lowers the price
	var lines := [{"inputs": {"iron_ore": 40}, "outputs": {}, "cycles": 1}]
	var high_demand := {"stock": {"iron_ore": 100}, "targets": {"iron_ore": 100}, "lines": lines}
	var a := Trade.execute(market, 5000, {}, 50.0, ore, &"buy", 1, _goods, _cfg)
	var b := Trade.execute(high_demand, 5000, {}, 50.0, ore, &"buy", 1, _goods, _cfg)
	_expect(int(b["total"]) > int(a["total"]), "same stock, more demand: dearer (%d vs %d)" % [b["total"], a["total"]])
	# a line-only good is on the market even without a target
	var line_only := Trade.execute({"stock": {"iron_ore": 5}, "targets": {}, "lines": lines}, 5000, {}, 50.0, ore, &"buy", 1, _goods, _cfg)
	_expect(line_only["ok"], "a good that only a line uses is listed")

	# round trip loses credits
	var bought := Trade.execute(market, 2000, {}, 50.0, ore, &"buy", 20, _goods, _cfg)
	var m2 := {"stock": {"iron_ore": bought["stock"]}, "targets": {"iron_ore": 100}, "lines": []}
	var back := Trade.execute(m2, bought["balance"], bought["cargo"], 50.0, ore, &"sell", 20, _goods, _cfg)
	_expect(back["ok"] and back["balance"] < 2000 and back["stock"] == 100, "buy 20 then sell 20: stock back to 100, credits lower (%d)" % back["balance"])

	print("[EconomyTradeCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _refuse(market: Dictionary, balance: int, cargo: Dictionary, hold: float, good: GoodDefinition, side: StringName, n: int, reason: String) -> void:
	var before_stock: Dictionary = (market["stock"] as Dictionary).duplicate()
	var r := Trade.execute(market, balance, cargo, hold, good, side, n, _goods, _cfg)
	_expect(not r["ok"] and r["reason"] == reason and r["balance"] == balance and r["cargo"] == cargo and market["stock"] == before_stock and r["total"] == 0,
			"refused '%s' (got %s) and nothing changed" % [reason, r["reason"]])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
		print("[EconomyTradeCheck] FAIL: %s" % what)
