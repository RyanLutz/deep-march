extends Node

## Live economy test (system-economy.md §13): Main.tscn at the start location, the player ship docks at
## the nearest station by autopilot, then the real station screen is used: overview, MARKET (buy),
## REPAIR. Logs what the screen holds and saves screenshots. Not headless (needs a renderer).
## Godot --path . res://test/EconomyLiveTest.tscn -- [--shots <dir>]

const _MAIN := preload("res://Main.tscn")

var _t := 0.0
var _sent := false
var _docked_t := -1.0
var _step := 0
var _shots := "user://economy_live"
var _screen: StationScreen


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(_shots)
	SiteGenerator.set_start_mode("authored")   # sol_start stays the authored test start
	TestFleet.add_escorts()
	add_child(_MAIN.instantiate())
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false):
			print("[EconomyLive] t %.1f dock state %s %s" % [_t, state, info.get("services", info.get("reason", ""))])
			if state == &"docked" and _docked_t < 0.0:
				_docked_t = _t)
	GameEventBus.wallet_changed.connect(func(b: int) -> void: print("[EconomyLive] t %.1f wallet %d" % [_t, b]))
	GameEventBus.market_snapshot.connect(func(k: String, rows: Array, _s: float) -> void: print("[EconomyLive] t %.1f market %s rows %d" % [_t, k, rows.size()]))
	GameEventBus.cargo_changed.connect(func(id: int, c: Dictionary, u: float, cap: float) -> void: print("[EconomyLive] t %.1f cargo %d %s %.1f/%.1f" % [_t, id, c, u, cap]))
	GameEventBus.economy_result.connect(func(k: StringName, ok: bool, why: String, info: Dictionary) -> void: print("[EconomyLive] t %.1f result %s %s %s %s" % [_t, k, ok, why, info]))
	GameEventBus.repair_quote.connect(func(k: String, ships: Array) -> void: print("[EconomyLive] t %.1f repair quote %s %s" % [_t, k, ships]))


func _process(delta: float) -> void:
	_t += delta
	if not _sent and _t > 3.0:
		var ship := PlayerState.get_active_ship()
		if ship != null:
			_sent = true
			var key := DockPanel.nearest_station_key(ship.global_position, EntityRegistry.of(ship).query(&"station"))
			print("[EconomyLive] dock request '%s'" % key)
			GameEventBus.request_dock.emit(key)
	if _t > 150.0:
		print("[EconomyLive] TIMEOUT step %d" % _step)
		get_tree().quit(1)
	if _docked_t < 0.0:
		return
	var since := _t - _docked_t
	match _step:
		0:
			if since > 2.0:
				_step = 1
				_find_screen()
				_report("docked")
				_shot("1_docked")
		1:
			if since > 3.0 and _screen != null:
				_step = 2
				_screen.open_service(&"market")
		2:
			if since > 5.0:
				_step = 3
				_report("market")
				_shot("2_market")
				var m: MarketTab = _screen.get("_market")
				if m != null and not m.row_goods().is_empty():
					m.select_good(m.row_goods()[0])
					m.set_amount(5)
					m.get("_buy").pressed.emit()
		3:
			if since > 7.0:
				_step = 4
				_report("after buy")
				_shot("3_bought")
				if _screen != null:
					_screen.close_module()
					_screen.open_service(&"repair")
		4:
			if since > 9.0:
				_step = 5
				_report("repair")
				_shot("4_repair")
				print("[EconomyLive] DONE")
				get_tree().quit(0)


func _find_screen() -> void:
	var found := get_tree().root.find_children("*", "StationScreen", true, false)
	print("[EconomyLive] StationScreen nodes: %d" % found.size())
	if not found.is_empty():
		_screen = found[0] as StationScreen


func _report(what: String) -> void:
	if _screen == null:
		print("[EconomyLive] %s: no StationScreen in the tree" % what)
		return
	var vis := _screen.is_visible_in_tree()
	var p := _screen.get_parent()
	print("[EconomyLive] %s: open %s visible_in_tree %s parent %s (visible %s) mode %s tab %s tabs %s header '%s' content %s" % [
		what, _screen.is_open(), vis, p.name if p else "-", p.is_visible_in_tree() if p is CanvasItem else "-",
		PlayerState.game_mode, _screen.current_tab(), _screen.tabs(), _screen.header_text(), _screen.content_lines()])


func _shot(name: String) -> void:
	var path := "%s/%s.png" % [_shots, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("[EconomyLive] shot %s" % path)
