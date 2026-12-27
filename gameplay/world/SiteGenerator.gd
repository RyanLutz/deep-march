class_name SiteGenerator
extends RefCounted

## Site generation (system-sites.md §5): fills LocationDefinition.sites of generated locations.
## Data only, places no scenes. Each location has its own RNG stream (rule 7), so the other
## generation does not change and a location always has the same sites.

static var _config: SitesConfig = null
static var _orch: Dictionary = {}
static var _noise: FastNoiseLite = null
static var _start_cache: Dictionary = {}   # "<seed>/<difficulty>" -> system id


## Stable key of site `index` of a location (system-sites.md §6): "<location id>@<index>".
static func site_key(location_id: StringName, index: int) -> String:
	return "%s@%d" % [location_id, index]


static func config() -> SitesConfig:
	if _config == null:
		var w := ResourceLoader.load("res://data/world_config.tres") as WorldConfig
		_config = w.sites
		_orch = w.orchestrator
		_apply_start_args(OS.get_cmdline_user_args())
	return _config


## True when `--start` named an authored system: its test_only systems list every location as known.
static var manual_start := false


## Command line (system-start_systems.md, Start override): `--start <system id>` [`--start-location <id>`]
## starts the new game in that authored system. Default location: the hub location, else the arrival.
static func _apply_start_args(args: PackedStringArray) -> void:
	var i := args.find("--start")
	if i < 0 or i + 1 >= args.size():
		return
	var sys := args[i + 1]
	if not ContentRegistry.systems.has(sys):
		push_error("[SiteGenerator] --start: unknown system '%s'" % sys)
		return
	_orch["start_mode"] = "authored"
	_orch["starting_system_id"] = sys
	var j := args.find("--start-location")
	_orch["start_location_id"] = args[j + 1] if j >= 0 and j + 1 < args.size() else ""   # "": hub_location, once StarField is ready
	manual_start = true


## `--start-location` (manual_start only; the world_config copy of the orchestrator is a separate dictionary).
static func override_location() -> StringName:
	return StringName(_orch.get("start_location_id", "")) if manual_start else &""


## The location holding `hub_station`, else "" (the arrival is used).
static func hub_location(sys: String) -> String:
	for d: LocationDefinition in LocationDirectory.get_system(StringName(sys)):
		for s in d.sites:
			if String((s as Dictionary).get("site_id", "")) == "hub_station":
				return String(d.id)
	return ""


## Fills `sites` of each location. `manifest` is the system manifest (planets, belts).
static func generate(locations: Array[LocationDefinition], manifest: Dictionary,
		system_id: String, galaxy_seed: int) -> void:
	var cfg := config()
	var stats := system_stats(manifest, system_id, galaxy_seed)
	var owner := system_owner(manifest, system_id, galaxy_seed) if stats.populated else &""
	for loc in locations:
		PerformanceMonitor.begin("Sites.generate")
		loc.sites = _generate_location(loc, manifest, stats, galaxy_seed, cfg, owner)
		PerformanceMonitor.end("Sites.generate")
	if is_searched_start(system_id, galaxy_seed):
		_ensure_start_hub(locations, galaxy_seed, cfg)
		_ensure_start_field(locations, galaxy_seed, cfg)


## Owner of a populated system (§5 Owner): the first `faction` of a station entry in the system
## data (authored systems), else one faction of data/factions that is not in hostile_owners, picked
## by `hash(galaxy_seed + system_id + "/owner")` from the ids sorted by name.
static func system_owner(manifest: Dictionary, system_id: String, galaxy_seed: int) -> StringName:
	for p: Dictionary in manifest.get("planets", []):
		for st: Dictionary in p.get("stations", []):
			if String(st.get("faction", "")) != "":
				return StringName(st["faction"])
	var hostile := config().hostile_owners
	var ids: Array = ContentRegistry.get_all_ids("factions").filter(
		func(f: String) -> bool: return not StringName(f) in hostile)
	if ids.is_empty():
		return &""
	ids.sort()
	return StringName(ids[posmod(hash(str(galaxy_seed) + system_id + "/owner"), ids.size())])


