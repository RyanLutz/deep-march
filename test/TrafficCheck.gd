extends Node

## Traffic and spawns (system-sites.md §10, S5). Headless, prints [TrafficCheck] lines and quits.
## Checks: traffic sites only in populated systems (unpopulated: none), traffic entries and spawns
## are deterministic, ship counts follow ships_curve on local population, a checkpoint with no owner
## spawns nothing, the ship budget stops the spawn, traffic ships are not hostile, path ships fly
## their loop (route_index advances, they stay near it) and patrols stay near the checkpoint.
## Run wrapped for the physics-only rule:
## Godot --headless --path . res://test/PhysicsMotionCheck.tscn -- --target res://test/TrafficCheck.tscn
## Alone: Godot --headless --path . res://test/TrafficCheck.tscn

@export var systems: int = 40
@export var populated_systems: int = 6
@export var populated_search: int = 5000
@export var loop_radius_m: float = 600.0     # test-only small loop (authored params override)
@export var legs_needed: int = 2
@export var live_timeout_sec: float = 150.0

var _fail: int = 0


func _ready() -> void:
	Session.discovery.set_process(false)
	_check_generation()
	var factory := ShipFactory.new()
	add_child(factory)
	_check_counts(factory)
	await _check_live(factory)
	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _check_generation() -> void:
	var seed := StarField.get_galaxy_seed()
	var pop_traffic := 0
	var unpop_traffic := 0
	var nondet: Array = []
	var pop_found := 0
	var n := 0
	for star: SFStarRecord in StarField.get_destinations():
		n += 1
		var sys := String(star.system_id)
		var is_pop := SiteGenerator.is_populated(sys, seed, String(star.star_type))
		if n > populated_search or (n > systems and pop_found >= populated_systems):
			break
		if n > systems and not is_pop:
			continue
		pop_found += 1 if is_pop else 0
		var gen := SolarSystemGenerator.new()
		var a: Array = gen.generate(sys, seed, SolarSystemGenerator.load_archetype_config())["locations"]
		var b: Array = gen.generate(sys, seed, SolarSystemGenerator.load_archetype_config())["locations"]
		for i in a.size():
			var d: LocationDefinition = a[i]
			var t := LocationSpawner.traffic_of(d)
			if is_pop:
				pop_traffic += t.size()
			else:
				unpop_traffic += t.size() + d.sites.filter(func(s: Dictionary) -> bool:
					return (ContentRegistry.sites[String(s.site_id)] as SiteDefinition).category == "traffic").size()
			if var_to_str(t) != var_to_str(LocationSpawner.traffic_of(b[i])):
				nondet.append(d.id)
	_expect(pop_found > 0 and pop_traffic > 0, "populated systems have traffic entries (%d in %d populated systems)" % [pop_traffic, pop_found])
	_expect(unpop_traffic == 0, "unpopulated systems have no traffic sites or entries (%d)" % unpop_traffic)
	_expect(nondet.is_empty(), "traffic entries deterministic (bad %s)" % [nondet.slice(0, 5)])


func _test_def(id: StringName, pop: float, checkpoint_owner: StringName) -> LocationDefinition:
	var def := (LocationDirectory.get_definition(&"sol_start/planet_2") as LocationDefinition).duplicate()
	def.id = id
	def.faction = &""
	def.spawn_tables.clear()
	def.local_population = pop
	def.sites.assign([
		{"site_id": &"traffic_path", "position": Vector3.ZERO, "heading_deg": 0.0, "owner": &"",
			"params": {"footprint_m": loop_radius_m}},
		{"site_id": &"patrol_checkpoint", "position": Vector3(6000, 0, 0), "heading_deg": 0.0, "owner": checkpoint_owner},
	])
	return def


func _spawn(def: LocationDefinition, factory: ShipFactory, max_ships: int) -> LocationInstance:
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(def.id))
	LocationSpawner.run(inst, LocationSpawner.tables_of(def), rng, factory, 1000, max_ships)
	return inst


