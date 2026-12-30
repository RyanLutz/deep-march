extends Node3D

## Weapon lab (system-weapon_lab.md). Play (windowed): mouse aims, left button or Space fires, T auto aim,
## R reset the numbers, P hide the panel.
##   Godot --path . res://test/WeaponLab.tscn
## Automatic run (writes the CSV table and quits):
##   Godot --headless --fixed-fps 60 --path . res://test/WeaponLab.tscn -- --auto [--out <file>] [--only <weapon id part>]
## `-- --shots <dir>`: the windowed lab fires by itself at three setups, saves a picture of each, quits.

const Rig := preload("res://test/WeaponLabRig.gd")
const Panel_ := preload("res://test/WeaponLabPanel.gd")
const Drawer := preload("res://test/WeaponLabDrawer.gd")
const CONFIG_PATH := "res://data/weapon_lab.tres"
const PANEL_W := 340.0
const DRAWER_W := 320.0
const DEFAULT_OUT := "res://build/weapon_lab.csv"
const COLUMNS: Array[String] = ["weapon", "projectile", "modules", "supply", "target", "surface", "size_m", "movement",
		"speed_mps", "distance_m", "count", "target_hp", "aim", "fire_s", "shots", "hit_pct", "dps", "time_to_destroy_s",
		"energy_per_s", "heat_per_s", "time_to_stop_s", "stop_reason"]

var _cfg: WeaponLabConfig
var _weapon := "autocannon-small"
var _projectile := ""
var _modules: Dictionary = {}   # "<hardpoint>/<slot>" -> module id
var _rig: Rig
var _camera: Camera3D
var _info: Label
var _panel: Panel_
var _frame: PanelContainer
var _drawer: Drawer
var _tab := "weapon"
var _auto_aim := false
var _scripted := false          # --shots: no mouse
var _surface_dps: Dictionary = {}   # surface -> last damage per second


func _ready() -> void:
	_cfg = load(CONFIG_PATH)
	var args := OS.get_cmdline_user_args()
	if args.has("--auto"):
		var out := _arg(args, "--out", DEFAULT_OUT)
		_auto_run(out, _arg(args, "--only", ""))
		return
	_build_scene()
	await _rebuild()
	var shots := _arg(args, "--shots", "")
	if shots != "":
		_save_shots(shots)


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


func _new_rig(target: WeaponLabTarget, preset: String, weapon: String, projectile: String, modules: Dictionary) -> Rig:
	var rig := Rig.new(_cfg, target, preset)
	add_child(rig)
	await rig.build(weapon, projectile, modules)
	return rig


# ─── Automatic run ───────────────────────────────────────────────────────────

func _auto_run(out: String, only: String) -> void:
	var path := out if out.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[WeaponLab] cannot write %s" % path)
		get_tree().quit(1)
		return
	file.store_csv_line(PackedStringArray(COLUMNS))
	var rows := 0
	var started := Time.get_ticks_msec()
	for c: Array in _cases(only):
		for target: WeaponLabTarget in _cfg.auto_targets:
			file.store_csv_line(await _run_case(c[0], c[1], c[2], target))
			rows += 1
		file.flush()
		print("[WeaponLab] %s %s %s" % [c[0], c[1], ",".join(c[2].values())])
	print("[WeaponLab] %d rows, %d s -> %s" % [rows, (Time.get_ticks_msec() - started) / 1000, path])
	get_tree().quit()


## [weapon, projectile, modules]: each weapon with each of its projectiles, and with each single module.
func _cases(only: String) -> Array:
	var out: Array = []
	var ids: Array = ContentRegistry.weapons.keys()
	ids.sort()
	for id: String in ids:
		if only != "" and not id.contains(only):
			continue
		var w := ContentRegistry.get_weapon(id)
		var choices := w.projectile_choices()
		choices.sort()
		for p in choices:
			out.append([id, p, {}])
		for slot: Dictionary in w.module_slots:
			for m in _modules_for(slot["type"]):
				out.append([id, w.default_projectile, {"%s/%s" % [Rig.HARDPOINT, slot["id"]]: m}])
	return out


