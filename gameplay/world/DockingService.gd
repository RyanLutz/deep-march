class_name DockingService
extends Node

## Server docking logic of one location instance (system-docking.md §5 to §10).
## A ship asks to dock, gets a landing berth, and flies in by autopilot. This node decides every
## end of the procedure (dock, clear, cancel). It never moves a ship: it pushes goals on the
## instance bus (`request_dock_goal`), stores a record when the ship holds, and rebuilds the ship
## at the berth hold point through ShipTransfer.rebuild (spawn state, physics spec §2.1).
## It works only through its instance bus. The three direct server touches have precedent in
## LocationManager: Session.record_of_ship, Session.to_peer and PlayerRecord.docked_at.

const FREE := &"FREE"
const REQUESTED := &"REQUESTED"
const APPROACHING := &"APPROACHING"
const DOCKED := &"DOCKED"
const UNDOCKING := &"UNDOCKING"

## net_id -> entry (states REQUESTED, APPROACHING, UNDOCKING). Keys: id, peer, station_key, berth,
## leader_id, index, anchor, seq, state, since_ms, goal, ahead, wait_point.
var _entries: Dictionary = {}
## station key -> Array of stored records (state DOCKED), in dock order.
var _stored: Dictionary = {}
## "<station key>/<berth index>" -> holder net_id (absent = free).
var _lanes: Dictionary = {}
## Next request order number.
var _seq: int = 0
## Next dock order number (stored in the record as "n").
var _dock_n: int = 0
## Stored records that wait to undock (the same Dictionary objects as in _stored).
var _marked: Array[Dictionary] = []
## "<station key>/<berth index>" -> {"dir": &"in" | &"out", "cap": int} (system-docking.md §7.5).
var _lane_dir: Dictionary = {}
## Next undock mark number (stored in the record as "mark_n").
var _mark_seq: int = 0
## Per pass: lane key -> lowest order number that waits to go in / out (§7.5).
var _want_in: Dictionary = {}
var _want_out: Dictionary = {}

var _stations: Dictionary = {}   # station key -> Station (cache)

var _cfg: StationConfig
var _bus: LocationEventBus
var _registry: EntityRegistry
var _factory: ShipFactory
var _perf: Node
## Carrier bays (system-carrier_docking.md): dock keys "ship:<net_id>" go to this child.
var _carrier: CarrierDock


func _ready() -> void:
	_cfg = ContentRegistry.get_station_config()
	_perf = PerformanceMonitor
	_bus = LocationEventBus.of(self)
	_registry = EntityRegistry.of(self)
	_factory = ShipFactory.new()
	_factory.name = "ShipFactory"
	add_child(_factory)
	_carrier = CarrierDock.new()
	_carrier.name = "CarrierDock"
	add_child(_carrier)
	_bus.dock_requested.connect(_on_dock_requested)
	_bus.undock_requested.connect(_on_undock_requested)
	_bus.market_requested.connect(_on_market_requested)
	_bus.trade_requested.connect(_on_trade_requested)
	_bus.contract_requested.connect(_on_contract_requested)
	_bus.refine_requested.connect(_on_refine_requested)
	_bus.ship_purchase_requested.connect(_on_ship_purchase_requested)
	_bus.crew_requested.connect(_on_crew_requested)
	_bus.pilot_requested.connect(_on_pilot_requested)
	_bus.repair_requested.connect(_on_repair_requested)
	_bus.outfit_requested.connect(_on_outfit_requested)
	_bus.repair_quote_requested.connect(_on_repair_quote_requested)
	_bus.request_tactical_stop.connect(_on_stop)
	_bus.request_tactical_move.connect(func(ids: Array, _dest: Vector3, _mode: String) -> void: _on_stop(ids))
	_bus.request_cruise.connect(func(id: int, _dest: Vector3) -> void: _on_stop([id]))   # system-cruise.md
	_bus.request_tactical_attack.connect(func(ids: Array, _target: int, _mode: String) -> void: _on_stop(ids))
	_bus.request_work_goal.connect(func(id: int, goal: Dictionary) -> void:   # mining orders (system-mining.md §6)
		if not goal.is_empty():
			_on_stop([id]))
	_bus.station_goods_changed.connect(_on_station_goods_changed)
	_bus.ship_destroyed.connect(_on_ship_destroyed)
	_bus.peer_ships_removed.connect(_on_peer_ships_removed)
	set_physics_process(false)


func _exit_tree() -> void:
	# The instance goes away with its stored ships: take them out of the count.
	var total := 0
	for key: String in _stored:
		total += (_stored[key] as Array).size()
	if total > 0:
		_perf.add_count("Docking.stored_count", -total)


# ─── Test getters and queries ────────────────────────────────────────────────

func state_of(ship_id: int) -> StringName:
	if _carrier.state_of(ship_id) != FREE:
		return _carrier.state_of(ship_id)
	if _entries.has(ship_id):
		return _entries[ship_id]["state"]
	for key: String in _stored:
		for rec: Dictionary in _stored[key]:
			if int(rec["net_id"]) == ship_id:
				return DOCKED
	return FREE


## Stored records of a station, in dock order (a copy of the list).
func stored_at(station_key: String) -> Array:
	return (_stored.get(station_key, []) as Array).duplicate()


## Net id of the ship that holds the lane, 0 when it is free.
func lane_holder(station_key: String, berth: int) -> int:
	return int(_lanes.get(_lane_key(station_key, berth), 0))


## True while a stored ship belongs to a connected peer. LocationManager keeps such an
## instance alive (owner decision Q4, system-docking.md §3.5).
func stores_ships_of_connected_peer() -> bool:
	if _carrier.stores_ships_of_connected_peer():
		return true
	for key: String in _stored:
		for rec: Dictionary in _stored[key]:
			if Session.is_peer_connected(int(rec["owner_peer"])):
				return true
	return false


## Core destroyed (system-stations.md §8.2): every stored ship undocks, whatever the lane and the
## procession rules. The exit clearance still applies.
func release_all(station_key: String) -> void:
	for rec: Dictionary in _stored.get(station_key, []):
		_mark(rec)
		rec["release"] = true
	_wake()


## Berth index for a ship of size rank `rank`, or -1 (system-docking.md §4.1). `berths` entries
## are Station.landing_berths() entries; an optional "working" key false skips an entry and an
## optional "taken" key true marks a berth in use. A free berth wins over a taken one, then the
## smallest rank that fits, then the nearest mouth to `from`, then the lower index.
static func choose_berth(berths: Array, rank: int, from: Vector3) -> int:
	var best := -1
	var best_rank := 0
	var best_dist := 0.0
	var best_taken := false
	for i in berths.size():
		var b: Dictionary = berths[i]
		if not b["reachable"] or not b.get("working", true) or int(b["rank"]) < rank:
			continue
		var d := from.distance_to(b["mouth"])
		var taken: bool = b.get("taken", false)
		if best < 0 or (best_taken and not taken) or (taken == best_taken and (int(b["rank"]) < best_rank
				or (int(b["rank"]) == best_rank and d < best_dist))):
			best = i
			best_rank = int(b["rank"])
			best_dist = d
			best_taken = taken
	return best


# ─── Requests ────────────────────────────────────────────────────────────────

func _on_dock_requested(peer_id: int, ship_ids: Array, station_key: String) -> void:
	_perf.begin("Docking.request")
	_handle_dock_request(peer_id, ship_ids, station_key)
	_perf.end("Docking.request")