func _check_counts(factory: ShipFactory) -> void:
	var path: SiteDefinition = ContentRegistry.sites["traffic_path"]
	var curve: Curve = path.params["ships_curve"]
	var ok := true
	for p in [0.0, 0.5, 1.0]:
		var t := LocationSpawner.traffic_of(_test_def(&"zz_traffic/c", p, &"axum"))
		ok = ok and t.size() == 2 and is_equal_approx(float(t[0].count), curve.sample(p))
	_expect(ok, "entry count = ships_curve(local population) at 0, 0.5, 1")
	_expect(LocationSpawner.traffic_of(_test_def(&"zz_traffic/c", 1.0, &"")).size() == 1,
		"checkpoint with no owner spawns no patrol")
	var lo := _spawn(_test_def(&"zz_traffic/lo", 0.0, &""), factory, 250)
	var hi := _spawn(_test_def(&"zz_traffic/hi", 1.0, &""), factory, 250)
	var n_lo := lo.registry.query(&"ship").size()
	var n_hi := hi.registry.query(&"ship").size()
	_expect(n_lo == roundi(curve.sample(0.0)) and n_hi == roundi(curve.sample(1.0)),
		"spawned ships follow the curve: pop 0 -> %d, pop 1 -> %d" % [n_lo, n_hi])
	var again := _spawn(_test_def(&"zz_traffic/hi", 1.0, &""), factory, 250)
	_expect(_positions(hi) == _positions(again), "spawn positions deterministic")
	var cap := _spawn(_test_def(&"zz_traffic/cap", 1.0, &"axum"), factory, 2)
	_expect(cap.registry.query(&"ship").size() == 2, "max_active_ships stops the spawn")
	for inst in [lo, hi, again, cap]:
		inst.viewport.free()


func _positions(inst: LocationInstance) -> Array:
	return inst.registry.query(&"ship").map(func(s: Node3D) -> String: return str(s.global_position.snapped(Vector3.ONE * 0.01)))


func _check_live(factory: ShipFactory) -> void:
	var def := _test_def(&"zz_traffic/live", 1.0, &"axum")
	var inst := _spawn(def, factory, 250)
	inst.set_state(LocationInstance.State.ACTIVE)
	var ships := inst.registry.query(&"ship")
	var traders: Array = []
	var patrols: Array = []
	var hostile := 0
	for s: Ship in ships:
		var ai := s.get_node("AIController") as AIController
		if s.is_in_group("enemies") or not ai.profile.detection_groups.is_empty():
			hostile += 1
		(traders if not ai.route.is_empty() else patrols).append(s)
	_expect(traders.size() == 4 and patrols.size() == 3, "4 traders on the path, 3 patrols (%d, %d)" % [traders.size(), patrols.size()])
	_expect(hostile == 0, "no hostile traffic ships (%d)" % hostile)
	_expect(traders.all(func(s: Ship) -> bool: return s.faction == "independent") \
		and patrols.all(func(s: Ship) -> bool: return s.faction == "axum"),
		"faction: unowned path -> default_faction, checkpoint -> owner")
	var legs := {}
	var last := {}
	for s: Ship in traders:
		legs[s] = 0
		last[s] = (s.get_node("AIController") as AIController).route_index
	var far := 0.0
	var patrol_far := 0.0
	var patrol_r := float((ContentRegistry.get_ai_profile("patrol") as AIProfile).wander_radius)
	var t := 0.0
	while t < live_timeout_sec and legs.values().min() < legs_needed:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		for s: Ship in traders:
			var idx := (s.get_node("AIController") as AIController).route_index
			if idx != last[s]:
				legs[s] += 1
				last[s] = idx
			if s.is_inside_tree():
				far = maxf(far, s.global_position.length())
		for s: Ship in patrols:
			if s.is_inside_tree():   # ShipFactory adds ships deferred
				patrol_far = maxf(patrol_far, s.global_position.distance_to(Vector3(6000, 0, 0)))
	_expect(legs.values().min() >= legs_needed, "every trader flew %d legs of its loop in %.0f s (legs %s)" % [legs_needed, t, legs.values()])
	_expect(far < loop_radius_m * 1.5, "traders stay near the loop (max %.0f m from centre, loop %.0f m)" % [far, loop_radius_m])
	_expect(patrol_far < patrol_r + 600.0, "patrols stay near the checkpoint (max %.0f m)" % patrol_far)
	inst.viewport.queue_free()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[TrafficCheck] %s" % msg)
