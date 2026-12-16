class_name SiteGenerator
extends RefCounted

## Site generation (system-sites.md §5): fills LocationDefinition.sites of generated locations.
## Data only, places no scenes. Each location has its own RNG stream (rule 7), so the other
## generation does not change and a location always has the same sites.

static var _config: SitesConfig = null


static func config() -> SitesConfig:
	if _config == null:
		_config = (ResourceLoader.load("res://data/world_config.tres") as WorldConfig).sites
	return _config


## Fills `sites` of each location. `manifest` is the system manifest (planets, belts).
static func generate(locations: Array[LocationDefinition], manifest: Dictionary,
		system_id: String, galaxy_seed: int) -> void:
	var cfg := config()
	var stats := system_stats(manifest, system_id, galaxy_seed)
	for loc in locations:
		PerformanceMonitor.begin("Sites.generate")
		loc.sites = _generate_location(loc, manifest, stats, galaxy_seed, cfg)
		PerformanceMonitor.end("Sites.generate")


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
		galaxy_seed: int, cfg: SitesConfig) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var kind: LocationKind = ContentRegistry.get_location_kind(loc.kind)
	if kind == null or kind.site_table.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(loc.id) + "/sites")
	var pop := local_population(loc, kind, manifest, float(stats.population_density))
	var picked: Array[StringName] = []
	var hub := false
	for w: SiteWeight in kind.site_table:
		var def: SiteDefinition = ContentRegistry.sites.get(String(w.site_id))
		if def == null:
			push_warning("SiteGenerator: unknown site %s in kind %s" % [w.site_id, loc.kind])
			continue
		var count := _roll(rng, w, def, pop, stats, loc, picked)
		# Step 6: an unpopulated system has no station or traffic sites.
		if not stats.populated and def.category in ["station", "traffic"]:
			count = 0
		# Step 5 (rule 3): at most one large station; a second one is dropped.
		if def.category == "station" and def.size_class == "large":
			count = 0 if hub else mini(count, 1)
			hub = hub or count > 0
		for _k in count:
			picked.append(w.site_id)
	# Step 4. ponytail: random point in the area, no footprint check against stations or
	# asteroids yet; add it when stations are placed as sites.
	var area := (loc.radius if loc.radius > 0.0 else LocationDirectory.config().default_radius) \
		* cfg.site_area_fraction
	for id in picked:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * area
		var def: SiteDefinition = ContentRegistry.sites[String(id)]
		out.append({
			"site_id": id,
			"position": Vector3(cos(a) * d, 0.0, sin(a) * d),
			"heading_deg": rng.randf() * 360.0,
			"owner": loc.faction if def.owner_required else &"",
		})
	return out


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
