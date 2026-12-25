extends Node3D

## Windowed look test of SpatialRift alone, seen with the game camera's angle and environment.
## Godot --path . res://test/SpatialRiftView.tscn --resolution 1280x720 -- --shots <absolute dir>
## Saves a picture per seed and camera height, prints the GPU time of the rift, quits.

const HEIGHTS: Array[float] = [150.0, 500.0, 1200.0]
const SEEDS: Array[int] = [1, 2]
const TIMED_FRAMES := 400

var _cam := Camera3D.new()
var _rift: SpatialRift


func _ready() -> void:
	_cam.fov = 60.0
	_cam.near = 0.5
	_cam.far = 20000.0
	add_child(_cam)
	_look_from(500.0)
	# A 20 m grey box on the play plane, for scale.
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	(box.mesh as BoxMesh).size = Vector3(8, 4, 20)
	box.position = Vector3(55, 0, 30)
	add_child(box)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, 30, 0)
	add_child(light)
	_build(SEEDS[0])
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shoot(args[i + 1])


func _build(rift_seed: int) -> void:
	if _rift != null:
		_rift.free()
	_rift = SpatialRift.new()
	add_child(_rift)
	_rift.setup({"seed": rift_seed})


## GameCamera's tilt curve with Main.tscn's values (min 50, max 80000, curve 0.25).
func _look_from(height: float) -> void:
	var tilt := deg_to_rad(lerpf(45.0, 90.0, pow((height - 50.0) / (80000.0 - 50.0), 0.25)))
	_cam.position = Vector3(0, height, height / tan(tilt))
	_cam.rotation = Vector3(-tilt, 0, 0)


func _wait(frames: int) -> void:
	for f in frames:
		await get_tree().process_frame


func _gpu_ms() -> float:
	var sum := 0.0
	for f in TIMED_FRAMES:
		await get_tree().process_frame
		sum += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	return sum / TIMED_FRAMES


func _shoot(dir: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(240)   # shaders compile, clocks settle
	for rift_seed in SEEDS:
		_build(rift_seed)
		for height in HEIGHTS:
			_look_from(height)
			await _wait(90)
			await RenderingServer.frame_post_draw
			var path := "%s/spatial_rift_seed%d_%dm.png" % [dir, rift_seed, int(height)]
			get_viewport().get_texture().get_image().save_png(path)
			_rift.visible = false
			await _wait(10)
			var off: float = await _gpu_ms()
			_rift.visible = true
			await _wait(10)
			var on: float = await _gpu_ms()
			print("[SpatialRiftView] %s  GPU rift %.3f ms (frame %.3f, without %.3f)" % [path, on - off, on, off])
	get_tree().quit()
