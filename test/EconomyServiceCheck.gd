extends Node3D

## Economy server wiring (system-economy.md §6.2, §8, §9). Headless. The scene is the instance (as in
## DockingCheck). Requests go through GameEventBus like a client's: RequestRouter, instance bus,
## DockingService, EconomyService. Ships are docked by the real dock procedure; only the setup
## placement at the hold point is a test teleport.
## Godot --headless --path . res://test/EconomyServiceCheck.tscn

var _fail: int = 0
var _cfg: StationConfig
var _factory: ShipFactory
var _svc: DockingService
var _eco: EconomyService
var _results: Array = []   # [kind, ok, reason, info]
var _wallets: Array = []
var _cargos: Array = []    # [ship_id, cargo, used, capacity]
var _snapshots: Array = [] # [key, rows, tick_in_sec]
var _quotes: Array = []    # [key, ships]
var _market_st: Station
var _plain_st: Station
var _rec: PlayerRecord
var _key_a := "test#market"
var _key_b := "test#plain"


func _ready() -> void:
	_cfg = ContentRegistry.get_station_config()
	LocationEventBus.of(self)   # installs the instance services on first use
	await get_tree().physics_frame
	await get_tree().physics_frame
	_svc = get_node_or_null("DockingService") as DockingService
	_eco = Session.economy
	_rec = Session.local_record()
	if _svc == null or _eco == null or _rec == null:
		_expect(false, "DockingService, EconomyService and the local record exist")
		_finish()
		return
	_factory = ShipFactory.new()
	add_child(_factory)
	GameEventBus.economy_result.connect(func(k: StringName, ok: bool, why: String, info: Dictionary) -> void: _results.append([k, ok, why, info]))
	GameEventBus.wallet_changed.connect(func(b: int) -> void: _wallets.append(b))
	GameEventBus.cargo_changed.connect(func(id: int, c: Dictionary, u: float, cap: float) -> void: _cargos.append([id, c, u, cap]))
	GameEventBus.market_snapshot.connect(func(k: String, rows: Array, t: float) -> void: _snapshots.append([k, rows, t]))
	GameEventBus.repair_quote.connect(func(k: String, ships: Array) -> void: _quotes.append([k, ships]))

	_expect(_eco.balance(EconomyService.account_of(_rec.peer_id)) == 2000 and int(_eco.ledger.get(&"start", 0)) == 2000,
			"the wallet of a new record starts at 2000, ledger `start` 2000")
	_build_stations()
	_market_st.announce_economy()
	_plain_st.announce_economy()
	_expect(_eco.markets.has(_key_a) and _eco.markets.has(_key_b), "station_economy_changed makes the markets on the server")
	var lines_a: Array = _eco.markets[_key_a]["lines"]
	_expect(lines_a.size() == _market_st.economy_lines().size() and not lines_a.is_empty(), "market lines come from the working modules (%d)" % lines_a.size())
	_expect(_plain_st.economy_lines().is_empty(), "a station with no production module has no lines")

	var ship := _fighter(_axis_start(_market_st))
	await _frames(2)
	_rec.set_controlled(ship)
	var id := ship.net_id
	var acct := EconomyService.account_of(_rec.peer_id)

	# Not docked: refused by the router. Nothing changes.
	await _trade(&"iron_ore", 1, &"buy")
	_expect(_last_result() == [&"trade", false, "not_docked"], "not docked: %s" % [_last_result()])
	_results.clear()
	GameEventBus.request_repair_quote.emit(_key_a)
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "not_docked"], "quote while not docked: not_docked")

	await _dock(ship, _market_st)
	_expect(_rec.docked_at == _key_a and _svc.state_of(id) == &"DOCKED", "the ship is docked at the market station")

	# Market request.
	_snapshots.clear()
	GameEventBus.request_market.emit(_key_a)
	await _frames(1)
	var rows: Array = _snapshots[-1][1] if not _snapshots.is_empty() else []
	var ore_row := _row(rows, "iron_ore")
	_expect(not ore_row.is_empty() and ore_row["buy_price"] > ore_row["sell_price"] and ore_row["capacity"] > 0 and ore_row["supply"] > 0,
			"market_snapshot rows carry stock, capacity, supply and prices (%s)" % [ore_row])
	_expect(not _wallets.is_empty() and _wallets[-1] == 2000 and not _cargos.is_empty() and _cargos[-1][3] == 20.0, "a market request also sends the wallet and the hold (capacity 20)")
	GameEventBus.request_market.emit(_key_b)   # docked elsewhere (by name)
	await _frames(1)
	_expect(_last_result() == [&"market", false, "not_docked"], "a market request for another station: not_docked")

	# Refusals change nothing.
	var stock0: int = _eco.markets[_key_a]["stock"]["iron_ore"]
	await _trade(&"iron_ore", 0, &"buy")
	_expect(_last_result() == [&"trade", false, "bad_amount"], "0 units: bad_amount")
	await _trade(&"missile_warheads", 1, &"buy")
	_expect(_last_result() == [&"trade", false, "no_market"], "a good the market does not list: no_market (%s)" % [_last_result()])
	await _trade(&"iron_ore", 7, &"sell")
	_expect(_last_result() == [&"trade", false, "no_cargo"], "selling what the hold lacks: no_cargo")
	await _trade(&"iron_ore", 21, &"buy")
	_expect(_last_result() == [&"trade", false, "hold_full"], "21 ore into a 20 vu hold: hold_full")
	_expect(_eco.balance(acct) == 2000 and _eco.markets[_key_a]["stock"]["iron_ore"] == stock0 and _svc.stored_at(_key_a)[0].get("cargo", {}).is_empty(),
			"refusals change no wallet, stock or cargo")

	# A good buy.
	_results.clear()
	_wallets.clear()
	_cargos.clear()
	_snapshots.clear()
	await _trade(&"iron_ore", 5, &"buy")
	var r := _last_result()
	var info: Dictionary = _results[-1][3] if not _results.is_empty() else {}
	_expect(r == [&"trade", true, ""] and int(info.get("total", 0)) > 0 and info.get("good") == &"iron_ore" and info.get("units") == 5 and info.get("side") == &"buy", "buy 5 ore: economy_result ok (%s)" % [info])
	var paid := int(info.get("total", 0))
	_expect(_eco.balance(acct) == 2000 - paid and not _wallets.is_empty() and _wallets[-1] == 2000 - paid, "wallet debited and wallet_changed sent (%d)" % _eco.balance(acct))
	_expect(_svc.stored_at(_key_a)[0]["cargo"] == {"iron_ore": 5}, "the stored record holds the cargo")
	_expect(not _cargos.is_empty() and _cargos[-1][0] == id and _cargos[-1][1] == {"iron_ore": 5} and is_equal_approx(_cargos[-1][2], 5.0), "cargo_changed sent with used volume")
	_expect(_eco.markets[_key_a]["stock"]["iron_ore"] == stock0 - 5 and not _snapshots.is_empty() and _snapshots[-1][0] == _key_a, "stock down by 5 and a fresh market_snapshot sent")
	_expect(int(_eco.ledger.get(&"trade_buy", 0)) == -paid, "ledger trade_buy is -%d" % paid)

	# No credits.
	_eco.wallets[acct] = 3
	await _trade(&"iron_ore", 2, &"buy")
	_expect(_last_result() == [&"trade", false, "no_credits"] and _eco.balance(acct) == 3, "a purse too small: no_credits")
	_eco.wallets[acct] = 2000 - paid

	# A sale.
	await _trade(&"iron_ore", 5, &"sell")
	_expect(_last_result()[1] == true and _svc.stored_at(_key_a)[0]["cargo"].is_empty() and _eco.balance(acct) < 2000 and int(_eco.ledger.get(&"trade_sell", 0)) > 0,
			"sell 5 back: cargo empty, wallet up, a round trip loses credits (%d)" % _eco.balance(acct))

	# Repair (the station has a repair bay).
	var hull_max := float(_factory.stats_of("axum-fighter-1", "axum_fighter_interceptor")["hp"])
	var stored: Dictionary = _svc.stored_at(_key_a)[0]
	stored["hull"] = hull_max / 2.0
	var before := _eco.balance(acct)
	var cost := Repair.cost(hull_max / 2.0, hull_max, ContentRegistry.get_ship("axum-fighter-1").base_value, ContentRegistry.get_economy_config())
	_eco.wallets[acct] = 1
	_request_repair([id])
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "no_credits"] and stored["hull"] == hull_max / 2.0, "repair with a purse too small: no_credits, hull unchanged")
	_eco.wallets[acct] = before
	# Quote: the damaged ship is listed with its cost, a full-hull ship is not.
	_quotes.clear()
	GameEventBus.request_repair_quote.emit(_rec_key())
	await _frames(1)
	var q: Array = _quotes[-1][1] if not _quotes.is_empty() else []
	_expect(_quotes.size() == 1 and _quotes[-1][0] == _key_a and q.size() == 1 and q[0]["id"] == id and q[0]["name"] == "Axum Fighter Mk.1"
			and is_equal_approx(q[0]["hull"], hull_max / 2.0) and is_equal_approx(q[0]["hull_max"], hull_max) and q[0]["cost"] == cost,
			"repair_quote lists the damaged ship with the cost (%s)" % [q])
	# A second stored ship at full hull is omitted; an own id that is not stored is refused.
	var twin: Dictionary = stored.duplicate(true)
	twin["net_id"] = 999997
	twin["hull"] = hull_max
	_svc._stored[_key_a].append(twin)
	_rec.owned[999997] = true
	_rec.owned[999998] = true
	_quotes.clear()
	GameEventBus.request_repair_quote.emit(_rec_key())
	await _frames(1)
	_expect(_quotes[-1][1].size() == 1 and _quotes[-1][1][0]["id"] == id, "a full-hull ship is not in the quote")
	_request_repair([id, 999998])
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "not_stored"] and stored["hull"] == hull_max / 2.0 and _eco.balance(acct) == before,
			"an own id that is not stored here: not_stored, all or nothing (%s)" % [_last_result()])
	_svc._stored[_key_a].erase(twin)
	_rec.owned.erase(999997)
	_rec.owned.erase(999998)
	_eco.wallets[acct] = before
	_request_repair([id, 999999])
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "not_owner"] and stored["hull"] == hull_max / 2.0 and _eco.balance(acct) == before, "a ship that is not the sender's: not_owner, all or nothing")
	_request_repair([])
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "bad_request"], "empty repair list: bad_request")
	for bad: Array in [[&"request_trade", [_rec_key(), &"iron_ore", "5", &"buy"]], [&"request_trade", [_rec_key()]],
			[&"request_repair", [_rec_key(), "x"]], [&"request_market", [42]], [&"request_repair_quote", []],
			[&"request_repair_quote", [_rec_key(), 1]]]:
		_results.clear()
		Session.router.server_route(_rec.peer_id, bad[0], bad[1])
		await _frames(1)
		_expect(_last_result().size() == 3 and _last_result()[2] == "bad_request" and _eco.balance(acct) == before, "malformed %s %s: bad_request, nothing changed" % [bad[0], bad[1]])
	_request_repair([id])
	await _frames(1)
	_expect(_last_result()[1] == true and stored["hull"] == hull_max and _eco.balance(acct) == before - cost and cost > 0 and int(_eco.ledger.get(&"repair", 0)) == -cost,
			"repair pays %d, hull is full again, ledger repair" % cost)
	_expect(not _quotes.is_empty() and _quotes[-1][0] == _key_a and _quotes[-1][1].is_empty() and _wallets[-1] == before - cost,
			"a repair sends an empty repair_quote and the new balance")

	# Quote refusals: busy.
	stored["undock"] = true
	_results.clear()
	GameEventBus.request_repair_quote.emit(_rec_key())
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "busy"], "quote of an undocking ship: busy")
	stored["undock"] = false

	# Busy: a ship that waits to undock does not trade.
	stored["undock"] = true
	await _trade(&"iron_ore", 1, &"buy")
	_expect(_last_result() == [&"trade", false, "busy"], "an undocking ship: busy")
	stored["undock"] = false

	# Buy some cargo for the trip, undock, restore.
	await _trade(&"iron_ore", 3, &"buy")
	var mass_empty := float(_factory.stats_of("axum-fighter-1", "axum_fighter_interceptor")["mass"])
	GameEventBus.request_undock.emit([])
	await _frames(2)
	var ship2 := EntityRegistry.of(self).get_entity(id) as Ship
	_expect(ship2 != null and ship2.cargo == {"iron_ore": 3} and is_equal_approx(ship2.mass, mass_empty + 9.0), "undock restores the cargo and its mass")
	_expect(not _cargos.is_empty() and _cargos[-1][0] == id and _cargos[-1][1] == {"iron_ore": 3}, "cargo_changed is sent after the undock")
	var b: Dictionary = _market_st.landing_berths()[_berth_of(_market_st)]
	_place(ship2, (b["exit"] as Vector3) + (b["out"] as Vector3) * (_cfg.undock_clear_m + 5.0))
	await _frames(3)

	# A station with no market / repair module.
	ship2.set_meta("test_driven", true)
	var start_b := _axis_start(_plain_st)
	_place(ship2, start_b)
	await _frames(1)
	await _dock(ship2, _plain_st)
	_expect(_rec.docked_at == _key_b, "docked at the plain station")
	await _trade(&"iron_ore", 1, &"buy")
	_expect(_last_result() == [&"trade", false, "no_service"], "no working market: no_service (%s)" % [_last_result()])
	_request_repair([id])
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "no_service"], "no working repair: no_service")
	_results.clear()
	GameEventBus.request_repair_quote.emit(_key_b)
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "no_service"], "quote: no_service")
	_results.clear()
	GameEventBus.request_repair_quote.emit(_key_a)   # docked at B, not A
	await _frames(1)
	_expect(_last_result() == [&"repair", false, "not_docked"], "quote for another station: not_docked")
	GameEventBus.request_market.emit(_key_b)
	await _frames(1)
	_expect(_last_result() == [&"market", false, "no_service"], "market request: no_service")

	# The wallet goes when the peer's grace ends (A4): close_wallet.
	_eco.open_wallet("player:9999")
	_eco.close_wallet("player:9999")
	_expect(not _eco.wallets.has("player:9999"), "close_wallet removes the wallet")
	var d := _eco.to_dict()
	var copy := EconomyService.new()
	copy.from_dict(d)
	_expect(copy.wallets == _eco.wallets and copy.markets == _eco.markets and copy.ledger == _eco.ledger, "to_dict / from_dict round trip")
	copy.free()
	_finish()


