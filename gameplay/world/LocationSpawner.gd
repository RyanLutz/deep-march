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
	var clear := {}   # site centre -> radius its ships keep out of (a hollow asteroid, system-hollow_asteroid.md)
	var hub_role := SiteGenerator.start_hub_role(def)   # search start: its first large station (system-start_systems.md)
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
		if hub_role != &"" and sd.size_class == "large":
			e["first_role"] = hub_role
			hub_role = &""
		index += 1
		if visible.is_valid() and not visible.call(e["site_key"]):
			e["hidden"] = true
		# A hideout owner may have fixed layouts in place of the generated one (system-pirates.md).
		var fd := ContentRegistry.get_faction(String(e["faction"]))
		if fd != null and not fd.hideout_stations.is_empty() and SiteGenerator.is_hideout(def) and not e.has("station_id"):
			# Own hash, the same on the server and a client; no generation stream moves.
			e["station_id"] = fd.hideout_stations[posmod(hash([StarField.get_galaxy_seed(), String(def.id), "/hideout_layout"]), fd.hideout_stations.size())]
		var sdef := ContentRegistry.get_station(StringName(e.get("station_id", ""))) if e.has("station_id") else null
		if sdef != null and sdef.hollow_size != &"" and not HollowRock.config().size_info(sdef.hollow_size).is_empty():
			clear[str(e["center"])] = float(HollowRock.config().size_info(sdef.hollow_size)["outer_radius_m"]) * 1.3 + 100.0
		out.append(e)
	for e: Dictionary in def.spawn_tables:
		var x: Dictionary = _resolve(e, def) if e.has("owner") or e.has("at_site") else e
		var ck := str(x.get("center", [0.0, 0.0]))
		if String(x.get("type", "")) == "ships" and clear.has(ck):   # guards start outside the shell
			x = x.duplicate()
			x["min_radius"] = maxf(float(x.get("min_radius", 0.0)), clear[ck])
			x["radius"] = maxf(float(x.get("radius", 500.0)), float(x["min_radius"]) + 400.0)
		out.append(x)
	out.append_array(traffic_of(def))
	out.append_array(site_objects_of(def))
	out.append_array(fields_of(def))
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


## One `traffic` entry per traffic site (system-sites_traffic.md), after the spawn tables so their
## draws do not move. Type: params.traffic_type (TrafficType), which gives the ship class (first match
## on kind and owner), AI profile, stop times and route rule. Faction: site owner, else location
## owner, else params.default_faction; none = no ships (a patrol checkpoint needs an owner). Routes
## (each a loop of nodes [x, z, dwell]): trade = entry point to station and station to station
## (gates are nodes too); industry = station to the near edge of a resource site; patrol = a loop of
## params.waypoints points on the params.footprint_m circle. Trade and industry need a station.
## No RNG draw here.
static func traffic_of(def: LocationDefinition) -> Array:
	var out: Array = []
	var stations: Array = []    # station site positions
	var gates: Array = []       # gate site positions (trade nodes)
	var resources: Array = []   # [site id, position, entity radius]
	for si in def.sites.size():
		var s: Dictionary = def.sites[si]
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null:
			continue
		var p: Vector3 = s.get("position", Vector3.ZERO)
		match sd.category:
			"station": stations.append(p)
			"gate": gates.append(p)
			_:
				var fld := SiteGenerator.site_field(def, si)
				resources.append([sd.id, p, float(fld["radius"]) if not fld.is_empty() \
						else float((sd.params.get("entity", {}) as Dictionary).get("radius", 0.0))])
	for s: Dictionary in def.sites:
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null or sd.category != "traffic":
			continue
		var prm: Dictionary = sd.params.duplicate()
		prm.merge(s.get("params", {}), true)
		var tt: TrafficType = ContentRegistry.traffic_types.get(String(prm.get("traffic_type", "")))
		var faction := StringName(s.get("owner", &""))
		if faction == &"":
			faction = def.faction if def.faction != &"" else StringName(prm.get("default_faction", ""))
		var curve: Curve = prm.get("ships_curve")
		if tt == null or faction == &"" or curve == null:
			continue
		var ships := traffic_mix(tt, def.kind, faction)
		var p: Vector3 = s.get("position", Vector3.ZERO)
		if prm.get("around_station", false) and not stations.is_empty():   # local traffic: a loop you can see from the station
			p = stations[out.filter(func(e: Dictionary) -> bool: return e.traffic_type == "local").size() % stations.size()]   # hub first
		var routes: Array = []
		var st := func(v: Vector3) -> Array: return [v.x, v.z, tt.station_dwell_sec]
		var nd := func(v: Vector3) -> Array: return [v.x, v.z, tt.node_dwell_sec]
		match tt.route:
			"trade":
				var nodes: Array = stations + gates
				if not stations.is_empty():
					for i in nodes.size() if nodes.size() > 2 else nodes.size() - 1:
						routes.append([st.call(nodes[i]), st.call(nodes[(i + 1) % nodes.size()])])
					for i in stations.size():
						if not def.entry_points.is_empty():
							var e: Vector3 = def.entry_points[i % def.entry_points.size()].get("position", Vector3.ZERO)
							routes.append([nd.call(e), st.call(stations[i])])
			"industry":
				for r: Array in resources:
					if not (StringName(r[0]) in tt.resource_sites):
						continue
					for sp: Vector3 in stations:
						var rp: Vector3 = r[1]
						routes.append([st.call(sp), nd.call(rp + (sp - rp).normalized() * float(r[2]))])
			"patrol":
				var n := int(prm.get("waypoints", 0))
				var rad := float(prm.get("footprint_m", 0.0))
				var h := deg_to_rad(float(s.get("heading_deg", 0.0)))
				var loop: Array = []
				for k in n:
					var a := h + TAU * k / n
					loop.append(nd.call(p + Vector3(cos(a), 0.0, sin(a)) * rad))
				if not loop.is_empty():
					routes.append(loop)
		if ships.is_empty() or routes.is_empty():
			continue
		out.append({
			"type": "traffic", "traffic_type": String(tt.id), "center": [p.x, p.z], "routes": routes,
			"count": curve.sample(def.local_population),
			"radius": float(prm.get("spawn_radius_m", 0.0)),
			"ships": ships, "first": absi(hash([def.id, out.size()])) % ships.size(),
			"ai_profile": tt.ai_profile, "faction": faction,
			"skill_mix": tt.skill_mix, "commander_skill": tt.commander_skill, "drop": String(tt.drop_flotsam),
		})
	return out


