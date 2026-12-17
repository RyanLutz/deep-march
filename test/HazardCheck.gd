extends Node

## Hazards (system-sites_hazard.md, Build 4). Headless, prints [HazardCheck] lines and a RESULT line.
## Checks: registry; site table entries; mine trigger, blast damage through the DamageResolver (shield
## first, only ships in the blast radius), early detonation by a shot, refill by tick catch-up,
## radiation hull damage over time (shields bypassed, AI ships too), gas drag on a ship.
## Godot --headless --path . res://test/HazardCheck.tscn

var _fail: int = 0
var _t: float = 0.0
var _damaged: Array = []


func _ready() -> void:
	var store := SiteStateStore.new()
	add_child(store)
	store.clock = func() -> float: return _t
	var tick := ContentRegistry.get_economy_config().tick_sec

	for id in ["minefield", "radiation_zone", "gas_cloud"]:
		_expect(ContentRegistry.sites.has(id) and (ContentRegistry.sites[id] as SiteDefinition).category == "hazard", "site %s is a hazard" % id)
	_table_has("pirate_hideout", "minefield")
	_table_has("deep_space", "minefield")
	_table_has("belt", "minefield")
	_table_has("deep_space", "radiation_zone")
	_table_has("spatial_rift", "radiation_zone")
	_table_has("planet_orbit", "gas_cloud")
	for k in ["deep_space", "belt", "planet_orbit", "spatial_rift"]:
		for w: SiteWeight in ContentRegistry.get_location_kind(k).site_table:
			if ContentRegistry.sites[String(w.site_id)].category == "hazard" and k != "pirate_hideout":
				_expect(w.own_stream and w.base_count <= 1.0, "%s: %s is own stream, small count" % [k, w.site_id])

	var def := (LocationDirectory.get_definition(&"sol_start/planet_2") as LocationDefinition).duplicate()
	def.id = &"sol_start/zz_hazard"
	def.sites.assign([
		{"site_id": &"minefield", "position": Vector3(50000, 0, 0), "heading_deg": 0.0, "owner": &""},
		{"site_id": &"radiation_zone", "position": Vector3(-50000, 0, 0), "heading_deg": 0.0, "owner": &""},
		{"site_id": &"gas_cloud", "position": Vector3(0, 0, 50000), "heading_deg": 0.0, "owner": &""},
	])
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	await get_tree().process_frame
	inst.bus.ship_damaged.connect(func(v: Node, _a: Node, amt: float) -> void: _damaged.append([v, amt]))
	var tables := LocationSpawner.tables_of(def)
	LocationSpawner.run(inst, tables, RandomNumberGenerator.new(), null, 1000, 0)
	var factory := ShipFactory.new()
	add_child(factory)
	var mines := inst.registry.query(&"asteroid").filter(func(n: Node) -> bool: return n is Mine)
	var sd: SiteDefinition = ContentRegistry.sites[&"minefield"]
	var cfg: Dictionary = sd.params.entity.mine
	_expect(mines.size() == int(sd.params.entity.count), "%d mines spawned" % mines.size())
	_expect(bool(mines[0].look.get("hidden_until_scanned")), "mines are hidden until scanned")

	var near := await _ship(factory, inst, mines[0].global_position + Vector3(float(cfg.trigger_radius_m) * 0.5, 0, 0))
	var far := await _ship(factory, inst, mines[0].global_position + Vector3(float(cfg.blast_radius_m) + 400.0, 0, 0))
	var far_before: float = far.shield_hp + far.hull_hp
	var far_mines := mines.filter(func(m: Node) -> bool: return m != mines[0] and m.global_position.distance_to(far.global_position) < float(cfg.trigger_radius_m))
	var shield0: float = near.shield_hp
	# Trigger: a ship far from every mine sets nothing off; one inside the radius does.
	var safe := await _ship(factory, inst, Vector3(0, 0, 0))
	for m: Mine in mines:
		m._physics_process(0.016)
	_expect(mines[0].is_queued_for_deletion(), "ship inside the trigger radius sets the mine off")
	_expect(is_equal_approx(near.shield_hp, shield0 - float(cfg.damage)) and near.hull_hp > 0.0, "blast damage went to the shield first (%.0f)" % near.shield_hp)
	_expect(_damaged.any(func(d: Array) -> bool: return d[0] == near), "ship_damaged emitted by the resolver")
	_expect(is_equal_approx(far.shield_hp + far.hull_hp, far_before) or not far_mines.is_empty(), "ship outside the blast radius took nothing")
	_expect(is_equal_approx(safe.shield_hp, safe.shield_max), "distant ship untouched")

	# Shot: projectile_impact on a mine detonates it.
	var m1: Mine = mines[1]
	var wid := "autocannon-small"
	if not m1.is_queued_for_deletion():
		inst.bus.projectile_impact.emit(m1.global_position, wid, 0, m1)
	_expect(m1.is_queued_for_deletion(), "a shot sets a mine off early")

	# Refill by tick catch-up.
	var gone := mines.filter(func(m: Node) -> bool: return m.is_queued_for_deletion()).size()
	await get_tree().process_frame
	_t = tick * 10
	var repop := LocationSpawner.catch_up_sites(tables, def, store)
	store.watch(inst.bus, LocationSpawner.site_counts.bind(inst.registry, repop))
	inst.bus.location_last_player_left.emit(def.id)
	var row := SiteStateStore.key(def.id, "site", 0)
	var live := int(store.to_dict().get(row, {}).get("count", -1))
	_expect(live == mines.size() - gone, "leave: %d mines stored (%d gone)" % [live, gone])
	_t = tick * 11
	var n1 := _mine_count(LocationSpawner.catch_up_sites(LocationSpawner.tables_of(def), def, store))
	_expect(n1 == mini(mines.size(), live + int(cfg.get("refill_check", 1))), "1 tick: +1 mine (%d)" % n1)
	_t = tick * 5000
	_expect(_mine_count(LocationSpawner.catch_up_sites(LocationSpawner.tables_of(def), def, store)) == mines.size(), "many ticks: field full again")

	# Radiation: hull damage over time, shields bypassed, AI ship too.
	var zone: HazardZone
	for z in inst.get_children():
		if z is HazardZone and z.kind == "radiation":
			zone = z
	var rz: Dictionary = (ContentRegistry.sites[&"radiation_zone"].params.zone as Dictionary)
	var rad := await _ship(factory, inst, zone.center + Vector3(100, 0, 0))
	var out := await _ship(factory, inst, zone.center + Vector3(float(rz.radius_m) + 500.0, 0, 0))
	_expect(rad.get_node_or_null("AIController") != null, "radiation test ship is an AI ship")
	var hull0: float = rad.hull_hp
	var sh0: float = rad.shield_hp
	for _i in 3:
		zone._t = zone.interval_sec
		zone._physics_process(0.016)
	_expect(is_equal_approx(rad.hull_hp, hull0 - 3.0 * float(rz.dps) * float(rz.interval_sec)) and rad.shield_hp == sh0, "radiation: hull -%.0f, shield kept" % (hull0 - rad.hull_hp))
	_expect(out.hull_hp == out.hull_max, "radiation: ship outside the zone untouched")

	# Gas drag: the zone sets the drag on a ship inside; the ship turns it into a force.
	var gz: HazardZone
	for z in inst.get_children():
		if z is HazardZone and z.kind == "drag":
			gz = z
	var gas := await _ship(factory, inst, gz.center + Vector3(10, 0, 0))
	var free := await _ship(factory, inst, gz.center + Vector3(float(gz.radius_m) + 500.0, 0, 0))
	gz._physics_process(0.016)
	_expect(is_equal_approx(gas.ambient_drag, gz.drag) and free.ambient_drag == 0.0, "gas: drag set inside the cloud only")
	inst.set_state(LocationInstance.State.ACTIVE)   # the physics space must run for forces
	gas.linear_velocity = Vector3(100, 0, 0)
	free.linear_velocity = Vector3(100, 0, 0)
	gas.ambient_drag = gz.drag
	gas._apply_ambient_drag()
	_expect(gas.ambient_drag == 0.0, "ship consumes the drag each tick")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_expect(gas.linear_velocity.x < free.linear_velocity.x - 0.1 and gas.linear_velocity.y == 0.0, "gas: ship slowed by a force (%.2f vs %.2f)" % [gas.linear_velocity.x, free.linear_velocity.x])

	print("[HazardCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _ship(factory: ShipFactory, parent: Node, at: Vector3) -> Ship:
	var s := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", at, "independent", false, {}, "default", parent)
	s.set_physics_process(false)
	if not s.is_inside_tree():
		await s.tree_entered
	s.global_position = at
	return s


func _mine_count(entries: Array) -> int:
	return (entries[0].objects as Array).size() if not entries.is_empty() else 0


func _table_has(kind: String, site: String) -> void:
	var k: LocationKind = ContentRegistry.get_location_kind(StringName(kind))
	_expect(k != null and k.site_table.any(func(w: SiteWeight) -> bool: return w.site_id == StringName(site)), "%s site table has %s" % [kind, site])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[HazardCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