func _finish() -> void:
	print("[EconomyServiceCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[EconomyServiceCheck] %s: %s" % ["ok  " if ok else "FAIL", what])


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _entry(id: StringName, cell: Vector3i, rot: int = 0) -> Dictionary:
	return {"module_id": id, "cell": cell, "rotation": rot, "stage": 0}


func _station(id: String, mods: Array, centre: Vector3, key: String, role: StringName) -> Station:
	var sdef := StationDefinition.new()
	sdef.id = StringName(id)
	sdef.display_name = id
	sdef.faction = &"independent"
	sdef.modules.assign(mods)
	if StationLayout.from_definition(sdef, func(m: StringName) -> StationModuleDefinition: return ContentRegistry.get_station_module(m), _cfg) == null:
		_expect(false, "test station '%s' has a valid layout" % id)
		return null
	var st := Station.build(self, sdef, centre, "Station_" + id)
	st.station_key = key
	st.role = role
	return st


func _build_stations() -> void:
	var hub := _entry(&"independent_core_hub", Vector3i(0, 0, 0))
	var pad := _entry(&"independent_landing_pad", Vector3i(-2, 0, -1))
	_market_st = _station("market", [hub, pad, _entry(&"independent_market_hub", Vector3i(0, 0, 3)),
			_entry(&"independent_repair_bay", Vector3i(3, 0, 0)), _entry(&"independent_ore_processor", Vector3i(1, 0, 6))],
			Vector3(0, 0, 0), _key_a, &"mining")
	_plain_st = _station("plain", [hub, pad], Vector3(6000, 0, 0), _key_b, &"outpost")
	_expect(_market_st != null and _plain_st != null and not _market_st.landing_berths().is_empty() and not _plain_st.landing_berths().is_empty(),
			"test stations have landing berths")
	_expect(_market_st.services(_cfg.service_functions).has(&"market") and _market_st.services(_cfg.service_functions).has(&"repair")
			and not _plain_st.services(_cfg.service_functions).has(&"market"), "services: market and repair on one, neither on the other")