## The ship mix of a traffic type at one place: the entries that match `kind` and `owner` (empty = any). Entries
## that name this owner replace the general ones. Repeat an entry to make it more common.
static func traffic_mix(tt: TrafficType, kind: StringName, faction: StringName) -> Array:
	var fit := tt.ships.filter(func(c: Dictionary) -> bool:
		return String(c.get("kind", "")) in ["", String(kind)] and String(c.get("owner", "")) in ["", String(faction)])
	var own := fit.filter(func(c: Dictionary) -> bool: return String(c.get("owner", "")) != "")
	return own if not own.is_empty() else fit


## One `site_objects` entry per site with `params.entity` (system-sites.md §6.1, S12), after the traffic
## entries. Object k of site i scatters on its own RNG, hash([galaxy seed, location id, i, k]), so no
## other draw moves. Each object: x, z, yaw, tier (sphere) and look (SiteBody data).
static func site_objects_of(def: LocationDefinition) -> Array:
	var out: Array = []
	var galaxy_seed: int = StarField.get_galaxy_seed() if StarField != null else 0
	var loc_rich := -1.0   # location richness and strange system flag, computed on first use
	var strange_sys := false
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
		# Generated asteroids (system-asteroids.md): richness and type of each body, own streams.
		var rocky := sd.category == "natural" and String(ent.get("shape", "sphere")) == "sphere" \
				and not (ent.has("tint") or ent.has("glow"))
		var lean := 0.0
		if rocky:
			if loc_rich < 0.0:
				loc_rich = location_richness(def)
				strange_sys = SiteGenerator.has_strange_planet(String(LocationDirectory.system_of(def.id)))
			var lr := RandomNumberGenerator.new()
			lr.seed = hash(key + "/lean")
			lean = lr.randf_range(-1.0, 1.0)
		for k in int(ent.get("count", 1)):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([galaxy_seed, String(def.id), i, k])
			var ang := rng.randf() * TAU
			var at := p + Vector3(cos(ang), 0.0, sin(ang)) * sqrt(rng.randf()) * radius
			var look := ent.duplicate(true)
			for drop in ["count", "radius", "size_weights", "husks", "rock"]:
				look.erase(drop)
			look["site_key"] = key
			look["name"] = sd.display_name
			if rocky:
				var ar := RandomNumberGenerator.new()
				ar.seed = hash([key, k, "/asteroid"])
				var gen := AsteroidMeshBuilder.config()
				look["obj_index"] = k
				look["richness"] = clampf(loc_rich + lean * gen.lean_gain + ar.randfn(0.0, gen.spread), 0.0, 1.0)
				var type := String(ent.get("asteroid_type", "rock"))
				var chance := ar.randf()
				if def.kind == &"strange_planet" or (type == "rock" and strange_sys and chance < gen.strange_fraction):
					type = "strange"
				look["asteroid_type"] = type
			look["label"] = bool(ent.get("label", false)) and k == 0
			for f in ["good", "drops", "harvest_mult"]:   # natural §2-3: the good id and drop amounts are site data
				if prm.has(f):
					look[f] = prm[f]
			if not husks.is_empty():
				look["parts"] = husks[k % husks.size()]
			var kit_owner := String(s.get("owner", ""))
			kit_parts(look, k, hash([galaxy_seed, String(def.id), i, k, "kit"]), kit_owner if kit_owner != "" else String(def.faction))
			var rock: Dictionary = ent.get("rock", {})   # a share of the bodies is a generated rock (system-sites_kits.md)
			var rock_rng := RandomNumberGenerator.new()
			rock_rng.seed = hash([key, k, "/rock"])
			var is_rock := not rock.is_empty() and rock_rng.randf() < float(rock.get("share", 0.0))
			if is_rock:
				if loc_rich < 0.0:
					loc_rich = location_richness(def)
				for f in ["kit", "parts", "kit_look", "kit_seed"]:
					look.erase(f)
				look.merge({"shape": "sphere", "asteroid_type": "rock", "obj_index": k,
						"richness": clampf(loc_rich + rock_rng.randfn(0.0, AsteroidMeshBuilder.config().spread), 0.0, 1.0)}, true)
				look["good"] = rock.get("good", look.get("good", ""))
			if look.has("asteroid_type"):
				Mining.stamp(look)
			if bool(prm.get("wreck", false)):   # derelict §Technology, §Traps: own seed, same on every visit
				_wreck_look(look, hash([galaxy_seed, String(def.id), i, k, "wreck"]), String(WreckRoll.config().site_wreck_faction))
				var fw: Dictionary = prm.get("force_wreck", {})   # authored test site: fixed rolls (start_systems 9b)
				if not fw.is_empty():
					look["tech"] = String(fw.get("tech", ""))
					if bool(fw.get("trap", false)):
						look["trap"] = WreckRoll.config().trap.duplicate()
					else:
						look.erase("trap")
			var tier := String(ent.get("tier", "")) if ent.has("tier") else _pick(rng, ent.get("size_weights", {}))
			if is_rock:
				tier = String(rock.get("tier", "small"))
			var yaw := rng.randf() * TAU
			if radius <= 0.0:   # one object at the site faces the site heading (gate rings)
				yaw = deg_to_rad(float(s.get("heading_deg", 0.0)))
			objects.append({"x": at.x, "z": at.z, "yaw": yaw, "tier": tier, "look": look})
		var entry := {"type": "site_objects", "site_key": key, "center": [p.x, p.z], "objects": objects}
		if bool(prm.get("wreck", false)):   # derelict §Population: a count that only falls (per_tick 0), first N exist
			entry["repop"] = {"key": SiteStateStore.key(def.id, "site", i), "per_tick": 0.0,
					"max": objects.size(), "flat": true}
		elif bool(prm.get("repopulates", false)):   # system-sites_natural.md §4: object k exists if k < population
			entry["repop"] = {"key": SiteStateStore.key(def.id, "site", i),
					"per_tick": float(prm.get("repop_per_tick", 0.0)),
					"max": mini(int(prm.get("population_max", objects.size())), objects.size()),
					"flat": bool(prm.get("repop_flat", false))}   # flat: richness 1 (mines refill in any location)
		out.append(entry)
	return out