## Fixed owner of a generated location of `kind`, "" when the kind has none. A pool is picked by
## its own hash, so no generation stream moves (system-pirates.md).
static func kind_owner(kind: LocationKind, location_id: StringName, galaxy_seed: int) -> StringName:
	if kind.owner_pool.is_empty():
		return kind.owner
	# Array hash: a String hash mod 4 is only the sum of its characters.
	return kind.owner_pool[posmod(hash([galaxy_seed, String(location_id), "/kind_owner"]), kind.owner_pool.size())]


## A location of a hostile owner, or of a kind with an owner pool: never the arrival or a start.
static func is_hideout(def: LocationDefinition) -> bool:
	var k: LocationKind = ContentRegistry.get_location_kind(def.kind)
	return def.faction in config().hostile_owners or (k != null and not k.owner_pool.is_empty())


## Rule 10: flags one location as the system's arrival, picked on its own stream from the
## locations whose owner is not in SitesConfig.hostile_owners. An already flagged location
## (authored) keeps the flag and no other is picked. deep_space has no owner (rule 11).
static func pick_arrival(locations: Array, system_id: String, galaxy_seed: int) -> void:
	if locations.any(func(d: LocationDefinition) -> bool: return d.is_arrival):
		return
	# Gate locations (S9) and exploration kinds (S10a) are never the arrival, so the system
	# keeps the arrival it had.
	var safe := locations.filter(func(d: LocationDefinition) -> bool:
		var k: LocationKind = ContentRegistry.get_location_kind(d.kind)
		return not is_hideout(d) and (k == null or (k.galaxy_pass == "none" and not k.exploration)))
	if safe.is_empty():
		push_warning("SiteGenerator: no arrival candidate in %s" % system_id)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + system_id + "/arrival")
	(safe[rng.randi_range(0, safe.size() - 1)] as LocationDefinition).is_arrival = true


## Richness 0-1 of a location (system-sites_natural.md §4). Placeholder: the kind's factor x the
## system's belt_density over SitesConfig.richness_belt_density_ref. No belts: 0.
static func richness(loc: LocationDefinition, stats: Dictionary) -> float:
	var kind: LocationKind = ContentRegistry.get_location_kind(loc.kind)
	var factor := kind.richness_factor if kind != null else 1.0
	return clampf(factor * float(stats.get("belt_density", 0.0)) / config().richness_belt_density_ref, 0.0, 1.0)


## True when a planet or moon of the system is of type `strange_planet` (system-asteroids.md: strange
## systems have strange asteroids). Read from the system manifest, so generated and authored systems agree.
static func has_strange_planet(system_id: String) -> bool:
	for p: Dictionary in LocationDirectory.bodies_of(StringName(system_id)).get("planets", []):
		if String(p.get("planet_type", "")) == "strange_planet":
			return true
		for m: Dictionary in p.get("moons", []):
			if String(m.get("planet_type", "")) == "strange_planet":
				return true
	return false


## System stats of §5 step 2.
static func system_stats(manifest: Dictionary, system_id: String, galaxy_seed: int) -> Dictionary:
	var density := 0.0
	var belts: Array = manifest.get("belts", [])
	for b: Dictionary in belts:
		density += float(b.get("density_multiplier", 1.0))
	var rec: SFStarRecord = StarField.record_for(StringName(system_id))
	var star_type := String(rec.star_type) if rec != null else ""
	return {
		"star_type": star_type,
		"belt_density": density / belts.size() if not belts.is_empty() else 0.0,
		"nebula_strength": nebula_strength(system_id),
		"population_density": population_density(system_id, galaxy_seed),
		"lawlessness": lawlessness(system_id),
		"populated": is_populated(system_id, galaxy_seed, star_type),
	}


## 0-1 from the galaxy position (§7): density_at the system's catalog position.
static func population_density(system_id: String, galaxy_seed: int) -> float:
	var rec: SFStarRecord = StarField.record_for(StringName(system_id))
	return density_at(rec.galaxy_position if rec != null else Vector3.ZERO, galaxy_seed)