func _handle_dock_request(peer_id: int, ship_ids: Array, station_key: String) -> void:
	var ships: Array[Ship] = []
	for id in ship_ids:
		var s := _ship(int(id))
		if s != null:
			ships.append(s)
	if ships.is_empty():
		return   # no leader in this instance
	if CarrierDock.is_key(station_key):
		_carrier.request(peer_id, ships, station_key)
		return
	var st := _station(station_key)
	if st == null:
		for s in ships:
			_refuse(peer_id, s.net_id, "unknown_station")
		return
	if _pos(ships[0]).distance_to(st.nav_center()) - st.nav_radius > _cfg.dock_request_range_m:
		for s in ships:
			_refuse(peer_id, s.net_id, "too_far")
		return
	var berths := st.landing_berths()
	var view: Array = []
	var any_usable := false
	for b in berths:
		var c: Dictionary = b.duplicate()
		c["working"] = st.module_working(int(b["module"]))
		c["taken"] = _berth_in_use(station_key, view.size())
		view.append(c)
		if b["reachable"] and c["working"]:
			any_usable = true
	_seq += 1
	var anchor := -1
	var leader_id := 0
	var index := 0
	for s in ships:
		var old: Dictionary = _entries.get(s.net_id, {})
		if not old.is_empty():
			if old["station_key"] == station_key:
				continue   # already docking here: nothing changes
			_end(s.net_id, "cancelled")
		var def := ContentRegistry.get_ship(s.class_id)
		var rank := _cfg.ship_size_order.find(def.size_class) if def != null and def.size_class != &"" else -1
		if rank < 0:
			_refuse(peer_id, s.net_id, "unknown_size_class")
			continue
		if not any_usable:
			_refuse(peer_id, s.net_id, "no_landing_dock")
			continue
		# The first accepted ship is the anchor: later ships measure from its berth mouth.
		var from: Vector3 = _pos(s) if anchor < 0 else berths[anchor]["mouth"]
		var berth := choose_berth(view, rank, from)
		if berth < 0:
			_refuse(peer_id, s.net_id, "no_berth")
			continue
		view[berth]["taken"] = true
		if anchor < 0:
			anchor = berth
			leader_id = s.net_id
		_entries[s.net_id] = {"id": s.net_id, "peer": peer_id, "station_key": station_key,
			"berth": berth, "leader_id": leader_id, "index": index, "anchor": anchor, "seq": _seq,
			"state": REQUESTED, "since_ms": Time.get_ticks_msec(), "goal": {}, "ahead": -1,
			"wait_point": Vector3.ZERO}
		index += 1
	_refresh_goals()
	_wake()


## True while a ship with an entry (requested, approaching, undocking) has this berth.
func _berth_in_use(station_key: String, berth: int) -> bool:
	for e: Dictionary in _entries.values():
		if e["station_key"] == station_key and int(e["berth"]) == berth:
			return true
	return false


func _refuse(peer_id: int, ship_id: int, reason: String) -> void:
	_msg(peer_id, ship_id, &"free", {"controlled": _is_controlled(peer_id, ship_id), "reason": reason})


## Stop, move and attack orders cancel a dock (N-20 comes through request_tactical_stop).
## A leader takes its procession with it; its ships already docked undock.
func _on_stop(ship_ids: Array) -> void:
	_carrier.on_stop(ship_ids)
	for raw in ship_ids:
		var id := int(raw)
		var e: Dictionary = _entries.get(id, {})
		if e.is_empty() or e["state"] == UNDOCKING:
			continue   # an undocking ship is ended by its clear test (system-docking.md §10)
		_end(id, "cancelled")
		if int(e["leader_id"]) != id:
			continue
		for other: Dictionary in _entries.values():
			if int(other["leader_id"]) == id and other["state"] != UNDOCKING:
				_end(int(other["id"]), "cancelled")
		for rec: Dictionary in _stored.get(e["station_key"], []):
			if int(rec["leader_id"]) == id:
				_mark(rec)
		_wake()


func _on_ship_destroyed(ship: Node, _pos_: Vector3, _faction: String, _damage_type: String) -> void:
	_carrier.on_ship_destroyed(ship)
	var id := EntityRegistry.id_of(ship)
	var e: Dictionary = _entries.get(id, {})
	if not e.is_empty():
		_end(id, "destroyed")


## End of a peer's disconnect grace: its stored ships and dock entries are deleted.
func _on_peer_ships_removed(peer_id: int) -> void:
	_carrier.on_peer_removed(peer_id)
	for key: String in _stored:
		var keep: Array = []
		for rec: Dictionary in _stored[key]:
			if int(rec["owner_peer"]) == peer_id:
				_marked.erase(rec)
				_perf.add_count("Docking.stored_count", -1)
			else:
				keep.append(rec)
		_stored[key] = keep
	for e: Dictionary in _entries.values():
		if int(e["peer"]) == peer_id:
			_end(int(e["id"]), "lost", false)


func _on_undock_requested(_peer_id: int, ship_ids: Array) -> void:
	_perf.begin("Docking.request")
	_carrier.undock(ship_ids)
	for raw in ship_ids:
		for key: String in _stored:
			for rec: Dictionary in _stored[key]:
				if int(rec["net_id"]) != int(raw):
					continue
				_launch(rec)
				if int(rec["leader_id"]) == int(rec["net_id"]):
					for other: Dictionary in _stored[key]:   # the escorts leave with their leader
						if int(other["leader_id"]) == int(rec["net_id"]):
							_launch(other)
	_wake()
	_perf.end("Docking.request")


## A fleet ship with a crew and no pilot stays docked (system-ai/system-pilots.md §6).
func _launch(rec: Dictionary) -> void:
	var peer := int(rec["owner_peer"])
	if not rec.get("is_player", false) and not _is_controlled(peer, int(rec["net_id"])) \
			and (rec.get("pilot", {}) as Dictionary).is_empty() and int(_crew_limits_of(rec)["capacity"]) > 0:
		Session.economy.send_result(peer, &"pilot", false, "no_pilot", {"ship_id": int(rec["net_id"])})
		return
	_mark(rec)


# ─── Economy requests (system-economy.md §6.2, §8, §9) ───────────────────────

## The stored record of ship `id` at `key` in this instance, {} when there is none.
func _stored_rec(key: String, id: int) -> Dictionary:
	for rec: Dictionary in _recs_at(key):
		if int(rec["net_id"]) == id:
			return rec
	return {}


## Service check shared by market, trade and repair: "" when the station has a working `function`.
func _service_reason(key: String, function: StringName, recs: Array) -> String:
	for rec: Dictionary in recs:
		if rec.get("undock", false):
			return "busy"
	if CarrierDock.is_key(key):   # a carrier refits from its hold; it sells and buys nothing (carrier spec §4)
		return "" if function == &"outfitting" else "no_service"
	var st := _station(key)
	if st == null or not st.services(_cfg.service_functions).has(function):
		return "no_service"
	if function == &"market" and not Session.economy.markets.has(key):
		Session.economy.set_station(key, st.market_role(), st.economy_lines())
	return ""


func _hold_of(rec: Dictionary) -> float:
	return float(_stats_of(rec).get("cargo_volume", 0.0))


func _stats_of(rec: Dictionary) -> Dictionary:
	return _factory.stats_of(rec["class_id"], rec["variant_id"], rec.get("loadout", {}))


# ─── Outfitting requests (system-loadout.md §8) ──────────────────────────────

## Item storage of a dock host: the player's station storage, or the carrier's hold (carrier spec §4).
func _storage_of(prec: PlayerRecord, key: String) -> Dictionary:
	return _carrier.items_at(key) if CarrierDock.is_key(key) else prec.storage.get(key, {})


func _store_count(prec: PlayerRecord, key: String, item_id: String) -> int:
	return int(_carrier.items_at(key).get(item_id, 0)) if CarrierDock.is_key(key) else prec.stored(key, item_id)


func _store_add(prec: PlayerRecord, key: String, item_id: String, n: int) -> void:
	if CarrierDock.is_key(key):
		_carrier.add_item(key, item_id, n)
	else:
		prec.store(key, item_id, n)


func _on_outfit_requested(peer_id: int, key: String, request: StringName, args: Array) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if rec.is_empty():
		return
	var kind := &"fit" if request == &"request_fit" else &"outfit"
	var info := {}
	var why := _service_reason(key, &"outfitting", [rec])
	if why == "" and CarrierDock.is_key(key) and request != &"request_fit":
		why = "no_service"   # a carrier only refits (carrier spec §4)
	if why == "":
		match request:
			&"request_outfit_buy":
				why = _outfit_buy(prec, key, String(args[0]), int(args[1]))
			&"request_outfit_sell":
				why = _outfit_sell(prec, key, int(args[0]), String(args[1]), int(args[2]))
			&"request_item_move":
				why = _item_move(prec, key, int(args[0]), int(args[1]), String(args[2]), int(args[3]))
			_:
				info = {"ship_id": int(args[0]), "place": String(args[1]), "item_id": String(args[2])}
				why = "not_fittable" if int(args[0]) != prec.controlled_id else _fit(prec, rec, key, info)
	Session.economy.send_result(peer_id, kind, why == "", why, info)
	if why != "":
		return
	var items: Dictionary = _storage_of(prec, key)
	Session.to_peer(peer_id, Session.client_emit, [&"storage_changed", [key, items.duplicate()]], true, 24 + 24 * items.size())
	Session.economy.send_wallet(peer_id)
	_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))   # FLEET tab refresh
	Session.economy.send_cargo(peer_id, int(rec["net_id"]), rec.get("cargo", {}), _hold_of(rec))
	if kind == &"fit":
		Session.to_peer(peer_id, Session.client_emit, [&"loadout_changed", [null, info["place"], info["item_id"]]], true, 48)