## One `asteroid_field` entry per site with `params.field` (system-asteroids/system-asteroid_fields.md): the
## rolled radius and density, the look every rock shares, the richness inputs and the repopulation row. Pure and
## deterministic: a remote client builds the same entries from the definition. No RNG stream is used.
static func fields_of(def: LocationDefinition) -> Array:
	var out: Array = []
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	var loc_rich := -1.0
	var strange_sys := false
	for i in def.sites.size():
		var s: Dictionary = def.sites[i]
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd == null or not sd.params.has("field"):
			continue
		var prm: Dictionary = sd.params.duplicate(true)
		var over: Dictionary = (s.get("params", {}) as Dictionary).duplicate()
		var fld: Dictionary = (prm["field"] as Dictionary).duplicate()
		fld.merge(over.get("field", {}), true)   # an authored site overrides single field keys
		over.erase("field")
		prm.merge(over, true)
		var roll := SiteGenerator.site_field(def, i)
		var key := SiteGenerator.site_key(def.id, i)
		var p: Vector3 = s.get("position", Vector3.ZERO)
		if loc_rich < 0.0:
			loc_rich = location_richness(def)
			strange_sys = SiteGenerator.has_strange_planet(String(LocationDirectory.system_of(def.id)))
		var lr := RandomNumberGenerator.new()
		lr.seed = hash(key + "/lean")
		var look := {"shape": "sphere", "site_key": key, "name": sd.display_name,
				"asteroid_type": String(fld.get("asteroid_type", "rock"))}
		for f in ["destructible", "harvest"]:
			if fld.has(f):
				look[f] = fld[f]
		for f in ["good", "drops", "harvest_mult"]:   # natural §2-3
			if prm.has(f):
				look[f] = prm[f]
		var rocks := AsteroidFieldGen.rocks(key, float(roll["radius"]), float(roll["density"]),
				fld.get("size_weights", {}), world_cfg)
		var entry := {"type": "asteroid_field", "site_key": key, "center": [p.x, p.z],
				"radius": float(roll["radius"]), "density": float(roll["density"]),
				"size_weights": fld.get("size_weights", {}), "look": look,
				"rich": loc_rich, "lean": lr.randf_range(-1.0, 1.0), "strange_sys": strange_sys,
				"strange_kind": def.kind == &"strange_planet", "rocks": rocks.size()}
		if bool(prm.get("repopulates", false)):
			var frac := float(prm.get("repop_frac", AsteroidFieldGen.config().repop_frac))
			entry["repop"] = {"key": SiteStateStore.key(def.id, "site", i), "per_tick": frac * rocks.size(),
					"max": rocks.size(), "flat": false}
		out.append(entry)
	return out