## Population density map (§7, S8): Voronoi bands. e = cellular distance2 - distance1 (0 on a
## cell edge); dense on the edges, thin inside the cells.
static func density_at(galaxy_pos: Vector3, galaxy_seed: int) -> float:
	var cfg := config()
	if _noise == null or _noise.seed != galaxy_seed:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		_noise.frequency = cfg.density_noise_frequency
		_noise.seed = galaxy_seed
	var e := _noise.get_noise_3d(galaxy_pos.x, galaxy_pos.y, galaxy_pos.z) + 1.0
	return lerpf(cfg.density_min, cfg.density_max, 1.0 - smoothstep(0.0, cfg.density_band_width, e))


## 0-1 security inverse (§4.2). Not defined yet (§12 point 14): 0.
static func lawlessness(_system_id: String) -> float:
	return 0.0


## Not in the catalog yet: 0.
static func nebula_strength(_system_id: String) -> float:
	return 0.0


## §7: populated when the system hash is below the populated chance. One hash gives the roll
## (low 16 bits) and f (next 16 bits).
## Rule 9: the start system is always populated; so is a common jump gate system (S9).
static func is_populated(system_id: String, galaxy_seed: int, star_type: String) -> bool:
	if StringName(system_id) in start_systems(galaxy_seed) \
			or String(system_id) == String(_orch.get("starting_system_id", "")):   # the authored test system stays populated
		return true
	var authored: SystemData = ContentRegistry.systems.get(system_id)   # 9b: an authored system may set it
	if authored != null and authored.populated:
		return true
	# Common jump gate systems are populated by force (system-sites_gate.md §3).
	if GateNetwork.has_gate(StringName(system_id), "jump_gate", galaxy_seed):
		return true
	var rc := _roll_chance(system_id, galaxy_seed, star_type, population_density(system_id, galaxy_seed))
	return rc.x < rc.y


## §7 (roll, chance) of a system.
static func _roll_chance(system_id: String, galaxy_seed: int, star_type: String, density: float) -> Vector2:
	var cfg := config()
	var h := hash(str(galaxy_seed) + system_id + "/populated")
	var f := float((h >> 16) & 0xffff) / 65536.0
	return Vector2(float(h & 0xffff) / 65536.0, lerpf(cfg.populated_chance_min, cfg.populated_chance_max, f) \
		* float(cfg.star_population_curve.get(star_type, 1.0)) * density)


## Start systems of the active mode (system-start_systems.md): "search" gives `count` (default
## SitesConfig.start_count) systems from the start search, spaced at least start_min_spacing apart
## (cached per seed, difficulty and count); else the authored starting_system_id alone.
static func start_systems(galaxy_seed: int, count: int = -1) -> Array[StringName]:
	var cfg := config()
	if String(_orch.get("start_mode", "authored")) != "search":
		return [StringName(_orch.get("starting_system_id", "sol_start"))]
	var n := count if count > 0 else cfg.start_count
	var difficulty := float(_orch.get("start_difficulty", 0.0))
	var key := "%d/%s/%d" % [galaxy_seed, difficulty, n]
	if not _start_cache.has(key):
		_start_cache[key] = _search(galaxy_seed, difficulty, n, cfg.start_min_spacing)
	return _start_cache[key]


## The first start system: the single player's start.
static func start_system(galaxy_seed: int) -> StringName:
	var all := start_systems(galaxy_seed)
	return all[0] if not all.is_empty() else &""


## Server: the first start with fewer than start_crowded_limit players; all crowded: the least
## crowded (first on a tie). `players` maps system id to player count.
static func assign_start(galaxy_seed: int, players: Dictionary) -> StringName:
	var all := start_systems(galaxy_seed)
	var limit := config().start_crowded_limit
	var best: StringName = &""
	for id in all:
		var n := int(players.get(id, 0))
		if n < limit:
			return id
		if best == &"" or n < int(players.get(best, 0)):
			best = id
	return best


