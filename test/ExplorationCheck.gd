extends Node

## Exploration kinds (system-exploration.md, S10a). Headless, prints [ExplorationCheck] lines and quits.
## Over `systems` generated systems: rarity of each kind within a tolerance; the kind follows the
## body type (strange planet, rogue body) or has no body (wonder, rift); one landmark first, no
## population-driven site, no owner, local population 0, never the arrival; deterministic; every
## system with no exploration location is byte-identical to a run with exploration switched off.
## Then a found event: a ship at a landmark discovers it once with discover_xp.
## Godot --headless --path . res://test/ExplorationCheck.tscn

@export var systems: int = 2000

const KINDS: Array[StringName] = [&"strange_planet", &"rogue_body", &"natural_wonder", &"spatial_rift"]

var _fail: int = 0


func _ready() -> void:
	Session.discovery.set_process(false)   # the test runs the check itself
	var galaxy_seed := StarField.get_galaxy_seed()
	var cfg := SolarSystemGenerator.load_archetype_config()
	var ids: Array[String] = []
	for star: SFStarRecord in StarField.get_destinations():
		if ids.size() >= systems:
			break
		if not ResourceLoader.exists("res://content/systems/%s/system.tres" % star.system_id):
			ids.append(String(star.system_id))

	var counts := {}
	for k in KINDS:
		counts[k] = 0
	var on := {}            # system id -> lines
	var with_expl := {}     # system ids with an exploration location
	var bad: Array = []
	var sample: LocationDefinition = null
	for sys in ids:
		var m := SolarSystemGenerator.new().generate(sys, galaxy_seed, cfg)
		var defs: Array = m["locations"]
		var planets: Array = m["planets"]
		on[sys] = _lines(defs)
		for i in planets.size():
			var t := String(planets[i].get("planet_type", ""))
			if t in ["strange_planet", "rogue_body"]:
				var at := defs.filter(func(d: LocationDefinition) -> bool: return d.owner_body == str(i))
				if at.size() != 1 or String(at[0].kind) != t:
					bad.append("%s body %d (%s): locations %s" % [sys, i, t, at.map(func(d: LocationDefinition) -> String: return String(d.kind))])
		for d: LocationDefinition in defs:
			if not d.kind in KINDS:
				continue
			counts[d.kind] += 1
			with_expl[sys] = true
			if sample == null:
				sample = d
			var body_ok := d.owner_body == "" if d.kind in [&"natural_wonder", &"spatial_rift"] \
				else d.owner_body.is_valid_int() and String(planets[d.owner_body.to_int()].planet_type) == String(d.kind)
			var landmarks := d.sites.filter(func(s: Dictionary) -> bool: return String(s.site_id).ends_with("_landmark")).size()
			var pop_sites := d.sites.filter(func(s: Dictionary) -> bool:
				return (ContentRegistry.sites[String(s.site_id)] as SiteDefinition).population_driven).size()
			if not body_ok or d.sites.is_empty() or String(d.sites[0].site_id) != String(d.kind) + "_landmark" \
					or landmarks != 1 or pop_sites > 0 or d.faction != &"" or d.local_population != 0.0 or d.is_arrival \
					or d.sites.any(func(s: Dictionary) -> bool: return s.owner != &""):
				bad.append("%s: body %s, sites %s, faction %s, pop %s, arrival %s" % [d.id, body_ok,
					d.sites.map(func(s: Dictionary) -> String: return String(s.site_id)), d.faction, d.local_population, d.is_arrival])
		if with_expl.has(sys) and _lines(SolarSystemGenerator.new().generate(sys, galaxy_seed, cfg)["locations"]) != on[sys]:
			bad.append("%s not deterministic" % sys)

	# Rarity: |count - expected| <= 3 sqrt(expected) + 2.
	var gen: Dictionary = cfg["generation"]
	var chance := {
		&"strange_planet": float(gen.get("strange_planet_chance", 0.0)),
		&"rogue_body": float(gen.get("rogue_body_chance", 0.0)),
		&"natural_wonder": ContentRegistry.get_location_kind(&"natural_wonder").chance,
		&"spatial_rift": ContentRegistry.get_location_kind(&"spatial_rift").chance,
	}
	for k in KINDS:
		var e: float = chance[k] * ids.size()
		_expect(absf(counts[k] - e) <= 3.0 * sqrt(e) + 2.0, "%s: %d in %d systems (expected %.1f)" % [k, counts[k], ids.size(), e])
	_expect(bad.is_empty(), "kind by body type, one landmark first, no population-driven site, no owner, never arrival, deterministic: %s" % [bad.slice(0, 5)])

	# Off run: no exploration bodies, no exploration kinds. Systems with none must be identical.
	var off_cfg := cfg.duplicate(true)
	off_cfg["generation"]["strange_planet_chance"] = 0.0
	off_cfg["generation"]["rogue_body_chance"] = 0.0
	var saved := {}
	for k in KINDS:
		saved[k] = ContentRegistry.location_kinds[String(k)]
		ContentRegistry.location_kinds.erase(String(k))
	var changed: Array = []
	for sys in ids:
		if not with_expl.has(sys) and _lines(SolarSystemGenerator.new().generate(sys, galaxy_seed, off_cfg)["locations"]) != on[sys]:
			changed.append(sys)
	for k in KINDS:
		ContentRegistry.location_kinds[String(k)] = saved[k]
	_expect(changed.is_empty(), "%d systems with no exploration location are byte-identical to the off run (changed %s)" % [
		ids.size() - with_expl.size(), changed.slice(0, 5)])

	await _found_event(sample)
	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## A ship spawned at the landmark discovers it once; site_discovered carries discover_xp.
func _found_event(def: LocationDefinition) -> void:
	if def == null:
		_expect(false, "an exploration location to test the found event")
		return
	var rec := Session.local_record()
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	await get_tree().process_frame
	var key := SiteGenerator.site_key(def.id, 0)
	var heard: Array = []
	inst.bus.site_discovered.connect(func(_peer: int, _loc: StringName, k: String, xp: int) -> void:
		if k == key:
			heard.append(xp))
	var factory := ShipFactory.new()
	add_child(factory)
	var ship := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", def.sites[0].position + Vector3(100, 0, 0),
		rec.faction, false, {}, "default", inst) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	rec.set_controlled(ship)
	var hidden := not key in DiscoveryService.visible_keys(rec, def)
	Session.discovery.check(rec)
	Session.discovery.check(rec)
	var xp := (ContentRegistry.sites[String(def.sites[0].site_id)] as SiteDefinition).discover_xp
	_expect(hidden and heard == [xp] and xp > 0, "%s: landmark hidden before, found once with discover_xp %d: %s" % [def.id, xp, heard])


func _lines(defs: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	for d: LocationDefinition in defs:
		var parts: PackedStringArray = []
		for p in d.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var v: String = var_to_str(d.get(p.name)).replace("\n", "")
				parts.append("%s=%s" % [p.name, v.md5_text() if p.name == "backdrop" else v])
		out.append("|".join(parts))
	return out


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[ExplorationCheck] %s" % msg)