func _run_case(weapon: String, projectile: String, modules: Dictionary, target: WeaponLabTarget) -> PackedStringArray:
	seed(_cfg.auto_seed)   # the same spread each run
	var rig: Rig = await _new_rig(target, _cfg.auto_preset, weapon, projectile, modules)
	var fire := int(_cfg.auto_fire_s * Engine.physics_ticks_per_second)
	rig.trigger = true
	for i in fire:
		await get_tree().physics_frame
	rig.trigger = false
	var seconds := rig.time
	var energy := rig.energy
	var heat := rig.heat
	for i in int(_cfg.auto_drain_s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
	var row := PackedStringArray([weapon, projectile, "+".join(modules.values()), _cfg.auto_preset, target.name, target.surface,
			_num(target.size_m), target.movement, _num(target.speed_mps if target.movement != "still" else 0.0),
			_num(target.distance_m), str(target.count), _num(target.target_hp), rig.aim_method(), _num(seconds),
			str(rig.shots), _num(rig.hit_percent()), _num(rig.damage / seconds),
			_num(rig.destroy_time) if rig.destroy_time >= 0.0 else "", _num(energy / seconds), _num(heat / seconds),
			_num(rig.stop_time) if rig.stop_time >= 0.0 else "", rig.stop_reason])
	rig.queue_free()
	for i in 2:
		await get_tree().physics_frame
	return row


static func _num(v: float) -> String:
	return "%.2f" % v


static func _modules_for(type: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in ContentRegistry.modules:
		var m := ContentRegistry.get_module(id)
		if m.category == type and not m.changes.is_empty():
			out.append(id)
	out.sort()
	return out


# ─── Play ────────────────────────────────────────────────────────────────────

func _build_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = UITokens.SURFACE_OPAQUE
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = UITokens.TEXT_PRIMARY
	env.ambient_light_energy = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	add_child(light)
	_camera = Camera3D.new()
	_camera.far = 20000.0
	_camera.current = true
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	add_child(_camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	_info = Label.new()
	_info.position = Vector2(UITokens.SPACE_LG, UITokens.SPACE_LG)
	UITokens.apply_font_data(_info, UITokens.SIZE_DATA)
	layer.add_child(_info)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", UITokens.panel_style())
	_frame.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_frame.offset_left = -PANEL_W
	_frame.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # wide contents grow into the view, not off screen
	layer.add_child(_frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	_frame.add_child(scroll)
	_panel = Panel_.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.edited.connect(_apply_edits)
	_panel.shape_changed.connect(func() -> void: _build_panel.call_deferred())
	_drawer = Drawer.new()
	_drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_drawer.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_drawer.picked.connect(func(id: String) -> void:
		_weapon = id
		_modules = {}
		_projectile = ""
		_rebuild.call_deferred())
	layer.add_child(_drawer)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	margin.add_child(_panel)
	scroll.add_child(margin)


var _building := false
var _panel_due := false
var _build_again := false

## A new rig for the chosen weapon, projectile, modules and target. One build at a time.
func _rebuild(panel := true) -> void:
	_panel_due = _panel_due or panel
	if _building:
		_build_again = true
		return
	_building = true
	_build_again = true
	while _build_again:
		_build_again = false
		await _build_rig()
	_building = false


func _build_rig() -> void:
	if _rig != null:
		_rig.queue_free()
		_rig = null
		for i in 2:   # the old pools are gone before the new targets stand in the same space
			await get_tree().physics_frame
	var w := ContentRegistry.get_weapon(_weapon)
	var fitted := Fit.modded(w, Rig.HARDPOINT, {"weapon_modules": _modules})
	_projectile = fitted.projectile_for(_projectile)
	if _panel_due:
		_panel_due = false
		var keep := _scroll().scroll_vertical
		_build_panel()
		_scroll().set_deferred("scroll_vertical", keep)
	var rig := Rig.new(_cfg, _cfg.target, _cfg.preset)
	add_child(rig)
	_rig = rig
	await rig.build(_weapon, _projectile, _modules)
	var h := maxf(_cfg.target.distance_m, 150.0) * 1.2
	_camera.position = Vector3(h * 0.15, h, -_cfg.target.distance_m * 0.5)


func _build_panel() -> void:
	for c in _panel.get_children():
		c.free()
	var row := HBoxContainer.new()
	_panel.add_child(row)
	_panel.button(row, "Save", _save)
	_panel.button(row, "Reset", _reset)
	var tabs := HBoxContainer.new()
	_panel.add_child(tabs)
	var boxes := {}
	var heads := {}
	for tab: String in ["weapon", "lab"]:
		_panel.button(tabs, tab.capitalize(), func() -> void:
			_tab = tab
			for t: String in boxes:
				boxes[t].visible = t == _tab
				UITokens.style_button(heads[t], t == _tab))
		heads[tab] = tabs.get_child(-1)
		UITokens.style_button(heads[tab], tab == _tab)
		boxes[tab] = VBoxContainer.new()
		boxes[tab].visible = tab == _tab
		_panel.add_child(boxes[tab])
	var box: VBoxContainer = boxes["weapon"]
	_panel.button(box, "%s  ▸" % ContentRegistry.get_weapon(_weapon).display_name, func() -> void:
		if _drawer.visible:
			_drawer.hide()
		else:
			_open_drawer())
	var w := ContentRegistry.get_weapon(_weapon)
	var fitted := Fit.modded(w, Rig.HARDPOINT, {"weapon_modules": _modules})
	var choices := fitted.projectile_choices()
	_panel.option(box, "projectile", choices, choices.find(_projectile), func(i: int) -> void:
		_projectile = choices[i]
		_rebuild.call_deferred())
	var mods: VBoxContainer = _panel.section(box, "modules") if not w.module_slots.is_empty() else null
	for slot: Dictionary in w.module_slots:
		var place := "%s/%s" % [Rig.HARDPOINT, slot["id"]]
		var items: Array = ["-"]
		items.append_array(_modules_for(slot["type"]))
		_panel.option(mods, slot["id"], items, maxi(items.find(_modules.get(place, "-")), 0), func(i: int) -> void:
			if i == 0:
				_modules.erase(place)
			else:
				_modules[place] = items[i]
			_rebuild.call_deferred())
	_panel.add_object(boxes["lab"], _cfg)
	_panel.add_object(_panel.section(box, "weapon values"), w)
	_panel.add_object(_panel.section(box, "projectile values", false), ContentRegistry.get_projectile(_projectile))
	for id: String in _modules.values():
		_panel.add_object(_panel.section(box, id, false), ContentRegistry.get_module(id))


## Left of the panel: its contents can make the panel wider than PANEL_W.
func _open_drawer() -> void:
	_drawer.offset_right = -_frame.size.x
	_drawer.offset_left = _drawer.offset_right - DRAWER_W
	_drawer.open(_weapon)


var _pending := false

## A panel value changed. The weapon and projectile take it at once; a target setting needs new targets.
func _apply_edits() -> void:
	if _pending:
		return
	_pending = true
	await get_tree().create_timer(0.25).timeout
	_pending = false
	ContentRegistry.get_projectile(_projectile).emit_changed()   # ProjectileManager reads the values again
	await _rebuild(false)


func _scroll() -> ScrollContainer:
	return _panel.get_parent().get_parent()


## Every resource that the panel edits.
func _edited_resources() -> Array:
	var out: Array = [_cfg, ContentRegistry.get_weapon(_weapon), ContentRegistry.get_projectile(_projectile)]
	for id: String in _modules.values():
		out.append(ContentRegistry.get_module(id))
	return out


func _save() -> void:
	for r: Resource in _edited_resources():
		print("[WeaponLab] save %s: %s" % [r.resource_path, error_string(ResourceSaver.save(r, r.resource_path))])


## Values from disk, into the objects that the game code holds.
func _reset() -> void:
	for r: Resource in _edited_resources():
		var fresh := ResourceLoader.load(r.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		for p: Dictionary in fresh.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE:
				r.set(p.name, fresh.get(p.name))
		r.emit_changed()
	_rebuild.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if _rig == null or k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_T:
			_auto_aim = not _auto_aim
		KEY_R:
			_rig.reset_meter()
		KEY_P:
			_frame.visible = not _frame.visible
			_drawer.hide()


func _physics_process(_delta: float) -> void:
	if _rig == null or not _rig.is_ready() or _scripted:
		return
	var mouse := get_viewport().get_mouse_position()
	var over_panel := _frame.visible and _frame.get_global_rect().has_point(mouse)
	_rig.trigger = not over_panel and not _drawer.visible and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE))
	_rig.auto_aim = _auto_aim
	var hit: Variant = Plane(Vector3.UP).intersects_ray(_camera.project_ray_origin(mouse), _camera.project_ray_normal(mouse))
	if hit != null:
		_rig.mouse_aim = hit


func _process(_delta: float) -> void:
	if _rig == null or not _rig.is_ready():
		return
	var t := maxf(_rig.time, 0.001)
	if _rig.time > 0.0:
		_surface_dps[_rig.surface] = _rig.damage / t
	var per_surface := ""
	for s: String in ["shield", "hull", "rock"]:
		per_surface += "\n  %s %s" % [s, "%.1f" % _surface_dps[s] if _surface_dps.has(s) else "-"]
	_info.text = ("damage per second:%s\ntime to destroy %s\nhit %.0f %%  (%d shots)\nenergy per second %.1f   now %.0f / %.0f\n"
			+ "heat per second %.1f   now %.0f / %.0f\nweapon stops after %s\nrounds %s%s\naim %s\n\n"
			+ "left button / Space fire\nT auto aim   R reset numbers   P panel") % [per_surface,
			"%.2f s" % _rig.destroy_time if _rig.destroy_time >= 0.0 else "-", _rig.hit_percent(), _rig.shots,
			_rig.energy / t, _rig.shooter.power_current, _rig.shooter.power_capacity,
			_rig.heat / t, _rig.hardpoint.heat_current, _rig.hardpoint.heat_capacity,
			"%.2f s (%s)" % [_rig.stop_time, _rig.stop_reason] if _rig.stop_time >= 0.0 else "-",
			str(_rig.gun.rounds_shown()) if _rig.gun.rounds_shown() >= 0 else "-", "  RELOAD" if _rig.gun.is_reloading() else "",
			"auto, " + _rig.aim_method() if _rig.auto_aim else "mouse"]


# ─── Pictures ────────────────────────────────────────────────────────────────

func _save_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_scripted = true
	var setups: Array = [["autocannon-small", "hull", "still", 200.0, 1], ["beam_laser-small", "shield", "circle", 400.0, 1],
			["test_missile_launcher", "hull", "line", 400.0, 3], ["test_shotgun", "rock", "still", 200.0, 5],
			["fusion_beam-omf320", "hull", "still", 200.0, 1, 110], ["fusion_beam-omf320", "hull", "still", 200.0, 1, 160],
			["solar_flare-omf250", "shield", "still", 150.0, 1, 12], ["solar_flare-omf250", "shield", "still", 150.0, 1, 30],
			["solar_flare-omf250", "shield", "still", 150.0, 1, 50]]   # the last value: ticks before the picture
	for s: Array in setups:
		_weapon = s[0]
		_projectile = ""
		_cfg.target.surface = s[1]
		_cfg.target.movement = s[2]
		_cfg.target.distance_m = s[3]
		_cfg.target.count = s[4]
		await _rebuild()
		var ticks: int = s[5] if s.size() > 5 else 100
		_rig.trigger = true
		for i in ticks:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("weapon_lab_%s_%d.png" % [s[0], ticks]))
		print("[WeaponLab] saved %s: shots %d hits %d damage %.1f" % [s[0], _rig.shots, _rig.hits, _rig.damage])
	# A panel edit and Reset: the next shots use the values.
	_weapon = "autocannon-small"
	_projectile = ""
	_cfg.target.movement = "still"
	_cfg.target.surface = "hull"
	_cfg.target.distance_m = 200.0
	_cfg.target.count = 1
	await _rebuild()
	var p := ContentRegistry.get_projectile(_projectile)
	var shell: ProjectileResult = p.impact_result("damage", "hull")
	var amount := shell.amount
	for pass_name: String in ["edited", "reset"]:
		if pass_name == "edited":
			shell.amount = amount * 10.0
			await _apply_edits()
		else:
			_reset()
			await get_tree().create_timer(0.5).timeout
		_rig.trigger = true
		for i in 100:
			await get_tree().physics_frame
		print("[WeaponLab] %s: hits %d damage %.1f (file amount %.1f)" % [pass_name, _rig.hits, _rig.damage, amount])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("weapon_lab_reset.png"))
	_open_drawer()
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("weapon_lab_drawer.png"))
	get_tree().quit()
