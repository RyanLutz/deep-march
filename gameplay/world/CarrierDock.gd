class_name CarrierDock
extends Node

## Carrier docking (system-carrier_docking.md). Server, child of the DockingService of one instance.
## A carrier is a dock host next to a station: its dock key is "ship:<net_id>". DockingService keeps
## the request and undock signals, the owner messages and the loadout path; this node chooses a bay,
## pushes bay goals to the AIPilot, tests the capture, stores records on the carrier
## (Ship.bay_records, so they ride along through warps), repairs them, launches them and handles the
## loss of a carrier. It never moves a ship: a launch is the spawn state of a new ship.
## The static helpers (key, bay frame, bay choice, capture test) are shared with the client UI.

const KEY_PREFIX := "ship:"
const APPROACHING := &"APPROACHING"
const UNDOCKING := &"UNDOCKING"

## ship id -> {id, peer, carrier, bay, leader_id, seq, index, state, since_ms, hold, slot, goal, tries}
var _entries: Dictionary = {}
## carrier id -> true while that carrier holds records (repair, launches).
var _carriers: Dictionary = {}
var _seq: int = 0
var _dock_n: int = 0
var _rng := RandomNumberGenerator.new()

var _svc: DockingService
var _cfg: CarrierConfig
var _bus: LocationEventBus
var _registry: EntityRegistry
var _perf: Node


func _ready() -> void:
	_svc = get_parent() as DockingService
	_cfg = ContentRegistry.get_carrier_config()
	_bus = LocationEventBus.of(self)
	_registry = EntityRegistry.of(self)
	_perf = PerformanceMonitor
	_rng.randomize()
	_bus.ship_spawned.connect(_on_ship_spawned)


# ─── Shared helpers (server and client) ──────────────────────────────────────

static func key_of(carrier_id: int) -> String:
	return KEY_PREFIX + str(carrier_id)


static func is_key(key: String) -> bool:
	return key.begins_with(KEY_PREFIX)


static func id_of(key: String) -> int:
	return int(key.trim_prefix(KEY_PREFIX)) if is_key(key) else 0


## Bay entries of the ship's class (ShipDefinition.bays), or [].
static func bays_of(ship: Node) -> Array:
	if ship == null or ship.get(&"class_id") == null:
		return []
	var def := ContentRegistry.get_ship(String(ship.get(&"class_id")))
	return def.bays if def != null else []


## Size rank (StationConfig.ship_size_order) of a ship class, or -1.
static func rank_of(class_id: String) -> int:
	var def := ContentRegistry.get_ship(class_id)
	return ContentRegistry.get_station_config().ship_size_order.find(def.size_class) if def != null and def.size_class != &"" else -1


## Bay `i` of `carrier` in world space (Y = 0): {point, out (unit), vel (velocity of the point, with the
## carrier's yaw rate)}.
static func bay_frame(carrier: Ship, i: int) -> Dictionary:
	var b: Dictionary = bays_of(carrier)[i]
	var t := carrier.global_transform
	var p: Vector3 = t * (b["point"] as Vector3)
	p.y = 0.0
	var out: Vector3 = t.basis * (b["out"] as Vector3)
	out.y = 0.0
	out = out.normalized()
	var w := Vector3.ZERO if carrier.replica else carrier.angular_velocity
	var vel := carrier.get_display_velocity() + w.cross(p - Vector3(t.origin.x, 0.0, t.origin.z))
	vel.y = 0.0
	return {"point": p, "out": out, "vel": vel}


## Route circle radius around the carrier: its farthest bay point plus the route clearance.
static func carrier_radius(carrier: Ship, cfg: CarrierConfig) -> float:
	var r := 0.0
	for b: Dictionary in bays_of(carrier):
		r = maxf(r, (b["point"] as Vector3).length())
	return r + cfg.route_clearance_m


