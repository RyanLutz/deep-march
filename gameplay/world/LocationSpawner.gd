extends RefCounted
class_name LocationSpawner

## Runs location spawn tables (system-locations.md §4.4, §7). Static helpers so
## test scenes can populate a field the same way LocationManager does.

## Spawn entries of a location: one `station` entry per station site (system-sites.md §4.4, S3), in
## site order, then its spawn tables. Server and client build the same list from the definition.
## `visible` (site key → bool, a remote client's replica, system-sites.md §6): a station site it
## refuses is marked `hidden` and keeps its station index, so the station keys do not move.
static func tables_of(def: LocationDefinition, visible: Callable = Callable()) -> Array:
	var out: Array = []
	var index := 0
	for i in def.sites.size():
		var s: Dictionary = def.sites[i]
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null or sd.category != "station":
			continue
		var e: Dictionary = sd.params.duplicate(true)
		e.merge(s.get("params", {}), true)   # an authored site may override params (system-sites.md §4.4)
		var p: Vector3 = s.get("position", Vector3.ZERO)
		e["type"] = "station"
		e["center"] = [p.x, p.z]
		e["faction"] = StringName(s.get("owner", &""))
		e["site_key"] = SiteGenerator.site_key(def.id, i)
		e["station_index"] = index
		index += 1
		if visible.is_valid() and not visible.call(e["site_key"]):
			e["hidden"] = true
		out.append(e)
	for e: Dictionary in def.spawn_tables:
		out.append(_resolve(e, def) if e.has("owner") or e.has("at_site") else e)
	out.append_array(traffic_of(def))
	out.append_array(site_objects_of(def))
	out.append_array(hazard_zones_of(def))
	return out


## Optional spawn-entry keys (system-locations.md §4.4, S6). `owner`: "none" = unowned locations
## only, a faction id = that owner only (no match: the entry is a no-op, count 0). `at_site`: centre
## at the first site with that id.
static func _resolve(entry: Dictionary, def: LocationDefinition) -> Dictionary:
	var e := entry.duplicate(true)
	var want := String(e.get("owner", ""))
	if want != "" and want != (String(def.faction) if def.faction != &"" else "none"):
		e["count"] = 0
	for s: Dictionary in def.sites:
		if e.has("at_site") and String(s.get("site_id", "")) == String(e["at_site"]):
			var p: Vector3 = s.get("position", Vector3.ZERO)
			e["center"] = [p.x, p.z]
			break
	return e


## One `traffic` entry per traffic site (system-sites.md §10, S5), after the spawn tables so their
## draws do not move. Faction: site owner, else location owner, else params.default_faction; none =
## no ships (a patrol checkpoint needs an owner). Route: params.waypoints points on a circle of
## radius params.footprint_m around the site, from its heading. No RNG draw here.
static func traffic_of(def: LocationDefinition) -> Array:
	var out: Array = []
	for s: Dictionary in def.sites:
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null or sd.category != "traffic":
			continue
		var prm: Dictionary = sd.params.duplicate()
		prm.merge(s.get("params", {}), true)
		var faction := StringName(s.get("owner", &""))
		if faction == &"":
			faction = def.faction if def.faction != &"" else StringName(prm.get("default_faction", ""))
		var curve: Curve = prm.get("ships_curve")
		if faction == &"" or curve == null:
			continue
		var p: Vector3 = s.get("position", Vector3.ZERO)
		var n := int(prm.get("waypoints", 0))
		var r := float(prm.get("footprint_m", 0.0))
		var h := deg_to_rad(float(s.get("heading_deg", 0.0)))
		var route: Array = []
		for k in n:
			var a := h + TAU * k / n
			route.append([p.x + cos(a) * r, p.z + sin(a) * r])
		out.append({
			"type": "traffic", "center": [p.x, p.z], "route": route,
			"count": curve.sample(def.local_population),
			"radius": float(prm.get("spawn_radius_m", 0.0)),
			"ship_class": prm.get("ship_class", ""), "variant": prm.get("variant", ""),
			"ai_profile": prm.get("ai_profile", "default"), "faction": faction,
		})
	return out


