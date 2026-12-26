extends Node

## Headless check of system-mining.md §7, §8, §9 on the server code: refine, station goods storage,
## sale from storage, refusals, buy the Atlas, new game config, and the start system's stations and
## field. `-- --shots <dir>` (windowed) also saves screenshots of the REFINE and SHIPYARD tabs.
## Godot --headless --path . res://test/RefineBuyCheck.tscn

var _fail: int = 0
var _results: Array = []
var _infos: Array = []


func _ready() -> void:
	var shots := ""
	var args := OS.get_cmdline_user_args()
	if args.has("--shots"):
		shots = args[args.find("--shots") + 1]
	GameEventBus.economy_result.connect(func(k: StringName, ok: bool, why: String, info: Dictionary) -> void:
		_results.append([k, ok, why, info.duplicate(true)]))
	GameEventBus.dock_state_changed.connect(func(_id: int, _s: StringName, info: Dictionary) -> void:
		_infos.append(info))
	_new_game_check()
	_start_system_check()
	await _server_check(shots)
	print("[RefineBuyCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _new_game_check() -> void:
	var cfg := load("res://data/world_config.tres") as WorldConfig
	var o: Dictionary = cfg.orchestrator
	_expect((o.get("player_starting_escorts", []) as Array).is_empty(), "new game: no escorts")
	_expect(o["player_ship_variant"] == "civic_shuttle_a", "new game: Civic shuttle")
	var def := ContentRegistry.get_ship("civic_shuttle")
	var loadout := ShipFactory.resolve_loadout(def, o.get("player_starting_loadout", {}), "civic_shuttle_a")
	_expect(not (loadout["weapons"] as Dictionary).values().has("mining_beam-small") and not loadout["weapons"].is_empty(),
		"new game: default weapons, no mining beam (%s)" % [loadout["weapons"].values()])
	_expect(ContentRegistry.get_economy_config().starting_credits == 2000, "new game: 2000 credits")
	_expect(Fit.price("mining_beam-small") == 1500, "beam has a price")


func _start_system_check() -> void:
	var gs := StarField.get_galaxy_seed()
	var saved := SiteGenerator._orch.duplicate()
	SiteGenerator._orch["start_mode"] = "search"
	SiteGenerator._start_cache.clear()
	var modules: Array[StationModuleDefinition] = []
	for m in ContentRegistry.station_modules.values():
		modules.append(m)
	for system in SiteGenerator.start_systems(gs):
		var loc := LocationDirectory.get_definition(SiteGenerator.start_location(system))
		_expect(loc.sites.any(func(s: Dictionary) -> bool: return String(s.site_id) == "asteroid_field"),
			"start %s has an asteroid field" % system)
		_expect(SiteGenerator.start_hub_role(loc) == &"start_hub", "start %s uses the start hub role" % system)
	SiteGenerator._orch = saved
	SiteGenerator._start_cache.clear()

	var role: StationRoleDefinition = ContentRegistry.station_roles[&"start_hub"]
	var cfg := ContentRegistry.get_station_config()
	var all_roles: Array[StationRoleDefinition] = []
	for r in ContentRegistry.station_roles.values():
		all_roles.append(r)
	for size in ["", "station", "outpost"]:
		var plan := StationGenerator.plan_site("a/b", 1, "", {"first_role": "start_hub", "core_size": size},
				&"independent", cfg, all_roles, modules, 0)
		_expect(plan[0]["role"] == &"start_hub" and (plan[0]["unmet"] as Array).is_empty(), "start role at a '%s' site" % size)
	var bad: Array = []
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var gen := StationGenerator.generate_station(rng, role, &"independent", cfg, modules)
		var holder := Node3D.new()
		add_child(holder)
		var st := Station.build(holder, gen["definition"], Vector3.ZERO, "S")
		var services := st.services(cfg.service_functions)
		var berth := false
		for b: Dictionary in st.landing_berths():
			berth = berth or (b["reachable"] and int(b["rank"]) >= cfg.ship_size_order.find(&"frigate"))
		for f in [&"market", &"outfitting", &"ore_processing", &"construction", &"repair"]:
			if not services.has(f):
				bad.append("seed %d no %s %s" % [i, f, gen["unmet"]])
		if not berth:   # a frigate berth also takes the shuttle
			bad.append("seed %d no frigate berth" % i)
		holder.queue_free()
	_expect(bad.is_empty(), "start hub: all services and berths over 40 seeds (%s)" % [bad.slice(0, 5)])
	var market := EconomyService.make_market("m", &"mining", [], ContentRegistry.get_economy_config())
	var listed := Pricing.market_goods(market["targets"], market["lines"])
	var missing: Array = []
	for type: Dictionary in ContentRegistry.get_mining_config().materials.values():
		for list: Array in type.values():
			for m in list:
				if not listed.has(m):
					missing.append(m)
	_expect(missing.is_empty(), "refinery market lists all 21 materials (%s)" % [missing])
	_expect(not listed.has("metallic_ore_low"), "ores are not sold")


## A real DockingService with the local peer's ship stored at a start hub station.
func _server_check(shots: String) -> void:
	var holder := Node3D.new()
	add_child(holder)
	var cfg := ContentRegistry.get_station_config()
	var modules: Array[StationModuleDefinition] = []
	for m in ContentRegistry.station_modules.values():
		modules.append(m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var gen := StationGenerator.generate_station(rng, ContentRegistry.station_roles[&"start_hub"], &"independent", cfg, modules)
	var st := Station.build(holder, gen["definition"], Vector3.ZERO, "Station_0")
	st.station_key = "s#1"
	st.role = &"start_hub"

	var svc := DockingService.new()
	svc._cfg = cfg
	svc._perf = PerformanceMonitor
	svc._factory = ShipFactory.new()
	svc.add_child(svc._factory)
	holder.add_child(svc)
	svc.set_physics_process(false)
	svc._stations["s#1"] = st
	var eco := Session.economy
	var rec := Session.local_record()
	var peer := rec.peer_id
	var account := EconomyService.account_of(peer)
	rec.controlled_id = 100
	rec.docked_at = "s#1"
	var ship := {"net_id": 100, "owner_peer": peer, "class_id": "civic_shuttle", "variant_id": "civic_shuttle_a",
		"faction": "civic_transit_union", "cargo": {"metallic_ore_high": 30}, "loadout": {}, "hull": 100.0,
		"station_key": "s#1", "leader_id": 100, "seq": 1, "n": 1, "berth": 0}
	svc._stored["s#1"] = [ship]
	eco.set_station("s#1", &"start_hub", st.economy_lines())
	_expect(eco.balance(account) == 2000, "wallet starts at 2000 (%d)" % eco.balance(account))

	var screen: StationScreen = null
	if shots != "":
		screen = StationScreen.new()
		add_child(screen)
		screen._info = svc._docked_info(ship, st)
		screen._open = true
		screen._station = st
		screen._build_directory()
		screen._set_shown(true)
		screen._refresh()
		rec.store_goods("s#1", "crystalline_ore_medium", 12)
		eco.send_wallet(peer)
		screen._refine.set_info(svc._docked_info(ship, st))
		screen.open_service(&"ore_processing")
		await _frames(4)

	# Refusals first: nothing changes.
	svc._on_refine_requested(peer, "s#1", 100, &"metallic_ore_high", 31)
	svc._on_refine_requested(peer, "s#1", 100, &"iron", 1)
	svc._on_refine_requested(peer, "s#1", 999, &"metallic_ore_high", 1)
	_expect(_results.map(func(r: Array) -> String: return r[2]) == ["no_cargo", "no_cargo", "bad_request"],
		"refine refusals (%s)" % [_results.map(func(r: Array) -> String: return r[2])])
	_expect(eco.balance(account) == 2000 and ship["cargo"] == {"metallic_ore_high": 30}, "refusals change nothing")

	svc._on_refine_requested(peer, "s#1", 100, &"metallic_ore_high", 20)
	var res: Array = _results[-1]
	var made: Dictionary = res[3].get("out", {})
	var total := 0
	for m in made:
		total += int(made[m])
	_expect(res[1] and total == 20 and eco.balance(account) == 1900, "20 ore -> 20 materials, fee 100 (%s %d %d)" % [res[2], total, eco.balance(account)])
	var held := 0
	for m in made:
		held += int(ship["cargo"].get(m, 0))
	_expect(int(ship["cargo"].get("metallic_ore_high", 0)) == 10 and held == 20, "materials go to the hold the ore came from (%s)" % [ship["cargo"]])

	if shots != "":
		await _shot(shots + "/refine_tab.png")

	# Storage ore -> storage materials.
	rec.store_goods("s#1", "volatile_ore_low", 4)
	svc._on_refine_requested(peer, "s#1", 0, &"volatile_ore_low", 4)
	var stored_total := 0
	for g in rec.goods_storage["s#1"]:
		if not String(g).contains("_ore_"):
			stored_total += int(rec.goods_storage["s#1"][g])
	_expect(_results[-1][1] and stored_total == 4 and rec.stored_goods("s#1", "volatile_ore_low") == 0, "storage ore refines into storage")

	# Overflow: a full hold sends the rest to storage.
	var cap: float = svc._hold_of(ship)
	ship["cargo"] = {"metallic_ore_low": 2, "scrap_metal": int(cap) - 2}
	svc._add_at(rec, "s#1", 100, "scrap_metal", 2)   # 2 vu over, so only part fits
	svc._on_refine_requested(peer, "s#1", 100, &"metallic_ore_low", 2)
	var over := 0
	for n in (_results[-1][3].get("stored", {}) as Dictionary).values():
		over += int(n)
	_expect(_results[-1][1] and over == 2, "materials that do not fit go to station storage (%s)" % [_results[-1][3]])

	# Sale takes the hold first, then storage.
	ship["cargo"] = {"iron": 2}
	rec.goods_storage["s#1"] = {"iron": 5}
	var before := eco.balance(account)
	svc._on_trade_requested(peer, "s#1", &"iron", 4, &"sell")
	_expect(_results[-1][1] and eco.balance(account) > before and not ship["cargo"].has("iron")
		and rec.stored_goods("s#1", "iron") == 3, "sell takes hold, then storage (%s %s)" % [_results[-1][2], rec.goods_storage["s#1"]])

	# Buy the Atlas.
	svc._on_ship_purchase_requested(peer, "s#1", "civic_atlas")
	_expect(not _results[-1][1] and _results[-1][2] == "no_credits" and svc._stored["s#1"].size() == 1, "no credits: no Atlas (%s)" % _results[-1][2])
	svc._on_ship_purchase_requested(peer, "s#1", "civic_shuttle")
	_expect(_results[-1][2] == "not_for_sale", "only listed ships are for sale")
	eco.credit(account, 40000, &"quest")
	var had := eco.balance(account)
	if screen != null:
		eco.send_wallet(peer)
		screen.close_module()
		screen.open_service(&"construction")
		await _frames(4)
		await _shot(shots + "/shipyard_tab.png")
	svc._on_ship_purchase_requested(peer, "s#1", "civic_atlas")
	var atlas: Dictionary = svc._stored["s#1"][-1]
	_expect(_results[-1][1] and eco.balance(account) == had - 30000 and atlas["class_id"] == "civic_atlas", "Atlas bought for 30000 (%s)" % _results[-1][2])
	_expect(rec.owns(int(atlas["net_id"])) and int(atlas["leader_id"]) == 100 and float(atlas["hull"]) > 0.0, "Atlas is owned, stored, follows the buyer's undock")
	var info: Dictionary = _infos[-1]
	_expect(info["fleet_docked"] == 2, "docked info lists the Atlas")
	if screen != null:
		screen._shipyard.set_info(info)
		await _frames(4)
		await _shot(shots + "/shipyard_bought.png")

	# It undocks as a real ship.
	var rebuilt := ShipTransfer.rebuild(svc._factory, atlas, holder, Vector3(0, 0, 3000), 0.0, Vector3.ZERO)
	_expect(rebuilt != null and rebuilt.class_id == "civic_atlas", "the stored Atlas rebuilds into a ship")


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[RefineBuyCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