func _outfit_buy(prec: PlayerRecord, key: String, item_id: String, n: int) -> String:
	if n < 1 or n > ContentRegistry.get_economy_config().max_trade_units:
		return "bad_amount"
	var price := Fit.price(item_id)
	if price <= 0:
		return "not_for_sale"
	if not Session.economy.debit(EconomyService.account_of(prec.peer_id), price * n, &"outfit_buy"):
		return "no_credits"
	prec.store(key, item_id, n)
	return ""


## The stored ship of this peer, or {}.
func _own_rec(prec: PlayerRecord, key: String, ship_id: int) -> Dictionary:
	var rec := _stored_rec(key, ship_id)
	return rec if not rec.is_empty() and int(rec["owner_peer"]) == prec.peer_id else {}


## How many of an item are at `source` (0 = storage, else an own docked ship).
func _count_at(prec: PlayerRecord, key: String, source: int, item_id: String) -> int:
	if source == 0:
		return prec.stored(key, item_id)
	return int(_own_rec(prec, key, source).get("cargo", {}).get(item_id, 0))


## Adds `n` (negative removes) of an item at `source`. The caller checks count and space.
func _add_at(prec: PlayerRecord, key: String, source: int, item_id: String, n: int) -> void:
	if source == 0:
		prec.store(key, item_id, n)
		return
	var rec := _own_rec(prec, key, source)
	var cargo: Dictionary = rec.get("cargo", {}).duplicate()
	cargo[item_id] = int(cargo.get(item_id, 0)) + n
	if cargo[item_id] <= 0:
		cargo.erase(item_id)
	rec["cargo"] = cargo


func _item_move(prec: PlayerRecord, key: String, from: int, to: int, item_id: String, n: int) -> String:
	if from == to or (from != 0 and _own_rec(prec, key, from).is_empty()) or (to != 0 and _own_rec(prec, key, to).is_empty()):
		return "bad_request"
	if not Cargo.is_item(item_id) or n < 1 or n > _count_at(prec, key, from, item_id):
		return "not_stored"
	if to != 0:
		var rec := _own_rec(prec, key, to)
		if Cargo.volume(rec.get("cargo", {}), ContentRegistry.goods) + Fit.volume(item_id) * n > _hold_of(rec) + Pricing.EPS:
			return "hold_full"
	_add_at(prec, key, from, item_id, -n)
	_add_at(prec, key, to, item_id, n)
	return ""


func _outfit_sell(prec: PlayerRecord, key: String, source: int, item_id: String, n: int) -> String:
	if not Cargo.is_item(item_id) or n < 1 or n > _count_at(prec, key, source, item_id):
		return "not_stored"
	var unit := roundi(Fit.price(item_id) * ContentRegistry.get_economy_config().outfit_sell_fraction)
	if unit <= 0:
		return "not_for_sale"
	_add_at(prec, key, source, item_id, -n)
	Session.economy.credit(EconomyService.account_of(prec.peer_id), unit * n, &"outfit_sell")
	return ""


## Moves one item between storage and the stored ship; "" or the refusal reason. All or nothing.
## Adds the new loadout to `info`. Hull damage stays; shield and power are full (the ship is docked).
func _fit(prec: PlayerRecord, rec: Dictionary, key: String, info: Dictionary) -> String:
	var def := ContentRegistry.get_ship(rec["class_id"])
	if def == null or def.kit.is_empty() or not def.default_loadout.has("core"):
		return "not_fittable"
	var place: String = info["place"]
	var item_id: String = info["item_id"]
	var loadout := ShipFactory.resolve_loadout(def, rec.get("loadout", {}), rec.get("variant_id", ""))
	var fit_id := item_id
	var is_part := place.begins_with("part:")
	var position := place.get_slice(":", 1)
	if is_part:
		var prefix := "%s/%s/" % [rec["class_id"], position]
		if not item_id.begins_with(prefix):
			return "wrong_part"
		fit_id = item_id.trim_prefix(prefix)
	# The item comes from storage first, then from the hold of this ship.
	var from_hold := not item_id.is_empty() and _store_count(prec, key, item_id) < 1
	var cargo: Dictionary = rec.get("cargo", {}).duplicate()
	if from_hold:
		if int(cargo.get(item_id, 0)) < 1:
			return "not_stored"
		cargo[item_id] = int(cargo[item_id]) - 1
		if cargo[item_id] <= 0:
			cargo.erase(item_id)
	var res := Fit.check(def, loadout, place, fit_id)
	if not res["ok"]:
		return res["reason"]
	var next: Dictionary = res["loadout"]
	next["fitted"] = true
	var old_stats := _stats_of(rec)
	var stats := _factory.stats_of(rec["class_id"], rec["variant_id"], next)
	if Cargo.volume(cargo, ContentRegistry.goods) > float(stats.get("cargo_volume", 0.0)):
		return "cargo_full"

	if from_hold:
		rec["cargo"] = cargo
	elif not item_id.is_empty():
		_store_add(prec, key, item_id, -1)
	var removed: Dictionary = res["removed"]
	for from: String in removed:
		_store_add(prec, key, removed[from], 1)
	if is_part:   # the old part itself
		var slot_ids: Array = def.kit["slots"].filter(func(s: Dictionary) -> bool: return s["parts"].keys()[0] == position)[0]["ids"]
		_store_add(prec, key, "%s/%s/%s" % [rec["class_id"], position, loadout.get("parts", {}).get(position, slot_ids[0])], 1)
	var lost := float(old_stats.get("hp", 0.0)) - float(rec["hull"])
	rec["hull"] = maxf(float(stats.get("hp", 0.0)) - lost, 1.0)
	rec["shield"] = float(stats.get("shield_max", 0.0))
	rec["power"] = float(stats.get("power_capacity", 0.0))
	rec["loadout"] = next
	rec.erase("hull_max")   # carrier repair recomputes it
	prec.loadout = next
	info["loadout"] = next.duplicate(true)
	return ""


func _on_market_requested(peer_id: int, key: String) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if rec.is_empty():
		return   # the ship is not stored in this instance
	var eco := Session.economy
	var why := _service_reason(key, &"market", [rec])
	if why != "":
		eco.send_result(peer_id, &"market", false, why)
		return
	eco.send_wallet(peer_id)
	_deliver(key, rec)
	eco.send_cargo(peer_id, int(rec["net_id"]), rec.get("cargo", {}), _hold_of(rec))
	eco.send_market(peer_id, key)
	eco.send_board(prec, key)


func _on_trade_requested(peer_id: int, key: String, good: StringName, units: int, side: StringName) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if rec.is_empty():
		return
	var eco := Session.economy
	var info := {"good": good, "units": units, "side": side, "total": 0}
	var why := _service_reason(key, &"market", [rec])
	if why != "":
		eco.send_result(peer_id, &"trade", false, why, info)
		return
	var cap := _hold_of(rec)
	var sell := side == &"sell"
	var ships := _peer_recs(key, peer_id)
	ships.erase(rec)
	ships.push_front(rec)   # the flown ship sells first
	var hold: Dictionary = rec.get("cargo", {})
	if sell:
		var total := 0
		for r: Dictionary in ships:
			total += int(r.get("cargo", {}).get(String(good), 0))
		total += prec.stored_goods(key, String(good))
		hold = hold.duplicate()
		hold[String(good)] = total
	var res := eco.execute_trade(key, EconomyService.account_of(peer_id), hold, cap, String(good), side, units)
	info["total"] = int(res["total"])
	eco.send_result(peer_id, &"trade", bool(res["ok"]), String(res["reason"]), info)
	if not res["ok"]:
		return
	if sell:
		var left := units
		for r: Dictionary in ships:
			var n := mini(left, int(r.get("cargo", {}).get(String(good), 0)))
			if n > 0:
				_add_at(prec, key, int(r["net_id"]), String(good), -n)
				left -= n
		if left > 0:
			prec.store_goods(key, String(good), -left)
	else:
		rec["cargo"] = res["cargo"]
	_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))
	eco.send_wallet(peer_id)
	eco.send_cargo(peer_id, int(rec["net_id"]), rec["cargo"], cap)
	eco.send_market(peer_id, key)


