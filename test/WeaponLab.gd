extends Node3D

## Weapon lab (system-weapon_lab.md). Play (windowed): mouse aims, left button or Space fires, T auto aim,
## R reset the numbers, P hide the panels.
##   Godot --path . res://test/WeaponLab.tscn
## Automatic run (writes the CSV table and quits):
##   Godot --headless --fixed-fps 60 --path . res://test/WeaponLab.tscn -- --auto [--out <file>] [--only <weapon id part>]
## `-- --shots <dir>`: the windowed lab fires by itself at three setups, saves a picture of each, quits.

const Rig := preload("res://test/WeaponLabRig.gd")
const Panel_ := preload("res://test/WeaponLabPanel.gd")
const Drawer := preload("res://test/WeaponLabDrawer.gd")
const CompositeDrawer := preload("res://test/WeaponLabCompositeDrawer.gd")
const ProjectileDrawer := preload("res://test/WeaponLabProjectileDrawer.gd")
const Manage := preload("res://test/WeaponLabManage.gd")
const Files := preload("res://test/WeaponLabFiles.gd")
const Effects := preload("res://test/WeaponLabEffects.gd")
const Projectile := preload("res://test/WeaponLabProjectile.gd")
const SPACE_ENVIRONMENT := "res://data/space_environment.tres"   # of Main.tscn: the same glow as the game
const CONFIG_PATH := "res://data/weapon_lab.tres"
const BEAM_MODES: Array[String] = ["pulse", "held"]
const PANEL_W := 380.0
const DRAWER_W := 320.0
const LEFT_W := 236.0
const LEFT_FIELD_W := 92.0
const _BALANCE = preload("res://core/resources/default_balance.tres")
const PICTURE_MS: Array[int] = [60, 300, 700, 1500, 2800]
const EXPLOSION_VIEW_M := 80.0
const DEATH_VIEW_M := 45.0   # --shots: camera height over a death explosion, per 1.0 of scale
const TABS: Array[String] = ["weapons", "projectiles"]
const LOOK_S := 1.0   # between two looks for files that something else changed
const EFFECTS_LAB := "res://test/EffectsLab.tscn"
const EFFECTS_LAB_ASK := "user://effects_lab_open.txt"   # the id that a running effects lab opens next
const DEFAULT_OUT := "res://build/weapon_lab.csv"
const COLUMNS: Array[String] = ["weapon", "projectile", "modules", "supply", "target", "surface", "size_m", "movement",
		"speed_mps", "distance_m", "count", "target_hp", "aim", "fire_s", "shots", "hit_pct", "dps", "time_to_destroy_s",
		"energy_per_s", "heat_per_s", "time_to_stop_s", "stop_reason"]

var _cfg: WeaponLabConfig
var _weapon := "autocannon-small"
var _projectile := ""           # loaded in the weapon
var _modules: Dictionary = {}   # "<hardpoint>/<slot>" -> module id
var _rig: Rig
var _camera: Camera3D
var _stats: Dictionary = {}     # row name -> value label
var _spread: Label
var _left: PanelContainer
var _settings: Panel_
var _panel: Panel_
var _shape: Projectile          # slots and triggers, in the Projectiles tab
var _boxes: Dictionary = {}     # tab -> its contents
var _heads: Dictionary = {}     # tab -> its button
var _picks: VBoxContainer        # left panel: what the lab fires
var _frame: PanelContainer
var _drawer: Drawer
var _composites: CompositeDrawer
var _projectiles: ProjectileDrawer
var _files := Files.new()
var _reticle: SpreadReticle
var _tab := "weapons"
var _effects_lab := -1          # process id of the effects lab that this lab started
var _conflicts: VBoxContainer   # files that changed on disk and have an edit here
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
	_files.watch()
	_add_test_weapon()
	_build_scene()
	await _rebuild()
	var clock := Timer.new()
	clock.wait_time = LOOK_S
	clock.autostart = true
	clock.timeout.connect(func() -> void:
		if _files.look():
			_files_changed())
	add_child(clock)
	var shots := _arg(args, "--shots", "")
	if shots != "":
		_save_shots(shots)


