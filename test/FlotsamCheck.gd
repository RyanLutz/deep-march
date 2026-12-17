extends Node

## Flotsam (system-sites_flotsam.md, Build 3). Headless, prints [FlotsamCheck] lines and a RESULT line.
## Checks: registry scan; kind tables carry flotsam, site tables do not carry the old props; first visit
## count = round(start_fraction x cap); cap; last-left store and tick catch-up; count deterministic while
## positions and contents follow the rng seed; not a site (no site_key, not in def.sites).
## Godot --headless --path . res://test/FlotsamCheck.tscn

var _fail: int = 0
var _t: float = 0.0


func _ready() -> void:
	var store := SiteStateStore.new()
	add_child(store)
	store.clock = func() -> float: return _t
	var tick := ContentRegistry.get_economy_config().tick_sec

	_expect(ContentRegistry.flotsam.has("container") and ContentRegistry.flotsam.has("escape_pod"), "registry scans flotsam")
	_expect(not ContentRegistry.sites.has("container_prop") and not ContentRegistry.sites.has("escape_pod_prop"), "props left the site list")
	for k: LocationKind in ContentRegistry.location_kinds.values():
		for w: SiteWeight in k.site_table:
			if w.site_id in [&"container_prop", &"escape_pod_prop"]:
				_expect(false, "site table still lists %s" % w.site_id)

	var def := (LocationDirectory.get_definition(&"sol_start/planet_2") as LocationDefinition).duplicate()
	def.id = &"sol_start/zz_flotsam"
	def.kind = &"belt"   # container cap 3, pod cap 1
	def.sites.clear()
	var kind := ContentRegistry.get_location_kind(def.kind)
	var cap := {}
	for w: FlotsamWeight in kind.flotsam_table:
		cap[String(w.flotsam_id)] = [w.cap, w.repop_per_tick, w.start_fraction]
	var cc: Array = cap["container"]

	# First visit: start_fraction x cap.
	_t = tick * 10
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var a := LocationSpawner.flotsam_of(def, store, rng)
	var ca := _count(a, "container")
	_expect(ca == roundi(cc[2] * cc[0]), "first visit: %d containers (start_fraction x cap)" % ca)
	_expect(_count(a, "escape_pod") == roundi(cap["escape_pod"][2] * cap["escape_pod"][0]), "first visit: pods")
	# Same seed: identical. Other seed: same counts, other places and contents.
	rng.seed = 42
	_expect(var_to_str(LocationSpawner.flotsam_of(def, store, rng)) == var_to_str(a), "same seed: same flotsam")
	rng.seed = 7
	var b := LocationSpawner.flotsam_of(def, store, rng)
	_expect(_count(b, "container") == ca, "other seed: same count")
	_expect(var_to_str(b) != var_to_str(a), "other seed: other places and contents")
	var d1 := LocationSpawner.flotsam_of(def, store)
	var d2 := LocationSpawner.flotsam_of(def, store)
	_expect(var_to_str(d1) != var_to_str(d2), "no seed: random each visit")
	for e: Dictionary in a:
		for o: Dictionary in e.objects:
			_expect(not (o.look as Dictionary).has("site_key") and (o.look as Dictionary).has("loot"), "body has loot, no site_key")
			break
	_expect(def.sites.is_empty(), "not in the site list")

	# Spawn, take one, last player leaves, ticks pass, re-enter.
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	LocationSpawner.run(inst, a, RandomNumberGenerator.new(), null, 1000, 0)
	store.watch(inst.bus, LocationSpawner.flotsam_counts.bind(inst.registry, a))
	var bodies := inst.registry.query(&"asteroid").filter(func(n: Node) -> bool: return n is SiteBody and n.look.get("flotsam_id") == "container")
	_expect(bodies.size() == ca, "spawned %d container bodies" % bodies.size())
	bodies[0].queue_free()
	await get_tree().process_frame
	_t = tick * 20
	_expect(store.to_dict().is_empty(), "occupied: nothing stored")
	inst.bus.location_last_player_left.emit(def.id)
	var row := SiteStateStore.key(def.id, "flotsam", "container")
	_expect(store.to_dict().get(row, {}) == {"count": ca - 1, "tick": 20}, "leave: stored %s" % [store.to_dict().get(row)])
	inst.viewport.free()
	_t = tick * 20
	_expect(_count(LocationSpawner.flotsam_of(def, store, rng), "container") == ca - 1, "0 ticks: unchanged")
	_t = tick * 22   # 2 ticks x 0.5 = +1
	var want := mini(cc[0], ca - 1 + int(floor(2 * cc[1])))
	_expect(_count(LocationSpawner.flotsam_of(def, store, rng), "container") == want, "2 ticks later: %d" % want)
	_t = tick * 5000
	_expect(_count(LocationSpawner.flotsam_of(def, store, rng), "container") == cc[0], "many ticks: capped at %d" % cc[0])

	# Placement inside the area.
	var area := LocationDirectory.radius_of(def) * SiteGenerator.config().flotsam_area_fraction
	var inside := true
	for e: Dictionary in LocationSpawner.flotsam_of(def, store, rng):
		for o: Dictionary in e.objects:
			inside = inside and Vector2(o.x, o.z).length() <= area + 0.01
	_expect(inside, "placed inside the area (%.0f m)" % area)

	print("[FlotsamCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _count(entries: Array, id: String) -> int:
	for e: Dictionary in entries:
		if e.flotsam.id == id:
			return (e.objects as Array).size()
	return 0


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[FlotsamCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