func _on_contract_requested(peer_id: int, key: String, contract_id: String) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if rec.is_empty():
		return
	var eco := Session.economy
	var why := _service_reason(key, &"market", [rec])
	var offer: Dictionary = {}
	for c: Dictionary in eco.contracts(prec, key):
		if c["id"] == contract_id:
			offer = c
	if why == "" and offer.is_empty():
		why = "no_contract"
	if why == "":
		var cargo: Dictionary = rec.get("cargo", {}).duplicate()
		cargo[TradeLife.cargo_key(offer)] = int(offer["units"])
		if Cargo.volume(cargo, ContentRegistry.goods) > _hold_of(rec) + Pricing.EPS:
			why = "hold_full"
		elif not eco.debit(EconomyService.account_of(peer_id), int(offer["deposit"]), &"contract_deposit"):
			why = "no_credits"
		else:
			offer["ship_id"] = int(rec["net_id"])
			offer["deadline"] = Time.get_ticks_msec() + int(ContentRegistry.get_economy_config().contract_minutes * 60000.0)
			prec.contracts.append(offer)
			rec["cargo"] = cargo
	eco.send_result(peer_id, &"contract", why == "", why, offer.merged({"accepted": true}))
	if why != "":
		return
	_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))
	eco.send_cargo(peer_id, int(rec["net_id"]), rec["cargo"], _hold_of(rec))
	eco.send_board(prec, key)


# ─── Refining and ship sales (system-mining.md §7, §8) ───────────────────────

var _refine_rng := RandomNumberGenerator.new()


func _on_refine_requested(peer_id: int, key: String, source: int, ore: StringName, units: int) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if rec.is_empty():
		return
	_perf.begin("Mining.refine")
	var info := {"ore": ore, "units": units}
	var why := _refine(prec, key, rec, source, String(ore), units, info)
	_perf.end("Mining.refine")
	Session.economy.send_result(peer_id, &"refine", why == "", why, info)
	if why == "":
		_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))
		Session.economy.send_cargo(peer_id, int(rec["net_id"]), rec.get("cargo", {}), _hold_of(rec))


## "" and `info` gets fee, out and stored ({material: units}), or the refusal reason. All or nothing.
func _refine(prec: PlayerRecord, key: String, rec: Dictionary, source: int, ore: String, units: int,
		info: Dictionary) -> String:
	var from := rec if source == 0 else _own_rec(prec, key, source)
	if from.is_empty():
		return "bad_request"
	var why := _service_reason(key, &"ore_processing", [rec, from])
	if why != "":
		return why
	var mining := ContentRegistry.get_mining_config()
	if units < 1 or units > ContentRegistry.get_economy_config().max_trade_units:
		return "bad_amount"
	var have := prec.stored_goods(key, ore) if source == 0 else int(from.get("cargo", {}).get(ore, 0))
	if not ContentRegistry.goods.has(ore) or not ore.contains("_ore_") or have < units:
		return "no_cargo"
	var fee := units * mining.refine_fee
	if fee > 0 and not Session.economy.debit(EconomyService.account_of(prec.peer_id), fee, &"refine"):
		return "no_credits"
	var made := Mining.refine(StringName(ore), units, _refine_rng, mining)
	var stored: Dictionary = {}
	if source == 0:
		prec.store_goods(key, ore, -units)
		stored = made.duplicate()
	else:
		_add_at(prec, key, source, ore, -units)
		var cap := _hold_of(from)
		for m: String in made:
			var volume: float = ContentRegistry.goods[m].volume
			var room := maxi(floori((cap - Cargo.volume(from.get("cargo", {}), ContentRegistry.goods) + Pricing.EPS) / volume), 0)
			var fit := mini(room, int(made[m]))
			if fit > 0:
				_add_at(prec, key, source, m, fit)
			if int(made[m]) > fit:
				stored[m] = int(made[m]) - fit
	for m: String in stored:
		prec.store_goods(key, m, int(stored[m]))
	info.merge({"fee": fee, "out": made, "stored": stored})
	return ""


## A hauler unloaded here: a player docked at this station sees the new storage at once.
func _on_station_goods_changed(peer_id: int, key: String) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if not rec.is_empty():
		_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))


func _on_ship_purchase_requested(peer_id: int, key: String, class_id: String) -> void:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var rec := _stored_rec(key, prec.controlled_id) if prec != null else {}
	if rec.is_empty():
		return
	var info := {"class_id": class_id}
	var why := _buy_ship(prec, key, rec, class_id, info)
	Session.economy.send_result(peer_id, &"buy_ship", why == "", why, info)
	if why == "":
		_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))


## A new stored ship with the default fit, docked in a berth that fits it. It leaves the bay with the
## buyer's ship (leader), outside the escort queue. "" or the refusal reason. All or nothing.
func _buy_ship(prec: PlayerRecord, key: String, buyer: Dictionary, class_id: String, info: Dictionary) -> String:
	var why := _service_reason(key, &"construction", [buyer])
	if why != "":
		return why
	var price := int(ContentRegistry.get_economy_config().ship_prices.get(class_id, 0))
	var def := ContentRegistry.get_ship(class_id)
	if price <= 0 or def == null:
		return "not_for_sale"
	var berth := choose_berth(_station(key).landing_berths(), _cfg.ship_size_order.find(def.size_class), _station(key).nav_center())
	if berth < 0:
		return "no_berth"
	if not Session.economy.debit(EconomyService.account_of(prec.peer_id), price, &"ship_buy"):
		return "no_credits"
	var variant: String = def.variants.keys()[0]
	var stats := _factory.stats_of(class_id, variant, {})
	_seq += 1
	_dock_n += 1
	var id := EntityRegistry.new_id()
	_stored[key].append({"net_id": id, "is_player": false, "owner_peer": prec.peer_id, "class_id": class_id,
		"variant_id": variant, "faction": buyer["faction"], "hull": float(stats.get("hp", 0.0)),
		"shield": float(stats.get("shield_max", 0.0)), "power": float(stats.get("power_capacity", 0.0)),
		"cargo": {}, "heat": {}, "loadout": {}, "ai_profile": "fleet_default", "fleet": true, "enemy": false, "pilot": {},
		"crew": {"sailors": int(Boarding.limits(stats, def.size_class)["required"]), "marines": 0},   # crew spec §3
		"station_key": key, "berth": berth, "leader_id": buyer["net_id"], "seq": _seq,
		"docked_ms": Time.get_ticks_msec(), "n": _dock_n})
	_perf.add_count("Docking.stored_count", 1)
	prec.owned[id] = true
	info.merge({"ship_id": id, "price": price})
	return ""


## Crew of a stored record ({sailors, marines}); a record without "crew" is full (crew spec §3).
func _crew_of(rec: Dictionary) -> Dictionary:
	var lim := _crew_limits_of(rec)
	return Boarding.clamp_crew(rec["crew"], lim) if rec.has("crew") else Boarding.full(lim)


func _crew_limits_of(rec: Dictionary) -> Dictionary:
	var def := ContentRegistry.get_ship(rec["class_id"])
	return Boarding.limits(_stats_of(rec), def.size_class if def != null else &"")


