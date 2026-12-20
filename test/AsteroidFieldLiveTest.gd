extends Node

## Windowed look at an asteroid field (system-asteroids/system-asteroid_fields.md): the ship stands in the field
## (test-only placement), pictures at three camera heights, then far away. Prints rocks, bodies and frame time.
## Godot --path . res://test/AsteroidFieldLiveTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/belt_1 --shots <dir>

const _MAIN := preload("res://Main.tscn")
const _HEIGHTS := [200.0, 600.0, 1800.0]
var _shots := "user://field_live"
var _shown := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _shown = true)
	_run()


func _place(ship: Ship, to: Vector3) -> void:
	PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(ship.global_basis, to))
	ship.global_position = to
	ship.linear_velocity = Vector3.ZERO


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var ship := PlayerState.get_active_ship() as Ship
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var cam := get_viewport().get_camera_3d() as GameCamera
	var fields: Array = []
	for f in get_tree().root.find_children("*", "Node3D", true, false):
		if f is AsteroidField and not (f as AsteroidField).replica:
			fields.append(f)
	for f: AsteroidField in fields:
		print("[FieldLive] %s radius %.0f rocks %d bodies %d" % [f.site_key, f._radius, f.rock_count(), f.live_bodies()])
	var fi := 0
	for f: AsteroidField in fields:
		_place(ship, f._center)
		for h: float in _HEIGHTS:
			cam._target_height = h
			await get_tree().create_timer(2.5).timeout
			await RenderingServer.frame_post_draw
			var file := "%s/field%d_h%d.png" % [_shots, fi, int(h)]
			get_viewport().get_texture().get_image().save_png(file)
			print("[FieldLive] %s bodies %d total bodies %d fps %d" % [file, f.live_bodies(), f._instance_bodies(), Engine.get_frames_per_second()])
		fi += 1
	if not fields.is_empty():
		_place(ship, Vector3(60000, 0, 0))
		await get_tree().create_timer(2.0).timeout
		print("[FieldLive] far away: bodies %d" % fields[0]._instance_bodies())
	print("[FieldLive] DONE")
	get_tree().quit()
