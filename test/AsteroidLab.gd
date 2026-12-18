extends Node3D

## Asteroid look lab (system-asteroids.md). Windowed: shows the system's asteroid meshes in a grid.
## Godot --path . res://test/AsteroidLab.tscn --resolution 1280x720
## Keys: R new seed, + / - richness of all, [ ] mesh count, T type (rock, ice, strange), L top-down or
## angled view, Space reload data/asteroid_gen.tres from disk and rebuild.
## `-- --out <dir>`: saves top-down and angled pictures of rock, ice and strange at richness 0.1, 0.5, 0.9, then quits.

const TYPES: Array[String] = ["rock", "ice", "strange"]
const RICHNESS_STEP := 0.1

var _seed: int = 1
var _richness: float = 0.5
var _count: int = 0
var _type_i: int = 0
var _angled: bool = false
var _info := Label.new()
var _holder := Node3D.new()
var _camera := Camera3D.new()
var _cols: int = 1
var _rows: int = 1
var _spacing: float = 2.6


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.5)
	env.ambient_light_energy = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40.0, 35.0, 0.0)
	light.light_energy = 1.6
	add_child(light)
	add_child(_holder)
	_camera.fov = 30.0
	_camera.current = true
	add_child(_camera)
	var layer := CanvasLayer.new()
	_info.position = Vector2(10, 8)
	layer.add_child(_info)
	add_child(layer)
	_count = AsteroidMeshBuilder.config().mesh_count
	_rebuild()
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		_save_all(args[i + 1])


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_R:
			_seed += 1
		KEY_EQUAL, KEY_KP_ADD, KEY_PLUS:
			_richness = clampf(_richness + RICHNESS_STEP, 0.0, 1.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_richness = clampf(_richness - RICHNESS_STEP, 0.0, 1.0)
		KEY_BRACKETRIGHT:
			_count = mini(_count + 1, 36)
		KEY_BRACKETLEFT:
			_count = maxi(_count - 1, 1)
		KEY_T:
			_type_i = (_type_i + 1) % TYPES.size()
		KEY_L:
			_angled = not _angled
		KEY_SPACE:
			AsteroidMeshBuilder.reload_config()
		_:
			return
	_rebuild()


## Builds the meshes (same path as the game: seeds from the system id) and lays them out.
func _rebuild() -> void:
	for c in _holder.get_children():
		c.free()
	AsteroidMeshBuilder.clear()
	var cfg := AsteroidMeshBuilder.config()
	var type := TYPES[_type_i]
	var strange := type == "strange"
	var sys := "lab%d" % _seed
	var seeds: Array = []
	for i in _count:
		seeds.append(AsteroidMeshBuilder.mesh_seed(_seed, sys, i))
	# Per mesh time: one by one on this thread. Then the cached build on the worker threads (wall time).
	var times: Array[float] = []
	var tris: Array[int] = []
	for s: int in seeds:
		var t0 := Time.get_ticks_usec()
		var a := AsteroidMeshBuilder.build_arrays(s, cfg, strange, cfg.grid_n)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		tris.append((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
	var meshes := _build_cached(sys, strange)
	_cols = ceili(sqrt(_count * 1.6))
	_rows = ceili(float(_count) / _cols)
	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i]
		mi.position = Vector3((i % _cols - (_cols - 1) * 0.5) * _spacing, 0.0, (i / _cols - (_rows - 1) * 0.5) * _spacing)
		mi.rotation.y = i * 0.7
		_holder.add_child(mi)
		AsteroidMeshBuilder.apply_look(mi, type, _richness)
	_place_camera()
	var sum := 0.0
	var tsum := 0
	for t in times:
		sum += t
	for t in tris:
		tsum += t
	_info.text = ("%s  richness %.1f  meshes %d  seed %d  view %s\nper mesh %.0f ms (min %.0f, max %.0f)  all on workers %.0f ms\n"
			+ "triangles per mesh avg %d (max %d)  grid %d\nR seed  +/- richness  [ ] count  T type  L view  Space reload config") % [
		type, _richness, _count, _seed, "angled" if _angled else "top-down",
		sum / maxf(times.size(), 1), times.min(), times.max(), AsteroidMeshBuilder.last_build_ms,
		tsum / maxi(tris.size(), 1), tris.max(), cfg.grid_n]
	print("[AsteroidLab] ", _info.text.get_slice("\n", 1), " | ", _info.text.get_slice("\n", 2))


func _build_cached(sys: String, strange: bool) -> Array:
	# AsteroidMeshBuilder.meshes uses the config mesh_count; the lab count may differ, so build the set here.
	var cfg := AsteroidMeshBuilder.config()
	var keep := cfg.mesh_count
	cfg.mesh_count = _count
	AsteroidMeshBuilder.request(sys, _seed, strange)
	var out := AsteroidMeshBuilder.meshes(sys, _seed, strange)
	cfg.mesh_count = keep
	return out


func _place_camera() -> void:
	var half := maxf(_cols, _rows) * _spacing * 0.5 + 1.0
	var d := half / tan(deg_to_rad(_camera.fov * 0.5)) * (1.25 if _angled else 1.0)
	if _angled:
		_camera.position = Vector3(0.0, d * cos(deg_to_rad(50.0)), d * sin(deg_to_rad(50.0)))
		_camera.look_at(Vector3.ZERO)
	else:
		_camera.position = Vector3(0.0, d, 0.0)
		_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_camera.h_offset = 0.0
	_camera.v_offset = half * 0.3   # room for the text


func _save_all(dir: String) -> void:
	var abs_dir := dir if dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	for ti in TYPES.size():
		_type_i = ti
		for r in [0.1, 0.5, 0.9]:
			_richness = r
			for angled in [false, true]:
				_angled = angled
				_rebuild()
				await get_tree().process_frame
				await get_tree().process_frame
				await get_tree().process_frame
				var path := abs_dir.path_join("%s_r%.1f_%s.png" % [TYPES[ti], r, "angled" if angled else "top"])
				get_viewport().get_texture().get_image().save_png(path)
				print("[AsteroidLab] saved ", path)
	get_tree().quit()