## `goal`, or a detour point beside the carrier when the line p → goal crosses its route circle.
static func route_point(p: Vector3, goal: Vector3, centre: Vector3, radius: float) -> Vector3:
	if p.distance_to(centre) <= radius or goal.distance_to(centre) <= radius:
		return goal
	var closest := Geometry3D.get_closest_point_to_segment(centre, p, goal)
	if closest.distance_to(centre) >= radius:
		return goal
	var g := (goal - centre).normalized()
	var side := (p - centre) - g * (p - centre).dot(g)
	if side.length_squared() < 0.01:
		side = g.cross(Vector3.UP)
	return centre + side.normalized() * radius * 1.2


## Smallest bay (rank of its class_max) that fits rank `rank` and has room; `used`: bay index -> ships.
## Ties take the lower index. -1 when none.
static func choose_bay(bays: Array, rank: int, used: Dictionary) -> int:
	var order := ContentRegistry.get_station_config().ship_size_order
	var best := -1
	var best_rank := 0
	for i in bays.size():
		var b: Dictionary = bays[i]
		var r := order.find(StringName(b.get("class_max", &"")))
		if r < rank or int(used.get(i, 0)) >= int(b.get("capacity", 0)):
			continue
		if best < 0 or r < best_rank:
			best = i
			best_rank = r
	return best


## Capture test (§3 rule 5): 1 = capture, -1 = at the bay outside the margins (break off), 0 = go on.
static func capture_state(pos: Vector3, vel: Vector3, fwd: Vector3, f: Dictionary, cfg: CarrierConfig) -> int:
	var rel := pos - (f["point"] as Vector3)
	rel.y = 0.0
	if rel.length() > cfg.capture_distance_m:
		return 0
	var rel_v := vel - (f["vel"] as Vector3)
	rel_v.y = 0.0
	var f2 := Vector3(fwd.x, 0.0, fwd.z)
	if rel_v.length() <= cfg.capture_rel_speed and rad_to_deg(f2.angle_to(-(f["out"] as Vector3))) <= cfg.capture_heading_deg:
		return 1
	return -1 if rel.dot(f["out"]) <= 0.0 else 0


# ─── Queries ─────────────────────────────────────────────────────────────────

func state_of(ship_id: int) -> StringName:
	if _entries.has(ship_id):
		return _entries[ship_id]["state"]
	return DockingService.DOCKED if not find_rec(ship_id).is_empty() else DockingService.FREE


## Records docked in the carrier with this key (the carrier's own list), or [].
func records_at(key: String) -> Array:
	var c := _ship(id_of(key))
	return c.bay_records if c != null else []


## The docked record of ship `id` in any carrier of this instance, or {}.
func find_rec(id: int) -> Dictionary:
	for s: Node in _registry.query(&"ship"):
		for rec: Dictionary in (s as Ship).bay_records:
			if int(rec["net_id"]) == id:
				return rec
	return {}


## Items (fittable ids) in the hold of the carrier with this key: the loadout source (§4).
func items_at(key: String) -> Dictionary:
	var c := _ship(id_of(key))
	var out := {}
	if c != null:
		for id: String in c.cargo:
			if Cargo.is_item(id):
				out[id] = int(c.cargo[id])
	return out


## Adds `n` (negative removes) of an item to the carrier's hold.
func add_item(key: String, item_id: String, n: int) -> void:
	var c := _ship(id_of(key))
	if c == null:
		return
	var cargo := c.cargo.duplicate()
	cargo[item_id] = int(cargo.get(item_id, 0)) + n
	if int(cargo[item_id]) <= 0:
		cargo.erase(item_id)
	c.set_cargo(cargo)


func host_name(key: String) -> String:
	var c := _ship(id_of(key))
	if c == null:
		return ""
	var def := ContentRegistry.get_ship(c.class_id)
	return (def.display_name if def != null and def.display_name != "" else c.class_id).to_upper()


func stores_ships_of_connected_peer() -> bool:
	for cid: int in _carriers:
		var c := _ship(cid)
		for rec: Dictionary in (c.bay_records if c != null else []):
			if Session.is_peer_connected(int(rec["owner_peer"])):
				return true
	return false


# ─── Requests (from DockingService) ──────────────────────────────────────────