## Role of the first large station of a search start system's hub location (`start_station_role`
## of world_config), else "": the player starts at a market and repair (stations §13.7).
static func start_hub_role(def: LocationDefinition) -> StringName:
	var gs := StarField.get_galaxy_seed()
	if def == null or not is_searched_start(String(def.system_id), gs) or start_location(def.system_id) != def.id:
		return &""
	return StringName(_orch.get("start_station_role", ""))


## Test hook: switch the start mode ("authored" or "search") and drop the cached search.
static func set_start_mode(mode: String) -> void:
	config()
	_orch["start_mode"] = mode
	_start_cache.clear()


static func is_searched_start(system_id: String, galaxy_seed: int) -> bool:
	config()
	return String(_orch.get("start_mode", "authored")) == "search" \
		and StringName(system_id) in start_systems(galaxy_seed)


## Start search (§8): candidates are the systems the §7 roll populates; score by chance
## (difficulty 0 = high, 1 = low) plus a seeded tie-break; in score order the first with
## start_reach_min..max reachable systems wins. Reads catalog data and hashes only.
static func find_start(galaxy_seed: int, difficulty: float) -> StringName:
	var r := _search(galaxy_seed, difficulty, 1, 0.0)
	return r[0] if not r.is_empty() else &""


## Up to `count` starts in score order, each with a valid reach and at least `spacing` galaxy
## units from the ones already picked. The first falls back to the best candidate.
static func _search(galaxy_seed: int, difficulty: float, count: int, spacing: float) -> Array[StringName]:
	var cfg := config()
	var top := cfg.populated_chance_max * cfg.density_max
	var curve_max := 0.0
	for v in cfg.star_population_curve.values():
		curve_max = maxf(curve_max, float(v))
	top *= curve_max if curve_max > 0.0 else 1.0
	var cat: Array[SFStarRecord] = StarField.get_destinations()
	var cands: Array = []   # [score, index]
	for i in cat.size():
		var star := cat[i]
		var id := String(star.system_id)
		var rc := _roll_chance(id, galaxy_seed, String(star.star_type), density_at(star.galaxy_position, galaxy_seed))
		if rc.x >= rc.y:
			continue
		var c := rc.y / top
		var j := float(hash(str(galaxy_seed) + id + "/start") & 0xffff) / 65536.0
		cands.append([lerpf(c, 1.0 - c, difficulty) + cfg.start_score_jitter * j, i])
	var out: Array[StringName] = []
	if cands.is_empty():
		return out
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var picked: Array[Vector3] = []
	var s2 := spacing * spacing
	for cand: Array in cands:
		if out.size() >= count:
			break
		var star := cat[cand[1]]
		if picked.any(func(p: Vector3) -> bool: return p.distance_squared_to(star.galaxy_position) < s2):
			continue   # cheap test first; reach_count scans the catalog
		var n := reach_count(star)
		if n >= cfg.start_reach_min and n <= cfg.start_reach_max:
			out.append(star.system_id)
			picked.append(star.galaxy_position)
	if out.is_empty():
		out.append(cat[cands[0][1]].system_id)
	return out


## Systems reachable from `star` (can_reach). ponytail: linear scan of the catalog; use the
## galaxy map grid if it is called per frame.
static func reach_count(star: SFStarRecord) -> int:
	var n := 0
	var r := StarField.jump_range_for(star)
	var r2 := r * r
	var p := star.galaxy_position
	for o: SFStarRecord in StarField.get_destinations():
		if o != star and p.distance_squared_to(o.galaxy_position) <= r2:
			n += 1
	return n