## The lab's own weapon (system-weapon_lab.md §9): in the registry while the lab runs, with no file.
func _add_test_weapon() -> void:
	var ids: Array = ContentRegistry.weapons.keys()
	ids.sort()
	var from := ContentRegistry.get_weapon(ids.filter(func(id: String) -> bool:
			return Files.weapon_errors(ContentRegistry.get_weapon(id)).is_empty())[0])
	var w := WeaponDefinition.new()
	for f: String in Files.WEAPON_BASE:
		w.set(f, from.get(f))
	w.id = Files.TEST_WEAPON
	w.display_name = "Test weapon"
	w.fire_mode = "automatic"
	w.fire_rate = 1.0
	w.ammo_type = "*"
	w.test_data = true
	ContentRegistry.weapons[w.id] = w


func _exit_tree() -> void:
	ContentRegistry.weapons.erase(Files.TEST_WEAPON)   # the game does not know it
	ContentRegistry._mounts.clear()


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
	var we := WorldEnvironment.new()
	we.environment = load(SPACE_ENVIRONMENT)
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
	_reticle = SpreadReticle.new()
	layer.add_child(_reticle)
	_build_left(layer)
	_frame = PanelContainer.new()
	var frame_style := UITokens.panel_style()
	frame_style.set_content_margin_all(UITokens.SPACE_MD)
	_frame.add_theme_stylebox_override("panel", frame_style)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_frame.offset_left = -PANEL_W
	_frame.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # wide contents grow into the view, not off screen
	layer.add_child(_frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_frame.add_child(column)
	_panel = Panel_.new()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	column.add_child(tabs)
	for tab in TABS:
		_heads[tab] = _panel.button(tabs, tab.to_upper(), _show_tab.bind(tab))
		_heads[tab].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_conflicts = VBoxContainer.new()
	column.add_child(_conflicts)
	column.add_child(_scrolled(_panel))
	_panel.edited.connect(_apply_edits)
	_panel.shape_changed.connect(func() -> void: _refresh_panel.call_deferred())
	_drawer = Drawer.new()
	_drawer.picked.connect(_load_weapon)
	_projectiles = ProjectileDrawer.new()
	_projectiles.picked.connect(_load_projectile)
	_composites = CompositeDrawer.new()
	_projectiles.allowed = func(id: String) -> bool: return _fitted().accepts(id)
	for drawer: Drawer in _drawers():
		var right := drawer == _composites
		drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE if right else Control.PRESET_LEFT_WIDE)
		if right:
			drawer.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		layer.add_child(drawer)


func _drawers() -> Array:
	return [_drawer, _projectiles, _composites]


func _load_weapon(id: String, projectile := "") -> void:
	if id == Files.TEST_WEAPON:   # it keeps the projectile that fires
		var w := ContentRegistry.get_weapon(id)
		projectile = projectile if projectile != "" else _projectile
		w.default_projectile = projectile
	_weapon = id
	_modules = {}
	_projectile = projectile
	_rebuild.call_deferred()


## Fire this projectile, from a weapon that takes it (system-weapon_lab.md §13).
func _load_projectile(id: String) -> void:
	if _fitted().accepts(id):
		_projectile = id
		_rebuild.call_deferred()
		return
	var takers := Files.takers(id)
	_load_weapon(takers[0] if not takers.is_empty() else Files.TEST_WEAPON, id)


## The loaded weapon with its modules.
func _fitted() -> WeaponDefinition:
	return Fit.modded(ContentRegistry.get_weapon(_weapon), Rig.HARDPOINT, {"weapon_modules": _modules})


## The loaded items exist and fit each other, also after an edit or a delete.
func _resolve() -> void:
	if not ContentRegistry.weapons.has(_weapon):
		var ids: Array = ContentRegistry.weapons.keys()
		ids.sort()
		_weapon = ids[0]
		_modules = {}
		_projectile = ""
	if _weapon == Files.TEST_WEAPON:
		var w := ContentRegistry.get_weapon(_weapon)
		if not ContentRegistry.projectiles.has(w.default_projectile):
			var shots: Array = ContentRegistry.projectiles.keys()
			shots.sort()
			w.default_projectile = shots[0]
	_projectile = _fitted().projectile_for(_projectile)


