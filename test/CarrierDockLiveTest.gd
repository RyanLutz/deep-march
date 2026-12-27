extends Node

## Carrier docking, playable (system-carrier_docking.md §7): a Civic Roadster in test_hub and an own
## Civic Sovereign carrier that flies a wide circle by move orders (thrust only). How to play: `_HELP`.
##   Godot --path . res://test/CarrierDockLiveTest.tscn -- --start test_hub
## Real key input, pictures of the approach, the docked view, the hangar and the launch:
##   Godot --path . res://test/CarrierDockLiveTest.tscn --resolution 1280x720 -- --start test_hub --shots <dir>

const _MAIN := preload("res://Main.tscn")
const _HELP := """[CarrierLive] Carrier docking test:
  - The Sovereign ahead is your carrier. It flies a wide circle at about 70 m/s.
  - G near it (prompt): the autopilot chases the moving bay and docks. Thrust (W/S/A/D) cancels.
  - Docked: the camera follows the carrier. HANGAR opens the FLEET tab (refit from the carrier's hold).
  - G or UNDOCK: the ship launches from the stern bay with the carrier's speed."""
const _CIRCLE_R := 4000.0
const _LEAD_DEG := 25.0

var _shots := ""
var _fail := 0
var _carrier: Ship
var _centre := Vector3.ZERO
var _states: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		DirAccess.make_dir_recursive_absolute(_shots)
	var rec := Session.local_record()   # made before this scene: change it before Main spawns the ship
	rec.ship_class = "civic_roadster"
	rec.ship_variant = "civic_roadster_a"
	add_child(_MAIN.instantiate())
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false):
			_states.append([state, info.get("reason", ""), info.get("carrier", false)]))
	_run()


func _run() -> void:
	while PlayerState.get_active_ship() == null:
		await get_tree().physics_frame
	await _sec(2.0)
	var ship := PlayerState.get_active_ship() as Ship
	var factory := ShipFactory.new()
	add_child(factory)
	var ahead := ship.get_heading()
	var spot := ship.position + ahead * 500.0 + ship.global_transform.basis.x * 150.0
	_carrier = factory.spawn_ship("civic_sovereign", "civic_sovereign_a", spot, ship.faction, false, {},
			"fleet_default", ship.get_parent(), 0, false, atan2(-ahead.x, -ahead.z)) as Ship
	_carrier.owner_peer = Session.local_peer
	_carrier.add_to_group("player_fleet")
	_carrier.set_cargo({"shield_standard": 1})   # an item to refit from
	_centre = spot + _carrier.transform.basis.x * _CIRCLE_R   # a right-hand circle
	await _sec(0.5)
	_steer()
	print(_HELP)
	if _shots == "":
		return

	await _sec(3.0)
	await _key(KEY_G)
	var ok := await _until(func() -> bool: return _last() == &"approaching", 20.0)
	_expect(ok and _states[-1][2], "G sends the dock request to the carrier: approaching the moving bay")
	ok = await _until(func() -> bool:
		var s := PlayerState.get_active_ship() as Ship
		return s != null and s.global_position.distance_to(CarrierDock.bay_frame(_carrier, 0)["point"]) < 120.0, 60.0)
	await _shot("1_approach")
	ok = await _until(func() -> bool: return _last() == &"docked", 90.0)
	_expect(ok and _states[-1][2], "the autopilot docks on the moving carrier (%.0f m/s)" % _carrier.linear_velocity.length())
	await _sec(2.5)
	await _shot("2_docked")
	var screen := get_tree().root.find_children("*", "StationScreen", true, false)
	if not screen.is_empty():
		(screen[0] as StationScreen).open_hangar()
		await _sec(1.0)
		await _shot("3_hangar")
		(screen[0] as StationScreen).close_module()
		await _sec(0.5)
	await _key(KEY_G)
	ok = await _until(func() -> bool: return _states.any(func(s: Array) -> bool: return s[1] == "undocked"), 30.0)
	await _sec(0.5)
	await _shot("4_launch")
	_expect(ok, "G launches the ship from the bay; it flies clear")
	var s2 := PlayerState.get_active_ship() as Ship
	_expect(s2 != null and s2.linear_velocity.length() > 20.0, "the launched ship carries the carrier's speed (%.0f m/s)" % (s2.linear_velocity.length() if s2 else 0.0))
	print("[CarrierLive] states %s" % [_states])
	print("[CarrierLive] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail else 0)


## The carrier flies a wide circle: every 2 s a move order to a point _LEAD_DEG ahead on the circle.
func _steer() -> void:
	while is_instance_valid(_carrier) and _carrier.is_inside_tree():
		var rel := _carrier.global_position - _centre
		rel.y = 0.0
		var dest := _centre + rel.normalized().rotated(Vector3.UP, deg_to_rad(_LEAD_DEG)) * _CIRCLE_R
		GameEventBus.request_tactical_move.emit([_carrier.net_id], dest, "replace")
		await _sec(2.0)


func _last() -> StringName:
	return _states[-1][0] if not _states.is_empty() else &""


func _until(cond: Callable, limit: float) -> bool:
	var end := Time.get_ticks_msec() + int(limit * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().physics_frame
	return true


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await _sec(0.1)


func _sec(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[CarrierLive] %s: %s" % ["ok  " if ok else "FAIL", what])


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, what])
