extends Node

## Site entities (system-sites.md §6.1, S12). Headless, prints [SiteEntitiesCheck] lines and quits.
## For up to `per_kind` locations of each kind in `systems` sampled systems: the site_objects entries
## are deterministic; spawning them gives params.entity.count bodies per site (budget allowing), each
## within its scatter radius of the site, at Y = 0, with collision; the total stays within the entity
## budget; no body lies inside a station site's footprint. Prints the body count per site type.
## Godot --headless --path . res://test/SiteEntitiesCheck.tscn

@export var systems: int = 40
@export var per_kind: int = 6

var _fail: int = 0


func _ready() -> void:
	Session.discovery.set_process(false)
	var seen_kinds: Dictionary = {}    # kind → locations checked
	var per_site: Dictionary = {}      # site id → [sites, bodies]
	var bad: Array = []
	var sampled := 0
	var scfg := ContentRegistry.get_station_config()
	var budget_cfg := LocationDirectory.config().max_physics_entities
	for star: SFStarRecord in StarField.get_destinations():
		if sampled >= systems:
			break
		sampled += 1
		for def: LocationDefinition in LocationDirectory.get_system(star.system_id):
			if int(seen_kinds.get(def.kind, 0)) >= per_kind:
				continue
			seen_kinds[def.kind] = int(seen_kinds.get(def.kind, 0)) + 1
			var entries := LocationSpawner.site_objects_of(def)
			if var_to_str(entries) != var_to_str(LocationSpawner.site_objects_of(def)):
				bad.append("%s not deterministic" % def.id)
			var budget := def.entity_budget_override if def.entity_budget_override > 0 else budget_cfg
			var inst := LocationInstance.create(self, def, LocationDirectory.config())
			LocationSpawner.run(inst, entries, RandomNumberGenerator.new(), null, budget, 0)
			var bodies: Array = inst.registry.query(&"asteroid").filter(func(b: Node) -> bool: return b is SiteBody)
			if bodies.size() > budget:
				bad.append("%s over budget %d" % [def.id, bodies.size()])
			var by_key: Dictionary = {}
			for b: SiteBody in bodies:
				(by_key.get_or_add(String(b.look.get("site_key", "")), []) as Array).append(b)
			var stations: Array = []
			for s: Dictionary in def.sites:
				var sd: SiteDefinition = ContentRegistry.sites.get(String(s.site_id))
				if sd != null and sd.category == "station":
					stations.append([s.position, SiteGenerator.footprint(sd, scfg)])
			for i in def.sites.size():
				var s: Dictionary = def.sites[i]
				var sd: SiteDefinition = ContentRegistry.sites.get(String(s.site_id))
				var ent: Dictionary = sd.params.get("entity", {}) if sd != null else {}
				var got: Array = by_key.get(SiteGenerator.site_key(def.id, i), [])
				var row: Array = per_site.get_or_add(String(s.site_id), [0, 0])
				row[0] += 1
				row[1] += got.size()
				if ent.is_empty():
					if not got.is_empty():
						bad.append("%s site %d (%s) has bodies but no entity" % [def.id, i, s.site_id])
					continue
				if got.size() != int(ent.get("count", 1)) and bodies.size() < budget:
					bad.append("%s site %d (%s) %d bodies, want %d" % [def.id, i, s.site_id, got.size(), ent.count])
				for b: SiteBody in got:
					var p := b.position
					if p.y != 0.0 or Vector3(p.x, 0, p.z).distance_to(s.position) > float(ent.get("radius", 0.0)) + 0.01:
						bad.append("%s %s body at %s off site %s" % [def.id, s.site_id, p, s.position])
					if b.find_children("*", "CollisionShape3D", false, false).is_empty():
						bad.append("%s %s body has no collision" % [def.id, s.site_id])
					for st: Array in stations:
						if p.distance_to(st[0]) < float(st[1]):
							bad.append("%s %s body inside a station footprint" % [def.id, s.site_id])
			inst.viewport.free()
	for k in seen_kinds:
		_log("kind %s: %d locations" % [k, seen_kinds[k]])
	for id in per_site:
		_log("site %s: %d sites, %d bodies" % [id, per_site[id][0], per_site[id][1]])
	_expect(bad.is_empty(), "counts, positions, Y = 0, collision, budget, station clearance, determinism (bad %d: %s)" % [bad.size(), bad.slice(0, 6)])
	_log("RESULT %s (%d failures, %d systems)" % ["PASS" if _fail == 0 else "FAIL", _fail, sampled])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, msg: String) -> void:
	if not ok:
		_fail += 1
	_log("%s %s" % ["PASS" if ok else "FAIL", msg])


func _log(msg: String) -> void:
	print("[SiteEntitiesCheck] %s" % msg)
