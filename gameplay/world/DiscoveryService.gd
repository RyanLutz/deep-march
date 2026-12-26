extends Node
class_name DiscoveryService

## Site discovery (system-sites.md §6, S4). Server child of Session. Keeps each player's
## discovered sites and visited locations on the PlayerRecord, sends the client only the
## visible sites, and runs the placeholder discovery by approach.

var _cfg: SitesConfig
var _acc: float = 0.0


func _ready() -> void:
	_cfg = SiteGenerator.config()


## Visible to `rec`: discovered, or owned by an allied faction.
## ponytail: allied = same faction or a SitesConfig.visible_owners entry (neutral); no faction
## relation data yet (friendly.md). Add relations here.
static func is_visible(rec: PlayerRecord, def: LocationDefinition, index: int) -> bool:
	if rec.discovered_sites.has(SiteGenerator.site_key(def.id, index)):
		return true
	var owner := StringName((def.sites[index] as Dictionary).get("owner", &""))
	return owner != &"" and (String(owner) == rec.faction or owner in SiteGenerator.config().visible_owners)


## Keys of the sites of `def` that `rec` may see.
static func visible_keys(rec: PlayerRecord, def: LocationDefinition) -> Array:
	var out: Array = []
	for i in def.sites.size():
		if is_visible(rec, def, i):
			out.append(SiteGenerator.site_key(def.id, i))
	return out


static func _definition(rec: PlayerRecord) -> LocationDefinition:
	if rec.bus == null or not is_instance_valid(rec.bus):
		return null
	var inst := rec.bus.get_parent() as LocationInstance
	return inst.definition if inst != null else null


## The peer entered `rec.bus` (Session._place, before client_enter): mark the location
## visited and send the visited ids and the visible site keys of the location.
func on_peer_moved(rec: PlayerRecord) -> void:
	var def := _definition(rec)
	if def == null:
		return
	rec.visited_locations[String(def.id)] = true
	rec.location_pips.erase(String(def.id))   # an entered pip is a named location now
	rec.scanned_objects.clear()               # net ids of the instance left
	rec.ore_scans.clear()
	var args := [rec.visited_locations.keys(), visible_keys(rec, def), rec.location_pips.keys()]
	Session.to_peer(rec.peer_id, PlayerState.client_set_discovery, args, true, var_to_bytes(args).size())
	var gi := GateNetwork.gate_site_index(def)
	if gi >= 0 and is_visible(rec, def, gi):   # an allied gate is found on entry
		note_gate(rec, def)
	send_gate_codes(rec)


## Ancient gate codes, found common gates to the client (system-sites_gate.md §3, §4).
static func send_gate_codes(rec: PlayerRecord) -> void:
	var args := [rec.known_gate_codes.keys(), rec.found_gates.keys(), rec.woken_gates.keys()]
	Session.to_peer(rec.peer_id, PlayerState.client_set_gate_codes, args, true, var_to_bytes(args).size())


## A common gate of `def` is found (system-sites_gate.md §3): its galaxy link shows. True when new.
static func note_gate(rec: PlayerRecord, def: LocationDefinition) -> bool:
	var k: LocationKind = ContentRegistry.get_location_kind(def.kind)
	if k == null or k.galaxy_pass != "jump_gate" or rec.found_gates.has(def.system_id):
		return false
	rec.found_gates[def.system_id] = true
	return true


## A discovered site with params.gate_code (ancient gate, ancient ruin; S9) gives its code for good.
## Returns true when the code is new.
static func learn_code(rec: PlayerRecord, site: Dictionary) -> bool:
	var code := String((site.get("params", {}) as Dictionary).get("gate_code", ""))
	if code == "" or rec.known_gate_codes.has(code):
		return false
	rec.known_gate_codes[code] = true
	print("[DiscoveryService] peer %d learned gate code %s" % [rec.peer_id, code])
	return true


## A discovered site with params.mystery (ancient gate; Step 8) gives its find for good: a technology,
## a lore id or a lead place (never a code). Returns true when it is new.
static func learn_mystery(rec: PlayerRecord, site: Dictionary) -> bool:
	var m: Dictionary = (site.get("params", {}) as Dictionary).get("mystery", {})
	var store: Dictionary
	var id := ""
	match String(m.get("kind", "")):
		"vault": store = rec.known_technologies; id = String(m.get("tech", ""))
		"artifact": store = rec.known_lore; id = String(m.get("lore", ""))
		"lead": store = rec.known_leads; id = String(m.get("lead", ""))
	if id == "" or store.has(id):
		return false
	store[id] = true
	return true