func _berth_of(st: Station) -> int:
	return DockingService.choose_berth(_view(st), _cfg.ship_size_order.find(&"fighter"), st.nav_center() + Vector3(0, 0, 900))


func _view(st: Station) -> Array:
	var out: Array = []
	for b in st.landing_berths():
		var c: Dictionary = b.duplicate()
		c["working"] = st.module_working(int(b["module"]))
		out.append(c)
	return out


func _axis_start(st: Station) -> Vector3:
	var b: Dictionary = st.landing_berths()[_berth_of(st)]
	return (b["mouth"] as Vector3) + (b["out"] as Vector3) * 500.0


func _fighter(pos: Vector3) -> Ship:
	var s := _factory.spawn_ship("axum-fighter-1", "axum_fighter_interceptor", pos, "independent", true, {}, "default", self) as Ship
	s.owner_peer = Session.local_peer
	s.set_meta("test_driven", true)
	return s


## Setup only: put a ship at a point, at rest.
func _place(ship: Ship, p: Vector3) -> void:
	ship.set_meta("test_teleport", true)
	ship.global_position = Vector3(p.x, 0.0, p.z)
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO


## The real dock request, then the ship sits at the hold point and docks.
func _dock(ship: Ship, st: Station) -> void:
	GameEventBus.request_dock.emit(st.station_key)
	await _frames(1)
	var b: Dictionary = st.landing_berths()[_berth_of(st)]
	var id := ship.net_id
	_place(ship, b["hold"])
	for _i in 4:
		await _frames(1)
		if _svc.state_of(id) == &"DOCKED":
			break


func _trade(good: StringName, n: int, side: StringName) -> void:
	_results.clear()
	GameEventBus.request_trade.emit(_rec_key(), good, n, side)
	await _frames(1)


func _rec_key() -> String:
	return _rec.docked_at if _rec.docked_at != "" else _key_a


func _request_repair(ids: Array) -> void:
	_results.clear()
	GameEventBus.request_repair.emit(_rec_key(), ids)


func _last_result() -> Array:
	if _results.is_empty():
		return []
	return [_results[-1][0], _results[-1][1], _results[-1][2]]


func _row(rows: Array, good: String) -> Dictionary:
	for r: Dictionary in rows:
		if r["good"] == good:
			return r
	return {}