## One `site_objects` entry per site with `params.entity` (system-sites.md §6.1, S12), after the traffic
## entries. Object k of site i scatters on its own RNG, hash([galaxy seed, location id, i, k]), so no
## other draw moves. Each object: x, z, yaw, tier (sphere) and look (SiteBody data).
static func site_objects_of(def: LocationDefinition) -> Array:
	var out: Array = []
	var galaxy_seed: int = StarField.get_galaxy_seed() if StarField != null else 0
	for i in def.sites.size():
		var s: Dictionary = def.sites[i]
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null:
			continue
		var prm: Dictionary = sd.params.duplicate(true)
		prm.merge(s.get("params", {}), true)
		if not prm.has("entity"):
			continue
		var ent: Dictionary = prm["entity"]
		var key := SiteGenerator.site_key(def.id, i)
		var p: Vector3 = s.get("position", Vector3.ZERO)
		var radius := float(ent.get("radius", 0.0))
		var husks: Array = ent.get("husks", [])
		var objects: Array = []
		for k in int(ent.get("count", 1)):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([galaxy_seed, String(def.id), i, k])
			var ang := rng.randf() * TAU
			var at := p + Vector3(cos(ang), 0.0, sin(ang)) * sqrt(rng.randf()) * radius
			var look := ent.duplicate(true)
			for drop in ["count", "radius", "size_weights", "husks"]:
				look.erase(drop)
			look["site_key"] = key
			look["name"] = sd.display_name
			look["label"] = bool(ent.get("label", false)) and k == 0
			for f in ["good", "drops", "harvest_mult"]:   # natural §2-3: the good id and drop amounts are site data
				if prm.has(f):
					look[f] = prm[f]
			if not husks.is_empty():
				look["parts"] = husks[k % husks.size()]
			var tier := String(ent.get("tier", "")) if ent.has("tier") else _pick(rng, ent.get("size_weights", {}))
			var yaw := rng.randf() * TAU
			if radius <= 0.0:   # one object at the site faces the site heading (gate rings)
				yaw = deg_to_rad(float(s.get("heading_deg", 0.0)))
			objects.append({"x": at.x, "z": at.z, "yaw": yaw, "tier": tier, "look": look})
		var entry := {"type": "site_objects", "site_key": key, "center": [p.x, p.z], "objects": objects}
		if bool(prm.get("repopulates", false)):   # system-sites_natural.md §4: object k exists if k < population
			entry["repop"] = {"key": SiteStateStore.key(def.id, "site", i),
					"per_tick": float(prm.get("repop_per_tick", 0.0)),
					"max": mini(int(prm.get("population_max", objects.size())), objects.size()),
					"flat": bool(prm.get("repop_flat", false))}   # flat: richness 1 (mines refill in any location)
		out.append(entry)
	return out


## One `hazard_zone` entry per site with `params.zone` {kind, radius_m, dps, interval_sec, drag}
## (system-sites_hazard.md). No RNG draw. Built by `run` on the server only.
static func hazard_zones_of(def: LocationDefinition) -> Array:
	var out: Array = []
	for i in def.sites.size():
		var s: Dictionary = def.sites[i]
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null or not sd.params.has("zone"):
			continue
		var p: Vector3 = s.get("position", Vector3.ZERO)
		var e: Dictionary = (sd.params["zone"] as Dictionary).duplicate()
		e["type"] = "hazard_zone"
		e["center"] = [p.x, p.z]
		e["site_key"] = SiteGenerator.site_key(def.id, i)
		out.append(e)
	return out


## Server, on instance creation (system-sites_natural.md §4 step 2): each repopulating `site_objects`
## entry of `tables` keeps its first N objects, N from the store's catch-up. Returns those entries.
static func catch_up_sites(tables: Array, def: LocationDefinition, store: SiteStateStore) -> Array:
	var out: Array = []
	var rich := -1.0
	for e: Dictionary in tables:
		if not e.has("repop"):
			continue
		if rich < 0.0:
			var sys := LocationDirectory.system_of(def.id)
			rich = SiteGenerator.richness(def, SiteGenerator.system_stats(
					LocationDirectory.bodies_of(sys), String(sys), StarField.get_galaxy_seed()))
		var r: Dictionary = e["repop"]
		var n := store.catch_up(r.key, r.max, r.per_tick, 1.0 if r.get("flat", false) else rich, r.max)
		e["objects"] = (e["objects"] as Array).slice(0, n)
		out.append(e)
	return out


## Snapshot for SiteStateStore.watch: {row key: live SiteBody count} of each entry's site.
static func site_counts(registry: EntityRegistry, entries: Array) -> Dictionary:
	var live: Dictionary = {}
	for a in registry.query(&"asteroid"):
		if a is SiteBody and not (a as Node).is_queued_for_deletion():
			var sk := String((a as SiteBody).look.get("site_key", ""))
			live[sk] = int(live.get(sk, 0)) + 1
	var out: Dictionary = {}
	for e: Dictionary in entries:
		out[e["repop"]["key"]] = int(live.get(e["site_key"], 0))
	return out


