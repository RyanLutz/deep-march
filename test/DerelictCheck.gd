extends Node

## Derelicts (system-sites_derelict.md, Build 6). Headless, prints [DerelictCheck] lines and a RESULT line.
## Checks: war rate (deterministic, follows its data); war husks by catch-up (count = rate x ticks, capped,
## first visit none); war husk and wreck rolls (tech id from the faction list, same every call); site wreck
## count only falls and never refills; trap blast through the DamageResolver, once, radius only; the store
## is not touched while a player is in the location (frozen).
## Godot --headless --path . res://test/DerelictCheck.tscn

var _fail: int = 0
var _t: float = 0.0


func _ready() -> void:
	var store := SiteStateStore.new()
	add_child(store)
	store.clock = func() -> float: return _t
	var tick := ContentRegistry.get_economy_config().tick_sec
	var wc := WreckRoll.config()
	var gseed: int = StarField.get_galaxy_seed()

	_expect(ContentRegistry.flotsam.has("war_husk") and (ContentRegistry.flotsam["war_husk"] as FlotsamDefinition).war_driven, "war_husk flotsam is war driven")
	for k in ["belt", "deep_space", "planet_orbit", "moon_orbit"]:
		_expect(ContentRegistry.get_location_kind(StringName(k)).flotsam_table.any(func(w: FlotsamWeight) -> bool: return w.flotsam_id == &"war_husk"), "%s holds war husks" % k)
	for id in ["derelict_ship", "graveyard", "dead_satellite"]:
		_expect(bool((ContentRegistry.sites[id] as SiteDefinition).params.get("wreck", false)), "%s is a wreck site" % id)

	# War rate: seeded, follows the data.
	var sys := &"test_gates"   # no hideout: base + noise only (test_hub has one)
	var r0 := WreckRoll.war_rate(sys, gseed)
	_expect(r0 == WreckRoll.war_rate(sys, gseed) and r0 >= wc.war_base and r0 <= wc.war_base + wc.war_noise, "war rate is deterministic, base + noise (%.3f)" % r0)
	var old_base := wc.war_base
	wc.war_base = old_base + 0.5
	_expect(is_equal_approx(WreckRoll.war_rate(sys, gseed), r0 + 0.5), "war rate follows war_base")
	wc.war_base = 0.4

	# War husks by catch-up (first visit none; then rate x ticks, capped).
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_derelict"
	def.kind = &"belt"
	def.sites.clear()
	var row := SiteStateStore.key(def.id, "flotsam", "war_husk")
	var cap := 0
	for w: FlotsamWeight in ContentRegistry.get_location_kind(&"belt").flotsam_table:
		if w.flotsam_id == &"war_husk":
			cap = w.cap
	_t = tick * 10
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_expect(_husks(LocationSpawner.flotsam_of(def, store, rng), "war_husk").size() == 0, "first visit: no war husks")
	store.store(row, 0)
	var rate := WreckRoll.war_rate(StringName(LocationDirectory.system_of(def.id)), gseed)
	for ticks in [1, 2, 50]:
		_t = tick * (10 + ticks)
		rng.seed = 1
		var n := _husks(LocationSpawner.flotsam_of(def, store, rng), "war_husk").size()
		_expect(n == mini(cap, int(floor(ticks * rate))), "%d ticks: %d husks (rate %.2f, cap %d)" % [ticks, n, rate, cap])
	# Husk k is the same wreck on every visit; owner is pirate or the local faction; tech id from its list.
	_t = tick * 60
	rng.seed = 1
	var ha := _husks(LocationSpawner.flotsam_of(def, store, rng), "war_husk")
	rng.seed = 99
	var hb := _husks(LocationSpawner.flotsam_of(def, store, rng), "war_husk")
	var same := not ha.is_empty()
	for k in ha.size():
		for f in ["owner", "tech", "parts", "trap"]:
			same = same and var_to_str(ha[k]["look"].get(f)) == var_to_str(hb[k]["look"].get(f))
		var o := String(ha[k]["look"]["owner"])
		_expect(o == "rust_warlords" or o == String(def.faction), "husk %d owner %s" % [k, o])
	_expect(same, "war husks: owner, parts, tech and trap are the same on each visit")

	# Roll: tech ids from the faction list, a few of many, deterministic; trapped few.
	var tech := 0
	var trapped := 0
	for i in 600:
		var r := WreckRoll.roll([gseed, i], "sol", 3)
		if r["tech"] != "":
			tech += 1
			_expect(r["tech"] in wc.technologies["sol"], "tech id %s is on the sol list" % r["tech"])
		if not (r["trap"] as Dictionary).is_empty():
			trapped += 1
		_expect(var_to_str(r) == var_to_str(WreckRoll.roll([gseed, i], "sol", 3)), "roll %d repeats" % i) if i < 5 else null
	_expect(tech > 30 and tech < 300, "most wrecks hold no technology (%d of 600)" % tech)
	_expect(trapped > 10 and trapped < 150, "a few wrecks are trapped (%d of 600)" % trapped)
	_expect(WreckRoll.roll([1], "nobody", 3)["tech"] == "", "unknown faction holds no technology")

	# Site wrecks: a graveyard keeps a count that only falls.
	def.sites.assign([{"site_id": &"graveyard", "position": Vector3(50000, 0, 0), "heading_deg": 0.0, "owner": &""}])
	var tables := LocationSpawner.tables_of(def)
	var e: Dictionary = tables.filter(func(x: Dictionary) -> bool: return x["type"] == "site_objects" and x.has("repop"))[0]
	var objs: Array = e["objects"]
	_expect(objs.size() == 6 and float(e["repop"]["per_tick"]) == 0.0, "graveyard: 6 wrecks, per_tick 0")
	_expect(objs.all(func(o: Dictionary) -> bool: return o["look"].has("tech") and o["look"]["owner"] == String(wc.site_wreck_faction)), "site wrecks carry a tech id slot and an owner")
	_expect(var_to_str(LocationSpawner.tables_of(def)) == var_to_str(tables), "site wreck rolls are the same on every visit")
	var srow: String = e["repop"]["key"]
	_t = 0.0
	_expect(srow == SiteStateStore.key(def.id, "site", 0), "row kind is site")
	store.store(srow, 4)   # two towed away
	_t = tick * 100000
	var kept := LocationSpawner.catch_up_sites(LocationSpawner.tables_of(def), def, store)
	_expect((kept[0]["objects"] as Array).size() == 4, "removed wrecks never come back (4 after 100000 ticks)")

	# Trap: a worked-on trapped wreck blasts once through the DamageResolver.
	var cfgd: Dictionary = wc.trap
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	await get_tree().process_frame
	var factory := ShipFactory.new()
	add_child(factory)
	var wreck: SiteBody = LocationSpawner.spawn_asteroid(inst, Vector3(0, 0, 0), "medium",
			ResourceLoader.load("res://data/world_config.tres"), 0, {"hp": 400.0, "shape": "box", "size": [5, 5, 5], "trap": cfgd.duplicate()})
	var near := await _ship(factory, inst, Vector3(float(cfgd.blast_radius_m) * 0.5, 0, 0))
	var far := await _ship(factory, inst, Vector3(float(cfgd.blast_radius_m) + 500.0, 0, 0))
	var sh0: float = near.shield_hp + near.hull_hp
	wreck.apply_damage(1.0)
	_expect(is_equal_approx(near.shield_hp + near.hull_hp, sh0 - float(cfgd.damage)), "trap: ship in the blast took %.0f" % (sh0 - near.shield_hp - near.hull_hp))
	_expect(is_equal_approx(far.shield_hp, far.shield_max), "trap: ship outside the blast untouched")
	wreck.apply_damage(1.0)
	_expect(is_equal_approx(near.shield_hp + near.hull_hp, sh0 - float(cfgd.damage)), "trap blasts once")
	var plain: SiteBody = LocationSpawner.spawn_asteroid(inst, Vector3(0, 0, 100), "medium",
			ResourceLoader.load("res://data/world_config.tres"), 0, {"hp": 400.0, "shape": "box", "size": [5, 5, 5]})
	plain.apply_damage(1.0)
	_expect(is_equal_approx(near.shield_hp + near.hull_hp, sh0 - float(cfgd.damage)), "untrapped wreck: no blast")

	# Frozen while occupied: nothing is stored until the last player leaves.
	var live_row := SiteStateStore.key(def.id, "site", 0)
	store.store(live_row, 6)
	var stamp: Dictionary = store.to_dict()[live_row].duplicate()
	store.watch(inst.bus, func() -> Dictionary: return {live_row: 5})
	_t += tick * 7
	_expect(store.to_dict()[live_row] == stamp, "occupied: row not updated while time passes")
	inst.bus.location_last_player_left.emit(def.id)
	_expect(int(store.to_dict()[live_row].count) == 5 and int(store.to_dict()[live_row].tick) == store.world_tick(), "last player left: count and tick stored")

	wc.war_base = old_base
	print("[DerelictCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _husks(entries: Array, id: String) -> Array:
	for e: Dictionary in entries:
		if e.get("flotsam", {}).get("id", "") == id:
			return e["objects"]
	return []


func _ship(factory: ShipFactory, parent: Node, at: Vector3) -> Ship:
	var s := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", at, "independent", false, {}, "default", parent)
	s.set_physics_process(false)
	if not s.is_inside_tree():
		await s.tree_entered
	s.global_position = at
	return s


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[DerelictCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