## Search start (§8, rule 9): when generation gave no location a large station, the generated
## location with the highest local population gets start_hub_site, placed like a station.
static func _ensure_start_hub(locations: Array[LocationDefinition], galaxy_seed: int, cfg: SitesConfig) -> void:
	var best: LocationDefinition = null
	for loc in locations:
		for st: Dictionary in loc.sites:
			var d: SiteDefinition = ContentRegistry.sites.get(String(st.site_id))
			if d != null and d.category == "station" and d.size_class == "large":
				return
		var k: LocationKind = ContentRegistry.get_location_kind(loc.kind)
		if k != null and k.exploration:   # S10a: never a forced hub
			continue
		if not is_hideout(loc) and (best == null or loc.local_population > best.local_population):
			best = loc
	var def: SiteDefinition = ContentRegistry.sites.get(String(cfg.start_hub_site))
	if best == null or def == null:
		return
	var scfg := ContentRegistry.get_station_config()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(best.id) + "/start_hub")
	var feet := _feet(best)
	for st: Dictionary in best.sites:
		feet.append([st.position, footprint(ContentRegistry.sites[String(st.site_id)], scfg)])
	var area := (best.radius if best.radius > 0.0 else LocationDirectory.config().default_radius) \
		* cfg.site_area_fraction
	best.sites.append({
		"site_id": cfg.start_hub_site,
		"position": _place(rng, area, footprint(def, scfg), feet, scfg, scfg.generation_try_limit),
		"heading_deg": rng.randf() * 360.0,
		"owner": best.faction if def.owner_required else &"",
	})


## Search start (system-mining.md §9): the start location gets an asteroid field when it has none.
static func _ensure_start_field(locations: Array[LocationDefinition], galaxy_seed: int, cfg: SitesConfig) -> void:
	var def: SiteDefinition = ContentRegistry.sites.get("asteroid_field")
	for loc in locations:
		if def == null or not loc.sites.any(_is_large_station):
			continue
		if loc.sites.any(func(st: Dictionary) -> bool: return String(st.site_id) == "asteroid_field"):
			return
		var scfg := ContentRegistry.get_station_config()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(galaxy_seed) + String(loc.id) + "/start_field")
		var fld := field_of(def, "%s/%d" % [loc.id, loc.sites.size()], galaxy_seed)
		fld["density"] = maxf(float(fld["density"]), 0.5)   # never an almost empty start field
		var feet := _feet(loc)
		for st: Dictionary in loc.sites:
			feet.append([st.position, footprint(ContentRegistry.sites[String(st.site_id)], scfg)])
		var area := (loc.radius if loc.radius > 0.0 else LocationDirectory.config().default_radius) * cfg.site_area_fraction
		loc.sites.append({
			"site_id": &"asteroid_field",
			"position": _place(rng, area, float(fld["radius"]), feet, scfg, scfg.generation_try_limit),
			"heading_deg": rng.randf() * 360.0,
			"owner": &"",
			"field": fld,
		})
		return


static func _is_large_station(st: Dictionary) -> bool:
	var d: SiteDefinition = ContentRegistry.sites.get(String(st.site_id))
	return d != null and d.category == "station" and d.size_class == "large"


## Location the new game starts in (§8): the start system's location with a large station, else its arrival.
static func start_location(system_id: StringName) -> StringName:
	for loc in LocationDirectory.get_system(system_id):
		for st: Dictionary in loc.sites:
			var d: SiteDefinition = ContentRegistry.sites.get(String(st.site_id))
			if d != null and d.category == "station" and d.size_class == "large":
				return loc.id
	return LocationDirectory.arrival_of(system_id)


## §5: population_density x planet-type factor (planet locations) or the kind factor.
static func local_population(loc: LocationDefinition, kind: LocationKind, manifest: Dictionary,
		density: float) -> float:
	var factor := kind.population_factor
	if kind.placement == "at_planet" and loc.owner_body.is_valid_int():
		var planets: Array = manifest.get("planets", [])
		var i := loc.owner_body.to_int()
		if i < planets.size():
			factor = float(config().planet_type_population.get(
				String(planets[i].get("planet_type", "")), factor))
	return density * factor