func request(peer_id: int, ships: Array[Ship], key: String) -> void:
	var carrier := _ship(id_of(key))
	if carrier == null:
		for s in ships:
			_svc._refuse(peer_id, s.net_id, "unknown_station")
		return
	var bays := bays_of(carrier)
	var used := _used(carrier.net_id)
	_seq += 1
	var index := 0
	var leader := 0
	for s in ships:
		if s == carrier:
			continue   # the carrier itself is in its owner's escort queue
		var old: Dictionary = _entries.get(s.net_id, {})
		if not old.is_empty():
			if int(old["carrier"]) == carrier.net_id:
				continue
			_end(s.net_id, "cancelled")
		var why := _refusal(peer_id, s, carrier, bays)
		var bay := -1
		if why == "":
			bay = choose_bay(bays, rank_of(s.class_id), used)
			if bay < 0:
				why = "no_berth"
		if why != "":
			_svc._refuse(peer_id, s.net_id, why)
			continue
		used[bay] = int(used.get(bay, 0)) + 1
		if leader == 0:
			leader = s.net_id
		_entries[s.net_id] = {"id": s.net_id, "peer": peer_id, "carrier": carrier.net_id, "bay": bay,
			"leader_id": leader, "seq": _seq, "index": index, "state": APPROACHING,
			"since_ms": Time.get_ticks_msec(), "hold": true, "slot": -1, "goal": {}, "tries": 0}
		index += 1
	_refresh_lanes()


## "" or the refusal reason of §3 rules 1 to 3.
func _refusal(peer_id: int, s: Ship, carrier: Ship, bays: Array) -> String:
	if bays.is_empty():
		return "no_landing_dock"
	if not bays_of(s).is_empty():
		return "carrier_on_carrier"
	if _pos(s).distance_to(_pos(carrier)) > _cfg.request_range_m:
		return "too_far"
	var rank := rank_of(s.class_id)
	if rank < 0:
		return "unknown_size_class"
	if rank >= rank_of(carrier.class_id):
		return "too_large"
	var owner := Session.record_of_ship(carrier.net_id)
	var f := ContentRegistry.get_faction(carrier.faction)
	if not (owner != null and owner.peer_id == peer_id) and not (f != null and f.stance_to(s.faction) == "friendly"):
		return "not_friendly"
	return ""


## Ships per bay of a carrier: docked records and live entries.
func _used(cid: int) -> Dictionary:
	var used := {}
	var c := _ship(cid)
	for rec: Dictionary in (c.bay_records if c != null else []):
		used[int(rec["berth"])] = int(used.get(int(rec["berth"]), 0)) + 1
	for e: Dictionary in _entries.values():
		if int(e["carrier"]) == cid and e["state"] == APPROACHING:
			used[int(e["bay"])] = int(used.get(int(e["bay"]), 0)) + 1
	return used


func undock(ids: Array) -> void:
	for raw in ids:
		for s: Node in _registry.query(&"ship"):
			var c := s as Ship
			for rec: Dictionary in c.bay_records:
				if int(rec["net_id"]) != int(raw):
					continue
				rec["undock"] = true
				if int(rec["leader_id"]) == int(rec["net_id"]):   # the escorts leave with their leader
					for other: Dictionary in c.bay_records:
						if int(other["leader_id"]) == int(rec["net_id"]):
							other["undock"] = true


## Stop, move and attack orders (and N-20 thrust) cancel an approach; a leader takes its ships with it.
func on_stop(ids: Array) -> void:
	for raw in ids:
		var e: Dictionary = _entries.get(int(raw), {})
		if e.is_empty() or e["state"] != APPROACHING:
			continue
		_end(int(raw), "cancelled")
		if int(e["leader_id"]) == int(raw):
			for o: Dictionary in _entries.values().duplicate():
				if int(o["leader_id"]) == int(raw) and o["state"] == APPROACHING:
					_end(int(o["id"]), "cancelled")


func on_peer_removed(peer_id: int) -> void:
	for cid: int in _carriers.keys():
		var c := _ship(cid)
		if c != null:
			c.bay_records = c.bay_records.filter(func(r: Dictionary) -> bool: return int(r["owner_peer"]) != peer_id)
	for e: Dictionary in _entries.values().duplicate():
		if int(e["peer"]) == peer_id:
			_end(int(e["id"]), "lost", false)


