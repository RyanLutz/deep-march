extends Node3D

## Asteroid look lab (system-asteroids.md). Windowed: shows the system's asteroid meshes in a grid.
## Godot --path . res://test/AsteroidLab.tscn --resolution 1280x720
## Keys: R new seed, + / - richness of all, [ ] mesh count, T type (rock, ice, strange), L top-down or
## angled view, Space reload data/asteroid_gen.tres from disk and rebuild, M next mesher, G game scale view
## (true size, the real pilot camera at 50 / 200 / 500 m: keys 1 / 2 / 3).
## `-- --out <dir>`: for each mesher (subfolder), rock richness 0.5 and 0.9, ice and strange: top-down and
## game scale pictures at 50, 200 and 500 m (plus a 4x zoom of the middle), then quits.
## `-- --lod-px <n>`: mesh LOD threshold in pixels for this run (default: the project setting).
## Side panel (P hides it): one control per exported setting of AsteroidGenConfig and its noise shells, built
## from get_property_list(). A change rebuilds after 0.25 s. Save writes data/asteroid_gen.tres, Reset reloads it.
## `-- --demo-layers <dir>`: sets other noise types on the layers, saves a picture of each (panel visible), quits.

const TYPES: Array[String] = ["rock", "ice", "strange"]
const RICHNESS_STEP := 0.1
const GAME_HEIGHTS: Array[float] = [50.0, 200.0, 500.0]
const GAME_TIER_SCALES: Array[float] = [0.75, 1.5, 3.0, 1.5, 0.75, 1.5]   # middle of world_config.asteroid_size / 10
const GAME_RADIUS := 5.0                                               # Asteroid._build_generated
const GAME_SPACING := 24.0
const ZOOM_CROP := Vector2i(320, 180)
const ZOOM_FACTOR := 4
const CONFIG_PATH := "res://data/asteroid_gen.tres"
const REBUILD_DELAY := 0.25
const PANEL_WIDTH := 260.0

var _seed: int = 1
var _richness: float = 0.5
var _count: int = 0
var _type_i: int = 0
var _angled: bool = false
var _game: bool = false
var _height_i: int = 1
var _mesher: int = -1   # -1: as in the config file
var _info := Label.new()
var _holder := Node3D.new()
var _camera := Camera3D.new()
var _cols: int = 1
var _rows: int = 1
var _spacing: float = 2.6
var _panel := PanelContainer.new()
var _panel_box := VBoxContainer.new()
var _timer := Timer.new()
var _heads: Dictionary = {}   # section title -> header button
var _first := ""   # info of the first mesh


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
	_timer.one_shot = true
	_timer.wait_time = REBUILD_DELAY
	_timer.timeout.connect(_rebuild)
	add_child(_timer)
	_panel.theme = Theme.new()
	_panel.theme.default_font_size = 11
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -PANEL_WIDTH
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_panel_box)
	_panel_box.custom_minimum_size.x = PANEL_WIDTH - 24.0
	_panel.add_child(scroll)
	layer.add_child(_panel)
	_count = AsteroidMeshBuilder.config().mesh_count
	_mesher = AsteroidMeshBuilder.config().mesher
	var args := OS.get_cmdline_user_args()
	var lp := args.find("--lod-px")
	if lp >= 0 and lp + 1 < args.size():
		get_viewport().mesh_lod_threshold = float(args[lp + 1])
	_build_panel()
	_rebuild()
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		_save_all(args[i + 1])
	i = args.find("--demo-layers")
	if i >= 0 and i + 1 < args.size():
		_demo_layers(args[i + 1])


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
			_reset()
		KEY_P:
			_panel.visible = not _panel.visible
			return
		KEY_M:
			_mesher = (_mesher + 1) % AsteroidGenConfig.Mesher.size()
		KEY_G:
			_game = not _game
		KEY_1, KEY_2, KEY_3:
			_height_i = k.keycode - KEY_1
		_:
			return
	_rebuild()


