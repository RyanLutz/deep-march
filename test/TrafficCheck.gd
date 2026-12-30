extends Node

## Traffic types, routes and stops (system-sites_traffic.md). Headless, prints [TrafficCheck] lines and quits.
## Checks: traffic sites only in populated systems, entries and spawns deterministic, counts follow
## ships_curve on local population, trade and industry need a station, a checkpoint with no owner
## spawns nothing, the ship budget stops the spawn, no hostile traffic, each type flies its route
## (trade: station and entry nodes, industry: station and resource edge, military: loop) and stops
## at each node for its dwell, ships stay near their route, a destroyed trader drops cargo flotsam
## (not a patrol, not a ship lost past the boundary).
## Run wrapped for the physics-only rule:
## Godot --headless --path . res://test/PhysicsMotionCheck.tscn -- --target res://test/TrafficCheck.tscn --max-sec 400
## Alone: Godot --headless --path . res://test/TrafficCheck.tscn

@export var systems: int = 40
@export var populated_systems: int = 6
@export var populated_search: int = 5000
@export var station_gap_m: float = 900.0     # test-only: stations at +-gap on X
@export var entry_ring_m: float = 1200.0     # test-only entry ring
@export var patrol_radius_m: float = 800.0   # test-only patrol loop
@export var test_dwell_sec: float = 2.0      # test-only stop time (all types)
@export var legs_needed: int = 2
@export var route_margin_m: float = 700.0
@export var live_timeout_sec: float = 300.0

const CHECKPOINT := Vector3(0, 0, -2500)
const CLUSTER := Vector3(0, 0, 2500)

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
	var types := {}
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
				for e: Dictionary in t:
					types[e.traffic_type] = int(types.get(e.traffic_type, 0)) + 1
			else:
				unpop_traffic += t.size() + d.sites.filter(func(s: Dictionary) -> bool:
					return (ContentRegistry.sites[String(s.site_id)] as SiteDefinition).category == "traffic").size()
			if var_to_str(t) != var_to_str(LocationSpawner.traffic_of(b[i])):
				nondet.append(d.id)
	_expect(pop_found > 0 and pop_traffic > 0, "populated systems have traffic entries (%d in %d populated systems, %s)" % [pop_traffic, pop_found, types])
	_expect(types.has("trade") and types.has("military") and types.has("industry"), "all three types generated")
	_expect(unpop_traffic == 0, "unpopulated systems have no traffic sites or entries (%d)" % unpop_traffic)
	_expect(nondet.is_empty(), "traffic entries deterministic (bad %s)" % [nondet.slice(0, 5)])


## Test location: two outposts, a small asteroid cluster, a trade lane, a mining lane and a checkpoint.
func _test_def(id: StringName, pop: float, checkpoint_owner: StringName, stations := true, lanes := ["traffic_path", "mining_lane", "patrol_checkpoint"]) -> LocationDefinition:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = id
	def.faction = &""
	def.spawn_tables.clear()
	def.local_population = pop
	def.entry_points = SolarSystemGenerator.make_entry_points(entry_ring_m)
	var sites: Array[Dictionary] = []
	if stations:
		for x in [-station_gap_m, station_gap_m]:
			sites.append({"site_id": &"outpost", "position": Vector3(x, 0, 0), "heading_deg": 0.0, "owner": &"axum"})
	sites.append({"site_id": &"asteroid_field", "position": CLUSTER, "heading_deg": 0.0, "owner": &"",
			"params": {"field": {"radius": 1200.0, "density": 0.5}}})
	for l: String in lanes:
		match l:
			"traffic_path", "mining_lane":
				sites.append({"site_id": StringName(l), "position": Vector3(4000, 0, 0), "heading_deg": 0.0, "owner": &""})
			"patrol_checkpoint":
				sites.append({"site_id": &"patrol_checkpoint", "position": CHECKPOINT, "heading_deg": 0.0,
					"owner": checkpoint_owner, "params": {"footprint_m": patrol_radius_m}})
	def.sites.assign(sites)
	return def


func _spawn(def: LocationDefinition, factory: ShipFactory, max_ships: int) -> LocationInstance:
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(def.id))
	LocationSpawner.run(inst, LocationSpawner.tables_of(def), rng, factory, 1000, max_ships)
	return inst


func _traffic_ships(inst: LocationInstance) -> Array:
	return inst.registry.query(&"ship").filter(func(s: Node) -> bool: return s.has_meta(&"traffic_type"))


