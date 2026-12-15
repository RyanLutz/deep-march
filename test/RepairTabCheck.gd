extends Node

## REPAIR tab of the station screen (system-economy.md §10). Headless: feeds owner events on
## GameEventBus and checks rows, total, REPAIR ALL, disabled reasons, result text.
## Godot --headless --path . res://test/RepairTabCheck.tscn

var _fail: int = 0


func _ready() -> void:
	var holder := Node3D.new()
	add_child(holder)
	preload("res://test/StationScreenCheck.gd").build_station(holder, &"trade_hub", "s#1")   # a real station: tabs open in module windows
	var screen := StationScreen.new()
	add_child(screen)
	var quotes: Array = []
	var repairs: Array = []
	GameEventBus.request_repair_quote.connect(func(k: String) -> void: quotes.append(k))
	GameEventBus.request_repair.connect(func(k: String, ids: Array) -> void: repairs.append([k, ids]))
	var info := {"controlled": true, "station_key": "s#1", "station_name": "Alpha", "role": "trade_hub",
			"services": [&"landing", &"market", &"repair"], "fleet_docked": 0, "waiting": false}
	GameEventBus.dock_state_changed.emit(1, &"docked", info)
	_expect(quotes == ["s#1"], "opening docked requests a quote (%s)" % [quotes])
	screen.open_service(&"repair")
	_expect(quotes.size() == 2, "selecting REPAIR requests a quote again")
	var tab: RepairTab = screen._repair
	_expect(tab.row_texts().is_empty() and tab.empty_text() == "NOTHING TO REPAIR" and tab.repair_disabled(), "no quote yet: NOTHING TO REPAIR, disabled")

	GameEventBus.wallet_changed.emit(1840)
	var ships := [
		{"id": 5, "name": "Axum Fighter Mk.1", "hull": 60.0, "hull_max": 120.0, "cost": 188},
		{"id": 9, "name": "Patrol Corvette", "hull": 300.0, "hull_max": 400.0, "cost": 375},
	]
	GameEventBus.repair_quote.emit("other#9", ships)
	_expect(tab.row_texts().is_empty(), "quote of another station ignored")
	GameEventBus.repair_quote.emit("s#1", ships)
	_expect(tab.row_texts() == ["AXUM FIGHTER MK.1 50% 188 CR", "PATROL CORVETTE 75% 375 CR"], "rows (%s)" % [tab.row_texts()])
	_expect(tab.total_text() == "TOTAL 563 CR" and not tab.repair_disabled() and tab.line_text() == "", "total, enabled (%s)" % tab.total_text())

	GameEventBus.wallet_changed.emit(500)
	_expect(tab.repair_disabled() and tab.line_text() == "NO CREDITS", "not enough credits: NO CREDITS (%s)" % tab.line_text())
	GameEventBus.wallet_changed.emit(563)
	_expect(not tab.repair_disabled(), "exactly enough credits: enabled")

	var waiting := info.duplicate()
	waiting["waiting"] = true
	GameEventBus.dock_state_changed.emit(1, &"docked", waiting)
	_expect(tab.repair_disabled() and tab.line_text() == UITokens.ECON_TEXT_REPAIR_WAITING, "waiting: disabled (%s)" % tab.line_text())
	tab.press_repair_all()
	_expect(repairs.is_empty(), "disabled button sends nothing")
	GameEventBus.dock_state_changed.emit(1, &"docked", info)
	_expect(not tab.repair_disabled() and tab.row_texts().size() == 2, "docked update keeps the rows")

	tab._button.pressed.emit()
	_expect(repairs == [["s#1", [5, 9]]], "REPAIR ALL sends request_repair(key, ids) (%s)" % [repairs])
	# The offline server answers at once (not_docked here), so set the pending state by hand.
	tab._pending = true
	tab._sent = 2
	tab._update()
	_expect(tab.repair_disabled() and tab.line_text() == UITokens.ECON_TEXT_PENDING, "pending: disabled (%s)" % tab.line_text())
	GameEventBus.economy_result.emit(&"trade", true, "", {})
	_expect(tab.is_pending(), "a trade result does not clear pending")
	GameEventBus.economy_result.emit(&"repair", true, "", {"total": 563})
	_expect(not tab.is_pending() and tab.status_text() == "REPAIRED 2 SHIP(S) · 563 CR", "ok result (%s)" % tab.status_text())
	GameEventBus.repair_quote.emit("s#1", [])
	_expect(tab.row_texts().is_empty() and tab.empty_text() == "NOTHING TO REPAIR" and tab.repair_disabled() and tab.total_text() == "", "empty quote: NOTHING TO REPAIR")
	GameEventBus.economy_result.emit(&"repair", false, "no_credits", {})
	_expect(tab.status_text() == "NO CREDITS", "refusal text (%s)" % tab.status_text())
	GameEventBus.economy_result.emit(&"repair", false, "not_stored", {})
	_expect(tab.status_text() == "SHIP NOT STORED HERE", "not_stored text (%s)" % tab.status_text())

	GameEventBus.repair_quote.emit("s#1", ships)
	var other := info.duplicate()
	other["station_key"] = "s#2"
	GameEventBus.dock_state_changed.emit(1, &"docked", other)
	_expect(tab.row_texts().is_empty() and tab.status_text() == "", "station change clears rows and result")

	print("[RepairTabCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[RepairTabCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
