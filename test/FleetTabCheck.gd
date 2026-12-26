extends Node

## FLEET tab and loadout screen (system-loadout.md §9) on Main: dock at the start hub, open the
## tab, fit a module through the screen's own buttons. Windowed for pictures: -- --shots <dir>
## Godot --path . res://test/FleetTabCheck.tscn --resolution 1920x1080

const _MAIN := preload("res://Main.tscn")

var _fail := 0
var _shots := ""
var _docked := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		DirAccess.make_dir_recursive_absolute(_shots)
	SiteGenerator.set_start_mode("authored")
	TestFleet.add_escorts()
	add_child(_MAIN.instantiate())
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false):
			_docked = state == &"docked")
	_run()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var ship := PlayerState.get_active_ship()
	GameEventBus.request_dock.emit(DockPanel.nearest_station_key(ship.global_position,
			EntityRegistry.of(ship).query(&"station")))
	while not _docked:
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(1.0).timeout
	var screen := get_tree().root.find_children("*", "StationScreen", true, false)[0] as StationScreen
	screen.open_service(&"outfitting")
	var tab := get_tree().root.find_children("*", "FleetTab", true, false)[0] as FleetTab
	await _shot("1_fleet")
	_expect(screen.current_tab() == &"outfitting" and tab.ship_count() >= 1, "fleet tab lists %d ships" % tab.ship_count())
	var prec := Session.local_record()
	tab.open_loadout(prec.controlled_id)
	await _shot("2_loadout")
	(get_tree().root.find_children("*", "ShipPreview", true, false)[-1] as ShipPreview).highlight("wing_l")
	await _shot("2b_hover")
	Session.economy.wallets[EconomyService.account_of(prec.peer_id)] = 5000
	tab.open_pick("module:hull_shield")
	_expect(tab.pick_items(true).has("shield_heavy"), "for sale lists the heavy shield")
	tab._set_sale(true)
	await _shot("3_picker")
	tab._buy("shield_heavy")
	await get_tree().create_timer(1.0).timeout
	_expect(prec.loadout.get("modules", {}).get("hull_shield") == "shield_heavy", "buy + fit: '%s'" % tab.status_text())
	tab.open_pick("module:hull_shield")
	_expect(tab.pick_items(false).has("shield_standard"), "owned lists the old shield")
	tab.open_pick("part:hull")
	_expect(tab.pick_items(false).is_empty(), "no owned hull yet")
	tab.open_pick("")
	await _shot("4_fitted")
	# hold view: move the old shield to the hold, then sell it on the market ITEMS view
	tab._close()
	tab.open_hold(prec.controlled_id)
	await _shot("5_hold")
	var key := prec.docked_at
	GameEventBus.request_item_move.emit(key, 0, prec.controlled_id, "shield_standard", 1)
	await get_tree().create_timer(1.0).timeout
	_expect(prec.stored(key, "shield_standard") == 0, "move to hold: '%s'" % tab.status_text())
	await _shot("6_moved")
	screen.open_service(&"market")
	var market := get_tree().root.find_children("*", "MarketTab", true, false)[0] as MarketTab
	market.show_items(false)
	await get_tree().create_timer(1.0).timeout
	await _shot("8_goods")
	# trade depth views: a shortage mark, a contract accepted through the screen, remembered prices
	market.show_view(2)
	await get_tree().create_timer(1.0).timeout
	_expect(not market.offers().is_empty(), "contracts offered: %d" % market.offers().size())
	await _shot("9_contracts")
	if not market.offers().is_empty():
		market.accept(market.offers()[0]["id"])
		await get_tree().create_timer(1.0).timeout
		_expect(market.accepted_contracts().size() == 1, "contract accepted")
		await _shot("10_accepted")
	market.show_view(3)
	await _shot("11_prices")
	var far: Dictionary = market._seen[0].duplicate(true)
	far.merge({"key": "test#far", "name": "Far Test Station", "age_s": 400}, true)
	for r: Dictionary in far["rows"]:
		r["sell_price"] = int(r["sell_price"]) * (2 if r["good"] in ["iron", "steel_ingots"] else 1)
	market._on_board(prec.docked_at, market.offers(), market.accepted_contracts(), market._seen + [far])
	_expect(market.best_routes().size() == 2 and market.best_routes()[0]["good"] == "steel_ingots", "two routes, best first: %s" % [market.best_routes()])
	await _shot("12_routes")
	market.show_view(0)
	market.select_good("steel_ingots")
	await _shot("13_detail")
	market.show_items(true)
	await get_tree().create_timer(1.0).timeout
	_expect(market.owned_items().has("shield_standard"), "market items list the hold item: %s" % [market.owned_items()])
	await _shot("7_items")
	market.sell_item("shield_standard")
	await get_tree().create_timer(1.0).timeout
	_expect(not market.owned_items().has("shield_standard"), "sold from the hold")
	print("[FleetTabCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _shot(name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	if _shots != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[FleetTabCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