func _check_counts(factory: ShipFactory) -> void:
	var curve: Curve = (ContentRegistry.sites["traffic_path"] as SiteDefinition).params["ships_curve"]
	var ok := true
	for p in [0.0, 0.5, 1.0]:
		var t := LocationSpawner.traffic_of(_test_def(&"zz_traffic/c", p, &"axum"))
		ok = ok and t.size() == 3 and is_equal_approx(float(t[0].count), curve.sample(p))
	_expect(ok, "three entries; trade count = ships_curve(local population) at 0, 0.5, 1")
	_expect(LocationSpawner.traffic_of(_test_def(&"zz_traffic/c", 1.0, &"")).size() == 2,
		"checkpoint with no owner spawns no patrol")
	var bare := LocationSpawner.traffic_of(_test_def(&"zz_traffic/c", 1.0, &"axum", false))
	_expect(bare.size() == 1 and bare[0].traffic_type == "military", "no station: no trade or industry traffic (%d entries)" % bare.size())
	var lo := _spawn(_test_def(&"zz_traffic/lo", 0.0, &"", true, ["traffic_path"]), factory, 250)
	var hi := _spawn(_test_def(&"zz_traffic/hi", 1.0, &"", true, ["traffic_path"]), factory, 250)
	var n_lo := _traffic_ships(lo).size()
	var n_hi := _traffic_ships(hi).size()
	_expect(n_lo == roundi(curve.sample(0.0)) and n_hi == roundi(curve.sample(1.0)),
		"spawned ships follow the curve: pop 0 -> %d, pop 1 -> %d" % [n_lo, n_hi])
	var again := _spawn(_test_def(&"zz_traffic/hi", 1.0, &"", true, ["traffic_path"]), factory, 250)
	_expect(_positions(hi) == _positions(again), "spawn positions deterministic")
	var cap := _spawn(_test_def(&"zz_traffic/cap", 1.0, &"axum"), factory, 2)
	_expect(_traffic_ships(cap).size() == 2, "max_active_ships stops the spawn")
	for inst in [lo, hi, again, cap]:
		inst.viewport.free()


func _positions(inst: LocationInstance) -> Array:
	return _traffic_ships(inst).map(func(s: Node3D) -> String: return str(s.position.snapped(Vector3.ONE * 0.01)))


## Distance from p to the closed polyline of route nodes.
func _route_dist(p: Vector3, route: Array) -> float:
	var best := INF
	for i in route.size():
		var a: Vector3 = route[i]
		var b: Vector3 = route[(i + 1) % route.size()]
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)))
	return best