## Hire (delta > 0) or dismiss (delta < 0) `kind` ("sailors" / "marines") on an own stored ship at a station
## with a working habitat (crew spec §3). All or nothing; answer economy_result kind &"crew".
func _on_crew_requested(peer_id: int, key: String, ship_id: int, kind: StringName, delta: int) -> void:
	var rec := _stored_rec(key, ship_id)
	if rec.is_empty():
		if not _peer_recs(key, peer_id).is_empty():
			Session.economy.send_result(peer_id, &"crew", false, "not_stored")
		return   # nothing of this peer here: another instance answers
	var info := {"ship_id": ship_id, "kind": kind, "delta": delta}
	var why := _crew_change(peer_id, key, rec, String(kind), delta, info)
	Session.economy.send_result(peer_id, &"crew", why == "", why, info)
	if why == "":
		_msg(peer_id, int(rec["net_id"]), &"docked", _docked_info(rec, _station(key)))


func _crew_change(peer_id: int, key: String, rec: Dictionary, kind: String, delta: int, info: Dictionary) -> String:
	if int(rec["owner_peer"]) != peer_id:
		return "not_owner"
	if not kind in ["sailors", "marines"] or delta == 0 or absi(delta) > 1000:
		return "bad_amount"
	var why := _service_reason(key, &"habitat", [rec])
	if why != "":
		return why
	var lim := _crew_limits_of(rec)
	var crew := _crew_of(rec)
	var n := int(crew[kind]) + delta
	if n < 0:
		return "none"
	if kind == "sailors" and n < 1 and Pilots.is_npc(rec.get("pilot", {})):
		return "pilot_aboard"   # the pilot is one of the crew and the last to go (system-pilots.md §6)
	if n > int(lim["capacity" if kind == "sailors" else "marines"]):
		return "full"
	var price := maxi(delta, 0) * int(Boarding.CFG.hire_price.get(kind, 0))
	if price > 0 and not Session.economy.debit(EconomyService.account_of(peer_id), price, &"crew"):
		return "no_credits"
	crew[kind] = n
	rec["crew"] = crew
	info["price"] = price
	info["crew"] = crew.duplicate()
	return ""


## Hire or move a pilot (system-ai/system-pilots.md §6) at a station with a working habitat. pilot_id 0 =
## hire a pilot of level `skill`; else move that own pilot (two ships swap). ship_id 0 = the player's pool.
## All or nothing; answer economy_result kind &"pilot".
func _on_pilot_requested(peer_id: int, key: String, pilot_id: int, ship_id: int, skill: StringName) -> void:
	var recs := _peer_recs(key, peer_id)
	if recs.is_empty():
		return   # nothing of this peer here: another instance answers
	var info := {"ship_id": ship_id, "price": 0}
	var why := _pilot_change(peer_id, key, recs, pilot_id, ship_id, String(skill), info)
	Session.economy.send_result(peer_id, &"pilot", why == "", why, info)
	if why == "":
		_msg(peer_id, int(recs[0]["net_id"]), &"docked", _docked_info(recs[0], _station(key)))


func _pilot_change(peer_id: int, key: String, recs: Array, pilot_id: int, ship_id: int, skill: String,
		info: Dictionary) -> String:
	var why := _service_reason(key, &"habitat", recs)
	if why != "":
		return why
	var prec: PlayerRecord = Session.records[peer_id]
	var dest := {}
	if ship_id != 0:
		dest = _stored_rec(key, ship_id)
		if dest.is_empty():
			return "not_stored"
		if int(dest["owner_peer"]) != peer_id:
			return "not_owner"
		if _is_controlled(peer_id, ship_id):
			return "you_fly"
		if int(_crew_of(dest)["sailors"]) < 1:
			return "no_crew"
	var old: Dictionary = dest.get("pilot", {})
	if pilot_id == 0:
		var level := ContentRegistry.get_pilot_skill(skill)
		if level == null or level.hire_price <= 0:
			return "not_hireable"
		if not Session.economy.debit(EconomyService.account_of(peer_id), level.hire_price, &"pilot"):
			return "no_credits"
		_seq += 1
		var hired := Pilots.create(StringName(skill), String(recs[0]["faction"]), hash([key, _seq, Time.get_ticks_usec()]))
		info["price"] = level.hire_price
		if ship_id == 0:
			prec.pilots.append(hired)
		else:
			if not old.is_empty():
				prec.pilots.append(old)
			dest["pilot"] = hired
		return ""
	var pooled := prec.pilots.filter(func(p: Dictionary) -> bool: return int(p["id"]) == pilot_id)
	var from := {}
	for r: Dictionary in recs:
		if int((r.get("pilot", {}) as Dictionary).get("id", 0)) == pilot_id:
			from = r
	if pooled.is_empty() and from.is_empty():
		return "not_found"
	if ship_id == 0:
		if from.is_empty():
			return "not_found"   # it is in the pool already
		prec.pilots.append(from["pilot"])
		from["pilot"] = {}
	elif not from.is_empty():
		if int(from["net_id"]) == ship_id:
			return "bad_amount"
		dest["pilot"] = from["pilot"]
		from["pilot"] = old   # swap
	else:
		prec.pilots.erase(pooled[0])
		if not old.is_empty():
			prec.pilots.append(old)
		dest["pilot"] = pooled[0]
	return ""


## Pays every accepted contract whose cargo is now docked at its destination; late ones are dropped.
func _deliver(key: String, rec: Dictionary) -> void:
	var prec: PlayerRecord = Session.records.get(int(rec.get("owner_peer", 0)))
	if prec == null:
		return
	for c: Dictionary in prec.contracts.duplicate():
		var cargo: Dictionary = rec.get("cargo", {})
		var hold_key := TradeLife.cargo_key(c)
		var late := Time.get_ticks_msec() > int(c["deadline"])
		if not cargo.has(hold_key) or (c["dest"] != key and not late):
			continue
		var carried := int(cargo[hold_key])
		cargo.erase(hold_key)
		prec.contracts.erase(c)
		prec.done_contracts.append(c["id"])
		var full := carried >= int(c["units"]) and not late
		if full:
			Session.economy.credit(EconomyService.account_of(prec.peer_id), int(c["deposit"]) + int(c["reward"]), &"quest")
		Session.economy.send_result(prec.peer_id, &"contract", full, "" if full else "contract_failed", c)


func _on_repair_requested(peer_id: int, key: String, ship_ids: Array) -> void:
	var mine := _peer_recs(key, peer_id)
	if mine.is_empty():
		return   # nothing of this peer is stored here (another instance, or not at this station)
	var recs: Array = []
	for raw in ship_ids:
		var r := _stored_rec(key, int(raw))
		if r.is_empty() or int(r["owner_peer"]) != peer_id:
			Session.economy.send_result(peer_id, &"repair", false, "not_stored")   # all or nothing
			return
		if r not in recs:
			recs.append(r)
	var eco := Session.economy
	var why := _service_reason(key, &"repair", recs)
	if why != "":
		eco.send_result(peer_id, &"repair", false, why)
		return
	var ships := _repair_inputs(recs)
	var total := Repair.total(ships, ContentRegistry.get_economy_config())
	if total > 0 and not eco.debit(EconomyService.account_of(peer_id), total, &"repair"):
		eco.send_result(peer_id, &"repair", false, "no_credits", {"total": total})
		return
	for i in recs.size():
		recs[i]["hull"] = ships[i]["hull_max"]
		recs[i].erase("parts")   # every part whole again (phase-damage_resolution.md §Part damage)
	eco.send_result(peer_id, &"repair", true, "", {"total": total})
	_send_repair_quote(peer_id, key, mine)


func _on_repair_quote_requested(peer_id: int, key: String) -> void:
	var mine := _peer_recs(key, peer_id)
	if mine.is_empty():
		return   # the peer has no ship stored here
	var why := _service_reason(key, &"repair", mine)
	if why != "":
		Session.economy.send_result(peer_id, &"repair", false, why)
		return
	_send_repair_quote(peer_id, key, mine)


## Stored records of `peer_id` at `key` in this instance: the controlled ship first, then by id.
func _peer_recs(key: String, peer_id: int) -> Array:
	var prec: PlayerRecord = Session.records.get(peer_id)
	var first := prec.controlled_id if prec != null else -1
	var out: Array = []
	for r: Dictionary in _stored.get(key, []):
		if int(r["owner_peer"]) == peer_id:
			out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka := -1 if int(a["net_id"]) == first else int(a["net_id"])
		var kb := -1 if int(b["net_id"]) == first else int(b["net_id"])
		return ka < kb)
	return out