static func _generate_location(loc: LocationDefinition, manifest: Dictionary, stats: Dictionary,
		galaxy_seed: int, cfg: SitesConfig, owner: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var kind: LocationKind = ContentRegistry.get_location_kind(loc.kind)
	if kind == null:
		return out
	var pop := local_population(loc, kind, manifest, float(stats.population_density))
	loc.local_population = pop
	stats = stats.duplicate()
	stats["planet_type"] = _planet_type_of(loc, manifest)   # hazard conditions (any_of planet_type)
	# Owner (§5): a kind's fixed owner first (S6); else a populated system owns every location
	# with people (local population > 0).
	var fixed := kind_owner(kind, loc.id, galaxy_seed)
	if fixed != &"":
		loc.faction = fixed
	elif owner != &"" and loc.faction == &"" and pop > 0.0:
		loc.faction = owner
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(loc.id) + "/sites")
	var picked: Array[StringName] = []
	var hub := false
	var own: Array[SiteWeight] = []
	for w: SiteWeight in kind.site_table:
		if not kind.allowed_site_categories.is_empty():   # Step 8: the ancient gate allows natural sites and props only
			var wd: SiteDefinition = ContentRegistry.sites.get(String(w.site_id))
			if wd != null and not kind.allowed_site_categories.has(wd.category):
				push_warning("SiteGenerator: site %s not allowed in kind %s" % [w.site_id, loc.kind])
				continue
		if w.own_stream:   # S9: rolled after, on its own stream, so the other draws keep
			own.append(w)
			continue
		var def: SiteDefinition = ContentRegistry.sites.get(String(w.site_id))
		if def == null:
			push_warning("SiteGenerator: unknown site %s in kind %s" % [w.site_id, loc.kind])
			continue
		var count := _roll(rng, w, def, pop, stats, loc, picked)
		# Step 6: an unpopulated system has no station or traffic sites, except in a location
		# whose kind fixes its owner (S6: the pirate hideout).
		if not stats.populated and fixed == &"" and def.category in ["station", "traffic"]:
			count = 0
		# Step 5 (rule 3): at most one large station; a second one is dropped.
		if def.category == "station" and def.size_class == "large":
			count = 0 if hub else mini(count, 1)
			hub = hub or count > 0
		for _k in count:
			picked.append(w.site_id)
	# Step 4: other sites first (one point each), then stations, which retry (try limit) until
	# their footprint keeps site_gap_m from every footprint placed so far: asteroid spawn areas,
	# entry points (radius 0), other sites (params footprint_m) and earlier stations.
	var scfg := ContentRegistry.get_station_config()
	var area := (loc.radius if loc.radius > 0.0 else LocationDirectory.config().default_radius) \
		* cfg.site_area_fraction
	var feet := _feet(loc)
	# Third pass (S5): traffic sites after stations, so earlier draws keep; they retry like stations.
	var placed := {}
	for pn in 3:
		for i in picked.size():
			var def: SiteDefinition = ContentRegistry.sites[String(picked[i])]
			if _pass_of(def) != pn:
				continue
			var r := footprint(def, scfg)
			var fld := field_of(def, "%s/%d" % [loc.id, i], galaxy_seed)   # asteroid field: rolled size, own hash
			if not fld.is_empty():
				r = float(fld["radius"])
			var p := _place(rng, area, r, feet, scfg, scfg.generation_try_limit if pn > 0 else 0)
			if def.params.get("at_center", false):   # S9 gate: the draw keeps, the point is the centre
				p = Vector3.ZERO
			feet.append([p, r])
			placed[i] = {
				"site_id": picked[i],
				"position": p,
				"heading_deg": rng.randf() * 360.0,
				"owner": loc.faction if def.owner_required else &"",
			}
			if not fld.is_empty():
				placed[i]["field"] = fld
	for i in picked.size():
		out.append(placed[i])
	# Own-stream weights (S9, e.g. ancient_ruin): one stream per site id, appended after the
	# other sites, so the existing site keys and positions keep.
	for w in own:
		var def: SiteDefinition = ContentRegistry.sites.get(String(w.site_id))
		if def == null:
			continue
		var orng := RandomNumberGenerator.new()
		orng.seed = hash(str(galaxy_seed) + String(loc.id) + "/sites/" + String(w.site_id))
		var n := _roll(orng, w, def, pop, stats, loc, picked)
		if not stats.populated and fixed == &"" and def.category in ["station", "traffic"]:
			n = 0   # step 6 for own-stream weights too (mining_lane)
		for _k in n:
			picked.append(w.site_id)   # later own-stream weights may use has_site (minefield near a wreck)
			var r := footprint(def, scfg)
			var p := _place(orng, area, r, feet, scfg, scfg.generation_try_limit)
			feet.append([p, r])
			out.append({"site_id": w.site_id, "position": p, "heading_deg": orng.randf() * 360.0,
				"owner": loc.faction if def.owner_required else &""})
	_add_fields(out, picked, loc, area, feet, galaxy_seed, cfg)
	fill_gate_params(out, loc, galaxy_seed)
	return out