## One `hazard_zone` entry per site with `params.zone` {kind, radius_m, dps, interval_sec, drag_max, falloff, noise, look}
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


## Richness L (0..1) of a location (system-sites_natural.md §4).
static func location_richness(def: LocationDefinition) -> float:
	var sys := LocationDirectory.system_of(def.id)
	return SiteGenerator.richness(def, SiteGenerator.system_stats(
			LocationDirectory.bodies_of(sys), String(sys), StarField.get_galaxy_seed()))


## Starts the build of the system's asteroid meshes (worker threads) for the instance `parent` when `tables`
## have generated asteroids; the first asteroid that needs them waits (system-asteroids.md).
static func request_asteroid_meshes(parent: Node, tables: Array) -> void:
	var inst := parent as LocationInstance
	if inst == null or inst.definition == null:
		return
	for e: Dictionary in tables:   # hollow asteroid shells build on the worker threads meanwhile
		var sdef := ContentRegistry.get_station(StringName(e.get("station_id", ""))) if e.get("type") == "station" and e.has("station_id") else null
		if sdef != null and sdef.hollow_size != &"" and not e.get("hidden", false):
			HollowRock.request(sdef, StationGenerator.site_key(inst.definition.id, int(e.get("station_index", 0))))
	var wanted := false
	for e: Dictionary in tables:
		if String(e.get("type", "")) in ["asteroids", "asteroid_field"]:
			wanted = true
		elif String(e.get("type", "")) == "site_objects":
			for o: Dictionary in e.get("objects", []):
				wanted = wanted or (o.get("look", {}) as Dictionary).has("asteroid_type")
	if not wanted:
		return
	var sys := String(LocationDirectory.system_of(inst.definition.id))
	var gs: int = StarField.get_galaxy_seed() if StarField != null else 0
	AsteroidMeshBuilder.request(sys, gs, false)
	AsteroidMeshBuilder.request(sys, gs, true)   # crystalline and strange rocks


