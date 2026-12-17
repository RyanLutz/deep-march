extends Node

## Cruise (system-cruise.md, S7). Headless, prints [CruiseCheck] lines and quits.
## A test location with a known station site 40 km away and a hidden one. Checks: a hidden site
## is refused; the interrupt hook and a stop order end cruise; a cruise to the known site stops
## within the brake margin, faster than the normal top speed allows, never above the scaled
## limits, and ends with cruise off and the normal thrust back.
## Godot --headless --path . res://test/CruiseCheck.tscn
## Wrapped: Godot --headless --path . res://test/PhysicsMotionCheck.tscn -- --target res://test/CruiseCheck.tscn

@export var site_distance_m: float = 40000.0
@export var max_sec: float = 240.0
@export var escort_gap_m: float = 300.0   # escort slot error allowed in cruise
@export var limit_tolerance: float = 1.03   # speed over the scaled limits (solver noise)

var _fail: int = 0
var _ship: Ship
var _bus: LocationEventBus
var _cruise_events: Array = []


func _ready() -> void:
	Session.discovery.set_process(false)
	var rec := Session.local_record()
	var scfg := SiteGenerator.config()
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"zz_cruise/test"
	def.spawn_tables.clear()
	var other := "axum" if rec.faction != "axum" else "sol"
	def.sites.assign([
		{"site_id": &"hub_station", "position": Vector3(0, 0, -site_distance_m), "heading_deg": 0.0, "owner": StringName(rec.faction)},
		{"site_id": &"hub_station", "position": Vector3(site_distance_m, 0, 0), "heading_deg": 0.0, "owner": StringName(other)},
	])
	var known := SiteGenerator.site_key(def.id, 0)
	var hidden := SiteGenerator.site_key(def.id, 1)
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	await get_tree().process_frame
	LocationSpawner.run(inst, LocationSpawner.tables_of(def), RandomNumberGenerator.new(), null, 0, 0)
	_bus = inst.bus
	inst.set_state(LocationInstance.State.ACTIVE)
	var station: Station = null
	for st in _bus.registry.query(&"station"):
		if (st as Station).site_key == known:
			station = st
	_expect(station != null, "known station site built")
	var factory := ShipFactory.new()
	add_child(factory)
	_ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3.ZERO, rec.faction, true,
		{}, "default", inst) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	rec.set_controlled(_ship)
	_bus.cruise_changed.connect(func(s: Node, on: bool) -> void:
		if s == _ship:
			_cruise_events.append(on))
	var pilot := _ship.get_node("AIPilot") as AIPilot
	var base_thrust := _ship.thruster_force
	var base_max := _ship.max_speed
	var normal_top := pilot.cruise_speed()
	_log("fighter normal: thrust %.0f N, max_speed %.0f, autopilot top %.0f m/s; station nav_radius %.0f m" % [
		base_thrust, base_max, normal_top, station.nav_radius if station else 0.0])

	# 1. Hidden site refused.
	GameEventBus.request_cruise.emit(hidden)
	await _frames(3)
	_expect(not _ship.cruise and _cruise_events.is_empty(), "hidden site refused (no cruise)")

	# 2. Interrupt hook ends cruise and brakes.
	GameEventBus.request_cruise.emit(known)
	await _frames(3)
	_expect(_ship.cruise and _cruise_events == [true], "known site: cruise on")
	_expect(is_equal_approx(_ship.thruster_force, base_thrust * scfg.cruise_thrust_scale)
		and is_equal_approx(_ship.max_speed, base_max * scfg.cruise_speed_scale), "cruise scales thrust and max_speed")
	await _seconds(2.0)
	_bus.request_cruise_interrupt.emit(_ship.net_id, &"test")
	await _frames(1)
	_expect(not _ship.cruise and is_equal_approx(_ship.thruster_force, base_thrust), "interrupt hook: cruise off, thrust back")
	await _until_slow()

	# 3. Stop order (the player) ends cruise.
	GameEventBus.request_cruise.emit(known)
	await _seconds(1.0)
	GameEventBus.request_tactical_stop.emit([_ship.net_id])
	await _frames(3)
	_expect(not _ship.cruise, "stop order: cruise off")
	await _until_slow()

	# 4. Full cruise to the site, with two escorts in the queue (they cruise with the leader).
	var escorts: Array[Ship] = []
	for i in 2:
		var e := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", _ship.global_position + rec.formation.slot_offset(i),
			rec.faction, false, {}, "fleet_default", inst) as Ship
		e.owner_peer = rec.peer_id
		e.add_to_group("player_fleet")
		escorts.append(e)
	await _frames(3)
	for e in escorts:
		GameEventBus.request_tactical_add_to_escort.emit(e.net_id)
	var e_max := escorts[0].max_speed
	var e_thrust := escorts[0].thruster_force
	await _seconds(1.0)
	_expect(not escorts[0].cruise, "escorts not in cruise while the leader is not")
	var centre := station.nav_center() if station else Vector3(0, 0, -site_distance_m)
	centre.y = 0.0
	var stop := (station.nav_radius if station else 0.0) + scfg.cruise_brake_margin_m
	var d0 := _flat(_ship.global_position).distance_to(centre) - stop
	var done := [false]
	_bus.navigation_order_completed.connect(func(id: int) -> void:
		if id == _ship.net_id:
			done[0] = true)
	GameEventBus.request_cruise.emit(known)
	await _frames(1)
	var t := 0.0
	var top := 0.0
	var over := 0
	var e_on := 0
	var e_gap := 0.0
	var e_top := 0.0
	var e_scaled := true
	while not done[0] and t < max_sec:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var v := _flat(_ship.linear_velocity).length()
		top = maxf(top, v)
		if _ship.cruise and t > 5.0 and not done[0]:
			for k in escorts.size():
				var e := escorts[k]
				e_on += int(e.cruise)
				e_top = maxf(e_top, _flat(e.linear_velocity).length())
				e_scaled = e_scaled and is_equal_approx(e.max_speed, e_max * scfg.cruise_speed_scale) and is_equal_approx(e.thruster_force, e_thrust * scfg.cruise_thrust_scale)
				if t > 20.0:   # after the escorts have formed up
					e_gap = maxf(e_gap, _flat(e.global_position).distance_to(_flat(_ship.global_position) + rec.formation.slot_offset(k)))
		if _ship.cruise:
			var phys_top := _ship.thruster_force / (_ship.mass * _ship.linear_damp)
			if v > minf(_ship.max_speed, phys_top) * limit_tolerance:
				over += 1
	var edge := _flat(_ship.global_position).distance_to(centre) - (station.nav_radius if station else 0.0)
	var speed := _flat(_ship.linear_velocity).length()
	_log("cruise %.1f km in %.1f s, top %.0f m/s (scaled cap %.0f), end %.0f m from the station edge at %.1f m/s; normal flight needs >= %.1f s" % [
		d0 / 1000.0, t, top, base_max * scfg.cruise_speed_scale, edge, speed, d0 / normal_top])
	_expect(done[0], "order completed within %.0f s" % max_sec)
	_expect(edge > 0.0 and edge <= scfg.cruise_brake_margin_m + pilot.profile.arrival_distance,
		"stops within the brake margin (%.0f m, margin %.0f)" % [edge, scfg.cruise_brake_margin_m])
	_expect(speed <= pilot.profile.arrival_speed, "stopped (%.1f m/s)" % speed)
	_expect(t < d0 / normal_top, "faster than normal flight can be (%.1f s < %.1f s)" % [t, d0 / normal_top])
	_expect(top > normal_top, "top speed above the normal top (%.0f > %.0f)" % [top, normal_top])
	_expect(over == 0, "never above the scaled limits (%d frames over)" % over)
	_expect(not _ship.cruise and is_equal_approx(_ship.thruster_force, base_thrust)
		and is_equal_approx(_ship.max_speed, base_max), "ends with cruise off, normal limits back")
	await _seconds(1.0)
	_log("escorts: cruise frames %d, scaled %s, top %.0f m/s, max slot error %.0f m" % [e_on, e_scaled, e_top, e_gap])
	_expect(e_on > 0 and e_scaled, "escorts cruise with scaled limits while the leader cruises")
	_expect(e_top > normal_top, "escorts pass the normal top speed (%.0f > %.0f)" % [e_top, normal_top])
	_expect(e_gap <= escort_gap_m, "escorts keep their slots (max error %.0f m <= %.0f)" % [e_gap, escort_gap_m])
	for e in escorts:
		_expect(not e.cruise and is_equal_approx(e.max_speed, e_max) and is_equal_approx(e.thruster_force, e_thrust), "escort cruise ends with the leader's, normal limits back")
	_expect(_cruise_events.back() == false, "cruise_changed(false) emitted")

	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func _until_slow() -> void:
	var t := 0.0
	while _flat(_ship.linear_velocity).length() > 5.0 and t < 30.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[CruiseCheck] %s" % msg)
