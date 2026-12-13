extends Node

## MARKET tab and economy header of the station screen (system-economy.md §10). Headless: feeds
## owner events on GameEventBus and checks header, rows, MAX, disabled reasons, requests.
## Godot --headless --path . res://test/MarketTabCheck.tscn

var _fail: int = 0


func _ready() -> void:
	var holder := Node3D.new()
	add_child(holder)
	preload("res://test/StationScreenCheck.gd").build_station(holder, &"trade_hub", "s#1")   # a real station: tabs open in module windows
	var screen := StationScreen.new()
	add_child(screen)
	var markets: Array = []
	var trades: Array = []
	GameEventBus.request_market.connect(func(k: String) -> void: markets.append(k))
	GameEventBus.request_trade.connect(func(k: String, g: StringName, n: int, s: StringName) -> void: trades.append([k, g, n, s]))
	var info := {"controlled": true, "station_key": "s#1", "station_name": "Alpha", "role": "trade_hub",
			"services": [&"landing", &"market"], "fleet_docked": 0, "waiting": false}
	GameEventBus.dock_state_changed.emit(1, &"docked", info)
	_expect(markets == ["s#1"], "opening docked requests the market once (%s)" % [markets])
	_expect(screen.header_text() == "CREDITS — | HOLD — / — VU", "header: dashes before events (%s)" % screen.header_text())
	screen.open_service(&"market")
	_expect(markets.size() == 2, "selecting MARKET requests again")
	var tab: MarketTab = screen._market

	GameEventBus.wallet_changed.emit(1000)
	GameEventBus.cargo_changed.emit(1, {"iron_ore": 40}, 40.0, 100.0)
	var mass: float = 40.0 * ContentRegistry.get_good(&"iron_ore").mass
	_expect(screen.header_text().begins_with("CREDITS 1000 | HOLD 40.0 / 100.0 VU"), "header: credits and hold (%s)" % screen.header_text())
	_expect(screen.header_text().ends_with("+%s MASS" % str(snappedf(mass, 0.1))), "header: cargo mass (%s)" % screen.header_text())

	var rows := [
		{"good": "iron_ore", "stock": 200, "capacity": 300, "supply": 5, "demand": 0, "buy_price": 22, "sell_price": 18},
		{"good": "circuit_boards", "stock": 0, "capacity": 50, "supply": 0, "demand": 2, "buy_price": 160, "sell_price": 140},
		{"good": "scrap_metal", "stock": 300, "capacity": 300, "supply": 0, "demand": 0, "buy_price": 10, "sell_price": 9},
	]
	GameEventBus.market_snapshot.emit("other#9", rows, 10.0)
	_expect(tab.row_goods().is_empty(), "snapshot of another station ignored")
	GameEventBus.market_snapshot.emit("s#1", rows, 10.0)
	_expect(tab.row_goods() == ["iron_ore", "circuit_boards", "scrap_metal"], "rows built")
	_expect(tab.row_text("iron_ore") == "IRON ORE 200 +5 — 22 18 40", "row text (%s)" % tab.row_text("iron_ore"))
	_expect(tab.row_text("circuit_boards") == "CIRCUIT BOARDS 0 — −2 160 140 —", "row text, demand and no held (%s)" % tab.row_text("circuit_boards"))

	tab.select_good("iron_ore")
	_expect(tab.max_units(&"buy") == 45 and tab.max_units(&"sell") == 40, "MAX iron ore: buy min(200, room 60, cash 45), sell held 40 (%d, %d)" % [tab.max_units(&"buy"), tab.max_units(&"sell")])
	tab.set_amount(10)
	_expect(not tab.buy_disabled() and not tab.sell_disabled(), "10 iron ore: both enabled")
	_expect("220" in tab.line_text() and "180" in tab.line_text(), "estimate line (%s)" % tab.line_text())
	tab.set_amount(50)
	_expect(tab.buy_disabled() and "NO CREDITS" in tab.line_text() and "ONLY 40 HELD" in tab.line_text(), "50: no credits to buy, only 40 to sell (%s)" % tab.line_text())
	tab.press_max()
	_expect(not tab.buy_disabled() and not tab.sell_disabled(), "MAX mode: both enabled")
	tab._buy.pressed.emit()
	_expect(trades == [["s#1", &"iron_ore", 45, &"buy"]], "BUY MAX sends request_trade (%s)" % [trades])
	# The offline server (Session autoload) answers at once (not_docked here), so pending is set by hand.
	_expect(not tab.is_pending() and tab.status_text() == "NOT DOCKED", "server reply clears pending (%s)" % tab.status_text())
	tab._pending = true
	tab._update()
	_expect(tab.buy_disabled() and tab.sell_disabled(), "pending: both disabled")
	tab._sell.pressed.emit()
	_expect(trades.size() == 1, "no second request while pending")
	GameEventBus.economy_result.emit(&"trade", true, "", {"good": &"iron_ore", "units": 45, "side": &"buy", "total": 1000})
	_expect(not tab.is_pending() and tab.status_text() == "BOUGHT 45 IRON ORE · 1000 CR", "result text (%s)" % tab.status_text())

	tab.select_good("circuit_boards")
	tab.set_amount(1)
	_expect(tab.buy_disabled() and "NO STOCK" in tab.line_text() and "NOTHING TO SELL" in tab.line_text() and tab.sell_disabled(), "boards: NO STOCK / NOTHING TO SELL (%s)" % tab.line_text())
	GameEventBus.wallet_changed.emit(5000)
	GameEventBus.cargo_changed.emit(1, {"iron_ore": 40}, 99.5, 100.0)
	tab.select_good("scrap_metal")
	_expect(tab.buy_disabled() and "HOLD FULL" in tab.line_text() and tab.sell_disabled() and "NOTHING TO SELL" in tab.line_text(), "scrap: HOLD FULL (%s)" % tab.line_text())
	GameEventBus.cargo_changed.emit(1, {"iron_ore": 40, "scrap_metal": 5}, 40.0, 100.0)
	_expect(tab.sell_disabled() and "STATION FULL" in tab.line_text(), "scrap: station full for sell (%s)" % tab.line_text())

	tab.select_good("iron_ore")
	tab.set_amount(1)
	trades.clear()
	tab._sell.pressed.emit()
	_expect(trades == [["s#1", &"iron_ore", 1, &"sell"]], "SELL sends request_trade")
	GameEventBus.economy_result.emit(&"trade", false, "no_credits", {})
	_expect(tab.status_text() == "NO CREDITS" and not tab.is_pending(), "refusal text")
	GameEventBus.economy_result.emit(&"trade", false, "bad_request", {})
	_expect(tab.status_text() == "BAD REQUEST", "bad_request text")
	for reason in ["bad_request", "not_docked", "not_owner", "no_market", "bad_amount", "no_stock", "hold_full", "no_credits", "no_cargo", "station_full", "no_service", "busy"]:
		_expect(UITokens.ECONOMY_REASON_TEXT.has(reason), "reason text: " + reason)

	var waiting := info.duplicate()
	waiting["waiting"] = true
	GameEventBus.dock_state_changed.emit(1, &"docked", waiting)
	_expect(tab.buy_disabled() and tab.sell_disabled() and tab.row_goods().size() == 3, "waiting: trade disabled, rows kept")
	var n := markets.size()
	GameEventBus.dock_state_changed.emit(1, &"docked", info)
	_expect(markets.size() == n, "update while open does not re-request")

	print("[MarketTabCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[MarketTabCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
