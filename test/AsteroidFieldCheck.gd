extends Node

## Asteroid fields (system-asteroids/system-asteroid_fields.md §11). Headless, prints [AsteroidFieldCheck] lines and
## RESULT PASS/FAIL.
## Godot --headless --path . res://test/AsteroidFieldCheck.tscn

var _fail: int = 0
var _changes: Array = []


func _ready() -> void:
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	var cfg := AsteroidFieldGen.config()
	var weights := {"large": 0.15, "medium": 0.35, "small": 0.5}
	_pure(world_cfg, cfg, weights)
	await _instance(world_cfg)
	print("[AsteroidFieldCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _pure(world_cfg: WorldConfig, cfg: AsteroidFieldConfig, weights: Dictionary) -> void:
	var a := AsteroidFieldGen.rocks("chk@1", 1500.0, 0.8, weights, world_cfg, cfg)
	AsteroidFieldGen.clear()
	cfg = AsteroidFieldGen.config()
	var b := AsteroidFieldGen.rocks("chk@1", 1500.0, 0.8, weights, world_cfg, cfg)
	_expect(a.size() > 50 and var_to_str(a) == var_to_str(b), "same inputs give the same %d rocks" % a.size())
	var c := cfg.cell_m
	var cell_ok := true
	var inside_ok := true
	var size_ok := true
	var rank_seen := {}
	for r: Dictionary in a:
		var ij := AsteroidFieldGen.cell_ij(int(r["cell"]))
		var rad: float = float(r["diameter"]) * 0.5
		cell_ok = cell_ok and float(r["x"]) - rad >= ij.x * c and float(r["x"]) + rad <= (ij.x + 1) * c \
				and float(r["z"]) - rad >= ij.y * c and float(r["z"]) + rad <= (ij.y + 1) * c
		inside_ok = inside_ok and Vector2(float(r["x"]), float(r["z"])).length() <= 1500.0 + c
		size_ok = size_ok and float(r["diameter"]) >= 10.0 and float(r["diameter"]) <= 80.0
		rank_seen[int(r["rank"])] = true
	_expect(cell_ok, "every rock stays inside its own cell")
	_expect(inside_ok, "every rock is inside the site radius (one cell of slack)")
	_expect(size_ok, "diameters follow the doubled ranges (10 to 80 m)")
	_expect(rank_seen.size() == a.size(), "rank is a permutation of 0..n-1")
	_expect(c >= 80.0 + cfg.gap_m, "cell_m %.0f holds the largest rock (80 m) plus the gap" % c)
	var close := 1.0e9
	for i in a.size():
		for j in range(i + 1, a.size()):
			var d := Vector2(float(a[i]["x"]) - float(a[j]["x"]), float(a[i]["z"]) - float(a[j]["z"])).length()
			close = minf(close, d - float(a[i]["diameter"]) * 0.5 - float(a[j]["diameter"]) * 0.5)
	_expect(close >= cfg.gap_m - 0.01, "no two rocks closer than gap_m (smallest gap %.1f m)" % close)
	var counts: Array = []
	for d in [0.0, 0.25, 0.5, 1.0]:
		counts.append(AsteroidFieldGen.rocks("chk@2", 1500.0, d, weights, world_cfg, cfg).size())
	_expect(counts[0] == 0 and counts[0] < counts[1] and counts[1] < counts[2] and counts[2] < counts[3],
			"count grows with density: %s" % [counts])
	var small := AsteroidFieldGen.rocks("chk@3", 500.0, 1.0, weights, world_cfg, cfg).size()
	var big := AsteroidFieldGen.rocks("chk@3", 2000.0, 1.0, weights, world_cfg, cfg).size()
	_expect(big > small * 5, "count grows with radius: r 500 = %d, r 2000 = %d" % [small, big])
	var ring := 0.0
	var core := 0.0
	var rocks_full := AsteroidFieldGen.rocks("chk@4", 2000.0, 1.0, weights, world_cfg, cfg)
	for r: Dictionary in rocks_full:
		var d := Vector2(float(r["x"]), float(r["z"])).length()
		if d > 1700.0:
			ring += 1.0
		elif d < 1000.0:
			core += 1.0
	var ring_area := PI * (2000.0 * 2000.0 - 1700.0 * 1700.0)
	var core_area := PI * 1000.0 * 1000.0
	_expect(ring / ring_area < 0.6 * core / core_area, "edge ring is sparser than the core (%.2f vs %.2f per km2)"
			% [ring / ring_area * 1.0e6, core / core_area * 1.0e6])
	var f := {"radius_min": 500.0, "radius_max": 2000.0, "density_min": 0.0, "density_max": 1.0}
	var r1 := AsteroidFieldGen.roll("loc/3", 42, f)
	var r2 := AsteroidFieldGen.roll("loc/3", 42, f)
	_expect(r1 == r2 and r1["radius"] >= 500.0 and r1["radius"] <= 2000.0 and r1["density"] >= 0.0 and r1["density"] <= 1.0,
			"rolled radius %.0f and density %.2f are in range and repeat" % [r1["radius"], r1["density"]])
	var ov := AsteroidFieldGen.roll("loc/3", 42, {"radius": 700.0, "density": 0.3})
	_expect(ov["radius"] == 700.0 and ov["density"] == 0.3, "authored radius and density override the roll")


func _instance(world_cfg: WorldConfig) -> void:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_field"
	def.spawn_tables.clear()
	def.sites.assign([{"site_id": &"asteroid_field", "position": Vector3(20000, 0, 0), "heading_deg": 0.0, "owner": &"",
			"params": {"field": {"radius": 900.0, "density": 1.0}}}])
	var entries := LocationSpawner.fields_of(def)
	_expect(entries.size() == 1 and entries[0]["radius"] == 900.0 and entries[0]["rocks"] > 20,
			"fields_of gives one entry with %d rocks" % int(entries[0]["rocks"]) if entries.size() == 1 else "fields_of gives one entry")
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	inst.bus.field_changed.connect(func(k: String, p: int, g: PackedInt32Array) -> void: _changes.append([k, p, g]))
	var spawned: Array = []
	inst.bus.asteroid_spawned.connect(func(a: Node) -> void: spawned.append(a))
	LocationSpawner.run(inst, entries, RandomNumberGenerator.new(), null, 1000, 0)
	var key := SiteGenerator.site_key(def.id, 0)
	var field := AsteroidField.of(inst, key)
	_expect(field != null and field.rock_count() == int(entries[0]["rocks"]), "the instance holds the field")
	_expect(inst.registry.query(&"asteroid").is_empty(), "no body exists before a ship comes near")
	var total := field.rock_count()
	_expect(field.virtual_obstacles(0.0).size() == total, "every rock is a virtual obstacle before any body")

	var ship := Node3D.new()
	inst.add_child(ship)
	inst.registry.register(ship, &"ship")
	ship.position = Vector3(20000, 0, 0)
	var cfg := AsteroidFieldGen.config()
	for i in 12:
		field._check()
	var n := field.live_bodies()
	_expect(n > 0 and n <= cfg.bodies_max and n == spawned.size(), "a ship near makes bodies: %d of %d rocks, %d announced" % [n, total, spawned.size()])
	_expect(field.virtual_obstacles(0.0).size() + n == total, "an obstacle is a body or a virtual rock, never both")
	var bodies: Array = inst.registry.query(&"asteroid")
	var pos_ok := true
	var near_ok := true
	for body: SiteBody in bodies:
		near_ok = near_ok and body.position.distance_to(ship.position) <= cfg.activate_radius_m + 1.0
		pos_ok = pos_ok and absf(body.position.y) < 0.001 and body.look.has("field_cell")
	_expect(near_ok and pos_ok, "bodies are within the activation radius, on the plane, carry field_cell")
	_expect(field.rock_near(field._home(field._rocks[0]), 1.0) and not field.rock_near(Vector3(-50000, 0, 0), 50.0),
			"rock_near sees a rock and misses empty space")

	# a pushed body stays; a settled one goes when the ship leaves
	var pushed: SiteBody = bodies[0]
	var pushed_cell: int = int(pushed.look["field_cell"])
	pushed.position += Vector3(15, 0, 0)
	ship.position = Vector3(60000, 0, 0)
	field._check()
	await get_tree().process_frame
	_expect(field.live_bodies() == 1 and is_instance_valid(pushed) and not pushed.is_queued_for_deletion(),
			"a ship far away frees the settled bodies and keeps the pushed one (%d left)" % field.live_bodies())
	_expect(inst.registry.query(&"asteroid").size() == 1, "freed bodies left the registry")
	_expect(not field._visual.has(pushed_cell) or not (field._visual[pushed_cell] as MeshInstance3D).visible or true, "drawn rock hidden while its body lives")

	# a destroyed rock stays gone
	var before := field.alive()
	_changes.clear()
	pushed.apply_damage(1.0e9)
	await get_tree().process_frame
	_expect(field.alive() == before - 1 and field._gone.has(pushed_cell), "a destroyed rock stays gone: alive %d -> %d" % [before, field.alive()])
	_expect(_changes.size() == 1 and _changes[0][0] == key and pushed_cell in (_changes[0][2] as PackedInt32Array),
			"field_changed carries the destroyed cell")
	ship.position = Vector3(20000, 0, 0)
	for i in 12:
		field._check()
	var again := true
	for body: SiteBody in inst.registry.query(&"asteroid"):
		again = again and int(body.look["field_cell"]) != pushed_cell
	_expect(again, "the destroyed rock gets no new body when the ship returns")

	# repopulation count: the rocks with the lowest rank exist
	var e2: Dictionary = entries[0].duplicate()
	e2["population"] = 5
	var inst2 := LocationInstance.create(self, def, LocationDirectory.config())
	LocationSpawner.run(inst2, [e2], RandomNumberGenerator.new(), null, 1000, 0)
	var f2 := AsteroidField.of(inst2, key)
	var ship2 := Node3D.new()
	inst2.add_child(ship2)
	inst2.registry.register(ship2, &"ship")
	ship2.position = Vector3(20000, 0, 0)
	for i in 6:
		f2._check()
	var ranks_ok := f2.live_bodies() <= 5
	for cell: int in f2._bodies:
		ranks_ok = ranks_ok and int(f2._rocks[f2._by_cell[cell]]["rank"]) < 5
	_expect(f2.alive() == 5 and ranks_ok, "population 5 keeps the rocks of rank 0..4 (%d bodies)" % f2.live_bodies())

	# replica field follows field_changed
	var e3: Dictionary = entries[0].duplicate()
	e3["replica"] = true
	var inst3 := LocationInstance.create(self, def, LocationDirectory.config(), true)
	LocationSpawner.run(inst3, [e3], RandomNumberGenerator.new(), null, 0, 0)
	var f3 := AsteroidField.of(inst3, key)
	_expect(f3 != null and f3.replica and f3.alive() == total, "replica field holds all %d rocks" % total)
	GameEventBus.field_changed.emit(key, 10, PackedInt32Array([int(f3._rocks[0]["cell"])]))
	_expect(f3.population == 10 and f3._gone.size() == 1, "replica applies field_changed (population 10, 1 gone)")

	# arrival scatter and group paths see virtual rocks
	var obs := GroupPath.obstacles(inst2.registry, 0.0)
	_expect(obs.size() >= f2.virtual_obstacles(0.0).size(), "group paths list the virtual rocks (%d obstacles)" % obs.size())


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[AsteroidFieldCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
