extends Node

## Site generation (system-sites.md §5, slice S1). Headless, prints [SiteGenCheck] lines and quits.
## Throwaway test sites (not shipped content) are added to the planet_orbit kind: two large
## stations (curve 3 each) and a population-driven prop (curve 0 -> 3).
## Checks: deterministic, different locations differ, Y = 0 inside the area, at most one large
## station per location (populated: exactly the first), unpopulated systems have no station
## sites, counts follow the curve and base_count on average. S2: every system has a deep_space
## location and exactly one arrival, not hostile-owned, the same on every run (rules 10, 11).
## Godot --headless --path . res://test/SiteGenCheck.tscn

@export var systems: int = 60
@export var populated_systems: int = 3
@export var populated_search: int = 5000

var _ok := true


func _ready() -> void:
	var kind: LocationKind = ContentRegistry.get_location_kind(&"planet_orbit")
	var saved := kind.site_table.duplicate()
	_add_site(kind, &"zz_hub_a", "station", "large", _flat(3.0))
	_add_site(kind, &"zz_hub_b", "station", "large", _flat(3.0))
	var ramp := _flat(0.0)
	ramp.clear_points()
	ramp.add_point(Vector2(0.0, 0.0))
	ramp.add_point(Vector2(1.0, 3.0))
	_add_site(kind, &"zz_count", "prop", "none", ramp)
	_run(kind, ramp)
	kind.site_table = saved
	for id in [&"zz_hub_a", &"zz_hub_b", &"zz_count"]:
		ContentRegistry.sites.erase(String(id))
	_log("RESULT %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit()


func _run(kind: LocationKind, ramp: Curve) -> void:
	var seed := StarField.get_galaxy_seed()
	var ids: Array[StringName] = [&"sol_start"]
	var populated: Array[StringName] = []
	var n := 0
	for star: SFStarRecord in StarField.get_destinations():
		n += 1
		if ids.size() <= systems and star.system_id != &"sol_start":
			ids.append(star.system_id)
		if populated.size() < populated_systems and n <= populated_search \
				and SiteGenerator.is_populated(String(star.system_id), seed, String(star.star_type)):
			populated.append(star.system_id)
	for p in populated:
		if not p in ids:
			ids.append(p)
	_check("populated systems found", populated.size() > 0, "%d, search limit %d" % [populated.size(), populated_search])

	var area := LocationDirectory.config().default_radius * SiteGenerator.config().site_area_fraction
	var seen := {}
	var dup := 0
	var bad: Array = []
	var pop_sys := 0
	var hub_ok := true
	var unpop_station := 0
	var count_exp := 0.0
	var count_got := 0
	var base_n := 0
	var base_got := 0
	var arrival_bad: Array = []
	for sys in ids:
		var gen := SolarSystemGenerator.new()
		var m := gen.generate(String(sys), seed, SolarSystemGenerator.load_archetype_config())
		var again: Array = gen.generate(String(sys), seed, SolarSystemGenerator.load_archetype_config())["locations"]
		var is_pop: bool = SiteGenerator.system_stats(m, String(sys), seed).populated
		pop_sys += 1 if is_pop else 0
		var locs: Array = m["locations"]
		var arr := locs.filter(func(d: LocationDefinition) -> bool: return d.is_arrival)
		var arr2 := again.filter(func(d: LocationDefinition) -> bool: return d.is_arrival)
		if not locs.any(func(d: LocationDefinition) -> bool: return d.kind == &"deep_space") \
				or arr.size() != 1 or arr2.size() != 1 or arr[0].id != arr2[0].id \
				or arr[0].faction in SiteGenerator.config().hostile_owners:
			arrival_bad.append(sys)
		for i in locs.size():
			var d: LocationDefinition = locs[i]
			if var_to_str(d.sites) != var_to_str(again[i].sites):
				bad.append("%s not deterministic" % d.id)
			if not d.sites.is_empty():
				var key := var_to_str(d.sites)
				dup += 1 if seen.has(key) else 0
				seen[key] = true
			var large := 0
			for s: Dictionary in d.sites:
				var def: SiteDefinition = ContentRegistry.sites[String(s.site_id)]
				var p: Vector3 = s.position
				if p.y != 0.0 or p.length() > area or s.heading_deg < 0.0 or s.heading_deg >= 360.0:
					bad.append("%s %s at %s" % [d.id, s.site_id, p])
				if def.category == "station":
					large += 1 if def.size_class == "large" else 0
					unpop_station += 0 if is_pop else 1
				if s.site_id == &"zz_hub_b":
					hub_ok = false
			if large > 1 or (is_pop and d.kind == &"planet_orbit" and large != 1):
				hub_ok = false
			if d.kind == &"planet_orbit":
				count_exp += ramp.sample(SiteGenerator.local_population(d, kind, m, 1.0))
				count_got += d.sites.filter(func(s: Dictionary) -> bool: return s.site_id == &"zz_count").size()
				base_n += 1
				base_got += d.sites.filter(func(s: Dictionary) -> bool:
					return s.site_id == &"asteroid_cluster_small").size()
	_check("deep_space, one arrival, not hostile, deterministic", arrival_bad.is_empty(),
		"%d systems, bad %s" % [ids.size(), arrival_bad.slice(0, 5)])
	_check("deterministic, Y = 0, inside area", bad.is_empty(), str(bad.slice(0, 5)))
	_check("different locations differ", dup == 0 and seen.size() > 0, "%d site lists, %d duplicates" % [seen.size(), dup])
	_check("hub cap (one large station, populated: the first)", hub_ok, "%d populated of %d systems" % [pop_sys, ids.size()])
	_check("unpopulated systems have no station sites", unpop_station == 0, "%d station sites" % unpop_station)
	_check("curve count on average", absf(count_got - count_exp) <= 0.1 * count_exp,
		"expected %.1f, got %d" % [count_exp, count_got])
	var base_exp := 0.8 * base_n   # asteroid_cluster_small base_count in planet_orbit
	_check("base_count on average", absf(base_got - base_exp) <= 0.15 * base_exp,
		"expected %.1f, got %d over %d locations" % [base_exp, base_got, base_n])


func _flat(v: float) -> Curve:
	var c := Curve.new()
	c.max_value = 10.0
	c.add_point(Vector2(0.0, v))
	c.add_point(Vector2(1.0, v))
	return c


func _add_site(kind: LocationKind, id: StringName, category: String, size: String, curve: Curve) -> void:
	var def := SiteDefinition.new()
	def.id = id
	def.category = category
	def.size_class = size
	def.population_driven = true
	ContentRegistry.sites[String(id)] = def
	var w := SiteWeight.new()
	w.site_id = id
	w.curve = curve
	kind.site_table.append(w)


func _check(name: String, ok: bool, detail: String) -> void:
	_ok = _ok and ok
	_log("%s %s (%s)" % ["PASS" if ok else "FAIL", name, detail])


func _log(msg: String) -> void:
	print("[SiteGenCheck] %s" % msg)