## §3 rule 10: each docked ship escapes with escape_chance (launched with a part of its hull);
## the others are lost like a destroyed ship. Approaches to this carrier end.
func on_ship_destroyed(ship: Node) -> void:
	var id := EntityRegistry.id_of(ship)
	if _entries.has(id):
		_end(id, "destroyed")
	for e: Dictionary in _entries.values().duplicate():
		if int(e["carrier"]) == id and e["state"] == APPROACHING:
			_end(int(e["id"]), "lost")
	var carrier := ship as Ship
	if carrier == null or carrier.bay_records.is_empty():
		return
	var key := key_of(id)
	for rec: Dictionary in carrier.bay_records.duplicate():
		if _rng.randf() < _cfg.escape_chance:
			rec["hull"] = maxf(float(rec["hull"]) * _cfg.escape_hull_fraction, 1.0)
			_launch(carrier, rec)
			continue
		var rid := int(rec["net_id"])
		var peer := int(rec["owner_peer"])
		var controlled := _svc._is_controlled(peer, rid)
		for r: PlayerRecord in Session.records.values():   # the loss path of a destroyed ship
			r.on_ship_destroyed(rid)
		var prec: PlayerRecord = Session.records.get(peer)
		if prec != null and prec.docked_at == key:
			prec.docked_at = ""
		_svc._msg(peer, rid, &"free", {"controlled": controlled, "reason": "destroyed"})
	carrier.bay_records = []
	_carriers.erase(id)


## A carrier arrived through a warp with docked records: repair and launches go on here.
func _on_ship_spawned(ship: Node) -> void:
	if ship is Ship and not (ship as Ship).bay_records.is_empty():
		_carriers[(ship as Ship).net_id] = true


# ─── Tick ────────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if _entries.is_empty() and _carriers.is_empty():
		return
	_perf.begin("Docking.carrier")
	_tests()
	_repair(delta)
	_launches()
	_perf.end("Docking.carrier")


## Capture, break-off, chase timeout, launch clear (§3 rules 4, 5, 8).
func _tests() -> void:
	var now := Time.get_ticks_msec()
	for e: Dictionary in _entries.values().duplicate():
		var id := int(e["id"])
		if not _entries.has(id):
			continue
		var ship := _ship(id)
		var carrier := _ship(int(e["carrier"]))
		var undocking: bool = e["state"] == UNDOCKING
		if ship == null:
			_end(id, "lost", not undocking)
			continue
		if carrier == null or not carrier.is_inside_tree() or not ship.is_inside_tree():
			if undocking or carrier == null:
				_end(id, "undocked" if undocking else "lost")
			continue
		var f := bay_frame(carrier, int(e["bay"]))
		if undocking:
			if _pos(ship).distance_to(f["point"]) >= _cfg.launch_done_m or now - int(e["since_ms"]) > int(_cfg.launch_timeout_sec * 1000.0):
				_end(id, "undocked")
			continue
		if e["hold"]:
			continue
		if now - int(e["since_ms"]) > int(_cfg.chase_timeout_sec * 1000.0):
			_end(id, "timeout")
			continue
		match capture_state(_pos(ship), ship.linear_velocity, -ship.global_transform.basis.z, f, _cfg):
			1:
				_store(e, ship, carrier)
			-1:   # break off: back to the lane start and try again (a new goal resets the pilot)
				e["tries"] = int(e["tries"]) + 1
				_push(e, true)


## Hull back over time (§4). The record holds no disrupted systems: a rebuilt ship starts clear.
func _repair(delta: float) -> void:
	for cid: int in _carriers.keys():
		var c := _ship(cid)
		if c == null:
			_carriers.erase(cid)
			continue
		for rec: Dictionary in c.bay_records:
			if not rec.has("hull_max"):
				rec["hull_max"] = float(_svc._stats_of(rec).get("hp", 0.0))
			rec["hull"] = minf(float(rec["hull"]) + _cfg.repair_hull_per_sec * delta, maxf(float(rec["hull_max"]), float(rec["hull"])))
			if float(rec["hull"]) >= float(rec["hull_max"]):
				rec.erase("parts")   # a finished repair makes every part whole (phase-damage_resolution.md §Part damage)


