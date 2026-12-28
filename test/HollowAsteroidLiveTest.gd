extends Node3D

## Hollow asteroid hideouts, in the game (system-hollow_asteroid.md). Windowed:
## Godot --path . res://test/HollowAsteroidLiveTest.tscn --resolution 1920x1080 -- --start test_hub
##     --start-location test_hub/hollow_1 --shots <dir> [--gate] [--warp test_hub/hollow_3]
## Main starts at the location. Pictures: from outside with the top cap closed, from above the centre with
## the cap faded, the first entry, the pilot camera inside (far and near zoom), docked. With --gate:
## a gate shut, then open for the player ship.

var _shots := ""
var _gate := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	_shots = args[i + 1] if i >= 0 and i + 1 < args.size() else "user://hollow_shots"
	_gate = args.has("--gate")
	DirAccess.make_dir_recursive_absolute(_shots)
	add_child((load("res://Main.tscn") as PackedScene).instantiate())
	await _wait(6.0)
	var w := args.find("--warp")   # a hideout is never a start location: warp there from the start
	if w >= 0 and w + 1 < args.size():
		GameEventBus.request_warp.emit(StringName(args[w + 1]))
		var t := 0.0
		while t < 120.0 and (not is_instance_valid(PlayerState.get_active_ship())
				or EntityRegistry.of(PlayerState.get_active_ship()).query(&"station").filter(func(s: Station) -> bool: return s.is_hollow()).is_empty()):
			await _wait(0.5)
			t += 0.5
		await _wait(3.0)
	var ship := PlayerState.get_active_ship() as Ship
	var stations := EntityRegistry.of(ship).query(&"station").filter(func(s: Station) -> bool: return s.is_hollow())
	if stations.is_empty():
		print("[HollowAsteroidLiveTest] FAIL no hollow station here")
		get_tree().quit(1)
		return
	var st: Station = stations[0]
	ship.hull_max = 1.0e9   # picture run only: guards stay, the test ship lives
	ship.hull_hp = ship.hull_max
	var cap := st.get_node("HollowRock/Cap") as MeshInstance3D
	print("[HollowAsteroidLiveTest] at %s, station %s, rock colour %s, cap type colour %s" % [st.station_key.get_slice("#", 0),
			st.station_key, st.hollow["rock_color"], cap.get_instance_shader_parameter(&"type_color")])
	await _shot("0_game_arrival")

	var cam := get_viewport().get_camera_3d()   # the game camera, taken over for the pictures
	var hud := get_tree().root.find_children("*", "CanvasLayer", true, false)
	var c := st.nav_center()
	var r := float(st.hollow["outer_r"])
	_take(cam, hud, true)
	cam.global_position = c + Vector3(0, r * 2.6, r * 2.9)
	cam.look_at(c, Vector3.UP)
	await _wait(2.0)
	await _shot("1_outside_cap_closed")
	print("[HollowAsteroidLiveTest] fade outside %.2f" % st._cap_fade)
	cam.global_position = c + Vector3(-0.55, 0.12, -0.83).normalized() * r * 1.9   # near, at the ring seams
	cam.look_at(c + Vector3(-0.55, 0.0, -0.83) * r * 0.8, Vector3.UP)
	await _wait(1.0)
	await _shot("1_outside_near")
	cam.global_position = c + Vector3(0, r * 3.2, 0.5)
	cam.look_at(c, Vector3(0, 0, -1))
	await _wait(2.0)
	await _shot("2_above_cap_faded")
	print("[HollowAsteroidLiveTest] fade above %.2f" % st._cap_fade)
	cam.global_position = c + Vector3(r * 0.4, r * 1.5, r * 1.2)
	cam.look_at(c + Vector3(0, -40, 0), Vector3.UP)
	await _wait(1.0)
	await _shot("3_inside_tilt")
	var entries := st.hollow_entries()
	if not entries.is_empty():   # the first entry from outside, at a low angle
		var ed: Vector3 = entries[0][0]
		cam.global_position = c + ed * r * 2.3 + Vector3(0, r * 0.45, 0) + ed.cross(Vector3.UP) * r * 0.5
		cam.look_at(c + ed * r * 0.8, Vector3.UP)
		await _wait(1.0)
		await _shot("3_entry")

	if _gate:
		var gate := st.find_children("Gate_*", "HollowGate", true, false)
		if not gate.is_empty():
			var g := gate[0] as HollowGate
			var gp := g.global_position
			var out := (Vector3(gp.x, 0, gp.z) - c).normalized()
			cam.global_position = gp + out * 420.0 + Vector3(0, 380, 0)
			cam.look_at(gp, Vector3.UP)
			await _wait(1.0)
			await _shot("4_gate_%s" % g.state)
	_take(cam, hud, false)

	GameEventBus.request_dock.emit(st.station_key)
	var docked := [false]
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false) and state == &"docked":
			docked[0] = true)
	for _z in 12:   # farthest pilot zoom
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var t := 0.0
	var n := 0
	var gate_shot := false
	var inside_shots := 0
	while not docked[0] and t < 120.0:
		await _wait(3.0)
		t += 3.0
		if inside_shots < 2 and is_instance_valid(ship) and st.inside_hollow(ship.global_position):
			if inside_shots == 1:
				for _z in 5:   # nearer pilot zoom
					_wheel(MOUSE_BUTTON_WHEEL_UP)
				await _wait(1.0)
			await _shot("6_pilot_inside_%d" % inside_shots)
			inside_shots += 1
		if _gate and not gate_shot:
			for g: HollowGate in st.find_children("Gate_*", "HollowGate", true, false):
				if g.state == &"open" and g.door_open >= 0.99:
					gate_shot = true
					_take(cam, hud, true)
					var gp := g.global_position
					cam.global_position = gp + (Vector3(gp.x, 0, gp.z) - c).normalized() * 420.0 + Vector3(0, 380, 0)
					cam.look_at(gp, Vector3.UP)
					await _wait(0.5)
					await _shot("5_gate_open")
					_take(cam, hud, false)
		if n < 4 and int(t) % 9 == 0:
			await _shot("6_flight_%d" % n)
			n += 1
	print("[HollowAsteroidLiveTest] docked %s after %.0f s" % [docked[0], t])
	await _wait(3.0)
	await _shot("7_docked")
	print("[HollowAsteroidLiveTest] fade docked %.2f" % st._cap_fade)
	_action(&"station_overview")
	await _wait(3.0)
	await _shot("8_docked_overview")
	print("[HollowAsteroidLiveTest] DONE")
	get_tree().quit(0)


## Takes the camera and hides the HUD (on), or gives both back as they were (off).
var _was: Dictionary = {}


func _take(cam: Camera3D, hud: Array, on: bool) -> void:
	cam.set_process(not on)
	cam.set_physics_process(not on)
	for h in hud:
		if on:
			_was[h] = (h as CanvasLayer).visible
		(h as CanvasLayer).visible = false if on else bool(_was.get(h, true))


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("[HollowAsteroidLiveTest] shot %s" % name)


func _wheel(button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	Input.parse_input_event(ev)


func _action(name: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)