## Never empty (system-sites.md §5): the fields that wreck sites bring (params `companions` {site id: count}), then
## filler fields up to `min_field_sites`. Appended last on their own stream, so earlier sites keep.
static func _add_fields(out: Array[Dictionary], picked: Array[StringName], loc: LocationDefinition, area: float,
		feet: Array, galaxy_seed: int, cfg: SitesConfig) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(loc.id) + "/sites/fields")
	var scfg := ContentRegistry.get_station_config()
	var add := func(id: StringName, at: Vector3) -> void:
		var def: SiteDefinition = ContentRegistry.sites.get(String(id))
		if def == null:
			return
		var e := {"site_id": id, "position": at, "heading_deg": rng.randf() * 360.0, "owner": &""}
		var r := footprint(def, scfg)
		var fld := field_of(def, "%s/%d" % [loc.id, out.size()], galaxy_seed)
		if not fld.is_empty():
			e["field"] = fld
			r = float(fld["radius"])
		feet.append([at, r])
		picked.append(id)
		out.append(e)
	for i in out.size():   # the range is fixed at the start: a companion brings no companions
		var def: SiteDefinition = ContentRegistry.sites[String(out[i].site_id)]
		var companions: Dictionary = def.params.get("companions", {})
		for id: String in companions:
			for k in int(companions[id]):
				var d := rng.randf_range(cfg.companion_range_m.x, cfg.companion_range_m.y)
				var at := (out[i].position as Vector3) + Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * d
				add.call(StringName(id), at.limit_length(area))
	var have := out.filter(func(e: Dictionary) -> bool: return e.site_id in cfg.field_sites).size()
	for k in cfg.min_field_sites - have:
		add.call(cfg.filler_site, _place(rng, area, 0.0, feet, scfg, 0))


## Code sites (S9) carry their access code (system-sites_gate.md §4); the mystery site its mystery (Step 8).
## `sites` of `loc`, generated or authored (LocationDirectory fills authored ones the same way).
static func fill_gate_params(sites: Array, loc: LocationDefinition, galaxy_seed: int) -> void:
	for i in sites.size():
		var def: SiteDefinition = ContentRegistry.sites.get(String((sites[i] as Dictionary).get("site_id", "")))
		if def == null:
			continue
		match String(def.params.get("gives_gate_code", "")):
			"self": sites[i]["params"] = {"gate_code": GateNetwork.code_of(loc.system_id, galaxy_seed)}
			"ruin": sites[i]["params"] = {"gate_code": GateNetwork.ruin_code(loc.id, i, galaxy_seed)}
		if def.params.get("gives_mystery", false):
			sites[i]["params"] = {"mystery": GateNetwork.mystery_of(loc.system_id, galaxy_seed)}


## Planet type of a planet location's body, else "".
static func _planet_type_of(loc: LocationDefinition, manifest: Dictionary) -> String:
	if not loc.owner_body.is_valid_int():
		return ""
	var planets: Array = manifest.get("planets", [])
	var i := loc.owner_body.to_int()
	return String(planets[i].get("planet_type", "")) if i < planets.size() else ""


## Step 4 placement pass: 0 other sites, 1 stations, 2 traffic.
static func _pass_of(def: SiteDefinition) -> int:
	return 1 if def.category == "station" else 2 if def.category == "traffic" else 0


## Rolled radius and density of an asteroid field site (system-asteroid_fields.md §3), {} for any other site.
## `key` names the roll (location id and pick index); the generation stream is not used.
static func field_of(def: SiteDefinition, key: String, galaxy_seed: int) -> Dictionary:
	if not def.params.has("field"):
		return {}
	return AsteroidFieldGen.roll(key, galaxy_seed, def.params["field"])