## The head of a tab: the name, Save and Reset of this item, then New, Duplicate and Delete.
func _item_head(box: VBoxContainer, kind: String, item: Resource) -> void:
	var title := _panel.text(box, item.display_name if item.display_name != "" else item.id, UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(title, UITokens.SIZE_LABEL, UITokens.WEIGHT_STRONG)
	title.clip_text = true
	_panel.text(box, item.id, UITokens.TEXT_MUTED).clip_text = true
	var row := HBoxContainer.new()
	box.add_child(row)
	UITokens.style_primary(_panel.button(row, "SAVE", _save.bind(kind)))
	_panel.button(row, "RESET", _reset.bind(kind), true)
	var manage := Manage.new()
	manage.name = "Manage"
	box.add_child(manage)
	manage.setup(_panel, _files, kind, item.id)
	manage.changed.connect(func(changed_id: String, made: Resource) -> void:
		if made == null:
			_rebuild.call_deferred()
		elif kind == Files.WEAPON:
			_load_weapon(changed_id)
		else:
			_load_projectile(changed_id))


## The column in a scroll box.
func _scrolled(column: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return scroll


## Stats, the foldable lab settings and the keys, on the left.
func _build_left(layer: CanvasLayer) -> void:
	_spread = Label.new()
	UITokens.apply_font_data(_spread, UITokens.SIZE_DATA_SMALL)
	_spread.add_theme_color_override("font_color", UITokens.TEXT_MUTED)
	layer.add_child(_spread)
	_left = PanelContainer.new()
	var style := UITokens.panel_style()
	style.set_content_margin_all(UITokens.SPACE_MD)
	_left.add_theme_stylebox_override("panel", style)
	_left.anchor_bottom = 0.0
	_left.offset_left = UITokens.SPACE_MD
	_left.offset_top = UITokens.SPACE_MD
	_left.offset_right = UITokens.SPACE_MD + LEFT_W
	layer.add_child(_left)
	_settings = Panel_.new()
	_settings.field_w = LEFT_FIELD_W
	_settings.edited.connect(_apply_edits)
	_settings.shape_changed.connect(func() -> void: _build_settings.call_deferred())
	_picks = VBoxContainer.new()
	_picks.add_theme_constant_override("separation", UITokens.SPACE_XS)
	_picks.set_meta(&"path", "picks")
	_settings.add_child(_picks)
	var title := _settings.text(_settings, "STATS", UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(title, UITokens.SIZE_LABEL, UITokens.WEIGHT_STRONG)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UITokens.SPACE_2XS)
	_settings.add_child(rows)
	for key: String in ["dps shield", "dps hull", "dps rock", "time to destroy", "hit", "energy /s", "heat /s", "stops after", "rounds", "aim"]:
		var h := HBoxContainer.new()
		rows.add_child(h)
		_settings.text(h, key, UITokens.TEXT_MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stats[key] = _settings.text(h, "", UITokens.TEXT_PRIMARY)
	_build_kill(_settings.section(_settings, "Kill target", false))
	_boxes["settings"] = _settings.section(_settings, "Lab settings", false)
	_boxes["settings"].visibility_changed.connect(_fit_left)
	_settings.button(_settings, "EFFECTS LAB  >", _open_effects_lab.bind(""))
	_settings.text(_settings, "LMB / Space fire   T auto aim\nR reset numbers    P panel", UITokens.TEXT_MUTED)
	_left.add_child(_scrolled(_settings))
	_build_settings()
	_settings.minimum_size_changed.connect(_fit_left)
	get_viewport().size_changed.connect(_fit_left)
	_fit_left.call_deferred()


## As high as its contents, at most the window.
func _fit_left() -> void:
	var room := get_viewport().get_visible_rect().size.y - 2.0 * UITokens.SPACE_MD
	_left.offset_bottom = _left.offset_top + minf(_settings.get_combined_minimum_size().y + 2.0 * UITokens.SPACE_MD + 2.0, room)


func _build_settings() -> void:
	var box: VBoxContainer = _boxes["settings"]
	for c in box.get_children():
		c.free()
	var row := HBoxContainer.new()
	box.add_child(row)
	_settings.button(row, "SAVE", func() -> void: _files.save(_cfg))
	_settings.button(row, "RESET", func() -> void:
		_files.revert(_cfg)
		_build_settings()
		_apply_edits(), true)
	_settings.add_object(box, _cfg)


var _kill_type := ""
var _kill_size := ""
var _kills := 0

## Choices and button of the death explosion (system-weapon_lab.md §9).
func _build_kill(box: VBoxContainer) -> void:
	box.visibility_changed.connect(_fit_left)
	var types: Array = ContentRegistry.get_all_ids("damage_types")
	types.sort()
	var sizes: Array = []
	for size: String in _BALANCE.death_size_by_class.values():
		if not size in sizes:
			sizes.append(size)
	_kill_type = types[0]
	_kill_size = sizes[0]
	_settings.option(box, "damage type", types, 0, func(i: int) -> void: _kill_type = types[i])
	_settings.option(box, "ship size", sizes, 0, func(i: int) -> void: _kill_size = sizes[i])
	_settings.button(box, "KILL TARGET", _kill_target)


## The target goes away and its death explosion plays, as for a ship of the chosen size. No damage.
func _kill_target() -> void:
	if _rig == null or not _rig.is_ready():
		return
	var target := _rig.targets[0]
	target.hide()
	_kills += 1
	var kill := _kills
	EffectsService.play_death(target.global_position, -target.global_basis.z, _kill_type, _kill_size, _ship_explosion(_kill_size))
	await get_tree().create_timer(_cfg.kill_hide_s).timeout
	if is_instance_valid(target) and kill == _kills:   # else: killed again
		target.show()


## The own explosion of the ship classes of this size, at their mean scale.
func _ship_explosion(size: String) -> EffectSlot:
	var slot := EffectSlot.new()
	var scales: Array[float] = []
	for def: ShipDefinition in ContentRegistry.ships.values():
		if _BALANCE.death_size_by_class.get(def.size_class, "") == size and def.effects.has("explosion"):
			slot = EffectSlot.of(def.effects["explosion"])
			scales.append(slot.value(&"scale", 1.0))
	if not scales.is_empty():
		slot.set(&"scale", scales.reduce(func(a: float, b: float) -> float: return a + b) / scales.size())
	return slot


func _show_tab(tab: String) -> void:
	_tab = tab
	for t in TABS:
		_boxes[t].visible = t == tab
		UITokens.style_tab(_heads[t], t == tab)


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
	_resolve()
	if _panel_due:
		_panel_due = false
		_refresh_panel()
	if not Files.weapon_errors(ContentRegistry.get_weapon(_weapon)).is_empty():
		return   # it cannot fire; the Weapons tab says why
	var rig := Rig.new(_cfg, _cfg.target, _cfg.preset)
	add_child(rig)
	_rig = rig
	await rig.build(_weapon, _projectile, _modules)
	var h := maxf(_cfg.target.distance_m, 150.0) * 1.2
	_camera.position = Vector3(h * 0.15, h, -_cfg.target.distance_m * 0.5)


func _refresh_panel() -> void:
	var keep := _scroll().scroll_vertical
	_build_panel()
	_scroll().set_deferred("scroll_vertical", keep)


func _build_panel() -> void:
	_resolve()
	for c in _panel.get_children():
		c.free()
	for tab in TABS:
		_boxes[tab] = VBoxContainer.new()
		_boxes[tab].add_theme_constant_override("separation", UITokens.SPACE_SM)
		_boxes[tab].set_meta(&"path", tab)
		_panel.add_child(_boxes[tab])
	var w := ContentRegistry.get_weapon(_weapon)
	var projectile := ContentRegistry.get_projectile(_projectile)
	_build_picks(w, projectile)
	var box: VBoxContainer = _boxes["weapons"]
	var errors := Files.weapon_errors(w)
	if w.id == Files.TEST_WEAPON:
		_panel.warning(box, "Test weapon: lab only, it has no file. It takes each projectile.")
	else:
		_item_head(box, Files.WEAPON, w)
		if not errors.is_empty():
			_panel.warning(box, "This weapon cannot fire: %s." % ", ".join(errors))
		if w.test_data:
			var lacks := Files.weapon_lacks(w)
			_panel.warning(box, "Test data: no ship gets it from a loadout table until test_data is off."
					+ (" It lacks: %s." % ", ".join(lacks) if not lacks.is_empty() else ""))
		_panel.add_object(_panel.section(box, "Weapon values"), w)
		for id: String in _modules.values():
			_panel.add_object(_panel.section(box, id, false), ContentRegistry.get_module(id))
	box = _boxes["projectiles"]
	_shape = Projectile.new()
	if projectile != null:
		_item_head(box, Files.PROJECTILE, projectile)
		var users := PackedStringArray(Array(_files.users(_projectile, Files.PROJECTILE)).filter(func(u: String) -> bool: return not u.begins_with("test/")))
		if not users.is_empty():
			_panel.warning(box, "Used by %d: %s" % [users.size(), Effects._names(users)])
	box.add_child(_shape)
	if projectile != null:
		_panel.add_object(_panel.section(box, "Projectile values"), projectile, null, ["triggers"])
	_shape.setup(_panel, _files)
	_shape.open_effect.connect(_open_effects_lab)
	_shape.pick_composite.connect(func(title: String, current: String, first: String, chosen: Callable) -> void:
		if _composites.ask(title, first, chosen):
			_open_beside(_composites, current))
	_shape.set_meta(&"path", "projectiles")
	_shape.open(projectile)
	_show_tab(_tab)


## Left panel: the weapon, the projectile and the modules that the lab fires.
func _build_picks(w: WeaponDefinition, projectile: ProjectileDefinition) -> void:
	for c in _picks.get_children():
		c.free()
	_pick_button("weapon", w.display_name, _drawer, _weapon)
	_pick_button("projectile", _projectile if projectile != null else "-", _projectiles, _projectile)
	if w.id == Files.TEST_WEAPON and projectile != null and projectile.movement == "instant":
		_settings.option(_picks, "beam", BEAM_MODES, 1 if w.fire_mode == "continuous" else 0, func(i: int) -> void:
			w.fire_mode = "continuous" if i == 1 else "automatic"
			_rebuild.call_deferred())
	var slots: Array[Dictionary] = w.module_slots if w.id != Files.TEST_WEAPON else ([] as Array[Dictionary])
	var mods: VBoxContainer = _settings.section(_picks, "Modules") if not slots.is_empty() else null
	for slot: Dictionary in slots:
		var place := "%s/%s" % [Rig.HARDPOINT, slot["id"]]
		var items: Array = ["-"]
		items.append_array(_modules_for(slot["type"]))
		_settings.option(mods, slot["id"], items, maxi(items.find(_modules.get(place, "-")), 0), func(i: int) -> void:
			if i == 0:
				_modules.erase(place)
			else:
				_modules[place] = items[i]
			_rebuild.call_deferred())
	_fit_left.call_deferred()


func _pick_button(title: String, shown: String, drawer: Drawer, current: String) -> void:
	_settings.text(_picks, title.to_upper(), UITokens.TEXT_MUTED)
	var b := _settings.button(_picks, shown + "  >", func() -> void:
		if drawer.visible:
			drawer.hide()
		else:
			_open_beside(drawer, current))
	b.name = title
	b.clip_text = true


## The composite drawer is left of the right panel (its contents can make it wider than PANEL_W), the others right of the left panel.
func _open_beside(drawer: Drawer, current: String) -> void:
	for other: Drawer in _drawers():
		other.hide()
	if drawer == _composites:
		drawer.offset_right = -_frame.size.x
		drawer.offset_left = drawer.offset_right - DRAWER_W
	else:
		drawer.offset_left = _left.offset_right + UITokens.SPACE_MD
		drawer.offset_right = drawer.offset_left + DRAWER_W
	drawer.open(current)


## The effects lab in its own window; one that this lab started before opens `id` instead.
func _open_effects_lab(id: String) -> void:
	if _effects_lab > 0 and OS.is_process_running(_effects_lab):
		var file := FileAccess.open(EFFECTS_LAB_ASK, FileAccess.WRITE)
		file.store_string(id)
		return
	var args := ["--path", ProjectSettings.globalize_path("res://"), EFFECTS_LAB]
	_effects_lab = OS.create_process(OS.get_executable_path(), args if id == "" else args + ["--", "--open", id])


## Something else changed files (the effects lab, the editor): the next shot uses them.
func _files_changed() -> void:
	EffectsService.rebuild()
	_resolve()
	_files.show_conflicts(_conflicts, _panel, _files_changed)
	_rebuild()


var _pending := false

## A panel value changed. The weapon and projectile take it at once; a target setting needs new targets.
func _apply_edits(file: Resource = null) -> void:
	if file != null:
		_files.dirty[file] = true
	ContentRegistry._mounts.clear()   # a size or a default projectile can be new
	var loaded := _projectile
	_resolve()
	if loaded != _projectile and file != null and file == ContentRegistry.get_projectile(loaded):
		_load_weapon(Files.TEST_WEAPON, loaded)   # its ammo_type changed: keep it in the tabs
	if _pending:
		return
	_pending = true
	await get_tree().create_timer(0.25).timeout
	_pending = false
	EffectsService.rebuild()
	for r: Resource in _files.dirty.keys() + [ContentRegistry.get_projectile(_projectile)]:
		if r is ProjectileDefinition:
			r.emit_changed()   # ProjectileManager reads the values again
	await _rebuild(false)


func _scroll() -> ScrollContainer:
	return _panel.get_parent()


## `kind` "": everything; else the selected item of this kind and the deletes of this kind.
func _save(kind := "") -> void:
	if _files.look(true):
		_files_changed()
	if kind == "":
		_files.save()
		return
	for r: Resource in _selected(kind):
		_files.save(r, kind)


func _reset(kind := "") -> void:
	if kind == "":
		_files.reset()
	else:
		for r: Resource in _selected(kind):
			_files.reset_one(r, kind)
	_build_settings()
	_files_changed()


## The resources that Save and Reset of a tab work on.
func _selected(kind: String) -> Array:
	if kind == Files.PROJECTILE:
		return [ContentRegistry.get_projectile(_projectile)]
	return [ContentRegistry.get_weapon(_weapon)] + _modules.values().map(ContentRegistry.get_module)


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
			_left.visible = _frame.visible
			for drawer: Drawer in _drawers():
				drawer.hide()


func _physics_process(_delta: float) -> void:
	if _rig == null or not _rig.is_ready() or _scripted:
		return
	var mouse := get_viewport().get_mouse_position()
	var over_panel := _frame.visible and (_frame.get_global_rect().has_point(mouse) or _left.get_global_rect().has_point(mouse))
	_rig.trigger = not over_panel and not _drawers().any(func(d: Drawer) -> bool: return d.visible) and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE))
	_rig.auto_aim = _auto_aim
	var hit: Variant = Plane(Vector3.UP).intersects_ray(_camera.project_ray_origin(mouse), _camera.project_ray_normal(mouse))
	if hit != null:
		_rig.mouse_aim = hit


func _process(_delta: float) -> void:
	if _rig == null or not _rig.is_ready():
		return
	# The hairs sit where the barrel points, at the range of the mouse (auto aim: of the target).
	var muzzle: Vector3 = _rig.gun.get_muzzle_pos() * Vector3(1.0, 0.0, 1.0)
	var reach := muzzle.distance_to(_rig.mouse_aim) if not _rig.auto_aim else _cfg.target.distance_m
	_reticle.show_spread(_camera, muzzle, muzzle + _rig.hardpoint.get_aim_direction().normalized() * reach, _rig.gun.spread_now())
	var t := maxf(_rig.time, 0.001)
	if _rig.time > 0.0:
		_surface_dps[_rig.surface] = _rig.damage / t
	var gun := _rig.gun
	var rounds := str(gun.rounds_shown()) if gun.rounds_shown() >= 0 else "-"
	var shown := {
		"time to destroy": "%.2f s" % _rig.destroy_time if _rig.destroy_time >= 0.0 else "-",
		"hit": "%.0f %%  (%d shots)" % [_rig.hit_percent(), _rig.shots],
		"energy /s": "%.1f   %.0f / %.0f" % [_rig.energy / t, _rig.shooter.power_current, _rig.shooter.power_capacity],
		"heat /s": "%.1f   %.0f / %.0f" % [_rig.heat / t, _rig.hardpoint.heat_current, _rig.hardpoint.heat_capacity],
		"stops after": "%.2f s (%s)" % [_rig.stop_time, _rig.stop_reason] if _rig.stop_time >= 0.0 else "-",
		"rounds": rounds + ("  RELOAD" if gun.is_reloading() else ""),
		"aim": "auto, " + _rig.aim_method() if _rig.auto_aim else "mouse",
	}
	for s: String in ["shield", "hull", "rock"]:
		shown["dps " + s] = "%.1f" % _surface_dps[s] if _surface_dps.has(s) else "-"
	for key: String in shown:
		_stats[key].text = shown[key]
	_stats["rounds"].add_theme_color_override("font_color", UITokens.STATUS_WARNING if gun.is_reloading() else UITokens.TEXT_PRIMARY)
	_spread.text = "spread %.1f°" % gun.spread_now()
	_spread.position = _reticle.label_place()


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
			await _apply_edits(p)
		else:
			_reset()
			await get_tree().create_timer(0.5).timeout
		_rig.trigger = true
		for i in 100:
			await get_tree().physics_frame
		print("[WeaponLab] %s: hits %d damage %.1f (file amount %.1f)" % [pass_name, _rig.hits, _rig.damage, amount])
	await _picture(dir, "reset")
	for tab in TABS:
		_show_tab(tab)
		await _picture(dir, "tab_" + tab)
	(_boxes["settings"].get_parent().get_child(0).get_child(0) as Button).pressed.emit()   # opens the lab settings
	await _picture(dir, "settings")
	await _effect_edit(dir)
	_open_beside(_drawer, _weapon)
	await _picture(dir, "drawer")
	_drawer.hide()
	await _library(dir)
	await _trigger_edit(dir)
	await _death_pictures(dir)
	get_tree().quit()


## The projectile drawer, the test weapon, a new weapon and the delete question; Reset brings all back.
func _library(dir: String) -> void:
	_show_tab("projectiles")
	_open_beside(_projectiles, _projectile)
	await _picture(dir, "projectiles_drawer")
	_projectiles.hide()
	var lost: Array = ContentRegistry.projectiles.keys().filter(func(id: String) -> bool: return Files.takers(id).is_empty())
	_load_projectile(lost[0])
	await _picture(dir, "test_weapon")
	_load_weapon("autocannon-small")
	await get_tree().create_timer(0.5).timeout
	_show_tab("weapons")
	var manage := _boxes["weapons"].find_child("Manage", true, false) as Control
	(manage.find_child("NewId", true, false) as LineEdit).text = "zz-lab-gun"
	(manage.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "NEW")[0] as Button).pressed.emit()
	await get_tree().create_timer(0.5).timeout
	await _picture(dir, "new_weapon")
	_reset()
	await get_tree().create_timer(0.5).timeout
	_load_weapon("autocannon-small")
	await get_tree().create_timer(0.5).timeout
	manage = _boxes["weapons"].find_child("Manage", true, false) as Control
	(manage.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "DELETE")[0] as Button).pressed.emit()
	await _picture(dir, "weapon_delete")
	print("[WeaponLab] library: no weapon takes %s; zz-lab-gun %s" % [lost, ContentRegistry.get_weapon("zz-lab-gun")])