## [{hull, hull_max, base_value}] for Repair.total, in the order of `recs`.
func _repair_inputs(recs: Array) -> Array:
	var ships: Array = []
	for r: Dictionary in recs:
		var def := ContentRegistry.get_ship(r["class_id"])
		ships.append({"hull": r["hull"], "hull_max": float(_stats_of(r).get("hp", 0.0)),
			"base_value": def.base_value if def != null else 0})
	return ships


## repair_quote (system-economy.md §9.2): the damaged ships among `recs` (already in display order).
func _send_repair_quote(peer_id: int, key: String, recs: Array) -> void:
	var cfg := ContentRegistry.get_economy_config()
	var inputs := _repair_inputs(recs)
	var out: Array = []
	for i in recs.size():
		var s: Dictionary = inputs[i]
		var c := Repair.cost(float(s["hull"]), float(s["hull_max"]), int(s["base_value"]), cfg)
		if float(s["hull"]) >= float(s["hull_max"]):
			continue
		var def := ContentRegistry.get_ship(recs[i]["class_id"])
		out.append({"id": int(recs[i]["net_id"]), "name": def.display_name if def != null else String(recs[i]["class_id"]),
			"hull": float(s["hull"]), "hull_max": float(s["hull_max"]), "cost": c})
	Session.economy.send_repair_quote(peer_id, key, out)


func _mark(rec: Dictionary) -> void:
	if not rec.get("undock", false):
		rec["undock"] = true
		rec["waiting"] = false
		_mark_seq += 1
		rec["mark_n"] = _mark_seq
		_marked.append(rec)


# ─── Tick ────────────────────────────────────────────────────────────────────

func _wake() -> void:
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	_perf.begin("Docking.update")
	_drop_and_timeout()
	_hold_tests()
	_lane_dirs()
	_grants()
	_undock_spawns()
	_clear_tests()
	_refresh_goals()
	_perf.end("Docking.update")
	if _entries.is_empty() and _marked.is_empty():
		_lane_dir.clear()   # every lane is empty and nobody waits: no direction (§7.5)
		set_physics_process(false)


## Step 1: entries whose ship left the registry end (`lost`); lane holders time out.
func _drop_and_timeout() -> void:
	var now := Time.get_ticks_msec()
	for e: Dictionary in _entries.values():
		var id := int(e["id"])
		var state: StringName = e["state"]
		if _ship(id) == null:
			_end(id, "lost", state != UNDOCKING)   # no message for an undocking ship (§10)
		elif state == APPROACHING and now - int(e["since_ms"]) > int(_cfg.lane_hold_timeout_sec * 1000.0):
			_end(id, "timeout")
		elif state == UNDOCKING and now - int(e["since_ms"]) > int(_cfg.undock_timeout_sec * 1000.0):
			_end(id, "undocked")


## Step 2: a lane holder docks when it is close to the hold point and slow.
func _hold_tests() -> void:
	for e: Dictionary in _entries.values():
		if e["state"] != APPROACHING:
			continue
		var ship := _ship(int(e["id"]))
		var st := _station(e["station_key"])
		if ship != null and st != null and _at_hold(ship, st.landing_berths()[int(e["berth"])]):
			_dock_ship(e, ship, st)


func _at_hold(ship: Ship, b: Dictionary) -> bool:
	return ship.is_inside_tree() and ship.global_position.distance_to(b["hold"]) <= _cfg.dock_tolerance_m \
			and ship.linear_velocity.length() <= _cfg.dock_tolerance_speed


## Step 3: lane grants (system-docking.md §7.2). Entries are visited in (seq, index) order, so the
## lowest one that meets the rules gets a free lane.
func _grants() -> void:
	var waiting: Array = []
	for e: Dictionary in _entries.values():
		if e["state"] == REQUESTED:
			waiting.append(e)
	if waiting.is_empty():
		return
	waiting.sort_custom(_before)
	for e: Dictionary in waiting:
		if e["state"] != REQUESTED or _lane_busy(_lane_key(e["station_key"], int(e["berth"]))) \
				or not _predecessor_in_lane(e) \
				or not _lane_allows(_lane_key(e["station_key"], int(e["berth"])), &"in", int(e["seq"])):
			continue
		var ship := _ship(int(e["id"]))
		var st := _station(e["station_key"])
		if ship == null or st == null or not ship.is_inside_tree():
			continue
		var b: Dictionary = st.landing_berths()[int(e["berth"])]
		if ship.global_position.distance_to(b["mouth"]) > _cfg.lane_call_distance_m:
			continue
		var lane_key := _lane_key(e["station_key"], int(e["berth"]))
		var ahead_id := int(_lanes.get(lane_key, 0))   # the ship still in front in this lane (0 = none)
		_lanes[lane_key] = int(e["id"])
		e["state"] = APPROACHING
		e["since_ms"] = Time.get_ticks_msec()
		e["ahead"] = 0
		var out: Vector3 = b["out"]
		_push_goal(e, {"mode": "lane", "mouth": b["mouth"], "hold": b["hold"], "facing": -out,
				"bands": b["def"].speed_bands, "ahead": ahead_id}.merged(_ring(st)))
		_msg(int(e["peer"]), int(e["id"]), &"approaching", _route_info(e, st, b))
		if _at_hold(ship, b):   # a ship that is already at the hold point docks at once
			_dock_ship(e, ship, st)


## Step 3a: lane directions (system-docking.md §7.5). A lane carries ships one way at a time and
## changes direction only while it is empty and its batch is done.
func _lane_dirs() -> void:
	_want_in.clear()
	_want_out.clear()
	for e: Dictionary in _entries.values():
		if e["state"] != REQUESTED:
			continue
		var ship := _ship(int(e["id"]))
		var st := _station(e["station_key"])
		if ship == null or st == null or not ship.is_inside_tree() or ship.global_position.distance_to(
				st.landing_berths()[int(e["berth"])]["mouth"]) > _cfg.lane_call_distance_m:
			continue
		_want_min(_want_in, _lane_key(e["station_key"], int(e["berth"])), int(e["seq"]))
	for rec: Dictionary in _marked:
		_want_min(_want_out, _lane_key(rec["station_key"], int(rec["berth"])), int(rec["mark_n"]))
	var keys: Dictionary = _lane_dir.duplicate()
	keys.merge(_want_in)
	keys.merge(_want_out)
	for key: String in keys:
		if _lanes.has(key):
			continue   # not empty: the direction stays
		var cur: Dictionary = _lane_dir.get(key, {})
		if not cur.is_empty():
			var mine: Dictionary = _want_in if cur["dir"] == &"in" else _want_out
			if mine.has(key) and int(mine[key]) <= int(cur["cap"]):
				continue   # the batch still has ships waiting
		var wi := _want_in.has(key)
		var wo := _want_out.has(key)
		var dir := &""
		if wi and wo:
			dir = &"out" if cur.get("dir", &"out") == &"in" else &"in"
		elif wi:
			dir = &"in"
		elif wo:
			dir = &"out"
		if dir == &"":
			_lane_dir.erase(key)
		else:
			_lane_dir[key] = {"dir": dir, "cap": _seq if dir == &"in" else _mark_seq}


static func _want_min(want: Dictionary, key: String, n: int) -> void:
	want[key] = mini(int(want.get(key, n)), n)


## A ship with order number n may use the lane in direction dir: the lane runs that way, and the
## ship is in the batch or nobody waits on the other side (§7.5).
func _lane_allows(key: String, dir: StringName, n: int) -> bool:
	var d: Dictionary = _lane_dir.get(key, {})
	if d.get("dir", &"") != dir:
		return false
	return n <= int(d["cap"]) or not (_want_out if dir == &"in" else _want_in).has(key)


## OUT lane: room for the next ship when the newest ship that spawned is undock_spacing_m from the hold.
func _out_room(key: String, hold: Vector3) -> bool:
	var holder := int(_lanes.get(key, 0))
	if holder == 0:
		return true
	var ship := _ship(holder)
	return (_entries.get(holder, {}) as Dictionary).get("state", &"") == UNDOCKING and ship != null \
			and _pos(ship).distance_to(hold) >= _cfg.undock_spacing_m


