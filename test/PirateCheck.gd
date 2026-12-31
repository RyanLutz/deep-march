extends Node

## Pirates first scope (system-sites.md §5.1 pirate_hideout, §10, S6; system-pirates.md). Headless,
## prints [PirateCheck] lines and quits. Checks: pirate_hideout locations exist in some of `systems`
## sampled systems and are rare, are deterministic, have an owner from the pool and a pirate station site
## of that owner; the arrival is never a hideout; raiders spawn at the pirate station, are Rust,
## hostile (enemies group, detect players), loiter near it and engage a player ship in range; an
## owned belt spawns no pirates and an unowned belt does.
## Run wrapped for the physics-only rule:
## Godot --headless --path . res://test/PhysicsMotionCheck.tscn -- --target res://test/PirateCheck.tscn
## Alone: Godot --headless --path . res://test/PirateCheck.tscn

@export var systems: int = 160
@export var max_hideout_share: float = 0.25   # "rare": at most this share of systems has a hideout
@export var loiter_sec: float = 20.0
@export var engage_timeout_sec: float = 15.0

var guarded: Dictionary = {}   # clan id -> generated hideouts with a guard entry
const CLAN_SHIPS := {
	&"maelstrom_syndicate": ["maelstrom_spark", "maelstrom_splice", "maelstrom_overclock"],
	&"rust_warlords": ["rust_scrapper", "rust_pursuer", "rust_war_rig"],
	&"corsair_fleet": ["corsair_skiff", "corsair_cutter", "corsair_sloop"],
}
var _fail: int = 0


func _ready() -> void:
	Session.discovery.set_process(false)
	var hideout := _check_generation()
	var factory := ShipFactory.new()
	add_child(factory)
	_check_belts(factory)
	if hideout != null:
		await _check_raiders(hideout, factory)
	await _check_clan_guards(factory)
	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## Returns a generated hideout whose raider entry was kept (chance), for the spawn checks.
func _check_generation() -> LocationDefinition:
	var seed := StarField.get_galaxy_seed()
	var with_hideout := 0
	var sampled := 0
	var bad: Array = []
	var picked: LocationDefinition = null
	var owners: Dictionary = {}
	var layouts: Dictionary = {}
	for star: SFStarRecord in StarField.get_destinations():
		if sampled >= systems:
			break
		sampled += 1
		var sys := String(star.system_id)
		var gen := SolarSystemGenerator.new()
		var a: Array = gen.generate(sys, seed, SolarSystemGenerator.load_archetype_config())["locations"]
		var b: Array = gen.generate(sys, seed, SolarSystemGenerator.load_archetype_config())["locations"]
		var found := false
		for i in a.size():
			var d: LocationDefinition = a[i]
			if d.kind != &"pirate_hideout":
				continue
			found = true
			if var_to_str(d.sites) != var_to_str(b[i].sites) or var_to_str(d.spawn_tables) != var_to_str(b[i].spawn_tables):
				bad.append("%s not deterministic" % d.id)
			var pool: Array[StringName] = ContentRegistry.get_location_kind(d.kind).owner_pool
			if not d.faction in pool or d.faction != b[i].faction or not SiteGenerator.is_hideout(d) \
					or not FactionData.has_black_market(d.faction):
				bad.append("%s owner '%s'" % [d.id, d.faction])
			owners[d.faction] = true
			# The station of the hideout is built from the owner's kit, or its fixed layout.
			var fixed: Array[StringName] = ContentRegistry.get_faction(String(d.faction)).hideout_stations
			for e: Dictionary in LocationSpawner.tables_of(d):
				if e.get("type") != "station":
					continue
				if not fixed.is_empty():
					if not e.get("station_id", &"") in fixed or e.station_id != LocationSpawner.tables_of(d)[0].station_id:
						bad.append("%s station_id '%s', want one of %s" % [d.id, e.get("station_id", ""), fixed])
					layouts[e.get("station_id", &"")] = true
					continue
				var inst := LocationInstance.create(self, d, LocationDirectory.config())
				for planned: Dictionary in LocationSpawner._plan_stations(inst, e, int(e.station_index)):
					var sdef: StationDefinition = planned["definition"]
					if sdef.faction != d.faction or sdef.modules.any(func(m: Dictionary) -> bool:
							return ContentRegistry.get_station_module(m["module_id"]).faction != d.faction):
						bad.append("%s kit '%s' for owner '%s'" % [d.id, sdef.faction, d.faction])
				inst.viewport.free()
			var st := d.sites.filter(func(s: Dictionary) -> bool: return s.site_id == &"pirate_outpost")
			if st.size() != 1 or st[0].owner != d.faction:
				bad.append("%s pirate station %s" % [d.id, st])
			if d.is_arrival:
				bad.append("%s is the arrival" % d.id)
			if d.spawn_tables.any(func(e: Dictionary) -> bool:
					return e.get("type") == "ships" and e.get("owner") == String(d.faction)):
				guarded[d.faction] = guarded.get(d.faction, []) + [d]
				if d.faction == &"rust_warlords" and picked == null:
					picked = d
		if a.filter(func(d: LocationDefinition) -> bool: return d.is_arrival).size() != 1:
			bad.append("%s arrival count" % sys)
		with_hideout += 1 if found else 0
	_expect(with_hideout > 0 and with_hideout <= int(sampled * max_hideout_share),
		"hideouts in %d of %d systems (rare: at most %d)" % [with_hideout, sampled, int(sampled * max_hideout_share)])
	_expect(bad.is_empty(), "hideouts deterministic, owner from the pool, station in the owner kit, never the arrival (bad %s)" % [bad.slice(0, 5)])
	# Factions list fixed layouts (Corsair 3, Rust 1); the sample need not hit all.
	_expect(layouts.size() >= 2, "more than one fixed hideout layout is picked (%s)" % [layouts.keys()])
	_expect(owners.size() == 3, "all three pool owners found (%s)" % [owners.keys()])
	_expect(picked != null, "a hideout with its raider entry found (%s)" % (picked.id if picked else "none"))
	return picked


