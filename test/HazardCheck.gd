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

	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_hazard"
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

	# Mine look (system-sites_hazard.md "Mine: look, blink and sound").
	var phases := {}
	for m: Mine in mines:
		phases[snappedf(m.blink_phase, 0.0001)] = true
	_expect(phases.size() == mines.size(), "mine blink phases differ (%d of %d distinct)" % [phases.size(), mines.size()])
	var thr := Environment.new().glow_hdr_threshold
	var tint: Color = mines[0].look.tint
	var lvl_far := Mine.blink_level(cfg, float(cfg.visible_range_m)) * maxf(tint.r, maxf(tint.g, tint.b))
	var lvl_near := Mine.blink_level(cfg, float(cfg.blink.near_m)) * maxf(tint.r, maxf(tint.g, tint.b))
	_expect(lvl_far < thr and lvl_near > thr, "spot below the glow threshold at visible_range_m (%.2f) and above it at near_m (%.2f), threshold %.1f" % [lvl_far, lvl_near, thr])
	_expect(Mine.period_at(cfg, float(cfg.blink.near_m)) < Mine.period_at(cfg, float(cfg.visible_range_m)), "the blink is faster near (%.1f s vs %.1f s)" % [Mine.period_at(cfg, float(cfg.blink.near_m)), Mine.period_at(cfg, float(cfg.visible_range_m))])
	var clicks := []
	GameEventBus.mine_clicked.connect(func(p: Vector3, _x: Dictionary) -> void: clicks.append(p))
	var in_range: bool = mines[2].flash_event(mines[2].global_position + Vector3(float(cfg.click_range_m) - 10.0, 0, 0))
	var out_range: bool = mines[2].flash_event(mines[2].global_position + Vector3(float(cfg.click_range_m) + 10.0, 0, 0))
	_expect(in_range and not out_range and clicks.size() == 1, "click only inside click_range_m (%d clicks)" % clicks.size())
	var ring: Node3D = mines[2].get_node_or_null("TriggerRing")
	_expect(ring != null and not ring.visible, "trigger ring exists, hidden before the scan")
	PlayerState.visible_sites[String(mines[2].look.site_key)] = true
	mines[2]._tick()
	_expect(ring.visible, "trigger ring shown after the scan")
	PlayerState.visible_sites.erase(String(mines[2].look.site_key))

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
	var wid := "autocannon_shell-small"
	if not m1.is_queued_for_deletion():
		inst.bus.projectile_impact.emit(m1.global_position, wid, 0, m1, Vector3.UP, Vector3.ZERO, 1.0, 0)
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
	var k_near := zone.field.intensity(rad.global_position)
	for _i in 3:
		zone._t = zone.interval_sec
		zone._physics_process(0.016)
	var near_dmg: float = hull0 - rad.hull_hp
	_expect(is_equal_approx(near_dmg, 3.0 * float(rz.dps) * k_near * float(rz.interval_sec)) and rad.shield_hp == sh0, "radiation: hull -%.2f (intensity %.2f), shield kept" % [near_dmg, k_near])
	_expect(out.hull_hp == out.hull_max, "radiation: ship outside the zone untouched")
	# Intensity: 1 at the centre, 0 at and beyond the edge, monotone, damage scales with it, none in the warning band.
	var f: ZoneField = zone.field
	var r := float(rz.radius_m)
	_expect(is_equal_approx(f.intensity(zone.center), 1.0), "intensity 1 at the centre")
	_expect(f.intensity(zone.center + Vector3(r, 0, 0)) == 0.0 and f.intensity(zone.center + Vector3(r * 1.2, 0, 0)) == 0.0, "intensity 0 at and beyond the edge")
	var mono := true
	var prev := 1.0
	for i in range(1, 101):
		var v := f.intensity(zone.center + Vector3(r * float(i) / 100.0, 0, 0))
		mono = mono and v <= prev + 0.0001
		prev = v
	_expect(mono, "intensity falls monotone from the centre to the edge")
	var mid := await _ship(factory, inst, zone.center + Vector3(r * 0.6, 0, 0))
	var warn := await _ship(factory, inst, zone.center + Vector3(r * 1.2, 0, 0))
	var hm: float = mid.hull_hp
	zone._t = zone.interval_sec
	zone._physics_process(0.016)
	_expect(is_equal_approx(hm - mid.hull_hp, float(rz.dps) * f.intensity(mid.global_position) * float(rz.interval_sec)) and hm - mid.hull_hp < near_dmg / 3.0, "damage per tick scales with intensity (%.2f at 0.6 R, %.2f at 0.03 R)" % [hm - mid.hull_hp, near_dmg / 3.0])
	_expect(warn.hull_hp == warn.hull_max and f.in_warning(warn.global_position), "no damage in the warning band")
	var cf := ZoneField.from_dict(zone.announcement())
	_expect(is_equal_approx(cf.intensity(mid.global_position), f.intensity(mid.global_position)), "client field equals the server field")

	# Gas drag: the zone sets the drag on a ship inside; the ship turns it into a force.
	var gz: HazardZone
	for z in inst.get_children():
		if z is HazardZone and z.kind == "drag":
			gz = z
	var gas := await _ship(factory, inst, gz.center + Vector3(10, 0, 0))
	var free := await _ship(factory, inst, gz.center + Vector3(float(gz.radius_m) + 500.0, 0, 0))
	gz._physics_process(0.016)
	_expect(is_equal_approx(gas.ambient_drag, gz.drag_max * gz.field.density(gas.global_position)) and gas.ambient_drag > 0.0 and free.ambient_drag == 0.0, "gas: drag = drag_max x density, inside the cloud only")
	# Gas density: 0 outside, same on server and client, drag scales with it, two ships at one point share it.
	var gf: ZoneField = gz.field
	var gfc := ZoneField.from_dict(gz.announcement())
	var gr := float(gz.radius_m)
	var same := true
	var lo := 1.0
	var hi := 0.0
	for i in 200:
		var q := gz.center + Vector3(sin(float(i) * 2.399) * gr * 0.9, 0, cos(float(i) * 2.399) * gr * float(i) / 220.0)
		same = same and gf.density(q) == gfc.density(q)
		lo = minf(lo, gf.density(q))
		hi = maxf(hi, gf.density(q))
	_expect(gf.density(gz.center + Vector3(gr, 0, 0)) == 0.0 and gf.density(gz.center + Vector3(gr * 1.5, 0, 0)) == 0.0, "gas: density 0 at the edge and outside")
	_expect(same, "gas: server and client give the same density at 200 points")
	_expect(lo < 0.15 and hi > 0.6, "gas: clear pockets and thick patches (density %.2f..%.2f)" % [lo, hi])
	var qa := gz.center
	var qb := gz.center
	for i in 400:   # a thick point and a thin one
		var q := gz.center + Vector3(sin(float(i) * 2.399), 0, cos(float(i) * 2.399)) * gr * float(i) / 450.0
		if gf.density(q) > gf.density(qa):
			qa = q
		if gf.density(q) > 0.02 and (gf.density(qb) < 0.02 or gf.density(q) < gf.density(qb)):
			qb = q
	var s1 := await _ship(factory, inst, qa)
	var s2 := await _ship(factory, inst, qa)
	var s3 := await _ship(factory, inst, qb)
	gz._physics_process(0.016)
	_expect(is_equal_approx(s1.ambient_drag, s2.ambient_drag) and is_equal_approx(s1.ambient_drag, gz.drag_max * gf.density(qa)), "gas: two ships at one point get the same drag (%.3f)" % s1.ambient_drag)
	_expect(is_equal_approx(s3.ambient_drag, gz.drag_max * gf.density(qb)) and not is_equal_approx(s3.ambient_drag, s1.ambient_drag), "gas: drag follows the density (%.3f at another point)" % s3.ambient_drag)

	inst.set_state(LocationInstance.State.ACTIVE)   # the physics space must run for forces
	gas.linear_velocity = Vector3(100, 0, 0)
	free.linear_velocity = Vector3(100, 0, 0)
	gas.ambient_drag = gz.drag_max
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