## Server, on instance creation (system-sites_flotsam.md §4): one `site_objects` entry per flotsam id of
## the location kind, to append to the tables. Count: store.catch_up (first visit start_fraction x cap).
## Placement and contents: random on `rng` (the flotsam's own stream; null = randomized), never the
## location's spawn stream. Flotsam is not a site: no site_key, no discovery. Entry `flotsam`: {id, key}.
static func flotsam_of(def: LocationDefinition, store: SiteStateStore, rng: RandomNumberGenerator = null) -> Array:
	var out: Array = []
	var kind: LocationKind = ContentRegistry.get_location_kind(def.kind)
	if kind == null or kind.flotsam_table.is_empty():
		return out
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var cfg := SiteGenerator.config()
	var scfg := ContentRegistry.get_station_config()
	var sys := LocationDirectory.system_of(def.id)
	var stats := SiteGenerator.system_stats(LocationDirectory.bodies_of(sys), String(sys), StarField.get_galaxy_seed())
	var area := LocationDirectory.radius_of(def) * cfg.flotsam_area_fraction
	var feet := SiteGenerator._feet(def)
	for s: Dictionary in def.sites:
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd != null:
			feet.append([s.get("position", Vector3.ZERO), SiteGenerator.footprint(sd, scfg)])
	for w: FlotsamWeight in kind.flotsam_table:
		var fd: FlotsamDefinition = ContentRegistry.flotsam.get(String(w.flotsam_id))
		if fd == null:
			continue
		var scale := 1.0
		for m: SiteModifier in w.modifiers:
			var v: Variant = String(def.faction) if m.stat == "owner" else stats.get(m.stat, "")
			var hit := (float(v) >= m.min_value and float(v) <= m.max_value) if m.use_range \
				else str(v) == m.value and m.value != ""
			if hit:
				scale *= m.scale
		var cap := int(floor(w.cap * scale))
		var row := SiteStateStore.key(def.id, "flotsam", w.flotsam_id)
		var n := store.catch_up(row, cap, w.repop_per_tick, 1.0, roundi(w.start_fraction * cap))
		var objects: Array = []
		for _k in n:
			var at := SiteGenerator._place(rng, area, 0.0, feet, scfg, cfg.flotsam_place_tries)
			var look := fd.entity.duplicate(true)
			look["name"] = fd.display_name
			look["label"] = false
			look["flotsam_id"] = String(fd.id)
			look["hidden_until_scanned"] = fd.hidden_until_scanned
			look["loot"] = _roll_reward(rng, fd.reward)
			objects.append({"x": at.x, "z": at.z, "yaw": rng.randf() * TAU, "tier": "medium", "look": look})
		out.append({"type": "site_objects", "center": [0.0, 0.0], "objects": objects,
				"flotsam": {"id": String(fd.id), "key": row}})
	return out


static func _roll_reward(rng: RandomNumberGenerator, r: Dictionary) -> Dictionary:
	if r.has("goods"):
		var goods: Array = r["goods"]
		return {"good": goods[rng.randi_range(0, goods.size() - 1)],
				"units": rng.randi_range(int(r.get("units_min", 1)), int(r.get("units_max", 1)))}
	if r.has("credits_min"):
		return {"credits": rng.randi_range(int(r["credits_min"]), int(r.get("credits_max", r["credits_min"])))}
	return {}


## Snapshot for SiteStateStore.watch: {row key: live flotsam body count} of each flotsam entry.
static func flotsam_counts(registry: EntityRegistry, entries: Array) -> Dictionary:
	var live: Dictionary = {}
	for a in registry.query(&"asteroid"):
		if a is SiteBody and not (a as Node).is_queued_for_deletion():
			var id := String((a as SiteBody).look.get("flotsam_id", ""))
			if id != "":
				live[id] = int(live.get(id, 0)) + 1
	var out: Dictionary = {}
	for e: Dictionary in entries:
		out[e["flotsam"]["key"]] = int(live.get(e["flotsam"]["id"], 0))
	return out


