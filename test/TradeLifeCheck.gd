extends Node3D

## Trade depth (system-trade.md): shortages, contracts, pirates, drops and pickup, patrol scan,
## black market. Headless.
## Godot --headless --path . res://test/TradeLifeCheck.tscn

var _fail := 0


func _ready() -> void:
	var bus := LocationEventBus.of(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var cfg := ContentRegistry.get_economy_config()
	var svc := get_node("DockingService") as DockingService
	var enc := get_node("TradeEncounters") as TradeEncounters
	var factory := ShipFactory.new()
	add_child(factory)
	var eco := Session.economy

	# shortage
	cfg.shortage_chance = 1.0
	eco.set_station("sol_start/planet_2#0", &"outpost", [])
	var market: Dictionary = eco.markets["sol_start/planet_2#0"]
	var short: Dictionary = market.get("short", {})
	_expect(not short.is_empty(), "a shortage starts: %s" % [short])
	var row: Dictionary = eco.rows("sol_start/planet_2#0").filter(func(r: Dictionary) -> bool: return r.has("short"))[0]
	var good := String(row["good"])
	eco.open_wallet("player:9")
	var before := eco.balance("player:9")
	var plain := int(Pricing.quote(ContentRegistry.get_good(StringName(good)), int(market["stock"][good]),
			int(EconomyService.limits(market, good, cfg)["ref"]), &"sell", 2, cfg)["total"])
	eco.execute_trade("sol_start/planet_2#0", "player:9", {good: 2}, 100.0, good, &"sell", 2)
	_expect(eco.balance("player:9") - before >= plain * 2 - 1, "shortage pays double (%d for %d plain)" % [eco.balance("player:9") - before, plain])
	cfg.shortage_chance = 0.0

	# destinations and offers
	var dests := TradeLife.destinations("sol_start/planet_2#0")
	_expect(not dests.is_empty(), "%d places take contracts, %d far" % [dests.size(), dests.filter(func(d: Dictionary) -> bool: return d["far"]).size()])
	var prec := Session.local_record()
	var offers := eco.contracts(prec, "sol_start/planet_2#0")
	_expect(offers.size() == cfg.contract_count, "%d offers: %s" % [offers.size(), offers.map(func(c: Dictionary) -> String: return "%d %s to %s pays %d" % [c["units"], c["good"], c["dest_name"], c["reward"]])])

	# a docked ship takes a contract and delivers it
	var ship := factory.spawn_ship("civic_shuttle", "civic_shuttle_a", Vector3.ZERO, "civic_transit_union", true,
			prec.loadout, "default", self) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	prec.owned[ship.net_id] = true
	prec.controlled_id = ship.net_id
	ship.owner_peer = prec.peer_id
	eco.open_wallet(EconomyService.account_of(prec.peer_id))
	eco.wallets[EconomyService.account_of(prec.peer_id)] = 20000
	var c: Dictionary = offers[0].duplicate()
	c.merge({"ship_id": ship.net_id, "deadline": Time.get_ticks_msec() + 60000})
	prec.contracts.append(c)
	var rec := {"owner_peer": prec.peer_id, "net_id": ship.net_id, "cargo": {TradeLife.cargo_key(c): c["units"]}}
	_expect(Cargo.volume(rec["cargo"], ContentRegistry.goods) > 0.0 and not Cargo.is_item(TradeLife.cargo_key(c)), "contract cargo takes space and is not an item")
	before = eco.balance(EconomyService.account_of(prec.peer_id))
	svc._deliver("wrong#0", rec)
	_expect(prec.contracts.size() == 1, "no pay at another station")
	svc._deliver(String(c["dest"]), rec)
	_expect(eco.balance(EconomyService.account_of(prec.peer_id)) == before + int(c["deposit"]) + int(c["reward"]) and prec.contracts.is_empty() and rec["cargo"].is_empty(), "delivery pays deposit and reward")

	# pirates
	ship.set_cargo({"circuit_boards": 100})
	var pirates := enc.ambush(ship)
	await get_tree().physics_frame
	_expect(pirates.size() >= 2 and (pirates[0] as Ship).is_in_group("enemies"), "%d pirates for %d CR of cargo" % [pirates.size(), TradeEncounters.cargo_value(ship.cargo)])
	for p: Node in pirates:
		p.queue_free()

	# scan: the smuggler hold hides 4 vu
	ship.set_cargo({"combat_stims": 30, "iron_ore": 2})
	_expect(TradeEncounters.found_by_scan(ship.cargo, 4.0) == {"combat_stims": 10}, "hidden volume covers 20 stims")
	before = eco.balance(EconomyService.account_of(prec.peer_id))
	enc.seize(ship)
	_expect(not ship.cargo.has("combat_stims") and ship.cargo.has("iron_ore") and eco.balance(EconomyService.account_of(prec.peer_id)) < before, "scan seizes and fines")

	# destroyed ship drops half, a second ship picks it up
	ship.set_cargo({"iron_ore": 8})
	enc._on_ship_destroyed(ship, Vector3(400, 0, 0), "")
	await get_tree().process_frame
	await get_tree().process_frame
	var drops := get_children().filter(func(n: Node) -> bool: return n is SiteBody and (n as SiteBody).look.get("loot", {}).get("good", "") == "iron_ore")
	_expect(drops.size() == 1 and int(drops[0].look["loot"]["units"]) == 4, "a destroyed ship drops half its ore")
	ship.set_cargo({})
	ship.global_position = Vector3(400, 0, 0)   # test placement only
	await get_tree().physics_frame
	enc._pick_up(ship)
	_expect(int(ship.cargo.get("iron_ore", 0)) == 4, "picked up: %s" % [ship.cargo])

	# black market
	eco.set_station("test#black", &"black_market", [])
	var goods: Array = eco.rows("test#black").map(func(r: Dictionary) -> String: return r["good"])
	_expect("combat_stims" in goods and "black_arms" in goods, "black market sells illegal goods")
	_expect(not eco.contracts(prec, "test#black").any(func(o: Dictionary) -> bool: return ContentRegistry.get_good(StringName(o["good"])).illegal), "no contract carries illegal goods")

	print("[TradeLifeCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[TradeLifeCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