## Marked records launch in dock order, one per bay while its point is clear (§3 rule 8).
func _launches() -> void:
	for cid: int in _carriers.keys():
		var c := _ship(cid)
		if c == null or not c.is_inside_tree():
			continue
		var done := {}   # bay -> true once a ship launched from it this step
		var marked := c.bay_records.filter(func(r: Dictionary) -> bool: return r.get("undock", false))
		marked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["n"]) < int(b["n"]))
		for rec: Dictionary in marked:
			var bay := int(rec["berth"])
			if done.has(bay) or _ship_near(bay_frame(c, bay)["point"], _cfg.launch_clear_m, c):
				done[bay] = true
				continue
			done[bay] = true
			_launch(c, rec)


# ─── Lanes and goals ─────────────────────────────────────────────────────────

## One ship flies in per bay at a time; the others hold places behind its lane start (§3 rule 4).
func _refresh_lanes() -> void:
	var groups: Dictionary = {}   # "<carrier>/<bay>" -> entries
	for e: Dictionary in _entries.values():
		if e["state"] != APPROACHING:
			continue
		var k := "%d/%d" % [int(e["carrier"]), int(e["bay"])]
		if not groups.has(k):
			groups[k] = []
		groups[k].append(e)
	for k: String in groups:
		var g: Array = groups[k]
		g.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["hold"] != b["hold"]:
				return not a["hold"]   # the ship already flying in stays first
			return int(a["seq"]) < int(b["seq"]) or (int(a["seq"]) == int(b["seq"]) and int(a["index"]) < int(b["index"])))
		for i in g.size():
			var e: Dictionary = g[i]
			var hold := i > 0
			var slot := i - 1
			if e["goal"].is_empty() or e["hold"] != hold or int(e["slot"]) != slot:
				if e["hold"] and not hold:
					e["since_ms"] = Time.get_ticks_msec()   # the chase timeout runs from the lane grant
				e["hold"] = hold
				e["slot"] = slot
				_push(e, false)


func _push(e: Dictionary, retry: bool) -> void:
	var goal := {"mode": "bay", "carrier": int(e["carrier"]), "bay": int(e["bay"]), "hold": e["hold"],
		"slot": maxi(int(e["slot"]), 0), "retry": int(e["tries"])}
	e["goal"] = goal
	_bus.request_dock_goal.emit(int(e["id"]), goal)
	if not retry:
		_svc._msg(int(e["peer"]), int(e["id"]), &"requested" if e["hold"] else &"approaching", _route_info(e))


func _route_info(e: Dictionary) -> Dictionary:
	var key := key_of(int(e["carrier"]))
	var c := _ship(int(e["carrier"]))
	var b: Dictionary = bays_of(c)[int(e["bay"])] if c != null else {}
	return {"controlled": _svc._is_controlled(int(e["peer"]), int(e["id"])), "station_key": key,
		"station_name": host_name(key), "carrier": true, "carrier_id": int(e["carrier"]),
		"berth": int(e["bay"]), "class_max": b.get("class_max", &""), "ahead": int(e["slot"]) + 1 if e["hold"] else 0}


# ─── Transfers ───────────────────────────────────────────────────────────────

## Capture passed: the ship leaves the world and the carrier stores its record. No write, no snap.
func _store(e: Dictionary, ship: Ship, carrier: Ship) -> void:
	_perf.begin("Docking.transfer")
	var id := int(e["id"])
	var key := key_of(carrier.net_id)
	var rec := ShipTransfer.capture(ship, ship)
	rec.erase("node")
	rec.erase("offset")
	rec.erase("bays")
	rec["station_key"] = key
	rec["berth"] = e["bay"]
	rec["leader_id"] = e["leader_id"]
	rec["seq"] = e["seq"]
	rec["docked_ms"] = Time.get_ticks_msec()
	_dock_n += 1
	rec["n"] = _dock_n
	carrier.bay_records.append(rec)
	_carriers[carrier.net_id] = true
	_entries.erase(id)
	var peer := int(e["peer"])
	var prec: PlayerRecord = Session.records.get(peer)
	if prec != null and prec.controlled_id == id:
		prec.docked_at = key
	_svc._msg(peer, id, &"docked", _svc._docked_info(rec, null))
	if prec != null and prec.controlled_id == id:
		Session.economy.send_wallet(peer)
		Session.economy.send_cargo(peer, id, rec.get("cargo", {}), _svc._hold_of(rec))
	ship.queue_free()   # Session sends client_set_controlled(0); peers get client_despawn
	_refresh_lanes()
	_perf.end("Docking.transfer")


