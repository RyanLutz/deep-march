class_name SiteGenerator
extends RefCounted

## Site generation (system-sites.md §5): fills LocationDefinition.sites of generated locations.
## Data only, places no scenes. Each location has its own RNG stream (rule 7), so the other
## generation does not change and a location always has the same sites.

static var _config: SitesConfig = null


## Stable key of site `index` of a location (system-sites.md §6): "<location id>@<index>".
static func site_key(location_id: StringName, index: int) -> String:
	return "%s@%d" % [location_id, index]


static func config() -> SitesConfig:
	if _config == null:
		_config = (ResourceLoader.load("res://data/world_config.tres") as WorldConfig).sites
	return _config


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


## Rule 10: flags one location as the system's arrival, picked on its own stream from the
## locations whose owner is not in SitesConfig.hostile_owners. An already flagged location
## (authored) keeps the flag and no other is picked. deep_space has no owner (rule 11).
static func pick_arrival(locations: Array, system_id: String, galaxy_seed: int) -> void:
	if locations.any(func(d: LocationDefinition) -> bool: return d.is_arrival):
		return
	var hostile := config().hostile_owners
	var safe := locations.filter(func(d: LocationDefinition) -> bool: return not d.faction in hostile)
	if safe.is_empty():
		push_warning("SiteGenerator: no arrival candidate in %s" % system_id)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + system_id + "/arrival")
	(safe[rng.randi_range(0, safe.size() - 1)] as LocationDefinition).is_arrival = true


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
		"population_density": population_density(system_id),
		"lawlessness": lawlessness(system_id),
		"populated": is_populated(system_id, galaxy_seed, star_type),
	}


## 0-1 from the galaxy position (§7). Flat 1 until the population density map exists.
static func population_density(_system_id: String) -> float:
	return 1.0


## 0-1 security inverse (§4.2). Not defined yet (§12 point 14): 0.
static func lawlessness(_system_id: String) -> float:
	return 0.0


## Not in the catalog yet: 0.
static func nebula_strength(_system_id: String) -> float:
	return 0.0


## §7: populated when the system hash is below the populated chance. One hash gives the roll
## (low 16 bits) and f (next 16 bits).
static func is_populated(system_id: String, galaxy_seed: int, star_type: String) -> bool:
	var cfg := config()
	var h := hash(str(galaxy_seed) + system_id + "/populated")
	var roll := float(h & 0xffff) / 65536.0
	var f := float((h >> 16) & 0xffff) / 65536.0
	var chance := lerpf(cfg.populated_chance_min, cfg.populated_chance_max, f) \
		* float(cfg.star_population_curve.get(star_type, 1.0)) * population_density(system_id)
	return roll < chance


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
	# Owner (§5): a kind's fixed owner first (S6); else a populated system owns every location
	# with people (local population > 0).
	if kind.owner != &"":
		loc.faction = kind.owner
	elif owner != &"" and loc.faction == &"" and pop > 0.0:
		loc.faction = owner
	if kind.site_table.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(loc.id) + "/sites")
	var picked: Array[StringName] = []
	var hub := false
	for w: SiteWeight in kind.site_table:
		var def: SiteDefinition = ContentRegistry.sites.get(String(w.site_id))
		if def == null:
			push_warning("SiteGenerator: unknown site %s in kind %s" % [w.site_id, loc.kind])
			continue
		var count := _roll(rng, w, def, pop, stats, loc, picked)
		# Step 6: an unpopulated system has no station or traffic sites, except in a location
		# whose kind fixes its owner (S6: the pirate hideout).
		if not stats.populated and kind.owner == &"" and def.category in ["station", "traffic"]:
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
	var feet: Array = []   # [centre, radius]
	for e: Dictionary in loc.spawn_tables:
		if e.get("type") == "asteroids":
			var c: Array = e.get("center", [0.0, 0.0])
			feet.append([Vector3(float(c[0]), 0.0, float(c[1])), float(e.get("area_radius", 0.0))])
	for ep: Dictionary in loc.entry_points:
		feet.append([ep["position"], 0.0])
	# Third pass (S5): traffic sites after stations, so earlier draws keep; they retry like stations.
	var placed := {}
	for pn in 3:
		for i in picked.size():
			var def: SiteDefinition = ContentRegistry.sites[String(picked[i])]
			if _pass_of(def) != pn:
				continue
			var r := footprint(def, scfg)
			var p := _point(rng, area)
			for _t in (scfg.generation_try_limit if pn > 0 else 0):
				if feet.all(func(f: Array) -> bool:
						return p.distance_to(f[0]) >= r + float(f[1]) + scfg.site_gap_m):
					break
				p = _point(rng, area)
			feet.append([p, r])
			placed[i] = {
				"site_id": picked[i],
				"position": p,
				"heading_deg": rng.randf() * 360.0,
				"owner": loc.faction if def.owner_required else &"",
			}
	for i in picked.size():
		out.append(placed[i])
	return out


## Step 4 placement pass: 0 other sites, 1 stations, 2 traffic.
static func _pass_of(def: SiteDefinition) -> int:
	return 1 if def.category == "station" else 2 if def.category == "traffic" else 0


## Footprint radius (m) of a site: params footprint_m, else a station's core size footprint.
static func footprint(def: SiteDefinition, scfg: StationConfig) -> float:
	return float(def.params.get("footprint_m",
		scfg.core_footprint_m.get(String(def.params.get("core_size", "")), 0.0)))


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