func _check_live(factory: ShipFactory) -> void:
	for t: TrafficType in ContentRegistry.traffic_types.values():
		t.station_dwell_sec = test_dwell_sec
		t.node_dwell_sec = test_dwell_sec
	var def := _test_def(&"zz_traffic/live", 1.0, &"axum")
	var inst := _spawn(def, factory, 250)
	inst.set_state(LocationInstance.State.ACTIVE)
	await get_tree().physics_frame
	var ships := _traffic_ships(inst)
	var by_type := {}
	var hostile := 0
	for s: Ship in ships:
		var ai := s.get_node("AIController") as AIController
		if s.is_in_group("enemies") or not ai.profile.detection_groups.is_empty():
			hostile += 1
		var t := String(s.get_meta(&"traffic_type"))
		by_type[t] = by_type.get(t, []) + [s]
	_expect(by_type.get("trade", []).size() == 14 and by_type.get("industry", []).size() == 8 and by_type.get("military", []).size() == 4,
		"14 trade, 8 industry, 4 military ships (%s)" % [by_type.keys().map(func(k: String) -> String: return "%s %d" % [k, by_type[k].size()])])
	_expect(hostile == 0, "no hostile traffic ships (%d)" % hostile)
	var st_a := Vector3(-station_gap_m, 0, 0)
	var st_b := Vector3(station_gap_m, 0, 0)
	var near := func(r: Array, p: Vector3, d: float) -> bool: return r.any(func(v: Vector3) -> bool: return v.distance_to(p) < d)
	var ok_routes := true
	for s: Ship in by_type.get("trade", []):
		var r: Array = (s.get_node("AIController") as AIController).route
		ok_routes = ok_routes and r.size() == 2 and (near.call(r, st_a, 1.0) or near.call(r, st_b, 1.0))
	for s: Ship in by_type.get("industry", []):
		var r: Array = (s.get_node("AIController") as AIController).route
		ok_routes = ok_routes and r.size() == 2 and near.call(r, CLUSTER, 1500.0) and (near.call(r, st_a, 1.0) or near.call(r, st_b, 1.0))
	for s: Ship in by_type.get("military", []):
		var r: Array = (s.get_node("AIController") as AIController).route
		ok_routes = ok_routes and r.size() == 4 and r.all(func(v: Vector3) -> bool: return absf(v.distance_to(CHECKPOINT) - patrol_radius_m) < 1.0)
	var trade_edge: bool = by_type.get("trade", []).any(func(s: Ship) -> bool:
		return def.entry_points.any(func(e: Dictionary) -> bool:
			return near.call((s.get_node("AIController") as AIController).route, e.position, 1.0)))
	_expect(ok_routes and trade_edge, "routes: trade station/entry nodes, industry station to cluster edge, military loop on the checkpoint")
	_expect(ships.all(func(s: Ship) -> bool: return s.faction == ("axum" if s.get_meta(&"traffic_type") == "military" else "independent")),
		"faction: unowned lanes -> default_faction, checkpoint -> owner")

	var legs := {}
	var last := {}
	var stop_t := {}
	var short_stop := 0
	var stops := 0
	var off := 0.0
	for s: Ship in ships:
		legs[s] = 0
		last[s] = (s.get_node("AIController") as AIController).route_index
		stop_t[s] = 0.0
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	while t < live_timeout_sec and legs.values().min() < legs_needed:
		await get_tree().physics_frame
		t += dt
		for s: Ship in ships:
			var ai := s.get_node("AIController") as AIController
			if ai._dwell_left >= 0.0:
				stop_t[s] += dt
			if ai.route_index != last[s]:
				stops += 1
				if stop_t[s] < test_dwell_sec * 0.9:
					short_stop += 1
				stop_t[s] = 0.0
				legs[s] += 1
				last[s] = ai.route_index
			off = maxf(off, _route_dist(s.position * Vector3(1, 0, 1), ai.route))
	for s: Ship in ships:
		if legs[s] < legs_needed:
			var ai := s.get_node("AIController") as AIController
			print("[TrafficCheck] slow: %s %s legs %d speed %.0f at %s next %s of %s" % [s.get_meta(&"traffic_type", ""), (s as Ship).display_name if "display_name" in s else s.name, legs[s], s.linear_velocity.length(), s.position.round(), ai.route[ai.route_index].round(), ai.route.size()])
	_expect(legs.values().min() >= legs_needed, "every traffic ship flew %d legs in %.0f s (legs %s)" % [legs_needed, t, legs.values()])
	_expect(stops > 0 and short_stop == 0, "every node reached was a stop of the dwell time (%d stops, %d short)" % [stops, short_stop])
	_expect(off < route_margin_m, "ships stay near their route (max %.0f m off)" % off)

	# Cargo drop (instance bus ship_destroyed): a trader drops one cargo_drop body; a patrol and a lost trader do not.
	var trader: Ship = by_type["trade"][0]
	var lost: Ship = by_type["trade"][1]
	var patrol: Ship = by_type["military"][0]
	lost.set_meta(&"death_cause", "lost")
	var died_at := trader.position   # the ship flies on after the signal
	for s: Ship in [trader, lost, patrol]:
		inst.bus.ship_destroyed.emit(s, s.position, s.faction, "")
	inst.bus.ship_destroyed.emit(trader, trader.position, trader.faction, "")   # twice: still one drop
	await get_tree().physics_frame
	await get_tree().physics_frame
	var drops := inst.registry.query(&"asteroid").filter(func(a: Node) -> bool:
		return a is SiteBody and String((a as SiteBody).look.get("flotsam_id", "")) == "cargo_drop")
	_expect(drops.size() == 1 and (drops[0] as Node3D).position.distance_to(Vector3(died_at.x, 0.0, died_at.z)) < 5.0 \
		and not ((drops[0] as SiteBody).look.get("loot", {}) as Dictionary).is_empty(),
		"destroyed trader drops one cargo flotsam with loot where it died (%d drops)" % drops.size())
	inst.viewport.queue_free()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[TrafficCheck] %s" % msg)