## Server, on instance creation (system-sites_natural.md §4 step 2): each repopulating `site_objects`
## entry of `tables` keeps its first N objects, N from the store's catch-up. Returns those entries.
static func catch_up_sites(tables: Array, def: LocationDefinition, store: SiteStateStore) -> Array:
	var out: Array = []
	var rich := -1.0
	for e: Dictionary in tables:
		if not e.has("repop"):
			continue
		if rich < 0.0:
			rich = location_richness(def)
		var r: Dictionary = e["repop"]
		var n := store.catch_up(r.key, r.max, r.per_tick, 1.0 if r.get("flat", false) else rich, r.max)
		if e.get("type", "") == "asteroid_field":
			e["population"] = n   # the field keeps the rocks with rank under n (system-asteroid_fields.md §7)
		else:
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
		if e.get("type", "") == "asteroid_field":
			out[e["repop"]["key"]] = int(e.get("population", e["rocks"]))   # no field node: the entry's count
			for f in registry.query(&"asteroid_field"):
				if (f as AsteroidField).site_key == e["site_key"]:
					out[e["repop"]["key"]] = (f as AsteroidField).alive()
			continue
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
		var per_tick := WreckRoll.war_rate(sys, StarField.get_galaxy_seed()) if fd.war_driven else w.repop_per_tick
		var n := store.catch_up(row, cap, per_tick, 1.0, roundi(w.start_fraction * cap))
		var objects: Array = []
		for k in n:
			var at := SiteGenerator._place(rng, area, 0.0, feet, scfg, cfg.flotsam_place_tries)
			var look := _flotsam_look(fd, rng)
			if fd.war_driven:
				_war_husk_look(look, fd, def, k, stats)
			objects.append({"x": at.x, "z": at.z, "yaw": rng.randf() * TAU, "tier": "medium", "look": look})
		out.append({"type": "site_objects", "center": [0.0, 0.0], "objects": objects,
				"flotsam": {"id": String(fd.id), "key": row}})
	return out


## War husk k (derelict §war rate): seeded owner (pirate or the local faction) and parts; same k, same wreck.
static func _war_husk_look(look: Dictionary, fd: FlotsamDefinition, def: LocationDefinition, k: int, _stats: Dictionary) -> void:
	var seed_v := hash([StarField.get_galaxy_seed(), String(def.id), "war_husk", k])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var c := WreckRoll.config()
	var faction := String(c.war_pirate_faction) if rng.randf() < c.war_pirate_share else String(def.faction)
	var husks: Array = fd.entity.get("husks", [])
	if not husks.is_empty():
		look["parts"] = husks[rng.randi() % husks.size()]
	if fd.entity.has("kit_roll"):   # the same wreck on every visit
		look["kit_roll"] = fd.entity["kit_roll"]
	kit_parts(look, k, seed_v, faction)
	_wreck_look(look, seed_v, faction)


## Final part list of a kit body (system-sites_kits.md): `kit_sets` (set k) or `kit_roll` (from `kit_seed`).
## `kit_faction` "owner" becomes the owner's id. The replicated look holds the result only.
static func kit_parts(look: Dictionary, k: int, kit_seed: int, owner_faction: String) -> void:
	if String(look.get("kit_faction", "")) == "owner":
		look["kit_faction"] = owner_faction
	if look.has("kit_sets"):
		var sets: Array = look["kit_sets"]
		look["parts"] = sets[posmod(k, sets.size())]
		look.erase("kit_sets")
	if look.has("kit_roll"):
		var data: Dictionary = look["kit_roll"]
		look["parts"] = SiteKit.roll(data, kit_seed)
		look["kit_seed"] = kit_seed & 0x7fffffff
		look["gap_max"] = data.get("gap_max", 0.0)
		look["tilt_deg"] = data.get("tilt_deg", 0.0)
		look.erase("kit_roll")


## Fills `look` with the roll of one wreck (tech id, trap) from `roll_seed`.
static func _wreck_look(look: Dictionary, roll_seed: int, faction: String) -> void:
	var r := WreckRoll.roll([roll_seed], faction, (look.get("parts", []) as Array).size())
	look["owner"] = faction
	look["tech"] = r["tech"]
	if not (r["trap"] as Dictionary).is_empty():
		look["trap"] = r["trap"]


