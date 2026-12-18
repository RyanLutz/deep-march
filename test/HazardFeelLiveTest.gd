extends Node

## Windowed check of the hazard look and sound (system-sites_hazard.md): Main starts in a zone location,
## the test puts the ship at several distances from the zone centre (test-only placement), waits for the
## smoothing and prints the camera blend, dust and Geiger rate, plus a picture each. Not headless.
## Godot --path . res://test/HazardFeelLiveTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/radiation_1 --shots <dir>
## Gas cloud: --start-location test_hub/planet_2 (see GasFogTest for frame times).

const _MAIN := preload("res://Main.tscn")
## Fractions of radius_m for the ship, from outside inwards. > 1 is outside the zone.
const _STEPS := [2.0, 1.2, 0.9, 0.5, 0.1]
var _shots := "user://hazard_feel"
var _zones: Array = []
var _shown := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _shown = true)
	GameEventBus.hazard_zone_changed.connect(func(z: Dictionary, a: bool) -> void:
		if a:
			_zones.append(z))
	_run()


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null or _zones.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var hf := get_tree().root.find_children("*", "HazardFeel", true, false)[0] as HazardFeel
	var ship := PlayerState.get_active_ship() as Ship
	var z: Dictionary = _zones[0]
	var c: Vector3 = z.center
	var r: float = z.radius_m
	print("[HazardFeelLive] feel zones %d, ship %s" % [hf._zones.size(), ship.global_position])
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false   # pictures without the HUD
	print("[HazardFeelLive] zone %s centre %s radius %.0f" % [z.kind, c, r])
	for step: float in _STEPS:
		ship.hull_hp = 1.0e6
		var to := c + Vector3(r * step, 0.0, 0.0)
		PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(ship.global_basis, to))
		ship.global_position = to
		ship.linear_velocity = Vector3.ZERO
		var rate_max := 0.0
		for _f in 150:   # 2.5 s: the blend settles; the click rate is read each frame
			await get_tree().process_frame
			rate_max = maxf(rate_max, hf.last_rate)
		var cam := get_viewport().get_camera_3d()
		print("[HazardFeelLive] ship %s cam %s zones %d rate %.1f" % [ship.global_position, cam.global_position, hf._zones.size(), hf.last_rate])
		print("[HazardFeelLive] at %.1f R: intensity(camera) %.3f, geiger rate %.1f/s, camera env %s, ambient %s, glow %.2f" % [
			step, hf.last_intensity if cam.environment != null else 0.0, rate_max, "copy" if cam.environment != null else "base (null)",
			cam.environment.ambient_light_color if cam.environment != null else "-",
			cam.environment.glow_intensity if cam.environment != null else -1.0])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%03d.png" % [_shots, z.kind, int(step * 100)])
	print("[HazardFeelLive] DONE")
	get_tree().quit()