## A new trigger with an effect result in the Projectiles tab, seen in flight; Reset removes it.
func _trigger_edit(dir: String) -> void:
	_show_tab("projectiles")
	var p := ContentRegistry.get_projectile(_projectile)
	var before := p.triggers.size()
	var t := ProjectileTrigger.new()
	t.condition = "interval"
	t.value = 0.1
	var r := ProjectileResult.new()
	r.kind = "effect"
	r.effect = EffectSlot.new()
	r.effect.id = "explosion_emp_small"
	r.effect.set(&"scale", 0.4)
	t.results.append(r)
	p.triggers.push_front(t)
	_shape.build()
	await _apply_edits(p)
	_rig.trigger = true
	for i in 40:
		await get_tree().physics_frame
	await _picture(dir, "projectile_slots")
	await _scroll_to(_scroll(), 480)
	await _picture(dir, "projectile_triggers")
	_shape.pick_composite.emit("trigger 1, result 1", r.effect.id, Effects.DEFAULT, func(_id: String) -> void: pass)
	await _picture(dir, "projectile_drawer")
	_composites.hide()
	_reset()
	await get_tree().create_timer(0.6).timeout
	print("[WeaponLab] trigger reset: %d (before %d)" % [p.triggers.size(), before])


## Pictures of an effect that starts now.
func _timed(dir: String, id: String) -> void:
	var start := Time.get_ticks_msec()
	for ms in PICTURE_MS:
		await get_tree().create_timer(maxf(ms - (Time.get_ticks_msec() - start), 1.0) / 1000.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%d.png" % [id, ms]))


## Each death explosion and weapon explosion at several times, from above, without the panels. One damage type per family.
func _death_pictures(dir: String) -> void:
	_drawer.hide()
	_frame.hide()
	_left.hide()
	_reticle.modulate.a = 0.0
	_spread.hide()
	_rig.trigger = false
	var height := _camera.position
	var done: Array = []
	for type: String in ContentRegistry.get_all_ids("damage_types"):
		for size: String in ["small", "medium", "large"]:
			var id := EffectsService.death_effect(type, size)
			if id in done or id == "":
				continue
			done.append(id)
			_kill_type = type
			_kill_size = size
			_camera.position = _rig.targets[0].global_position + Vector3.UP * DEATH_VIEW_M * float(_ship_explosion(size).value(&"scale", 1.0))
			_kill_target()
			await _timed(dir, id)
			await get_tree().create_timer(_cfg.kill_hide_s - PICTURE_MS[-1] / 1000.0).timeout
	for id: String in ContentRegistry.effect_composites:
		if not id.begins_with("explosion_"):
			continue
		var place := Vector3(0.0, 0.0, -_cfg.target.distance_m * 0.5)
		_camera.position = place + Vector3.UP * EXPLOSION_VIEW_M
		EffectsService.spawn(id, place, Vector3.FORWARD)
		await _timed(dir, id)
	_camera.position = height
	print("[WeaponLab] death pictures: %s" % [done])


func _scroll_to(scroll: ScrollContainer, y: int) -> void:
	for i in 2:   # the layout first
		await get_tree().process_frame
	scroll.scroll_vertical = y


func _picture(dir: String, shot: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("weapon_lab_%s.png" % shot))


## An edit of the slot, the layer and the atom shows on the next shot; Reset brings the files back.
func _effect_edit(dir: String) -> void:
	_show_tab("projectiles")
	var controls := _panel.find_children("*", "SpinBox", true, false).size()
	var slot := ContentRegistry.get_projectile(_projectile).muzzle_flash
	var layer := ContentRegistry.get_composite(slot.id).layers[0]
	var file := layer.atom.lifetime
	slot.set(&"color", UITokens.ACCENT)
	layer.override.clear(&"lifetime")
	layer.atom.lifetime = 0.5
	_files.dirty[layer.atom] = true
	_files.dirty[ContentRegistry.get_composite(slot.id)] = true
	await _apply_edits(ContentRegistry.get_projectile(_projectile))
	print("[WeaponLab] effect edit: colour %s, lifetime %.3f, panel kept %s" % [EffectsService.layer_values(layer, slot)[&"color"],
			EffectsService.layer_values(layer, slot)[&"lifetime"], controls == _panel.find_children("*", "SpinBox", true, false).size()])
	_rig.trigger = true
	for i in 12:
		await get_tree().physics_frame
	await _picture(dir, "effect_edited")
	_reset()
	await get_tree().create_timer(0.5).timeout
	layer = ContentRegistry.get_composite(slot.id).layers[0]
	print("[WeaponLab] effect reset: atom lifetime %.3f (file %.3f), layer lifetime %.3f" % [layer.atom.lifetime, file,
			EffectsService.layer_values(layer)[&"lifetime"]])