static func _flotsam_look(fd: FlotsamDefinition, rng: RandomNumberGenerator) -> Dictionary:
	var look := fd.entity.duplicate(true)
	look["name"] = fd.display_name
	look["label"] = false
	look["flotsam_id"] = String(fd.id)
	look["hidden_until_scanned"] = fd.hidden_until_scanned
	look["loot"] = _roll_reward(rng, fd.reward)
	if not fd.war_driven:   # a war husk gets its parts from its own seed (_war_husk_look)
		kit_parts(look, rng.randi(), rng.randi(), "")
	return look


## Server, on the instance bus's ship_destroyed (system-sites_traffic.md, Interaction): a traffic ship
## whose type has drop_flotsam leaves one flotsam body of that type where it died (not when lost past
## the boundary). Contents rolled on a random stream. The drop is outside the flotsam_table, so it
## is not counted or saved: it goes with the instance, like the ambient traffic.
static func _drop_cargo(ship: Node, pos: Vector3, _faction: String, _damage_type: String, parent: Node3D) -> void:
	if not is_instance_valid(ship) or not ship.has_meta(&"cargo_drop") or String(ship.get_meta(&"death_cause", "")) == "lost":
		return
	var fd: FlotsamDefinition = ContentRegistry.flotsam.get(String(ship.get_meta(&"cargo_drop")))
	ship.remove_meta(&"cargo_drop")   # once
	if fd == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var look := _flotsam_look(fd, rng)
	var yaw := rng.randf() * TAU
	(func() -> void:   # deferred: ship_destroyed can come from a physics callback
		if is_instance_valid(parent):
			spawn_asteroid(parent, Vector3(pos.x, 0.0, pos.z), "medium",
					ResourceLoader.load("res://data/world_config.tres"), 0, look, yaw)).call_deferred()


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
	request_asteroid_meshes(parent, tables)
	var entities := 0
	var ships := 0
	var warned := false
	var loose := 0      # index of the next spawn-table rock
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
					spawn_asteroid(parent, pos, _pick(rng, weights), world_cfg, 0, _loose_look(parent, loose))
					loose += 1
					entities += 1
			"ships":
				if factory == null:
					continue
				var radius := float(entry.get("radius", 500.0))
				var min_radius := float(entry.get("min_radius", 0.0))   # keeps spawns off a solid centre
				for _i in int(entry.get("count", 0)):
					if entities >= max_entities or ships >= max_ships:
						warned = _warn_once(warned, parent)
						break
					var ang := rng.randf() * TAU
					var pos := center + Vector3(cos(ang), 0.0, sin(ang)) * lerpf(min_radius, radius, rng.randf())
					var ship := factory.spawn_ship(
						String(entry.get("ship_class", "axum-fighter-1")),
						String(entry.get("variant", "axum_fighter_patrol")),
						pos, String(entry.get("faction", "")), false, ShipFactory.NPC_DRAW,
						String(entry.get("ai_profile", "default")), parent)
					if ship:
						ship.add_to_group("enemies")
						entities += 1
						ships += 1
			"traffic":   # non-hostile ships, flying their route by thrust (system-sites_traffic.md)
				if factory == null:
					continue
				var routes: Array = entry.get("routes", [])
				var e := float(entry.get("count", 0.0))
				var n := int(floor(e)) + (1 if rng.randf() < e - floor(e) else 0)
				var radius := float(entry.get("radius", 0.0))
				var drop := String(entry.get("drop", ""))
				if drop != "" and not parent.has_meta(&"cargo_drop_hooked"):
					parent.set_meta(&"cargo_drop_hooked", true)
					LocationEventBus.of(parent).ship_destroyed.connect(LocationSpawner._drop_cargo.bind(parent))
				var group: Array = []
				for k in n:
					if entities >= max_entities or ships >= max_ships:
						warned = _warn_once(warned, parent)
						break
					var route: Array = routes[k % routes.size()]
					var j := (k / routes.size()) % route.size()
					# Spawn mid-leg (never on a station node), heading for the next node.
					var at := _xz(route[j]).lerp(_xz(route[(j + 1) % route.size()]), 0.5)
					var ang := rng.randf() * TAU
					var mix: Array = entry.get("ships", [])
					var pick: Dictionary = mix[(int(entry.get("first", 0)) + k) % mix.size()]
					var ship := factory.spawn_ship(String(pick.get("ship_class", "")),
						String(pick.get("variant", "")),
						at + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf() * radius,
						String(entry.get("faction", "")), false, ShipFactory.NPC_DRAW,
						String(entry.get("ai_profile", "default")), parent)
					if ship == null:
						continue
					var mix_of_type: Dictionary = entry.get("skill_mix", {})
					if not mix_of_type.is_empty():
						Pilots.assign(ship, int(ship.pilot.get("seed", 0)), mix_of_type)
					ship.set_meta(&"traffic_type", String(entry.get("traffic_type", "")))
					if drop != "":
						ship.set_meta(&"cargo_drop", drop)
					var ai := ship.get_node_or_null("AIController") as AIController
					if ai != null:
						ai.route.assign(route.map(func(a: Array) -> Vector3: return _xz(a)))
						ai.route_dwell.assign(route.map(func(a: Array) -> float: return float(a[2])))
						ai.route_index = (j + 1) % route.size()
					group.append(ship)
					entities += 1
					ships += 1
				_make_group(parent, String(entry.get("faction", "")), String(entry.get("traffic_type", "")), group,
						StringName(entry.get("commander_skill", &"")))
			"site_objects":   # site entities (system-sites.md §6.1); placed at spawn only
				for o: Dictionary in entry.get("objects", []):
					if entities >= max_entities:
						warned = _warn_once(warned, parent)
						break
					spawn_asteroid(parent, Vector3(float(o["x"]), 0.0, float(o["z"])),
							String(o.get("tier", "medium")), world_cfg, 0, o.get("look", {}), float(o.get("yaw", 0.0)))
					entities += 1
			"asteroid_field":   # rocks drawn, bodies on demand (system-asteroid_fields.md §5)
				var fnode := AsteroidField.new()
				fnode.name = "AsteroidField_%d" % entities
				fnode.setup(entry, world_cfg, bool(entry.get("replica", false)))
				parent.add_child(fnode)
			"hazard_zone":
				var z := HazardZone.new()
				z.name = "HazardZone"
				z.kind = String(entry.get("kind", "radiation"))
				z.radius_m = float(entry.get("radius_m", 1000.0))
				z.dps = float(entry.get("dps", 0.0))
				z.interval_sec = float(entry.get("interval_sec", 1.0))
				z.drag_max = float(entry.get("drag_max", 0.0))
				z.entry = entry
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
	var built_in := parent as LocationInstance
	if built_in != null and built_in.definition != null:   # no build of this system left running
		AsteroidMeshBuilder.wait_system(String(LocationDirectory.system_of(built_in.definition.id)))


