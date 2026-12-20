extends Node

## Windowed look at the asteroid backdrop in a belt: three camera heights at the origin and far from it
## (test-only ship placement), one picture each, no HUD.
## Godot --path . res://test/BackdropLiveTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/belt_1 --shots <dir>

const _MAIN := preload("res://Main.tscn")
const _HEIGHTS := [200.0]
const _POSITIONS := [Vector3.ZERO]
var _shots := "user://backdrop_live"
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


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var ship := PlayerState.get_active_ship() as Ship
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var cam := get_viewport().get_camera_3d() as GameCamera
	for b in get_tree().root.find_children("*", "LocationBackdrop", true, false):
		var bd := b as LocationBackdrop
		print("[BackdropLive] backdrop %s world_match %s lights %d" % [bd.get_path(), bd.get_world_3d() == get_tree().root.world_3d, bd._lights.size()])
		for l: DirectionalLight3D in bd._lights:
			print("[BackdropLive]   light energy %.2f dir %s visible %s cull %d" % [l.light_energy, -l.global_basis.z, l.is_visible_in_tree(), l.light_cull_mask])
	for pi in _POSITIONS.size():
		var to: Vector3 = _POSITIONS[pi]
		PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(ship.global_basis, to))
		ship.global_position = to
		ship.linear_velocity = Vector3.ZERO
		for h: float in _HEIGHTS:
			cam._target_height = h
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			var f := "%s/pos%d_h%d.png" % [_shots, pi, int(h)]
			get_viewport().get_texture().get_image().save_png(f)
			print("[BackdropLive] %s cam %s" % [f, cam.global_position])
	print("[BackdropLive] DONE")
	get_tree().quit()