## A clan hideout spawns only that clan's ships, all armed, hostile, at its station.
func _check_clan_guards(factory: ShipFactory) -> void:
	for clan: StringName in CLAN_SHIPS:
		var ids: Array = CLAN_SHIPS[clan]
		var seen: Dictionary = {}
		var bad: Array = []
		var real: Array = guarded.get(clan, [])
		_expect(not real.is_empty(), "%s: a generated hideout with guards found" % clan)
		if real.is_empty():
			continue
		# The generated one, then the same one with every entry of the kind (no chance roll):
		# the owner filter must leave this clan's ships only, the rare medium one included.
		var all: LocationDefinition = (real[0] as LocationDefinition).duplicate()
		all.spawn_tables.assign(ContentRegistry.get_location_kind(all.kind).spawn_tables.duplicate(true))
		for def: LocationDefinition in [real[0], all]:
			var inst := _spawn(def, factory)
			var guards := _pirates(inst)
			for _f in 30:   # ShipFactory adds ships deferred
				if guards.all(func(s: Node) -> bool: return s.is_inside_tree()):
					break
				await get_tree().physics_frame
			var home: Vector3 = def.sites.filter(func(s: Dictionary) -> bool: return s.site_id == &"pirate_outpost")[0].position
			var reach := 0.0   # a hollow asteroid layout pushes its guards farther out
			for e: Dictionary in LocationSpawner.tables_of(def):
				if e.get("type") == "ships":
					reach = maxf(reach, float(e.get("radius", 0.0)))
			var all_ships := inst.registry.query(&"ship")
			if all_ships.size() != guards.size():
				bad.append("%s has %d ships, %d guards" % [def.id, all_ships.size(), guards.size()])
			for s: Ship in all_ships:
				seen[s.class_id] = true
				var ai := s.get_node("AIController") as AIController
				if clan == &"corsair_fleet" and s.global_position.distance_to(home) < 440.0:
					bad.append("%s guard %.0f m from the rock centre" % [def.id, s.global_position.distance_to(home)])
				if s.faction != String(clan) or not s.class_id in ids or s.get_hardpoints().is_empty() \
						or not "player" in ai.profile.detection_groups or s.global_position.distance_to(home) > reach + 1.0:
					bad.append("%s %s %s, %d weapons" % [def.id, s.faction, s.class_id, s.get_hardpoints().size()])
			inst.viewport.free()
		_expect(bad.is_empty() and seen.size() == ids.size(),
			"%s hideouts spawn only its own armed ships %s (bad %s)" % [clan, seen.keys(), bad.slice(0, 5)])