## Gives `to` the ancient gate code `code` from `from` (system-sites_ancient_gate.md §5.2). "" when it
## works (also when `to` knows it), else the refusal reason.
static func share_code(from: PlayerRecord, to: PlayerRecord, code: String) -> String:
	if not from.known_gate_codes.has(code):
		return "code_unknown"
	if to == null or to == from:
		return "no_target"
	if not same_place(from, to):
		return "not_here"
	if learn_code(to, {"params": {"gate_code": code}}):
		send_gate_codes(to)
	return ""


## Both controlled ships are in the same location instance.
static func same_place(a: PlayerRecord, b: PlayerRecord) -> bool:
	var sa := a.controlled_ship()
	var sb := b.controlled_ship()
	return sa != null and sb != null and sa.get_parent() != null and sa.get_parent() == sb.get_parent()


## A site whose entity has hidden_until_scanned (minefield): approach never finds it, only a scan
## (system-discovery.md Build 10). The site's own params.entity replaces the definition's.
static func is_hidden_type(s: Dictionary) -> bool:
	var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
	var base: Dictionary = sd.params.get("entity", {}) if sd != null else {}
	return bool(((s.get("params", {}) as Dictionary).get("entity", base) as Dictionary).get("hidden_until_scanned", false))


## The location and the controlled ship's local position: {def, at, inst}, or {} when there is none.
static func _here(rec: PlayerRecord) -> Dictionary:
	var def := _definition(rec)
	var ship := rec.controlled_ship()
	if def == null or ship == null or not ship.is_inside_tree():
		return {}
	var inst := rec.bus.get_parent() as LocationInstance
	var at := inst.to_local(ship.global_position)
	at.y = 0.0
	return {"def": def, "at": at, "inst": inst}


func _process(delta: float) -> void:
	if Session.is_client():
		return
	_acc += delta
	if _acc < _cfg.discover_check_interval_sec:
		return
	_acc = 0.0
	for rec: PlayerRecord in Session.records.values():
		check(rec)


## Placeholder discovery by approach (§12 point 1): every site of the location within
## discover_radius_m of the controlled ship and not yet discovered is discovered once; a hidden type
## (minefield) only by a scan. Returns the new keys.
func check(rec: PlayerRecord) -> Array:
	var found: Array = []
	var here := _here(rec)
	if here.is_empty():
		return found
	var def: LocationDefinition = here.def
	var r2 := _cfg.discover_radius_m * _cfg.discover_radius_m
	for i in def.sites.size():
		var key := SiteGenerator.site_key(def.id, i)
		var s: Dictionary = def.sites[i]
		if rec.discovered_sites.has(key) or is_hidden_type(s) \
				or (here.at as Vector3).distance_squared_to(s.get("position", Vector3.ZERO)) > r2:
			continue
		_discover(rec, def, i)
		found.append(key)
	_share(rec, def.id, found, [], [])
	return found


## The finder's discovery of site i: the key, codes, gate link, mystery find, discover_xp and signals.
func _discover(rec: PlayerRecord, def: LocationDefinition, i: int) -> void:
	var key := SiteGenerator.site_key(def.id, i)
	var s: Dictionary = def.sites[i]
	rec.discovered_sites[key] = true
	var new_gate := i == GateNetwork.gate_site_index(def) and note_gate(rec, def)
	if learn_code(rec, s) or new_gate:
		send_gate_codes(rec)
	var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
	var xp := sd.discover_xp if sd != null else 0
	learn_mystery(rec, s)
	var my: Dictionary = (s.get("params", {}) as Dictionary).get("mystery", {})
	if not my.is_empty():
		xp = int(my.get("xp", xp))
	rec.bus.site_discovered.emit(rec.peer_id, def.id, key, xp)
	var args := [rec.peer_id, def.id, key, xp]
	Session.to_peer(rec.peer_id, Session.client_emit, [&"site_discovered", args], true, var_to_bytes(args).size())


# ─── Scan (system-discovery.md Build 10) ─────────────────────────────────────

## Starts a scan of the controlled ship. "" when it starts, else "busy" or "no_ship".
func start_scan(rec: PlayerRecord) -> String:
	if rec.scanning:
		return "busy"
	if _here(rec).is_empty():
		return "no_ship"
	rec.scanning = true
	Session.to_peer(rec.peer_id, Session.client_emit, [&"scan_started", [_cfg.scan_time_sec]], true, 8)
	get_tree().create_timer(_cfg.scan_time_sec).timeout.connect(finish_scan.bind(rec))
	return ""


func finish_scan(rec: PlayerRecord) -> void:
	if not is_instance_valid(rec) or not rec.scanning:
		return
	rec.scanning = false
	var r := scan(rec)
	var args := [(r.sites as Array).size(), (r.pips as Array).size()]
	Session.to_peer(rec.peer_id, Session.client_emit, [&"scan_completed", args], true, 8)


