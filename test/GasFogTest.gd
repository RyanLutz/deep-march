extends Node

## Windowed fog test (system-sites_hazard.md, gas cloud "Test before commit"): frame time with the fog
## (camera in the thick part of the cloud) and without it (camera far outside) at the lowest, a middle and
## the highest camera height, and pictures of the player ship in a thick and a thin patch.
## Godot --path . res://test/GasFogTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/planet_2 --shots <dir>

const _MAIN := preload("res://Main.tscn")
const _HEIGHTS := [50.0, 500.0, 80000.0]
const _FRAMES := 180
var _shots := "user://gas_fog"
var _zones: Array = []
var _shown := false
var _cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _shown = true)
	GameEventBus.hazard_zone_changed.connect(func(z: Dictionary, a: bool) -> void:
		if a and z.kind == "drag":
			_zones.append(z))
	_run()


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null or _zones.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var ship := PlayerState.get_active_ship() as Ship
	var z: Dictionary = _zones[0]
	var f := ZoneField.from_dict(z)
	var thick := f.center
	var thin := f.center
	var best := 0.0
	var best_thin := 1.0
	for gx in range(-20, 21):
		for gz in range(-20, 21):
			var p := f.center + Vector3(gx, 0, gz) * f.radius_m * 0.04
			var d := f.density(p)
			if d > best:
				best = d
				thick = p
			if d > 0.05 and d < best_thin and f.distance(p) < f.radius_m * 0.6:
				best_thin = d
				thin = p
	print("[GasFogTest] thick patch %s density %.2f, thin patch %s density %.2f" % [thick, best, thin, best_thin])
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var hf := get_tree().root.find_children("*", "HazardFeel", true, false)[0] as HazardFeel
	var out := f.center + Vector3(f.radius_m * 4.0, 0, 0)
	for h: float in _HEIGHTS:
		var off := await _measure(ship, out, h)
		var on := await _measure(ship, thick, h)
		print("[GasFogTest] height %6.0f: no fog %.2f ms (gpu %.2f), fog %.2f ms (gpu %.2f), fog volumes %d, env fog %s" % [
			h, off[0], off[1], on[0], on[1], get_tree().root.find_children("GasFog", "FogVolume", true, false).size(),
			str(_cam.environment != null and _cam.environment.volumetric_fog_enabled)])
	for pair in [["thick", thick], ["thin", thin]]:
		for h: float in [300.0, 1500.0, 3000.0, 6000.0, 10000.0, 20000.0, 80000.0]:
			await _place(ship, pair[1], h)
			await get_tree().create_timer(2.0).timeout
			print("[GasFogTest] %s h%d: cam_y %.0f blend %.2f fog_on %s env %s zones %d fogs %d" % [pair[0], int(h), _cam.global_position.y, hf._blend, hf._fog_on, _cam.environment != null, hf._zones.size(), hf._fogs.size()])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/gas_%s_h%d.png" % [_shots, pair[0], int(h)])
	print("[GasFogTest] wind: %.1f dB, DONE" % hf.last_wind_db)
	get_tree().quit()


func _place(ship: Ship, p: Vector3, h: float) -> void:
	ship.hull_hp = 1.0e6
	PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(ship.global_basis, p))
	ship.global_position = p
	ship.linear_velocity = Vector3.ZERO
	_cam = get_viewport().get_camera_3d()
	_cam.release()
	_cam.set("_target_height", h)
	_cam.set("_current_height", h)
	_cam.rotation_degrees = Vector3(-_cam.call("_tilt"), 0, 0)
	_cam.global_position = Vector3(p.x, h, p.z + GameCamera._depth_back(h, _cam.call("_tilt")))
	await get_tree().process_frame


## [mean frame ms, mean GPU ms] over _FRAMES frames with the ship and camera at `p`, camera height `h`.
func _measure(ship: Ship, p: Vector3, h: float) -> Array:
	await _place(ship, p, h)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await get_tree().create_timer(2.0).timeout   # smoothing settles
	var t := 0.0
	var g := 0.0
	for _i in _FRAMES:
		await get_tree().process_frame
		t += get_process_delta_time() * 1000.0
		g += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	return [t / _FRAMES, g / _FRAMES]
