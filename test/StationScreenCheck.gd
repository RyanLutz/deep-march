extends Node

## StationScreen (system-docking.md §12.3). Headless: feeds dock_state_changed events and checks
## the window state, tabs, content and the UNDOCK request.
## Godot --headless --path . res://test/StationScreenCheck.tscn

var _fail: int = 0


func _ready() -> void:
	var screen := StationScreen.new()
	add_child(screen)
	var sent: Array = []
	GameEventBus.request_undock.connect(func(ids: Array) -> void: sent.append(ids))
	var docked := {"controlled": true, "station_key": "test#1", "station_name": "Alpha", "role": "trade_hub",
			"services": [&"landing", &"market", &"repair", &"odd_thing"], "fleet_docked": 2, "waiting": false}

	_expect(not screen.is_open(), "closed at start")
	GameEventBus.dock_state_changed.emit(1, &"docked", {"controlled": false, "services": []})
	_expect(not screen.is_open(), "escort event ignored")
	GameEventBus.dock_state_changed.emit(1, &"approaching", {"controlled": true})
	_expect(not screen.is_open(), "approaching: closed")

	GameEventBus.dock_state_changed.emit(1, &"docked", docked)
	_expect(screen.is_open(), "docked: open")
	_expect(screen.tabs() == [&"overview", &"market", &"repair", &"odd_thing"], "tabs: overview + services, no landing (%s)" % [screen.tabs()])
	_expect(StationScreen.tab_name(&"odd_thing") == "ODD THING" and StationScreen.tab_name(&"market") == "MARKET", "tab names")
	_expect(screen.content_lines() == [UITokens.STATION_TEXT_SERVICES, "MARKET, REPAIR, ODD THING"], "overview content (%s)" % [screen.content_lines()])

	screen.select_tab(&"market")
	_expect(screen.current_tab() == &"market" and screen.content_lines().is_empty(), "market tab: MarketTab, no placeholder")
	var quotes: Array = []
	GameEventBus.request_repair_quote.connect(func(k: String) -> void: quotes.append(k))
	screen.select_tab(&"repair")
	_expect(screen.content_lines().is_empty() and screen._repair.visible and not screen._market.visible, "repair tab: RepairTab, no placeholder")
	_expect(quotes == ["test#1"], "selecting REPAIR requests a quote (%s)" % [quotes])
	screen.select_tab(&"odd_thing")
	_expect(screen.content_lines() == ["ODD THING", UITokens.STATION_TEXT_SOON] and not screen._repair.visible, "third tab: placeholder")
	screen.select_tab(&"market")
	screen.select_tab(&"nothing")
	_expect(screen.current_tab() == &"market", "unknown tab ignored")
	var again := docked.duplicate()
	again["waiting"] = true
	GameEventBus.dock_state_changed.emit(1, &"docked", again)
	_expect(screen.current_tab() == &"market", "update while docked keeps the tab")

	screen._undock.pressed.emit()
	_expect(sent == [[]], "UNDOCK button sends request_undock([])")

	GameEventBus.dock_state_changed.emit(1, &"undocking", {"controlled": true})
	_expect(not screen.is_open(), "undocking: closed")
	GameEventBus.dock_state_changed.emit(1, &"docked", {"controlled": true, "station_key": "t#2", "station_name": "B", "role": "outpost", "services": []})
	_expect(screen.current_tab() == &"overview" and screen.content_lines()[1] == UITokens.STATION_TEXT_NO_SERVICES, "reopen: overview, no services")

	print("[StationScreenCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[StationScreenCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