## The ships of one traffic entry are one AI group when their faction has a doctrine for that type
## (system-ai_commander.md §5). The ships of another faction in the entry are left alone.
# ponytail: one group per entry, spread over its routes; split by route if a convoy must start together
static func _make_group(parent: Node, faction: String, group_type: String, ships: Array, commander_skill := &"") -> void:
	var f := ContentRegistry.get_faction(faction)
	var doctrine := ContentRegistry.get_doctrine(StringName(f.doctrines.get(group_type, ""))) if f != null else null
	if doctrine != null and not ships.is_empty():
		Commander.create(parent, faction, doctrine, ships, commander_skill)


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
	var diameter := world_cfg.asteroid_diameter(tier, asteroid._mesh_pick())   # position (or look) is set above
	var hp: float = float(look.get("hp", world_cfg.asteroid_health(tier, diameter)))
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
	asteroid.setup_mesh(diameter / 10.0)
	return asteroid


## The look of rock `k` of the `asteroids` spawn tables: ore as in a field rock (system-mining.md §4.1), no site.
## Own RNG, so the placement draws do not move. Drops are those of the asteroid field site.
static func _loose_look(parent: Node, k: int) -> Dictionary:
	var gen := AsteroidMeshBuilder.config()
	var inst := parent as LocationInstance
	var def: LocationDefinition = inst.definition if inst != null else null
	var ar := RandomNumberGenerator.new()
	var id := hash([String(def.id) if def != null else "", k, "/loose"])
	ar.seed = id
	var look := {"shape": "sphere", "site_key": "", "name": "Asteroid", "asteroid_type": "rock", "obj_index": id,
			"richness": clampf((location_richness(def) if def != null else gen.plain_richness) + ar.randfn(0.0, gen.spread), 0.0, 1.0)}
	var field: SiteDefinition = ContentRegistry.sites.get("asteroid_field")
	if field != null:
		for f in ["good", "drops", "harvest_mult"]:
			look[f] = field.params[f]
	Mining.stamp(look)
	return look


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
	var st := Station.build(parent, sdef, at, "Station_%d" % index, key)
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
