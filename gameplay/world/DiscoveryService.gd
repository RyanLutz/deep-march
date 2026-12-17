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
	var args := [rec.visited_locations.keys(), visible_keys(rec, def)]
	Session.to_peer(rec.peer_id, PlayerState.client_set_discovery, args, true, var_to_bytes(args).size())
	var gi := GateNetwork.gate_site_index(def)
	if gi >= 0 and is_visible(rec, def, gi):   # an allied gate is found on entry
		note_gate(rec, def)
	send_gate_codes(rec)


## Ancient gate codes, found common gates to the client (system-sites_gate.md §3, §4).
static func send_gate_codes(rec: PlayerRecord) -> void:
	var args := [rec.known_gate_codes.keys(), rec.found_gates.keys()]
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
	var a := from.controlled_ship()
	var b := to.controlled_ship()
	if a == null or b == null or a.get_parent() == null or a.get_parent() != b.get_parent():
		return "not_here"
	if learn_code(to, {"params": {"gate_code": code}}):
		send_gate_codes(to)
	return ""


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
## discover_radius_m of the controlled ship and not yet discovered is discovered once.
## Returns the new keys.
func check(rec: PlayerRecord) -> Array:
	var found: Array = []
	var def := _definition(rec)
	var ship := rec.controlled_ship()
	if def == null or ship == null or not ship.is_inside_tree():
		return found
	var at := (rec.bus.get_parent() as LocationInstance).to_local(ship.global_position)
	at.y = 0.0
	var r2 := _cfg.discover_radius_m * _cfg.discover_radius_m
	for i in def.sites.size():
		var key := SiteGenerator.site_key(def.id, i)
		var s: Dictionary = def.sites[i]
		if rec.discovered_sites.has(key) or at.distance_squared_to(s.get("position", Vector3.ZERO)) > r2:
			continue
		rec.discovered_sites[key] = true
		found.append(key)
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
	return found