## Radius and density of asteroid field site `index` of `def`: the values the generator stored in the site, else
## (authored sites) rolled from the site key; `params.field` of the site overrides. {} for any other site.
static func site_field(def: LocationDefinition, index: int) -> Dictionary:
	var s: Dictionary = def.sites[index]
	var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
	if sd == null or not sd.params.has("field"):
		return {}
	var f: Dictionary = (sd.params["field"] as Dictionary).duplicate()
	f.merge((s.get("params", {}) as Dictionary).get("field", {}), true)
	var out: Dictionary = AsteroidFieldGen.roll(site_key(def.id, index), StarField.get_galaxy_seed(), f)
	if s.has("field"):
		out.merge(s["field"], true)
	for k in ["radius", "density"]:   # an authored override wins over the stored roll
		if f.has(k):
			out[k] = f[k]
	return out


## Footprint radius (m) of a site: params footprint_m, else a station's core size footprint.
static func footprint(def: SiteDefinition, scfg: StationConfig) -> float:
	return float(def.params.get("footprint_m",
		scfg.core_footprint_m.get(String(def.params.get("core_size", "")), 0.0)))


## Footprints of a location before its sites: asteroid spawn areas and entry points. [centre, radius]
static func _feet(loc: LocationDefinition) -> Array:
	var feet: Array = []
	for e: Dictionary in loc.spawn_tables:
		if e.get("type") == "asteroids":
			var c: Array = e.get("center", [0.0, 0.0])
			feet.append([Vector3(float(c[0]), 0.0, float(c[1])), float(e.get("area_radius", 0.0))])
	for ep: Dictionary in loc.entry_points:
		feet.append([ep["position"], 0.0])
	return feet


## Step 4: a random point, retried `tries` times until it keeps site_gap_m from every footprint.
static func _place(rng: RandomNumberGenerator, area: float, r: float, feet: Array,
		scfg: StationConfig, tries: int) -> Vector3:
	var p := _point(rng, area)
	for _t in tries:
		if feet.all(func(f: Array) -> bool:
				return p.distance_to(f[0]) >= r + float(f[1]) + scfg.site_gap_m):
			break
		p = _point(rng, area)
	return p


static func _point(rng: RandomNumberGenerator, area: float) -> Vector3:
	var a := rng.randf() * TAU
	var d := sqrt(rng.randf()) * area
	return Vector3(cos(a) * d, 0.0, sin(a) * d)


## Step 3: e = base x product(modifiers); floor(e) plus 1 with probability frac(e).
## One draw per weight, always, so a data change in one weight keeps the others' rolls.
static func _roll(rng: RandomNumberGenerator, w: SiteWeight, def: SiteDefinition, pop: float,
		stats: Dictionary, loc: LocationDefinition, picked: Array[StringName]) -> int:
	var r := rng.randf()
	if not w.any_of.is_empty() and not w.any_of.any(func(c: SiteCondition) -> bool:
			if c.value != "":
				return str(stats.get(c.stat, "")) == c.value
			var v := pop if c.stat == "local_population" else float(stats.get(c.stat, 0.0))
			return v >= c.min_value and v <= c.max_value):
		return 0
	var e := w.base_count
	if def.population_driven:
		e = w.curve.sample(pop) if w.curve != null else 0.0
	for m: SiteModifier in w.modifiers:
		var v: Variant
		match m.stat:
			"owner": v = String(loc.faction)
			"has_site": v = String(StringName(m.value)) if picked.has(StringName(m.value)) else ""
			_: v = stats.get(m.stat, "")
		var hit := (float(v) >= m.min_value and float(v) <= m.max_value) if m.use_range \
			else str(v) == m.value and m.value != ""
		if hit:
			e *= m.scale
	var count := int(floor(e)) + (1 if r < e - floor(e) else 0)
	return mini(count, w.max_per_location) if w.max_per_location > 0 else count
