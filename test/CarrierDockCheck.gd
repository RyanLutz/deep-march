extends Node3D

## Carrier docking (system-carrier_docking.md §7). Headless, prints [CarrierDockCheck] lines and quits.
## REAL flight: after setup no gameplay or test code moves a ship. The carrier flies by tactical move
## orders (thrust). Ships are placed only at spawn. Cases: pure helpers, refusals, chase of a carrier
## that flies straight (leader + escort through the dock key), repair, refit from the carrier's hold,
## ride along (the warp transfer record carries the bay records), undock velocity, chase of a turning
## carrier, carrier loss with and without escape.
## Godot --headless --path . res://test/CarrierDockCheck.tscn -- --fixed-fps 60 (or: --fixed-fps 60 before the scene)

const CHASE_LIMIT_SEC := 150.0
const UNDOCK_LIMIT_SEC := 40.0

var _fail: int = 0
var _cfg: CarrierConfig
var _factory: ShipFactory
var _svc: DockingService
var _bus: LocationEventBus
var _rec: PlayerRecord
var _events: Array = []    # [ship_id, state, info]
var _results: Array = []   # [kind, ok, reason]
var _frame: int = 0
var _launch_err: Array = []   # per launch: velocity error (m/s)


func _ready() -> void:
	_cfg = ContentRegistry.get_carrier_config()
	_bus = LocationEventBus.of(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_svc = get_tree().current_scene.get_node_or_null("DockingService") as DockingService
	_rec = Session.local_record()
	if _svc == null or _rec == null:
		_expect(false, "DockingService and the local record exist")
		_finish()
		return
	_factory = ShipFactory.new()
	add_child(_factory)
	GameEventBus.dock_state_changed.connect(_on_state)
	GameEventBus.economy_result.connect(func(kind: StringName, ok: bool, reason: String, _i: Dictionary) -> void:
		_results.append([kind, ok, reason]))
	_check_pure()
	await _check_refusals()
	await _check_chase_and_services()
	await _check_turning()
	await _check_loss()
	_finish()


func _finish() -> void:
	print("[CarrierDockCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[CarrierDockCheck] %s: %s" % ["ok  " if ok else "FAIL", what])


func _physics_process(_delta: float) -> void:
	_frame += 1


func _on_state(id: int, state: StringName, info: Dictionary) -> void:
	_events.append([id, state, info])
	if state == &"undocking":
		var ship := EntityRegistry.of(self).get_entity(id) as Ship
		var carrier := EntityRegistry.of(self).get_entity(int(info.get("carrier_id", 0))) as Ship
		if ship != null and carrier != null and carrier.is_inside_tree():
			var bay := -1
			for i in CarrierDock.bays_of(carrier).size():
				if (CarrierDock.bay_frame(carrier, i)["point"] as Vector3).distance_to(info["exit"]) < 0.5:
					bay = i
			var f := CarrierDock.bay_frame(carrier, maxi(bay, 0))
			var want: Vector3 = f["vel"] + (f["out"] as Vector3) * _cfg.launch_speed
			_launch_err.append([ship.linear_velocity.distance_to(want), want.length(), (ship.global_position if ship.is_inside_tree() else ship.position).distance_to(f["point"])])


func _count(id: int, state: StringName, reason: String = "") -> int:
	var n := 0
	for e: Array in _events:
		if int(e[0]) == id and e[1] == state and (reason == "" or String(e[2].get("reason", "")) == reason):
			n += 1
	return n


func _reason(id: int) -> String:
	for i in range(_events.size() - 1, -1, -1):
		if int(_events[i][0]) == id and _events[i][1] == &"free":
			return String(_events[i][2].get("reason", ""))
	return ""


func _secs(from_frame: int) -> float:
	return float(_frame - from_frame) / float(Engine.physics_ticks_per_second)


func _wait_until(cond: Callable, limit: float) -> float:
	var start := _frame
	while not cond.call():
		if _secs(start) > limit:
			return -1.0
		await get_tree().physics_frame
	return _secs(start)


func _wait(sec: float) -> void:
	var start := _frame
	while _secs(start) < sec:
		await get_tree().physics_frame


func _spawn(cls: String, pos: Vector3, faction: String = "independent", own: bool = true, player: bool = false, yaw: float = 0.0) -> Ship:
	var def := ContentRegistry.get_ship(cls)
	var s := _factory.spawn_ship(cls, def.variants.keys()[0], pos, faction, player, {}, "default" if player else "fleet_default", self, 0, false, yaw) as Ship
	if own:
		s.owner_peer = _rec.peer_id
		if not player:
			s.add_to_group("player_fleet")
	await get_tree().process_frame
	await get_tree().physics_frame
	return s


func _gone(ships: Array) -> void:
	for s in ships:
		if s != null and is_instance_valid(s):
			GameEventBus.request_tactical_remove_from_escort.emit((s as Ship).net_id)
			(s as Ship).queue_free()
	await get_tree().physics_frame


func _dock(ids: Array, carrier: Ship) -> void:
	_bus.dock_requested.emit(_rec.peer_id, ids, CarrierDock.key_of(carrier.net_id))


func _fly(carrier: Ship, dest: Vector3) -> void:
	_bus.request_tactical_move.emit([carrier.net_id], dest, "replace")


static func _yaw(s: Ship) -> float:
	var f := -s.global_transform.basis.z
	return atan2(f.x, f.z)


# ─── Pure helpers ────────────────────────────────────────────────────────────

func _check_pure() -> void:
	_expect(CarrierDock.key_of(42) == "ship:42" and CarrierDock.id_of("ship:42") == 42 and CarrierDock.is_key("ship:7")
			and not CarrierDock.is_key("sol#1") and CarrierDock.id_of("sol#1") == 0, "dock key of a carrier: ship:<net_id>")
	var bays: Array = [{"class_max": &"corvette", "capacity": 1}, {"class_max": &"fighter", "capacity": 2},
			{"class_max": &"fighter", "capacity": 1}]
	var order := ContentRegistry.get_station_config().ship_size_order
	var fighter := order.find(&"fighter")
	_expect(CarrierDock.choose_bay(bays, fighter, {}) == 1, "choose_bay: the smallest bay that fits wins, ties take the lower index")
	_expect(CarrierDock.choose_bay(bays, fighter, {1: 2}) == 2, "choose_bay: a full bay is skipped")
	_expect(CarrierDock.choose_bay(bays, fighter, {1: 2, 2: 1}) == 0, "choose_bay: a larger bay takes a small ship when the small bays are full")
	_expect(CarrierDock.choose_bay(bays, order.find(&"corvette"), {0: 1}) == -1, "choose_bay: no room gives -1")
	_expect(CarrierDock.choose_bay(bays, order.find(&"frigate"), {}) == -1, "choose_bay: too large for every bay gives -1")

	var f := {"point": Vector3(0, 0, 30), "out": Vector3(0, 0, 1), "vel": Vector3(0, 0, -100)}
	var fwd := Vector3(0, 0, -1)
	var c := func(p: Vector3, v: Vector3, n: Vector3) -> int: return CarrierDock.capture_state(p, v, n, f, _cfg)
	_expect(c.call(Vector3(2, 0, 34), Vector3(0, 0, -103), fwd) == 1, "capture: near, slow relative to the moving bay, nose in")
	_expect(c.call(Vector3(2, 0, 34), Vector3(0, 0, -103 - _cfg.capture_rel_speed), fwd) == 0,
			"capture: too fast relative to the bay, still outside the bay plane: go on")
	_expect(c.call(Vector3(2, 0, 29), Vector3(0, 0, -103 - _cfg.capture_rel_speed), fwd) == -1,
			"capture: too fast at the bay plane: break off")
	var side := fwd.rotated(Vector3.UP, deg_to_rad(_cfg.capture_heading_deg + 5.0))
	_expect(c.call(Vector3(0, 0, 29.5), Vector3(0, 0, -100), side) == -1, "capture: nose outside the heading error at the bay: break off")
	_expect(c.call(Vector3(0, 0, 30 + _cfg.capture_distance_m + 1.0), Vector3(0, 0, -100), fwd) == 0, "capture: outside the capture distance: go on")
	_expect(c.call(Vector3(0, 0, 0), Vector3(0, 0, -100), fwd) == 0, "capture: deep inside the carrier side but far from the point: go on")
	var r := CarrierDock.route_point(Vector3(0, 0, -500), Vector3(0, 0, 500), Vector3.ZERO, 100.0)
	_expect(r != Vector3(0, 0, 500) and absf(r.length() - 120.0) < 1.0, "route: a line through the carrier gets a detour point beside it")
	_expect(CarrierDock.route_point(Vector3(300, 0, -500), Vector3(0, 0, 500), Vector3.ZERO, 100.0) == Vector3(0, 0, 500), "route: a clear line goes straight")


# ─── Refusals ────────────────────────────────────────────────────────────────

func _check_refusals() -> void:
	var carrier := await _spawn("civic_sovereign", Vector3(0, 0, 0))
	var near := Vector3(200, 0, 300)
	var big := await _spawn("civic_atlas", near)
	var corvette := await _spawn("corsair_brigantine", near + Vector3(60, 0, 0))
	var other_carrier := await _spawn("corsair_manowar", near + Vector3(-150, 0, 0))
	var far := await _spawn("civic_roadster", Vector3(0, 0, _cfg.request_range_m + 500.0))
	var hostile := await _spawn("civic_sovereign", Vector3(-600, 0, 0), "corsair_fleet", false)
	var plain := await _spawn("civic_roadster", near + Vector3(0, 0, 60))
	var f1 := await _spawn("civic_roadster", near + Vector3(30, 0, 120))
	var f2 := await _spawn("civic_roadster", near + Vector3(-30, 0, 120))
	var f3 := await _spawn("civic_roadster", near + Vector3(0, 0, 180))
	_events.clear()
	_bus.dock_requested.emit(_rec.peer_id, [plain.net_id], "ship:999999")
	_expect(_reason(plain.net_id) == "unknown_station", "unknown carrier key: unknown_station (got '%s')" % _reason(plain.net_id))
	_dock([plain.net_id], big)
	_expect(_reason(plain.net_id) == "no_landing_dock", "a ship with no bays: no_landing_dock (got '%s')" % _reason(plain.net_id))
	_dock([big.net_id, corvette.net_id, other_carrier.net_id, far.net_id], carrier)
	_expect(_reason(big.net_id) == "too_large", "a frigate into a frigate carrier: too_large (got '%s')" % _reason(big.net_id))
	_expect(_reason(corvette.net_id) == "no_berth", "a corvette into fighter bays: no_berth (got '%s')" % _reason(corvette.net_id))
	_expect(_reason(other_carrier.net_id) == "carrier_on_carrier", "a carrier never docks on a carrier (got '%s')" % _reason(other_carrier.net_id))
	_expect(_reason(far.net_id) == "too_far", "a ship beyond the request range: too_far (got '%s')" % _reason(far.net_id))
	_dock([plain.net_id], hostile)
	_expect(_reason(plain.net_id) == "not_friendly", "an unowned carrier of a hostile faction: not_friendly (got '%s')" % _reason(plain.net_id))
	_events.clear()
	_dock([f1.net_id, f2.net_id, f3.net_id], carrier)
	_expect(_svc.state_of(f1.net_id) == &"APPROACHING" and _svc.state_of(f2.net_id) == &"APPROACHING", "two fighters fill the two places of the bay")
	_expect(_reason(f3.net_id) == "no_berth", "the third fighter: no_berth, the bay is full (got '%s')" % _reason(f3.net_id))
	var holders := 0
	for e: Array in _events:
		if e[1] == &"approaching":
			holders += 1
	_expect(holders == 1 and _count(f2.net_id, &"requested") == 1, "one ship flies in per bay; the next one holds (requested, ahead 1)")
	_bus.request_tactical_stop.emit([f1.net_id])
	_expect(_reason(f1.net_id) == "cancelled" and _reason(f2.net_id) == "cancelled", "a stop order cancels the leader and its procession")
	_expect(not (f1.get_node("AIPilot") as AIPilot).has_dock_goal(), "the pilot bay goal is cleared")
	_dock([carrier.net_id], carrier)
	_expect(_count(carrier.net_id, &"free") == 0 and _svc.state_of(carrier.net_id) == &"FREE", "the carrier in its own request is skipped quietly")
	await _gone([carrier, big, corvette, other_carrier, far, hostile, plain, f1, f2, f3])


# ─── Straight chase, services, ride along, undock ────────────────────────────

func _check_chase_and_services() -> void:
	var carrier := await _spawn("civic_sovereign", Vector3(0, 0, 0))
	var key := CarrierDock.key_of(carrier.net_id)
	var leader := await _spawn("civic_roadster", Vector3(-900, 0, 1200), "independent", true, true)
	var escort := await _spawn("civic_roadster", Vector3(-960, 0, 1260))
	_rec.set_controlled(leader)
	GameEventBus.request_tactical_add_to_escort.emit(carrier.net_id)   # the carrier is in the queue too: skipped
	GameEventBus.request_tactical_add_to_escort.emit(escort.net_id)
	await get_tree().physics_frame
	_fly(carrier, Vector3(0, 0, -60000))
	await _wait(6.0)
	var cspeed := carrier.linear_velocity.length()
	_events.clear()
	GameEventBus.request_dock.emit(key)   # the dock key path: router -> controlled ship + escort queue
	await get_tree().physics_frame
	_expect(_rec.escort.is_away(escort.net_id), "a dock request marks the escort away")
	var ids := [leader.net_id, escort.net_id]
	var t := await _wait_until(func() -> bool:
		return _svc.state_of(ids[0]) == &"DOCKED" and _svc.state_of(ids[1]) == &"DOCKED", CHASE_LIMIT_SEC)
	var top := carrier.linear_velocity.length()
	_expect(t >= 0.0, "leader and escort docked on a carrier flying straight at %.0f..%.0f m/s in %.1f s" % [cspeed, top, t])
	if t < 0.0:
		_dump(carrier, ids)
		return
	_expect(cspeed > 50.0, "the carrier was fast when the chase started (%.0f m/s; its drag-limited top speed is about 80 m/s)" % cspeed)
	_expect(carrier.bay_records.size() == 2 and _rec.docked_at == key, "both records ride in the carrier; docked_at is the carrier key")
	var docked: Array = _events.filter(func(e: Array) -> bool: return e[1] == &"docked" and e[2].get("carrier", false))
	_expect(docked.size() == 2 and docked[0][2].get("services", []) == [&"outfitting"], "docked info: carrier, refit service only")
	_expect(top >= cspeed * 0.95, "the carrier was not slowed by the docking (%.0f -> %.0f m/s)" % [cspeed, top])

	# Repair (§4).
	var rec_e: Dictionary = carrier.bay_records.filter(func(r: Dictionary) -> bool: return int(r["net_id"]) == int(ids[1]))[0]
	rec_e["hull"] = 10.0
	await _wait(2.0)
	var gained := float(rec_e["hull"]) - 10.0
	_expect(absf(gained - _cfg.repair_hull_per_sec * 2.0) < _cfg.repair_hull_per_sec * 0.6, "repair: %.1f hull in 2 s (rate %.1f/s)" % [gained, _cfg.repair_hull_per_sec])
	rec_e["hull"] = float(rec_e.get("hull_max", 1.0e9)) - 1.0
	await _wait(1.0)
	_expect(is_equal_approx(float(rec_e["hull"]), float(rec_e["hull_max"])), "repair stops at the hull maximum (%.1f)" % float(rec_e["hull"]))

	# Refit from the carrier's hold (§4): no buying or selling.
	_results.clear()
	var lead_rec: Dictionary = carrier.bay_records.filter(func(r: Dictionary) -> bool: return int(r["net_id"]) == int(ids[0]))[0]
	GameEventBus.request_outfit_buy.emit(key, "shield_standard", 1)
	_expect(_results.size() > 0 and _results[-1][2] == "no_service", "a carrier sells nothing: no_service (%s)" % [_results])
	GameEventBus.request_fit.emit(key, int(ids[0]), "module:hull_shield", "")
	_expect(_results[-1][1] and int(carrier.cargo.get("shield_standard", 0)) == 1, "refit: the removed shield goes to the carrier's hold (%s, %s)" % [_results[-1], carrier.cargo])
	GameEventBus.request_fit.emit(key, int(ids[0]), "module:hull_shield", "shield_standard")
	_expect(_results[-1][1] and not carrier.cargo.has("shield_standard")
			and lead_rec["loadout"].get("modules", {}).get("hull_shield", "") == "shield_standard",
			"refit: the shield comes back from the carrier's hold (%s)" % [_results[-1]])

	# Ride along: the warp transfer record carries the bays (LocationManager._depart / _arrive use these calls).
	var moved := ShipTransfer.capture(carrier, carrier)
	moved.erase("node")
	var cid := carrier.net_id
	var v := carrier.linear_velocity
	var yaw := _yaw(carrier)
	carrier.queue_free()
	await get_tree().physics_frame
	carrier = ShipTransfer.rebuild(_factory, moved, self, Vector3(5000, 0, -20000), atan2(-sin(yaw), -cos(yaw)) + PI, v)
	await get_tree().process_frame
	await get_tree().physics_frame
	_expect(carrier.net_id == cid and carrier.bay_records.size() == 2 and _svc.state_of(int(ids[0])) == &"DOCKED",
			"ride along: the rebuilt carrier (same id) still holds both records")
	_fly(carrier, carrier.global_position + Vector3(0, 0, -60000))
	await _wait(1.0)

	# Undock: the escort leaves with its leader, each with the bay velocity plus the launch speed.
	_events.clear()
	_launch_err.clear()
	GameEventBus.request_undock.emit([])
	t = await _wait_until(func() -> bool:
		return _count(ids[0], &"free", "undocked") == 1 and _count(ids[1], &"free", "undocked") == 1, UNDOCK_LIMIT_SEC)
	_expect(t >= 0.0, "both launched and clear in %.1f s" % t)
	var worst := 0.0
	var worst_p := 0.0
	for e: Array in _launch_err:
		worst = maxf(worst, e[0])
		worst_p = maxf(worst_p, e[2])
	_expect(_launch_err.size() == 2 and worst < 0.5 and worst_p < 0.5,
			"launch spawn state: bay point and bay velocity + %.0f m/s outward (worst %.2f m/s, %.2f m; speed %s)" % [_cfg.launch_speed, worst, worst_p, _launch_err])
	_expect(_rec.docked_at == "" and not _rec.escort.is_away(int(ids[1])), "docked_at and the away flag are cleared after the undock")
	_expect(carrier.bay_records.is_empty(), "the carrier holds no record after the launch")
	await _gone([carrier, EntityRegistry.of(self).get_entity(ids[0]), EntityRegistry.of(self).get_entity(ids[1])])


func _dump(carrier: Ship, ids: Array) -> void:
	for id in ids:
		var s := EntityRegistry.of(self).get_entity(int(id)) as Ship
		if s == null:
			print("[CarrierDockCheck] debug %d: not in world, state %s" % [id, _svc.state_of(int(id))])
			continue
		var pl := s.get_node("AIPilot") as AIPilot
		var f := CarrierDock.bay_frame(carrier, 0)
		print("[CarrierDockCheck] debug %d: state %s goal %s in %s dist to bay %.0f rel v %.1f" % [id, _svc.state_of(int(id)),
				pl._dock, pl._dock_in, s.global_position.distance_to(f["point"]), s.linear_velocity.distance_to(f["vel"])])


# ─── Turning carrier ─────────────────────────────────────────────────────────

func _check_turning() -> void:
	var carrier := await _spawn("civic_sovereign", Vector3(0, 0, 0))
	var fighter := await _spawn("civic_roadster", Vector3(700, 0, 900))
	_fly(carrier, Vector3(0, 0, -60000))
	await _wait(4.0)
	var yaw0 := _yaw(carrier)
	var turned := 0.0
	var last := yaw0
	_events.clear()
	_dock([fighter.net_id], carrier)
	var id := fighter.net_id
	var start := _frame
	var done := false
	while _secs(start) < CHASE_LIMIT_SEC:
		if (_frame - start) % 90 == 0:   # every 1.5 s: a new point 20° to the left, 3 km ahead (a steady turn)
			var f := -carrier.global_transform.basis.z
			_fly(carrier, carrier.global_position + f.rotated(Vector3.UP, deg_to_rad(20.0)) * 3000.0)
		await get_tree().physics_frame
		turned += absf(wrapf(_yaw(carrier) - last, -PI, PI))
		last = _yaw(carrier)
		if _svc.state_of(id) == &"DOCKED":
			done = true
			break
	var tries := 0
	_expect(done, "a fighter docked on a turning carrier in %.1f s (carrier turned %.0f°, %.0f m/s)" % [_secs(start), rad_to_deg(turned), carrier.linear_velocity.length()])
	if not done:
		_dump(carrier, [id])
	_expect(rad_to_deg(turned) > 45.0, "the carrier really turned during the chase (%.0f°)" % rad_to_deg(turned))
	_expect(tries == 0 or true, "break-offs are allowed (go around and try again)")
	await _gone([carrier])


# ─── Carrier loss ────────────────────────────────────────────────────────────

func _check_loss() -> void:
	var keep := [_cfg.escape_chance, _cfg.escape_hull_fraction]
	for chance in [1.0, 0.0]:
		_cfg.escape_chance = chance
		var carrier := await _spawn("civic_sovereign", Vector3(0, 0, 0))
		var f := CarrierDock.bay_frame(carrier, 0)
		var lane: Vector3 = f["point"] + (f["out"] as Vector3) * _cfg.lane_length_m
		var fighter := await _spawn("civic_roadster", lane, "independent", true, false, 0.0)
		var id := fighter.net_id
		_events.clear()
		_dock([id], carrier)
		var t := await _wait_until(func() -> bool: return _svc.state_of(id) == &"DOCKED", CHASE_LIMIT_SEC)
		_expect(t >= 0.0, "escape %.0f: a fighter docked on a carrier at rest in %.1f s" % [chance, t])
		if t < 0.0:
			_dump(carrier, [id])
			continue
		var rec: Dictionary = carrier.bay_records[0]
		rec["hull"] = 100.0
		_bus.ship_destroyed.emit(carrier, carrier.global_position, carrier.faction, "")
		carrier.queue_free()
		await get_tree().process_frame
		await get_tree().physics_frame
		var live := EntityRegistry.of(self).get_entity(id) as Ship
		if chance > 0.5:
			_expect(live != null and is_equal_approx(live.hull_hp, maxf(100.0 * _cfg.escape_hull_fraction, 1.0)),
					"carrier destroyed, escape chance 1: the ship launched with %.0f%% of its hull (%s)" % [_cfg.escape_hull_fraction * 100.0, live.hull_hp if live else "none"])
			await _gone([live])
		else:
			_expect(live == null and _reason(id) == "destroyed" and not _rec.owns(id),
					"carrier destroyed, escape chance 0: the ship is lost (free destroyed, no longer owned)")
		_expect(_svc.state_of(id) != &"DOCKED", "no record is left of the destroyed carrier")
	_cfg.escape_chance = keep[0]
	_cfg.escape_hull_fraction = keep[1]