## Rule 1 of §7.2: a lane is busy while it has a holder that is not an approaching ship inside the
## release distance of its hold point.
func _lane_busy(lane_key: String) -> bool:
	var holder := int(_lanes.get(lane_key, 0))
	if holder == 0:
		return false
	var h: Dictionary = _entries.get(holder, {})
	var ship := _ship(holder)
	var st := _station(h["station_key"]) if not h.is_empty() else null
	if h.is_empty() or h["state"] != APPROACHING or ship == null or st == null or not ship.is_inside_tree():
		return true
	return ship.global_position.distance_to(st.landing_berths()[int(h["berth"])]["hold"]) > _cfg.lane_release_distance_m


## Rule 2 of §7.2: the previous ship of the same procession is in its lane, docked or gone.
func _predecessor_in_lane(e: Dictionary) -> bool:
	var pred: Dictionary = {}
	for o: Dictionary in _entries.values():
		if int(o["seq"]) == int(e["seq"]) and int(o["index"]) < int(e["index"]) \
				and (pred.is_empty() or int(o["index"]) > int(pred["index"])):
			pred = o
	return pred.is_empty() or pred["state"] != REQUESTED


static func _before(a: Dictionary, b: Dictionary) -> bool:
	return int(a["seq"]) < int(b["seq"]) or (int(a["seq"]) == int(b["seq"]) and int(a["index"]) < int(b["index"]))


## Step 4: marked records leave in (seq, dock order) when their lane runs OUT with room and the hold
## point is clear (§7.5). The ship is built inside the bay and flies out down the lane.
func _undock_spawns() -> void:
	if _marked.is_empty():
		return
	var order: Array = _marked.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["seq"]) < int(b["seq"]) or (int(a["seq"]) == int(b["seq"]) and int(a["n"]) < int(b["n"])))
	var blocked: Dictionary = {}   # seq -> true once a record of that procession stays
	for rec: Dictionary in order:
		var seq := int(rec["seq"])
		var released: bool = rec.get("release", false)
		var st := _station(rec["station_key"])
		var ok := st != null and (released or not blocked.has(seq))
		if ok:
			var key := _lane_key(rec["station_key"], int(rec["berth"]))
			var b: Dictionary = st.landing_berths()[int(rec["berth"])]
			ok = (released or (_lane_allows(key, &"out", int(rec["mark_n"])) and _out_room(key, b["hold"]))) \
					and not _ship_near(b["hold"], _cfg.undock_exit_clearance_m)
		if not ok:
			blocked[seq] = true
			if not rec.get("waiting", false):   # tell the owner once that the ship waits
				rec["waiting"] = true
				_msg(int(rec["owner_peer"]), int(rec["net_id"]), &"docked", _docked_info(rec, st))
			continue
		_spawn_undocked(rec, st)


## Step 5: an undocked ship releases its lane when it is far enough from the exit.
func _clear_tests() -> void:
	for e: Dictionary in _entries.values():
		if e["state"] != UNDOCKING:
			continue
		var ship := _ship(int(e["id"]))
		if ship != null and ship.is_inside_tree() and ship.global_position.distance_to(e["exit"]) >= _cfg.undock_clear_m \
				and not (e.get("hollow", false) and _inside_station(ship, e["station_key"])):
			_end(int(e["id"]), "undocked")


## Step 6: wait points of the columns (system-docking.md §4.4). A ship gets a new goal and a new
## `requested` message only when its wait point or its place in the queue changed.
func _refresh_goals() -> void:
	var columns: Dictionary = {}   # "<station key>/<anchor>" -> Array of entries
	for e: Dictionary in _entries.values():
		if e["state"] == REQUESTED:
			var ckey := _lane_key(e["station_key"], int(e["anchor"]))
			if not columns.has(ckey):
				columns[ckey] = []
			columns[ckey].append(e)
	for ckey: String in columns:
		var col: Array = columns[ckey]
		col.sort_custom(_before)
		for k in col.size():
			var e: Dictionary = col[k]
			var st := _station(e["station_key"])
			if st == null:
				continue
			var anchor: Dictionary = st.landing_berths()[int(e["anchor"])]
			var out: Vector3 = anchor["out"]
			# One spacing to the side of the lane axis: leaving ships fly out along the axis (§4.4, §7.5).
			var wait_point: Vector3 = anchor["mouth"] + (out * (k + 1) + out.cross(Vector3.UP)) * _cfg.procession_spacing_m
			if st.is_hollow():   # outside the entry, not in the cavity (system-hollow_asteroid.md §5)
				var x: Array = st.hollow_exit(anchor["hold"])
				var dir: Vector3 = x[3]
				wait_point = x[0] + (dir * (k + 1) + dir.cross(Vector3.UP)) * HollowRock.config().wait_spacing_m
			var ahead := k + (1 if _lanes.has(_lane_key(e["station_key"], int(e["berth"]))) else 0)
			var moved: bool = wait_point != e["wait_point"]
			if not moved and ahead == int(e["ahead"]):
				continue
			e["wait_point"] = wait_point
			e["ahead"] = ahead
			if moved:
				_push_goal(e, {"mode": "wait", "point": wait_point, "facing": -out}.merged(_ring(st)))
			var info := _route_info(e, st, st.landing_berths()[int(e["berth"])])
			_msg(int(e["peer"]), int(e["id"]), &"requested", info)


# ─── Transfers ───────────────────────────────────────────────────────────────

## The hold test passed: the ship is stored and removed from the world. No write, no snap.
func _dock_ship(e: Dictionary, ship: Ship, st: Station) -> void:
	_perf.begin("Docking.transfer")
	var id := int(e["id"])
	var rec := ShipTransfer.capture(ship, ship)
	rec.erase("node")
	rec.erase("offset")
	rec["station_key"] = e["station_key"]
	rec["berth"] = e["berth"]
	rec["leader_id"] = e["leader_id"]
	rec["seq"] = e["seq"]
	rec["docked_ms"] = Time.get_ticks_msec()
	_dock_n += 1
	rec["n"] = _dock_n
	if not _stored.has(e["station_key"]):
		_stored[e["station_key"]] = []
	_stored[e["station_key"]].append(rec)
	_perf.add_count("Docking.stored_count", 1)
	_entries.erase(id)
	_release_lane(e)
	var prec: PlayerRecord = Session.records.get(int(e["peer"]))
	if prec != null and prec.controlled_id == id:
		prec.docked_at = e["station_key"]
	_deliver(String(e["station_key"]), rec)
	_msg(int(e["peer"]), id, &"docked", _docked_info(rec, st))
	if prec != null and prec.controlled_id == id:   # §12.3: the station header shows credits and hold at once
		Session.economy.send_wallet(int(e["peer"]))
		Session.economy.send_cargo(int(e["peer"]), id, rec.get("cargo", {}), _hold_of(rec))
	ship.queue_free()   # Session sends client_set_controlled(0); peers get client_despawn
	_perf.end("Docking.transfer")