## Builds the meshes (same path as the game: seeds from the system id) and lays them out.
func _rebuild() -> void:
	for c in _holder.get_children():
		c.free()
	AsteroidMeshBuilder.clear()
	var cfg := AsteroidMeshBuilder.config()
	cfg.mesher = _mesher as AsteroidGenConfig.Mesher
	var type := TYPES[_type_i]
	var strange := type == "strange"
	var sys := "lab%d" % _seed
	var seeds: Array = []
	for i in _count:
		seeds.append(AsteroidMeshBuilder.mesh_seed(_seed, sys, i))
	# Per mesh time: one by one on this thread (arrays, LODs and hull). Then the cached build on the worker threads.
	var times: Array[float] = []
	var tris: Array[int] = []
	var lod_tris: Array[int] = []
	var hull_pts: Array[int] = []
	for s: int in seeds:
		var t0 := Time.get_ticks_usec()
		var d: Dictionary = AsteroidMeshBuilder.build_data(s, cfg, strange)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		tris.append((d.arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		hull_pts.append((d.hull as PackedVector3Array).size())
		var li := 0
		for key: float in d.lods.keys():
			if lod_tris.size() <= li:
				lod_tris.append(0)
			lod_tris[li] += (d.lods[key] as PackedInt32Array).size() / 3
			li += 1
	var meshes := _build_cached(sys, strange)
	_cols = ceili(sqrt(_count * 1.6))
	_rows = ceili(float(_count) / _cols)
	if _game:
		for i in GAME_TIER_SCALES.size():
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[i % meshes.size()]
			mi.scale = Vector3.ONE * GAME_RADIUS * GAME_TIER_SCALES[i]
			mi.position = Vector3((i - (GAME_TIER_SCALES.size() - 1) * 0.5) * GAME_SPACING, 0.0, 0.0)
			mi.rotation.y = i * 0.7
			_holder.add_child(mi)
			AsteroidMeshBuilder.apply_look(mi, type, _richness)
	else:
		for i in meshes.size():
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[i]
			mi.position = Vector3((i % _cols - (_cols - 1) * 0.5) * _spacing, 0.0, (i / _cols - (_rows - 1) * 0.5) * _spacing)
			mi.rotation.y = i * 0.7
			_holder.add_child(mi)
			AsteroidMeshBuilder.apply_look(mi, type, _richness)
	_place_camera()
	var n := maxi(times.size(), 1)
	var lod_text := ""
	for t in lod_tris:
		lod_text += " / %d" % (t / n)
	var view := "game scale %.0f m" % GAME_HEIGHTS[_height_i] if _game else ("angled" if _angled else "top-down")
	_first = "first mesh: %d triangles, %.0f ms, %d hull points" % [tris[0], times[0], hull_pts[0]] if not tris.is_empty() else ""
	_info.text = ("mesher %s  %s  richness %.1f  meshes %d  seed %d  view %s\nbuild per mesh %.0f ms (min %.0f, max %.0f)  all on workers %.0f ms\n"
			+ "triangles per mesh LOD0%s: %d%s (max LOD0 %d)  hull points avg %d (max %d)  lod px %.1f\n"
			+ _first + "\nR seed  +/- richness  [ ] count  T type  L view  M mesher  G game scale  1 2 3 height  P panel  Space reload config") % [
		AsteroidGenConfig.Mesher.keys()[_mesher].to_lower(), type, _richness, _count, _seed, view,
		_sum(times) / n, times.min(), times.max(), AsteroidMeshBuilder.last_build_ms,
		" / LOD1 / LOD2" if lod_tris.size() > 1 else "", _isum(tris) / n, lod_text, tris.max(),
		_isum(hull_pts) / n, hull_pts.max(), get_viewport().mesh_lod_threshold]
	print("[AsteroidLab] ", _info.text.get_slice("\n", 0), " | ", _info.text.get_slice("\n", 1), " | ", _info.text.get_slice("\n", 2))


# ─── Settings panel ──────────────────────────────────────────────────────────

func _reset() -> void:
	AsteroidMeshBuilder.reload_config()
	_mesher = AsteroidMeshBuilder.config().mesher
	_count = AsteroidMeshBuilder.config().mesh_count
	_build_panel()


func _save_config() -> void:
	var err := ResourceSaver.save(AsteroidMeshBuilder.config(), CONFIG_PATH)
	print("[AsteroidLab] save %s: %s" % [CONFIG_PATH, error_string(err)])


func _build_panel() -> void:
	for c in _panel_box.get_children():
		c.free()
	_heads.clear()
	var row := HBoxContainer.new()
	for b: Array in [["Save", _save_config], ["Reset", func() -> void: _reset(); _rebuild()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(b[1])
		row.add_child(btn)
	_panel_box.add_child(row)
	_add_object(_panel_box, AsteroidMeshBuilder.config())


## One control per exported property of `obj`; groups and sub-resources are collapsible headers.
func _add_object(parent: VBoxContainer, obj: Object) -> void:
	var box := parent
	for p: Dictionary in obj.get_property_list():
		var usage: int = p.usage
		if usage & PROPERTY_USAGE_GROUP:
			if p.name == "Resource":   # the built-in group of every Resource
				continue
			box = _add_section(parent, p.name)
			continue
		if not (usage & PROPERTY_USAGE_EDITOR) or not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var name: String = p.name
		var v: Variant = obj.get(name)
		match int(p.type):
			TYPE_OBJECT:
				if v is Resource:
					_add_object(_add_section(box, name), v)
			TYPE_BOOL:
				var cb := CheckBox.new()
				cb.text = name
				cb.button_pressed = v
				cb.focus_mode = Control.FOCUS_NONE
				cb.toggled.connect(func(on: bool) -> void: _changed(obj, name, on))
				box.add_child(cb)
			TYPE_COLOR:
				var h := _row(box, name)
				var cp := ColorPickerButton.new()
				cp.color = v
				cp.custom_minimum_size.x = 80.0
				cp.focus_mode = Control.FOCUS_NONE
				cp.color_changed.connect(func(c: Color) -> void: _changed(obj, name, c))
				h.add_child(cp)
			TYPE_INT, TYPE_FLOAT:
				if p.hint == PROPERTY_HINT_ENUM:
					_add_enum(box, obj, name, v, p.hint_string)
				else:
					_add_slider(box, obj, name, v, int(p.type) == TYPE_INT, p.hint_string if p.hint == PROPERTY_HINT_RANGE else "")


func _add_section(parent: VBoxContainer, title: String) -> VBoxContainer:
	var head := Button.new()
	head.text = "v " + title
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.focus_mode = Control.FOCUS_NONE
	var body := VBoxContainer.new()
	head.pressed.connect(func() -> void:
		body.visible = not body.visible
		head.text = ("v " if body.visible else "> ") + title)
	parent.add_child(head)
	parent.add_child(body)
	_heads[title] = head
	return body


func _row(parent: VBoxContainer, name: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = name
	l.custom_minimum_size.x = 90.0
	l.clip_text = true
	h.add_child(l)
	parent.add_child(h)
	return h


func _add_enum(box: VBoxContainer, obj: Object, name: String, v: int, hint: String) -> void:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	var i := 0
	for e in hint.split(","):
		var parts := e.split(":")
		ob.add_item(parts[0].capitalize(), int(parts[1]) if parts.size() > 1 else i)
		i += 1
	ob.select(ob.get_item_index(v))
	ob.item_selected.connect(func(idx: int) -> void: _changed(obj, name, ob.get_item_id(idx)))
	_row(box, name).add_child(ob)


func _add_slider(box: VBoxContainer, obj: Object, name: String, v: float, is_int: bool, hint: String) -> void:
	var parts := hint.split(",")
	var lo := float(parts[0]) if parts.size() >= 2 else 0.0
	var hi := float(parts[1]) if parts.size() >= 2 else maxf(1.0, absf(v) * 4.0)
	var step := float(parts[2]) if parts.size() >= 3 else (1.0 if is_int else 0.001)
	var h := _row(box, name)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = v
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size.x = 60.0
	var lab := Label.new()
	lab.custom_minimum_size.x = 40.0
	lab.text = _fmt(v, is_int)
	sl.value_changed.connect(func(nv: float) -> void:
		lab.text = _fmt(nv, is_int)
		_changed(obj, name, int(nv) if is_int else nv))
	h.add_child(sl)
	h.add_child(lab)


func _fmt(v: float, is_int: bool) -> String:
	return str(int(v)) if is_int else str(snappedf(v, 0.001))


func _changed(obj: Object, name: String, value: Variant) -> void:
	obj.set(name, value)
	if name == "mesher":
		_mesher = value
	elif name == "mesh_count":
		_count = clampi(value, 1, 36)
	_timer.start()


## Demo: other noise types on the layers, one picture of each with the panel shown.
func _demo_layers(dir: String) -> void:
	var abs_dir := dir if dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var L := AsteroidNoiseLayer
	var demos: Array = [
		["ridged_a_cellular_edge_b", func(c: AsteroidGenConfig) -> void:
			c.rock_noise.layer_a.fractal = L.Fractal.RIDGED
			c.rock_noise.layer_a.amplitude = 0.14
			c.rock_noise.layer_b.noise_type = L.NoiseType.CELLULAR
			c.rock_noise.layer_b.fractal = L.Fractal.NONE
			c.rock_noise.layer_b.cellular_return = L.CellularReturn.DISTANCE2_SUB
			c.rock_noise.layer_b.frequency = 3.0
			c.rock_noise.layer_b.amplitude = -0.06],
		["billow_multiply", func(c: AsteroidGenConfig) -> void:
			c.rock_noise.layer_a.noise_type = L.NoiseType.PERLIN
			c.rock_noise.layer_a.shaping = L.Shaping.BILLOW
			c.rock_noise.layer_a.amplitude = 0.2
			c.rock_noise.layer_b.noise_type = L.NoiseType.VALUE
			c.rock_noise.blend = AsteroidNoiseShell.Blend.MULTIPLY],
		["value_max_metal_cellular", func(c: AsteroidGenConfig) -> void:
			c.rock_noise.layer_a.noise_type = L.NoiseType.VALUE_CUBIC
			c.rock_noise.layer_a.amplitude = 0.15
			c.rock_noise.layer_b.amplitude = 0.2
			c.rock_noise.layer_b.shaping = L.Shaping.RIDGE
			c.rock_noise.blend = AsteroidNoiseShell.Blend.MAX
			c.rock_noise.blend_strength = 0.8
			c.metal_noise.layer_a.noise_type = L.NoiseType.CELLULAR
			c.metal_noise.layer_a.cellular_return = L.CellularReturn.DISTANCE
			c.metal_noise.layer_a.frequency = 2.5],
	]
	for d: Array in demos:
		AsteroidMeshBuilder.reload_config()
		_mesher = AsteroidMeshBuilder.config().mesher
		(d[1] as Callable).call(AsteroidMeshBuilder.config())
		_build_panel()
		for t: String in ["Meshes", "Mesher", "LOD and hull", "Shape", "Craters", "Strange", "Look", "Richness"]:
			if _heads.has(t):
				(_heads[t] as Button).pressed.emit()   # collapse, so the noise layers show
		_richness = 0.9
		_game = false
		_rebuild()
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(abs_dir.path_join(d[0] + ".png"))
		print("[AsteroidLab] saved ", d[0])
	AsteroidMeshBuilder.reload_config()
	get_tree().quit()


func _sum(a: Array[float]) -> float:
	var t := 0.0
	for v in a:
		t += v
	return t


func _isum(a: Array[int]) -> int:
	var t := 0
	for v in a:
		t += v
	return t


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
	if _game:
		# The real pilot camera: default fov and tilt of GameCamera at this height, looking at the middle.
		var gc := GameCamera.new()
		var h := GAME_HEIGHTS[_height_i]
		var t := clampf((h - gc.zoom_height_min) / (gc.zoom_height_max - gc.zoom_height_min), 0.0, 1.0)
		var tilt := lerpf(gc.angle_at_min_height, gc.angle_at_max_height, pow(t, gc.angle_curve))
		_camera.fov = gc.fov
		gc.free()
		_camera.far = 20000.0
		_camera.position = Vector3(0.0, h, h * tan(deg_to_rad(90.0 - tilt)))
		_camera.rotation_degrees = Vector3(-tilt, 0.0, 0.0)
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		return
	_camera.fov = 30.0
	_camera.far = 4000.0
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
	var looks: Array = [["rock_r0.5", 0, 0.5], ["rock_r0.9", 0, 0.9], ["ice", 1, 0.5], ["strange", 2, 0.5]]
	for m in AsteroidGenConfig.Mesher.size():
		_mesher = m
		var sub := abs_dir.path_join(String(AsteroidGenConfig.Mesher.keys()[m]).to_lower())
		DirAccess.make_dir_recursive_absolute(sub)
		for look: Array in looks:
			_type_i = look[1]
			_richness = look[2]
			_game = false
			_angled = false
			await _shot(sub.path_join("%s_top.png" % look[0]), false)
			_game = true
			for hi in GAME_HEIGHTS.size():
				_height_i = hi
				await _shot(sub.path_join("%s_game_%dm.png" % [look[0], int(GAME_HEIGHTS[hi])]), true)
	get_tree().quit()


func _shot(path: String, zoom: bool) -> void:
	_rebuild()
	for i in 4:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	if zoom:
		var c := img.get_size() / 2
		var crop := img.get_region(Rect2i(c - ZOOM_CROP / 2, ZOOM_CROP))
		crop.resize(ZOOM_CROP.x * ZOOM_FACTOR, ZOOM_CROP.y * ZOOM_FACTOR, Image.INTERPOLATE_NEAREST)
		crop.save_png(path.replace(".png", "_zoom.png"))
	print("[AsteroidLab] saved ", path)