## The scan from the controlled ship now: sites (hidden types too) and hidden flotsam within
## scan_range_m, locations of the system within long_scan_range as pips. Returns the new
## {sites, objects, pips}.
func scan(rec: PlayerRecord) -> Dictionary:
	var out := {"sites": [], "objects": [], "pips": []}
	var here := _here(rec)
	if here.is_empty():
		return out
	var def: LocationDefinition = here.def
	var at: Vector3 = here.at
	var inst: LocationInstance = here.inst
	var r2 := _cfg.scan_range_m * _cfg.scan_range_m
	for i in def.sites.size():
		var key := SiteGenerator.site_key(def.id, i)
		if not rec.discovered_sites.has(key) and at.distance_squared_to(def.sites[i].get("position", Vector3.ZERO)) <= r2:
			_discover(rec, def, i)
			out.sites.append(key)
	for a: Node in inst.registry.query(&"asteroid"):
		var look: Dictionary = (a as SiteBody).look if a is SiteBody else {}
		if not bool(look.get("hidden_until_scanned", false)) or String(look.get("site_key", "")) != "":
			continue   # mines go with their site; only hidden flotsam (no site record) is an object
		var id := EntityRegistry.id_of(a)
		var p := inst.to_local((a as Node3D).global_position)
		p.y = 0.0
		if not rec.scanned_objects.has(id) and at.distance_squared_to(p) <= r2:
			rec.scanned_objects[id] = true
			out.objects.append(id)
	for d: LocationDefinition in LocationDirectory.get_system(def.system_id):
		var id := String(d.id)
		if d.id != def.id and not rec.visited_locations.has(id) and not rec.location_pips.has(id) \
				and d.system_position.distance_to(def.system_position) <= _cfg.long_scan_range:
			rec.location_pips[id] = true
			out.pips.append(id)
	# Ore marks (system-mining.md §4.6): the position is enough, both sides test bodies against it.
	# ponytail: a scan within 1 km of an old one adds nothing (its far rim is not marked); keeps the list short.
	var new_mark := not rec.ore_scans.any(func(c: Vector3) -> bool: return c.distance_to(at) < 1000.0)
	if new_mark:
		rec.ore_scans.append(at)
	if new_mark or not (out.objects as Array).is_empty() or not (out.pips as Array).is_empty():
		send_scan(rec)
	_share(rec, def.id, out.sites, out.objects, out.pips)
	return out


## Pips and scanned objects to the client.
static func send_scan(rec: PlayerRecord) -> void:
	var args := [rec.location_pips.keys(), rec.scanned_objects.keys(), rec.ore_scans]
	Session.to_peer(rec.peer_id, PlayerState.client_set_scan, args, true, var_to_bytes(args).size())


# ─── Sharing (system-discovery.md Build 10) ──────────────────────────────────

## Gives `to` site keys, scanned objects and pips: no discover_xp, and no precious data (a site's
## code, technology, lore or lead is not learned). A pip the target visited is skipped.
static func give(to: PlayerRecord, location_id: StringName, keys: Array, objects: Array, pips: Array) -> void:
	for k: String in keys:
		if to.discovered_sites.has(k):
			continue
		to.discovered_sites[k] = true
		var args := [to.peer_id, location_id, k, 0]
		Session.to_peer(to.peer_id, Session.client_emit, [&"site_discovered", args], true, var_to_bytes(args).size())
	var changed := false
	for id in objects:
		changed = changed or not to.scanned_objects.has(id)
		to.scanned_objects[id] = true
	for id: String in pips:
		if not to.visited_locations.has(id) and not to.location_pips.has(id):
			to.location_pips[id] = true
			changed = true
	if changed:
		send_scan(to)


## Group share: members with the same non-zero group_id in the same location instance get the finds.
static func _share(rec: PlayerRecord, location_id: StringName, keys: Array, objects: Array, pips: Array) -> void:
	if rec.group_id == 0 or (keys.is_empty() and objects.is_empty() and pips.is_empty()):
		return
	for o: PlayerRecord in Session.records.values():
		if o != rec and o.group_id == rec.group_id and o.bus != null and o.bus == rec.bus:
			give(o, location_id, keys, objects, pips)


## Manual share (request_share_discovery): `item` is a site key or a location id. "" when it works
## (also when `to` knows it), else "unknown", "no_target" or "not_here".
static func share_discovery(from: PlayerRecord, to: PlayerRecord, item: String) -> String:
	var is_site := "@" in item
	if not (from.discovered_sites.has(item) if is_site
			else (from.visited_locations.has(item) or from.location_pips.has(item))):
		return "unknown"
	if to == null or to == from:
		return "no_target"
	if not same_place(from, to):
		return "not_here"
	if is_site:
		give(to, StringName(item.get_slice("@", 0)), [item], [], [])
	else:
		give(to, &"", [], [], [item])
	return ""