## Spawns every entry of `tables` under `parent`. Stops at the budgets and warns
## once. `factory` is needed only for "ships" entries.
static func run(parent: Node3D, tables: Array, rng: RandomNumberGenerator,
		factory: ShipFactory, max_entities: int, max_ships: int) -> void:
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	var entities := 0
	var ships := 0
	var warned := false
	var stations := 0   # index of the next station of this site (its key is "<location id>#<n>")
	for entry: Dictionary in tables:
		var center := _xz(entry.get("center", [0.0, 0.0]))
		match String(entry.get("type", "")):
			"asteroids":
				var area := float(entry.get("area_radius", 1000.0))
				var weights: Dictionary = entry.get("size_weights", {})
				for _i in int(entry.get("count", 0)):
					if entities >= max_entities:
						warned = _warn_once(warned, parent)
						break
					var ang := rng.randf() * TAU
					var dist := sqrt(rng.randf()) * area
					var pos := center + Vector3(cos(ang), 0.0, sin(ang)) * dist
					spawn_asteroid(parent, pos, _pick(rng, weights), world_cfg)
					entities += 1
			"ships":
				if factory == null:
					continue
				var radius := float(entry.get("radius", 500.0))
				for _i in int(entry.get("count", 0)):
					if entities >= max_entities or ships >= max_ships:
						warned = _warn_once(warned, parent)
						break
					var ang := rng.randf() * TAU
					var pos := center + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf() * radius
					var ship := factory.spawn_ship(
						String(entry.get("ship_class", "axum-fighter-1")),
						String(entry.get("variant", "axum_fighter_patrol")),
						pos, String(entry.get("faction", "pirate")), false, {},
						String(entry.get("ai_profile", "default")), parent)
					if ship:
						ship.add_to_group("enemies")
						entities += 1
						ships += 1
			"traffic":   # non-hostile ships, flying the route by thrust (system-sites.md §10)
				if factory == null:
					continue
				var route: Array = (entry.get("route", []) as Array).map(func(a: Array) -> Vector3: return _xz(a))
				var e := float(entry.get("count", 0.0))
				var n := int(floor(e)) + (1 if rng.randf() < e - floor(e) else 0)
				var radius := float(entry.get("radius", 0.0))
				for k in n:
					if entities >= max_entities or ships >= max_ships:
						warned = _warn_once(warned, parent)
						break
					var at: Vector3 = route[k % route.size()] if not route.is_empty() else center
					var ang := rng.randf() * TAU
					var ship := factory.spawn_ship(String(entry.get("ship_class", "")),
						String(entry.get("variant", "")),
						at + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf() * radius,
						String(entry.get("faction", "")), false, {},
						String(entry.get("ai_profile", "default")), parent)
					if ship == null:
						continue
					var ai := ship.get_node_or_null("AIController") as AIController
					if ai != null and not route.is_empty():
						ai.route.assign(route)
						ai.route_index = (k + 1) % route.size()
					entities += 1
					ships += 1
			"site_objects":   # site entities (system-sites.md §6.1); placed at spawn only
				for o: Dictionary in entry.get("objects", []):
					if entities >= max_entities:
						warned = _warn_once(warned, parent)
						break
					spawn_asteroid(parent, Vector3(float(o["x"]), 0.0, float(o["z"])),
							String(o.get("tier", "medium")), world_cfg, 0, o.get("look", {}), float(o.get("yaw", 0.0)))
					entities += 1
			"hazard_zone":
				var z := HazardZone.new()
				z.name = "HazardZone"
				z.kind = String(entry.get("kind", "radiation"))
				z.radius_m = float(entry.get("radius_m", 1000.0))
				z.dps = float(entry.get("dps", 0.0))
				z.interval_sec = float(entry.get("interval_sec", 1.0))
				z.drag = float(entry.get("drag", 0.0))
				z.site_key = String(entry.get("site_key", ""))
				z.center = center
				parent.add_child(z)
			"station":
				# `station_type` is the old stub key. It is ignored.
				stations = int(entry.get("station_index", stations))
				if entry.get("hidden", false):
					stations += 1   # a hidden site (system-sites.md §6) keeps its index
					continue
				var loc_id: StringName = _location_id(parent)
				if entry.has("station_id"):
					# Authored station: one station, as before.
					var sdef: StationDefinition = ContentRegistry.get_station(StringName(entry["station_id"]))
					if sdef == null:
						push_warning("[LocationSpawner] Unknown station '%s'; skipped." % entry["station_id"])
						continue
					_build_station(parent, sdef, center, stations, &"", StationGenerator.site_key(loc_id, stations),
							String(entry.get("site_key", "")))
					stations += 1
				else:
					for planned in _plan_stations(parent, entry, stations):
						_build_station(parent, planned["definition"], center + (planned["center"] as Vector3),
								stations, planned["role"], planned["key"], String(entry.get("site_key", "")))
						stations += 1