## Rebuilds a docked ship at its bay, nose out, with the bay point's velocity plus the launch speed
## outward (spawn state only, §3 rule 8), then flies it clear with a leave goal.
func _launch(carrier: Ship, rec: Dictionary) -> void:
	_perf.begin("Docking.transfer")
	var key := key_of(carrier.net_id)
	var f := bay_frame(carrier, int(rec["berth"]))
	var out: Vector3 = f["out"]
	carrier.bay_records.erase(rec)
	if carrier.bay_records.is_empty():
		_carriers.erase(carrier.net_id)
	rec.erase("undock")
	rec.erase("hull_max")
	var ship := ShipTransfer.rebuild(_svc._factory, rec, carrier.get_parent(), f["point"], atan2(-out.x, -out.z),
		f["vel"] + out * _cfg.launch_speed)
	if ship == null:
		push_error("CarrierDock: could not rebuild ship %d (%s); record dropped" % [int(rec["net_id"]), rec["class_id"]])
		_perf.end("Docking.transfer")
		return
	var id := ship.net_id
	var peer := int(rec["owner_peer"])
	var goal := {"mode": "leave", "point": f["point"] + out * (_cfg.launch_done_m + _cfg.capture_distance_m), "facing": out}
	_entries[id] = {"id": id, "peer": peer, "carrier": carrier.net_id, "bay": int(rec["berth"]),
		"leader_id": rec["leader_id"], "seq": rec["seq"], "index": 0, "state": UNDOCKING,
		"since_ms": Time.get_ticks_msec(), "hold": false, "slot": -1, "goal": goal, "tries": 0}
	var prec: PlayerRecord = Session.records.get(peer)
	if prec != null and prec.docked_at == key and rec["is_player"]:
		prec.docked_at = ""
	Session.economy.send_cargo(peer, id, ship.cargo, ship.cargo_volume)
	ship.ready.connect(func() -> void: _bus.request_dock_goal.emit(id, goal), CONNECT_ONE_SHOT)
	_svc._msg(peer, id, &"undocking", {"controlled": _svc._is_controlled(peer, id), "station_key": key,
		"exit": f["point"], "carrier": true, "carrier_id": carrier.net_id})
	_perf.end("Docking.transfer")


## An entry ends: goal cleared, the order completed, the owner told.
func _end(id: int, reason: String, notify: bool = true) -> void:
	var e: Dictionary = _entries.get(id, {})
	if e.is_empty():
		return
	_entries.erase(id)
	if _ship(id) != null:
		if not (e["goal"] as Dictionary).is_empty():
			_bus.request_dock_goal.emit(id, {})
		_bus.navigation_order_completed.emit(id)
	if notify:
		_svc._msg(int(e["peer"]), id, &"free", {"controlled": _svc._is_controlled(int(e["peer"]), id), "reason": reason})
	_refresh_lanes()


# ─── Helpers ─────────────────────────────────────────────────────────────────

func _ship(id: int) -> Ship:
	var s := _registry.get_entity(id) as Ship if id != 0 else null
	return s if s != null and not s.is_queued_for_deletion() else null


static func _pos(ship: Ship) -> Vector3:
	var p := ship.global_position if ship.is_inside_tree() else ship.position
	return Vector3(p.x, 0.0, p.z)


func _ship_near(point: Vector3, radius: float, skip: Ship) -> bool:
	for s: Node in _registry.query(&"ship"):
		if s != skip and not s.is_queued_for_deletion() and _pos(s as Ship).distance_to(point) <= radius:
			return true
	return false
