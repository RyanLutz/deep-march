extends Node

## Site state store and tick catch-up (system-sites_natural.md §4, Build 1). Headless, prints
## [SiteStateCheck] lines and quits. Clock injected (no 600 s waits). Checks: catch_up math (0 ticks,
## many ticks, richness, cap), first visit start_count, store stamps the tick, to_dict / from_dict
## through JSON, determinism, and end to end on an asteroid cluster: enter, destroy bodies, ticks pass
## while occupied (frozen), leave (stored), ticks pass, re-enter (caught up, first N objects).
## Godot --headless --path . res://test/SiteStateCheck.tscn

var _fail: int = 0
var _t: float = 0.0


func _ready() -> void:
	var store := SiteStateStore.new()
	add_child(store)
	store.clock = func() -> float: return _t
	var tick := ContentRegistry.get_economy_config().tick_sec
	var k := SiteStateStore.key(&"sys/loc", "site", 3)
	_expect(k == "sys/loc#site:3", "row key format: %s" % k)

	# First visit.
	_expect(store.get_count(k, 10, 10) == 10 and store.catch_up(k, 10, 1.0, 1.0, 7) == 7, "no row: start_count")
	# Store stamps the tick.
	_t = tick * 2 + 5
	store.store(k, 3)
	_expect(store.to_dict()[k] == {"count": 3, "tick": 2}, "store stamps world tick 2: %s" % [store.to_dict()[k]])
	_expect(store.get_count(k, 10, 10) == 3 and store.get_count(k, 2, 10) == 2, "get_count: stored, capped")
	# Catch-up math.
	_t = tick * 3 - 1
	_expect(store.catch_up(k, 10, 1.0, 1.0, 10) == 3, "0 ticks: unchanged")
	_t = tick * 7
	_expect(store.catch_up(k, 10, 1.0, 1.0, 10) == 8, "5 ticks x 1.0: 3 + 5 = 8")
	_expect(store.catch_up(k, 10, 1.0, 0.5, 10) == 5, "5 ticks x 1.0 x 0.5: 3 + floor(2.5) = 5")
	_t = tick * 1000
	_expect(store.catch_up(k, 10, 1.0, 1.0, 10) == 10, "many ticks: capped at max")
	_expect(store.to_dict()[k].count == 3, "catch_up stores nothing")
	_t = 0.0
	_expect(store.catch_up(k, 10, 1.0, 1.0, 10) == 3, "row from a later clock: 0 ticks, not negative")
	# Deterministic and JSON roundtrip.
	_t = tick * 9
	_expect(store.catch_up(k, 10, 0.7, 0.9, 10) == store.catch_up(k, 10, 0.7, 0.9, 10), "deterministic")
	store.store(SiteStateStore.key(&"sys/loc", "flotsam", "container"), 4)
	var copy := SiteStateStore.new()
	add_child(copy)
	copy.clock = store.clock
	copy.from_dict(JSON.parse_string(JSON.stringify(store.to_dict())))
	_expect(copy.to_dict() == store.to_dict(), "to_dict / from_dict through JSON: %s" % [copy.to_dict()])

	await _end_to_end(store, tick)
	_log("%s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _end_to_end(store: SiteStateStore, tick: float) -> void:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_sitestate"
	def.spawn_tables.clear()
	def.sites.assign([{"site_id": &"asteroid_field", "position": Vector3(20000, 0, 0), "heading_deg": 0.0, "owner": &"",
			"params": {"field": {"radius": 900.0, "density": 1.0}}}])
	var sys := LocationDirectory.system_of(def.id)
	var stats := SiteGenerator.system_stats(LocationDirectory.bodies_of(sys), String(sys), StarField.get_galaxy_seed())
	var rich := SiteGenerator.richness(def, stats)
	_expect(rich > 0.0 and rich <= 1.0, "richness of test_hub (belt_density %.2f): %.3f" % [stats.belt_density, rich])
	var full: Dictionary = LocationSpawner.fields_of(def)[0]
	var total := int(full["rocks"])
	var row := SiteStateStore.key(def.id, "site", 0)

	# Enter (first visit): every rock of the field.
	_t = tick * 10
	var inst := _activate(def, store)
	var field := AsteroidField.of(inst, SiteGenerator.site_key(def.id, 0))
	_expect(field != null and field.alive() == total, "first visit: all %d rocks" % total)
	# Mine 5 to nothing; ticks pass while a player is in it: nothing changes.
	for i in 5:
		field.rock_destroyed(int(field._rocks[i]["cell"]))
	_t = tick * 20
	_expect(not store.to_dict().has(row), "occupied: nothing stored, not updated")
	# Last player leaves at tick 20.
	inst.bus.location_last_player_left.emit(def.id)
	var left := total - 5
	_expect(store.to_dict().get(row, {}) == {"count": left, "tick": 20}, "leave: stored %d at tick 20: %s" % [left, store.to_dict().get(row)])
	inst.viewport.free()
	# Four ticks later, re-enter.
	_t = tick * 24
	var per_tick := float(full["repop"]["per_tick"])
	var want := mini(total, left + int(floor(4 * per_tick * rich)))
	var tables := LocationSpawner.tables_of(def)
	LocationSpawner.catch_up_sites(tables, def, store)
	var entry: Dictionary = tables.filter(func(e: Dictionary) -> bool: return e.get("type") == "asteroid_field")[0]
	_expect(int(entry["population"]) == want, "re-enter after 4 ticks: %d rocks (%d + floor(4 x %.2f x %.3f))" % [int(entry["population"]), left, per_tick, rich])


func _activate(def: LocationDefinition, store: SiteStateStore) -> LocationInstance:
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	var tables := LocationSpawner.tables_of(def)
	var repop := LocationSpawner.catch_up_sites(tables, def, store)
	LocationSpawner.run(inst, tables, RandomNumberGenerator.new(), null, 1000, 0)
	store.watch(inst.bus, LocationSpawner.site_counts.bind(inst.registry, repop))
	return inst


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[SiteStateCheck] %s" % msg)