func _spawn(def: LocationDefinition, factory: ShipFactory) -> LocationInstance:
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(def.id))
	LocationSpawner.run(inst, LocationSpawner.tables_of(def), rng, factory, 1000, 250)
	return inst


func _pirates(inst: LocationInstance) -> Array:
	return inst.registry.query(&"ship").filter(func(s: Node) -> bool: return s.is_in_group("enemies"))


## §10 S6: the belt pirate entry has owner "none": owned belts spawn no pirates, unowned belts do.
func _check_belts(factory: ShipFactory) -> void:
	var kind: LocationKind = ContentRegistry.get_location_kind(&"belt")
	var def := LocationDefinition.new()
	def.id = &"zz_pirate/belt"
	def.kind = &"belt"
	for e: Dictionary in kind.spawn_tables:
		if e.get("type") == "ships":
			def.spawn_tables.append(e.duplicate(true))
	var unowned := _spawn(def, factory)
	var owned_def := def.duplicate()
	owned_def.id = &"zz_pirate/belt_owned"
	owned_def.faction = &"sol"
	var owned := _spawn(owned_def, factory)
	var n_un := _pirates(unowned).size()
	var n_own := _pirates(owned).size()
	_expect(n_un == 3 and n_own == 0, "unowned belt spawns 3 pirates (%d), owned belt none (%d)" % [n_un, n_own])
	unowned.viewport.free()
	owned.viewport.free()


func _check_raiders(def: LocationDefinition, factory: ShipFactory) -> void:
	var entries: Array = def.spawn_tables.filter(func(e: Dictionary) -> bool:
		return e.get("type") == "ships" and e.get("owner") == String(def.faction))
	var entry: Dictionary = entries[0]
	var count := 0
	for e: Dictionary in entries:
		count += int(e.count)
	var home: Vector3 = def.sites.filter(func(s: Dictionary) -> bool: return s.site_id == &"pirate_outpost")[0].position
	var inst := _spawn(def, factory)
	inst.set_state(LocationInstance.State.ACTIVE)
	var raiders := _pirates(inst)
	for _f in 30:   # ShipFactory adds ships deferred
		if raiders.all(func(s: Node) -> bool: return s.is_inside_tree()):
			break
		await get_tree().physics_frame
	var radius := float(entry.radius)
	var ok_spawn := raiders.all(func(s: Ship) -> bool:
		var ai := s.get_node("AIController") as AIController
		return s.faction == "rust_warlords" and "player" in ai.profile.detection_groups \
			and s.global_position.distance_to(home) <= radius + 1.0)
	_expect(raiders.size() == count and ok_spawn,
		"%d raiders, Rust, hostile (enemies, detect player), within %.0f m of the pirate station at %s" % [raiders.size(), radius, home])
	var wander := float((ContentRegistry.get_ai_profile(String(entry.ai_profile)) as AIProfile).wander_radius)
	var far := 0.0
	var moved := 0.0
	var start := raiders.map(func(s: Ship) -> Vector3: return s.global_position)
	var t := 0.0
	while t < loiter_sec:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		for i in raiders.size():
			far = maxf(far, (raiders[i] as Ship).global_position.distance_to(home))
			moved = maxf(moved, (raiders[i] as Ship).global_position.distance_to(start[i]))
	_expect(moved > 20.0 and far < radius + wander + 300.0,
		"raiders loiter at home for %.0f s (max %.0f m from the station, moved up to %.0f m)" % [loiter_sec, far, moved])
	# A player ship in detection range: a raider pursues or engages it (existing AI).
	var target := factory.spawn_ship("axum-fighter-1", "axum_fighter_scout",
		(raiders[0] as Ship).global_position + Vector3(300, 0, 0), "sol", false, {}, "trader", inst)
	target.add_to_group("player")   # as ShipFactory does for a player ship
	target.collision_layer |= AIController.PLAYER_DETECT_LAYER
	await get_tree().physics_frame
	var engaged := false
	t = 0.0
	while t < engage_timeout_sec and not engaged:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		engaged = raiders.any(func(s: Ship) -> bool:
			var st: int = (s.get_node("AIController") as AIController)._current_state
			return st == AIController.State.PURSUE or st == AIController.State.ENGAGE)
	_expect(engaged, "a raider pursues or engages a player ship in range (%.1f s)" % t)
	inst.viewport.queue_free()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[PirateCheck] %s" % msg)