## `net_id` > 0: a client replica with the server's id (system-netcode.md §5.3), frozen.
## `look` not empty: a site entity (SiteBody, system-sites.md §6.1); `look.hp` overrides the tier HP.
## `yaw`: spawn heading (radians).
static func spawn_asteroid(parent: Node3D, pos: Vector3, tier: String, world_cfg: WorldConfig,
		net_id: int = 0, look: Dictionary = {}, yaw: float = 0.0) -> Asteroid:
	var asteroid: Asteroid = Asteroid.new() if look.is_empty() else (Mine.new() if look.has("mine") else SiteBody.new())
	if not look.is_empty():
		(asteroid as SiteBody).look = look
	asteroid.net_id = net_id
	if net_id != 0:
		asteroid.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		asteroid.freeze = true
	asteroid.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, 0.0, pos.z))   # spawn placement only
	var hp: float = float(look.get("hp", world_cfg.asteroid_hp.get(tier, 100.0)))
	asteroid.hull_hp = hp
	asteroid.hull_max = hp
	asteroid.size_tier = tier
	var d: Dictionary = world_cfg.debris
	asteroid._debris_count_min = int(d.get("count_min", 2))
	asteroid._debris_count_max = int(d.get("count_max", 5))
	asteroid._debris_speed_min = float(d.get("speed_min", 40.0))
	asteroid._debris_speed_max = float(d.get("speed_max", 160.0))
	asteroid._debris_lifetime = float(d.get("lifetime", 3.5))
	parent.add_child(asteroid)
	asteroid.setup_mesh(float(world_cfg.asteroid_scale.get(tier, 1.0)))
	return asteroid


static func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for v in weights.values():
		total += float(v)
	if total <= 0.0:
		return "medium"
	var roll := rng.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return String(k)
	return String(weights.keys()[-1])


static func _xz(a: Array) -> Vector3:
	return Vector3(float(a[0]), 0.0, float(a[1])) if a.size() >= 2 else Vector3.ZERO


static func _warn_once(warned: bool, parent: Node) -> bool:
	if not warned:
		push_warning("[LocationSpawner] Entity budget reached in %s; spawn table stopped." % parent.name)
	return true


## Builds one station named Station_<n> with its key. Both server and client run this.
static func _build_station(parent: Node3D, sdef: StationDefinition, at: Vector3, index: int,
		role: StringName, key: String, site_key: String = "") -> void:
	var st := Station.build(parent, sdef, at, "Station_%d" % index)
	if st == null:
		return
	st.station_key = key
	st.site_key = site_key
	st.role = role
	st.announce_economy()   # server: EconomyService makes the market; a client has no listener


static func _location_id(parent: Node) -> StringName:
	return (parent as LocationInstance).definition.id if parent is LocationInstance else &"default"


## Generated stations of a site, from the entry (system-stations.md §13.7). Same result on the
## server and on a client: the plan uses its own RNG, seeded from the galaxy seed and location id.
static func _plan_stations(parent: Node, entry: Dictionary, first_index: int) -> Array[Dictionary]:
	var def: LocationDefinition = (parent as LocationInstance).definition if parent is LocationInstance else null
	var galaxy_seed: int = StarField.get_galaxy_seed() if StarField != null else 0
	var roles: Array[StationRoleDefinition] = []
	for r in ContentRegistry.station_roles.values():
		roles.append(r)
	var modules: Array[StationModuleDefinition] = []
	for m in ContentRegistry.station_modules.values():
		modules.append(m)
	# A faction with no core of its own is built from the fallback kit inside the generator.
	var faction: StringName = StringName(entry.get("faction", def.faction if def != null else &""))
	var orch: Dictionary = (ResourceLoader.load("res://data/world_config.tres") as WorldConfig).orchestrator
	if first_index == 0 and def != null and String(def.id) == orch.get("start_location_id", "") and orch.has("start_station_role"):
		entry = entry.duplicate()
		entry["first_role"] = orch["start_station_role"]   # the player starts at a market and repair (system-economy.md §13)
	return StationGenerator.plan_site(_location_id(parent), galaxy_seed, _planet_type(def), entry,
			faction, ContentRegistry.get_station_config(), roles, modules, first_index)


## Type of the planet the station site orbits. The definition keeps only the planet index
## (`owner_body`); the type is in the backdrop's planet list. "" if unknown.
static func _planet_type(def: LocationDefinition) -> String:
	if def == null or not def.owner_body.is_valid_int():
		return ""
	var planets: Array = def.backdrop.get("planets", [])
	var i := int(def.owner_body)
	return String((planets[i] as Dictionary).get("planet_type", "")) if i >= 0 and i < planets.size() else ""
