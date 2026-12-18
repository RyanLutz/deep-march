extends Node

## Windowed look of a minefield (system-sites_hazard.md): the camera over a mine at three heights, before
## and after a scan, with pictures over one blink period, and the clicks heard. Not headless.
## Godot --path . res://test/MineLiveTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/minefield_1 --shots <dir>

const _MAIN := preload("res://Main.tscn")
var _shots := "user://mine_live"
var _shown := false
var _clicks := 0
var _cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _shown = true)
	GameEventBus.mine_clicked.connect(func(_p: Vector3, _x: Dictionary) -> void: _clicks += 1)
	_run()


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var ship := PlayerState.get_active_ship() as Ship
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var mine := (EntityRegistry.of(ship).query(&"asteroid").filter(func(a: Node) -> bool: return a is Mine))[0] as Mine
	print("[MineLive] mines %d, first %s, ship %s" % [EntityRegistry.of(ship).query(&"asteroid").filter(func(a: Node) -> bool: return a is Mine).size(), mine.global_position, ship.global_position])
	ship.hull_hp = 1.0e6
	for phase in ["before_scan", "after_scan"]:
		if phase == "after_scan":
			GameEventBus.request_scan.emit()
			await get_tree().create_timer(SiteGenerator.config().scan_time_sec + 2.0).timeout
		# Ship 150 m off the mine (outside the trigger radius 100 m, inside click range), camera over the mine.
		var at := mine.global_position + Vector3(150.0, 0.0, 0.0)
		PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(ship.global_basis, at))
		ship.global_position = at
		ship.linear_velocity = Vector3.ZERO
		for h: float in [60.0, 250.0, 700.0]:
			await _frame(mine.global_position, h)
			for k in 5:   # five pictures a second apart: one blink period is about 4 s
				await get_tree().create_timer(1.0).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/mine_%s_h%d_%d.png" % [_shots, phase, int(h), k])
	print("[MineLive] clicks heard (signals) %d, DONE" % _clicks)
	get_tree().quit()


func _frame(p: Vector3, h: float) -> void:
	_cam = get_viewport().get_camera_3d()
	_cam.release()
	_cam.set("_target_height", h)
	_cam.set("_current_height", h)
	_cam.rotation_degrees = Vector3(-_cam.call("_tilt"), 0, 0)
	_cam.global_position = Vector3(p.x, h, p.z + GameCamera._depth_back(h, _cam.call("_tilt")))
	await get_tree().create_timer(0.5).timeout