## Rebuilds a stored ship at its berth exit, nose out along the lane (spawn state only, §9.2).
func _spawn_undocked(rec: Dictionary, st: Station) -> void:
	_perf.begin("Docking.transfer")
	var key: String = rec["station_key"]
	var b: Dictionary = st.landing_berths()[int(rec["berth"])]
	var out: Vector3 = b["out"]
	var yaw := atan2(-out.x, -out.z)
	var speed := minf(_cfg.undock_exit_speed, _factory.top_speed(rec["class_id"], rec["variant_id"], rec.get("loadout", {})))
	var ship := ShipTransfer.rebuild(_factory, rec, get_parent(), b["hold"], yaw, out * speed)
	(_stored[key] as Array).erase(rec)
	_marked.erase(rec)
	_perf.add_count("Docking.stored_count", -1)
	if ship == null:
		push_error("DockingService: could not rebuild ship %d (%s); record dropped" % [int(rec["net_id"]), rec["class_id"]])
		_perf.end("Docking.transfer")
		return
	var id := ship.net_id
	var peer := int(rec["owner_peer"])
	var e := {"id": id, "peer": peer, "station_key": key, "berth": rec["berth"],
		"leader_id": rec["leader_id"], "index": 0, "anchor": rec["berth"], "seq": rec["seq"],
		"state": UNDOCKING, "since_ms": Time.get_ticks_msec(), "goal": {}, "ahead": 0,
		"wait_point": Vector3.ZERO, "exit": b["exit"]}
	var goal := {"mode": "leave", "point": b["exit"] + out * (_cfg.undock_clear_m + _cfg.dock_tolerance_m), "facing": out,
		"station_key": key}
	var x: Array = st.hollow_exit(b["hold"])
	if not x.is_empty():   # out of a hollow asteroid through its entry (system-hollow_asteroid.md §5)
		e["exit"] = x[0]
		e["hollow"] = true
		goal["route"] = [x[1], x[0]]
		goal["point"] = x[0] + (x[3] as Vector3) * (_cfg.undock_clear_m + _cfg.dock_tolerance_m)
		goal["facing"] = x[3]
	_entries[id] = e
	_lanes[_lane_key(key, int(rec["berth"]))] = id
	var prec: PlayerRecord = Session.records.get(peer)
	if prec != null and prec.docked_at == key and rec["is_player"]:
		prec.docked_at = ""
	Session.economy.send_cargo(peer, id, ship.cargo, ship.cargo_volume)   # §9.4: the hold shows in the world too
	# The ship enters the tree deferred and its AIPilot connects in its own _ready: push the goal
	# when the ship is ready.
	# The point is a little past the clear distance: the ship brakes to it, so it passes the clear test.
	e["goal"] = goal
	ship.ready.connect(func() -> void: _bus.request_dock_goal.emit(id, goal), CONNECT_ONE_SHOT)
	_msg(peer, id, &"undocking", {"controlled": _is_controlled(peer, id), "station_key": key, "exit": b["exit"]})
	_perf.end("Docking.transfer")


## An entry ends: lane freed, goal cleared, the order is completed, and the owner is told.
func _end(id: int, reason: String, notify: bool = true) -> void:
	var e: Dictionary = _entries.get(id, {})
	if e.is_empty():
		return
	_entries.erase(id)
	_release_lane(e)
	var in_world := _ship(id) != null
	if in_world and not (e["goal"] as Dictionary).is_empty():
		_bus.request_dock_goal.emit(id, {})
	if in_world:
		_bus.navigation_order_completed.emit(id)
	if notify:
		_msg(int(e["peer"]), id, &"free", {"controlled": _is_controlled(int(e["peer"]), id), "reason": reason})


func _release_lane(e: Dictionary) -> void:
	var key := _lane_key(e["station_key"], int(e["berth"]))
	if int(_lanes.get(key, 0)) == int(e["id"]):
		_lanes.erase(key)
		for o: Dictionary in _entries.values():   # a ship still in front keeps the lane
			if o["station_key"] == e["station_key"] and int(o["berth"]) == int(e["berth"]) \
					and o["state"] in [APPROACHING, UNDOCKING] and int(o["id"]) != int(e["id"]):
				_lanes[key] = int(o["id"])


## A ship still within the nav circle of a station (a hollow asteroid: not out of the shell yet).
func _inside_station(ship: Ship, key: String) -> bool:
	var st := _station(key)
	return st != null and _pos(ship).distance_to(st.nav_center()) < st.nav_radius


func _push_goal(e: Dictionary, goal: Dictionary) -> void:
	e["goal"] = goal
	_bus.request_dock_goal.emit(int(e["id"]), goal)


## The docking ring of a station (system-docking.md §4.5), as goal keys.
func _ring(st: Station) -> Dictionary:
	return {"centre": st.nav_center(), "radius": st.nav_radius + _cfg.dock_ring_clearance_m, "clear": st.nav_radius,
		"station_key": st.station_key}


# ─── Owner messages ──────────────────────────────────────────────────────────

func _msg(peer_id: int, ship_id: int, state: StringName, info: Dictionary) -> void:
	Session.to_peer(peer_id, Session.client_emit, [&"dock_state_changed", [ship_id, state, info]], true, 200)


func _is_controlled(peer_id: int, ship_id: int) -> bool:
	var prec: PlayerRecord = Session.records.get(peer_id)
	return prec != null and prec.controlled_id == ship_id


func _route_info(e: Dictionary, st: Station, b: Dictionary) -> Dictionary:
	return {"controlled": _is_controlled(int(e["peer"]), int(e["id"])), "station_key": e["station_key"],
		"station_name": _station_name(st), "berth": e["berth"], "class_max": b["def"].ship_class_max,
		"mouth": b["mouth"], "entry": b["entry"], "hold": b["hold"], "exit": b["exit"],
		"bands": b["def"].speed_bands, "wait_point": e["wait_point"], "ahead": e["ahead"]}


func _docked_info(rec: Dictionary, st: Station) -> Dictionary:
	var peer := int(rec["owner_peer"])
	var ships: Array = []
	for o: Dictionary in _recs_at(rec["station_key"]):
		if int(o["owner_peer"]) == peer:
			var def := ContentRegistry.get_ship(o["class_id"])
			ships.append({"ship_id": int(o["net_id"]), "class_id": o["class_id"], "variant_id": o["variant_id"],
				"controlled": _is_controlled(peer, int(o["net_id"])), "faction": o.get("faction", ""),
				"cargo": (o.get("cargo", {}) as Dictionary).duplicate(), "hold": _hold_of(o),
				"crew": _crew_of(o), "crew_limits": _crew_limits_of(o),
				"pilot": (o.get("pilot", {}) as Dictionary).duplicate(),
				"loadout": ShipFactory.resolve_loadout(def, o.get("loadout", {}), o["variant_id"]) if def != null else {}})
	var prec: PlayerRecord = Session.records.get(peer)
	var key: String = rec["station_key"]
	if CarrierDock.is_key(key):   # carrier spec §3 rule 9, §4: refit from the carrier's hold only
		return {"controlled": _is_controlled(peer, int(rec["net_id"])), "station_key": key,
			"station_name": _carrier.host_name(key), "role": "", "services": [&"outfitting"], "carrier": true,
			"carrier_id": CarrierDock.id_of(key), "fleet_docked": ships.size(), "ships": ships,
			"waiting": false, "storage": _carrier.items_at(key), "goods": {}}
	return {"controlled": _is_controlled(peer, int(rec["net_id"])), "station_key": key,
		"station_name": _station_name(st), "role": String(st.role) if st != null and st.role != &"" else "",
		"services": st.services(_cfg.service_functions) if st != null else [],
		"fleet_docked": ships.size(), "ships": ships, "waiting": rec.get("waiting", false),
		"pilots": prec.pilots.duplicate(true) if prec != null else [],
		"storage": prec.storage.get(key, {}).duplicate() if prec != null else {},
		"goods": prec.goods_storage.get(key, {}).duplicate() if prec != null else {}}


static func _station_name(st: Station) -> String:
	if st == null:
		return ""
	if st.definition != null and st.definition.display_name != "":
		return st.definition.display_name
	return String(st.role).to_upper()


# ─── Helpers ─────────────────────────────────────────────────────────────────

## Stored records of a dock host: a station's list, or the carrier's bay records.
func _recs_at(key: String) -> Array:
	return _carrier.records_at(key) if CarrierDock.is_key(key) else _stored.get(key, [])


static func _lane_key(station_key: String, berth: int) -> String:
	return "%s/%d" % [station_key, berth]


## The station with this key in this instance (cached), or null.
func _station(key: String) -> Station:
	var st: Station = _stations.get(key)
	if st == null or not is_instance_valid(st):
		st = Station.find_by_key(get_parent(), key)
		if st != null:
			_stations[key] = st
	return st


## The live ship with this id in this instance, or null.
func _ship(id: int) -> Ship:
	var s := _registry.get_entity(id) as Ship
	return s if s != null and not s.is_queued_for_deletion() else null


## World position (a ship that is not in the tree yet has its spawn position).
static func _pos(ship: Ship) -> Vector3:
	return ship.global_position if ship.is_inside_tree() else ship.position


func _ship_near(point: Vector3, radius: float) -> bool:
	for s: Ship in _registry.query(&"ship"):
		if not s.is_queued_for_deletion() and _pos(s).distance_to(point) <= radius:
			return true
	return false
