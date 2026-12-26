extends Node3D

## Outfitting requests (system-loadout.md §8), through GameEventBus, RequestRouter and
## DockingService. The stored ship record is setup only (no flight). Headless.
## Godot --headless --path . res://test/OutfitCheck.tscn

const KEY := "test/outfit"

var _fail := 0
var _results: Array = []


func _ready() -> void:
	var bus := LocationEventBus.of(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var svc := get_node("DockingService") as DockingService
	var factory := ShipFactory.new()
	add_child(factory)
	GameEventBus.economy_result.connect(func(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
		_results.append([kind, ok, reason, info]))

	var sdef := StationDefinition.new()
	sdef.id = &"outfit"
	sdef.faction = &"independent"
	sdef.modules.assign([{"module_id": &"independent_core_hub", "cell": Vector3i.ZERO, "rotation": 0, "stage": 0},
			{"module_id": &"independent_dock_capital", "cell": Vector3i(0, 0, -5), "rotation": 0, "stage": 0},
			{"module_id": &"independent_market_hub", "cell": Vector3i(0, 0, 3), "rotation": 0, "stage": 0}])
	var st := Station.build(self, sdef, Vector3(3000, 0, 0), "Outfit")
	st.station_key = KEY

	var prec := Session.local_record()
	var ship := factory.spawn_ship("civic_shuttle", "civic_shuttle_a", Vector3.ZERO, "civic_transit_union", true,
			prec.loadout, "default", self) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	var shield_before := ship.shield_hp
	prec.owned[ship.net_id] = true
	ship.owner_peer = prec.peer_id
	prec.controlled_id = ship.net_id
	var rec := ShipTransfer.capture(ship, ship)
	rec.erase("node")
	rec.merge({"owner_peer": prec.peer_id, "station_key": KEY, "berth": 0, "leader_id": ship.net_id, "seq": 1, "n": 1})
	svc._stored[KEY] = [rec]
	prec.docked_at = KEY
	ship.queue_free()
	var account := EconomyService.account_of(prec.peer_id)
	Session.economy.open_wallet(account)
	Session.economy.wallets[account] = 2000

	_fit(rec, "module:hull_shield", "shield_heavy", "not_stored")
	_buy("nothing", "not_for_sale")
	_buy("shield_heavy", "")
	_expect(Session.economy.balance(account) == 200 and prec.stored(KEY, "shield_heavy") == 1, "buy: credits down, item stored")
	_buy("shield_heavy", "no_credits")
	_fit(rec, "module:hull_cargo", "shield_heavy", "wrong_category")
	_fit(rec, "module:hull_shield", "shield_heavy", "")
	_expect(prec.stored(KEY, "shield_heavy") == 0 and prec.stored(KEY, "shield_standard") == 1, "fit: new item out, old item stored")
	_expect(prec.loadout["modules"]["hull_shield"] == "shield_heavy", "fit: the player loadout has the new module")
	var rebuilt := ShipTransfer.rebuild(factory, rec, self, Vector3.ZERO, 0.0, Vector3.ZERO)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_expect(rebuilt.shield_max > shield_before and is_equal_approx(rebuilt.shield_hp, rebuilt.shield_max),
			"undock: the ship has the new shield (%.0f, was %.0f)" % [rebuilt.shield_max, shield_before])
	Session.economy.wallets[account] += 1500
	_buy("mining_beam-small", "")   # system-mining.md §5
	_fit(rec, "weapon:turret_hull_A01_1_hp_1", "mining_beam-small", "")
	_fit(rec, "module:hull_shield", "", "")
	_expect(prec.stored(KEY, "shield_heavy") == 1 and not prec.loadout["modules"].has("hull_shield"), "remove: the slot is empty, the item is stored")
	GameEventBus.request_outfit_sell.emit(KEY, 0, "shield_heavy", 1)
	_expect(_last() == "" and Session.economy.balance(account) == 1100 and prec.stored(KEY, "shield_heavy") == 0, "sell: half the price back")

	# hold items and the combined sell (a second own ship docked here)
	var other := rec.duplicate(true)
	other["net_id"] = int(rec["net_id"]) + 1
	other["cargo"] = {"iron": 5}
	svc._stored[KEY].append(other)
	rec["cargo"] = {"iron": 3}
	var id := int(rec["net_id"])
	prec.store(KEY, "shield_standard", 1)
	var in_storage := prec.stored(KEY, "shield_standard")
	_move(0, id, "shield_standard", 1, "")
	_expect(int(rec["cargo"].get("shield_standard", 0)) == 1 and prec.stored(KEY, "shield_standard") == in_storage - 1, "move: storage to hold")
	_expect(is_equal_approx(Cargo.volume(rec["cargo"], ContentRegistry.goods), 3.5), "hold: the item takes space")
	_move(0, id, "iron", 1, "not_stored")
	_move(id, 999, "shield_standard", 1, "bad_request")
	rec["cargo"]["iron"] = 74
	_move(0, id, "shield_standard", 1, "hold_full")
	rec["cargo"]["iron"] = 3
	prec.store(KEY, "shield_standard", -prec.stored(KEY, "shield_standard"))
	_fit(rec, "module:hull_shield", "shield_standard", "")
	_expect(not rec["cargo"].has("shield_standard"), "fit: the item came from the hold")
	Session.economy.set_station(KEY, st.role, st.economy_lines())
	Session.economy.markets[KEY]["targets"]["iron"] = 100   # this station has no recipe that trades ore
	GameEventBus.request_trade.emit(KEY, &"iron", 6, &"sell")
	_expect(_last() == "" and int(rec["cargo"].get("iron", 0)) == 0 and int(other["cargo"].get("iron", 0)) == 2,
			"sell: both holds, the flown ship first ('%s', %s, %s)" % [_last(), rec["cargo"], other["cargo"]])

	print("[OutfitCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _buy(item: String, reason: String) -> void:
	GameEventBus.request_outfit_buy.emit(KEY, item, 1)
	_expect(_last() == reason, "buy %s: '%s' (got '%s')" % [item, reason, _last()])


func _move(from: int, to: int, item: String, n: int, reason: String) -> void:
	GameEventBus.request_item_move.emit(KEY, from, to, item, n)
	_expect(_last() == reason, "move %s %d->%d: '%s' (got '%s')" % [item, from, to, reason, _last()])


func _fit(rec: Dictionary, place: String, item: String, reason: String) -> void:
	GameEventBus.request_fit.emit(KEY, int(rec["net_id"]), place, item)
	_expect(_last() == reason, "fit %s '%s': '%s' (got '%s')" % [place, item, reason, _last()])


func _last() -> String:
	return "no result" if _results.is_empty() else String(_results[-1][2])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[OutfitCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
