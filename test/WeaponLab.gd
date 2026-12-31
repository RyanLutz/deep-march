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
const Player := preload("res://test/WeaponLabPlayer.gd")
const Effects := preload("res://test/WeaponLabEffects.gd")
const Projectile := preload("res://test/WeaponLabProjectile.gd")
const SPACE_ENVIRONMENT := "res://data/space_environment.tres"   # of Main.tscn: the same glow as the game
const CONFIG_PATH := "res://data/weapon_lab.tres"
const PANEL_W := 340.0
const DRAWER_W := 320.0
const LEFT_W := 236.0
const LEFT_FIELD_W := 92.0
const _BALANCE = preload("res://core/resources/default_balance.tres")
const PICTURE_MS: Array[int] = [60, 300, 700, 1500, 2800]
const EXPLOSION_VIEW_M := 80.0
const DEATH_VIEW_M := 45.0   # --shots: camera height over a death explosion, per 1.0 of scale
const TABS: Array[String] = ["weapons", "projectiles", "effects"]
const DEFAULT_OUT := "res://build/weapon_lab.csv"
const COLUMNS: Array[String] = ["weapon", "projectile", "modules", "supply", "target", "surface", "size_m", "movement",
		"speed_mps", "distance_m", "count", "target_hp", "aim", "fire_s", "shots", "hit_pct", "dps", "time_to_destroy_s",
		"energy_per_s", "heat_per_s", "time_to_stop_s", "stop_reason"]

var _cfg: WeaponLabConfig
var _weapon := "autocannon-small"
var _projectile := ""           # loaded in the weapon
var _editing := ""              # projectile in the tabs when the loaded weapon does not take it, else ""
var _modules: Dictionary = {}   # "<hardpoint>/<slot>" -> module id
var _rig: Rig
var _camera: Camera3D
var _stats: Dictionary = {}     # row name -> value label
var _spread: Label
var _left: PanelContainer
var _settings: Panel_
var _panel: Panel_
var _effects: Effects
var _shape: Projectile          # slots and triggers, in the Projectiles tab
var _boxes: Dictionary = {}     # tab -> its contents
var _heads: Dictionary = {}     # tab -> its button
var _frame: PanelContainer
var _drawer: Drawer
var _composites: CompositeDrawer
var _projectiles: ProjectileDrawer
var _files := Files.new()
var _player := Player.new()
var _reticle: SpreadReticle
var _tab := "weapons"
var _dirty: Dictionary = {}     # file resource with an edit since the last Save or Reset -> true
var _auto_aim := false
var _scripted := false          # --shots: no mouse
var _slot_shown := 0            # selected row of the Effects tab, kept when the panel is built again
var _effects_of: ProjectileDefinition = null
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
	var row := HBoxContainer.new()
	column.add_child(row)
	_panel.button(row, "SAVE", _save)
	_panel.button(row, "RESET", _reset)
	var tabs := HBoxContainer.new()
	column.add_child(tabs)
	for tab in TABS:
		_heads[tab] = _panel.button(tabs, tab.to_upper(), _show_tab.bind(tab))
		_heads[tab].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_scrolled(_panel))
	_panel.edited.connect(_apply_edits)
	_panel.shape_changed.connect(func() -> void: _refresh_panel.call_deferred())
	_drawer = Drawer.new()
	_drawer.picked.connect(_load_weapon)
	_projectiles = ProjectileDrawer.new()
	_projectiles.picked.connect(_load_projectile)
	_composites = CompositeDrawer.new()
	for drawer: Drawer in _drawers():
		drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		drawer.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		layer.add_child(drawer)
	_player.where = _play_place
	add_child(_player)


func _drawers() -> Array:
	return [_drawer, _projectiles, _composites]


func _load_weapon(id: String, projectile := "") -> void:
	_weapon = id
	_modules = {}
	_projectile = projectile
	_editing = ""
	_rebuild.call_deferred()


## Edit this projectile, in a weapon that takes it when there is one (system-weapon_lab.md §13).
func _load_projectile(id: String) -> void:
	var takers := Files.takers(id)
	_editing = ""
	if _fitted().accepts(id):
		_projectile = id
		_rebuild.call_deferred()
	elif not takers.is_empty():
		_load_weapon(takers[0], id)
	else:
		_editing = id
		_refresh_panel.call_deferred()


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
	_projectile = _fitted().projectile_for(_projectile)
	if _editing == _projectile or not ContentRegistry.projectiles.has(_editing):
		_editing = ""


## New, Duplicate and Delete below the list of a drawer.
func _manage(drawer: Drawer, kind: String, id: String) -> void:
	for c in drawer.footer.get_children():
		c.free()
	if not Files.registry(kind).has(id):
		return
	var manage := Manage.new()
	drawer.footer.add_child(manage)
	manage.setup(_panel, _files, kind, id)
	manage.changed.connect(func(changed_id: String, made: Resource) -> void:
		drawer.hide()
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
	if tab != _tab and tab != "weapons":   # the other tab can have changed the same slots
		(_effects if tab == "effects" else _shape).build()
	_tab = tab
	for t in TABS:
		_boxes[t].visible = t == tab
		UITokens.style_button(_heads[t], t == tab)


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
	_slot_shown = _effects._selected if _effects != null else 0
	for c in _panel.get_children():
		c.free()
	for tab in TABS:
		_boxes[tab] = VBoxContainer.new() if tab != "effects" else Effects.new()
		_boxes[tab].add_theme_constant_override("separation", UITokens.SPACE_SM)
		_boxes[tab].set_meta(&"path", tab)
		_panel.add_child(_boxes[tab])
	var w := ContentRegistry.get_weapon(_weapon)
	var box: VBoxContainer = _boxes["weapons"]
	_panel.button(box, "%s  >" % w.display_name.to_upper(), func() -> void:
		if _drawer.visible:
			_drawer.hide()
		else:
			_open_drawer())
	var errors := Files.weapon_errors(w)
	if not errors.is_empty():
		_panel.warning(box, "This weapon cannot fire: %s." % ", ".join(errors))
	if w.test_data:
		var lacks := Files.weapon_lacks(w)
		_panel.warning(box, "Test data: no ship gets it from a loadout table until test_data is off."
				+ (" It lacks: %s." % ", ".join(lacks) if not lacks.is_empty() else ""))
	var mods: VBoxContainer = _panel.section(box, "Modules") if not w.module_slots.is_empty() else null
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
	_panel.add_object(_panel.section(box, "Weapon values"), w)
	for id: String in _modules.values():
		_panel.add_object(_panel.section(box, id, false), ContentRegistry.get_module(id))
	box = _boxes["projectiles"]
	_panel.button(box, "ALL PROJECTILES  >", func() -> void:
		if _projectiles.visible:
			_projectiles.hide()
		else:
			_open_projectiles())
	var choices := _fitted().projectile_choices()
	_panel.option(box, "projectile", choices, choices.find(_projectile), func(i: int) -> void:
		_projectile = choices[i]
		_editing = ""
		_rebuild.call_deferred()).custom_minimum_size.x = Effects.SLOT_FIELD_W
	var projectile := ContentRegistry.get_projectile(_shown_projectile())
	_projectile_notes(box)
	_shape = Projectile.new()
	box.add_child(_shape)
	if projectile != null:
		_panel.add_object(_panel.section(box, "Projectile values"), projectile, null, ["triggers"])
	var fresh: Effects = _boxes["effects"]
	for view: Effects in [_shape, fresh]:
		view.setup(_panel, _files, _player)
		view.pick_composite.connect(func(title: String, current: String, first: String, chosen: Callable) -> void:
			if _composites.ask(title, first, chosen):
				_open_beside(_composites, current))
	_shape.set_meta(&"path", "projectiles")
	_shape.open(projectile, 0)
	fresh.open(projectile, _slot_shown if projectile == _effects_of else 0)
	_effects = fresh
	_effects_of = projectile
	_show_tab(_tab)


## Id of the projectile that the tabs edit.
func _shown_projectile() -> String:
	return _editing if _editing != "" else _projectile


## Who uses the projectile, and why the lab fires another one.
func _projectile_notes(box: VBoxContainer) -> void:
	var id := _shown_projectile()
	if _editing != "":
		var takers := Files.takers(id)
		_panel.button(box, "<  BACK TO " + _projectile, func() -> void:
			_editing = ""
			_refresh_panel(), true).clip_text = true
		_panel.warning(box, "%s takes this projectile: %s. The lab fires %s." % ["No weapon" if takers.is_empty() else "Another weapon", id, _projectile])
		if not takers.is_empty():
			_panel.button(box, "LOAD A WEAPON FOR IT", _load_projectile.bind(id), true)
	var users := PackedStringArray(Array(_files.users(id, Files.PROJECTILE)).filter(func(u: String) -> bool: return not u.begins_with("test/")))
	if not users.is_empty():
		_panel.warning(box, "Used by %d: %s" % [users.size(), Effects._names(users)])


func _open_projectiles() -> void:
	_manage(_projectiles, Files.PROJECTILE, _shown_projectile())
	_open_beside(_projectiles, _shown_projectile())


## Left of the panel: its contents can make the panel wider than PANEL_W.
func _open_drawer() -> void:
	_manage(_drawer, Files.WEAPON, _weapon)
	_open_beside(_drawer, _weapon)


func _open_beside(drawer: Drawer, current: String) -> void:
	for other: Drawer in _drawers():
		other.hide()
	drawer.offset_right = -_frame.size.x
	drawer.offset_left = drawer.offset_right - DRAWER_W
	drawer.open(current)


## [place, forward direction] to play a composite. "target": on the side that faces the ship, as a hit.
func _play_place(place: String) -> Array:
	var target: RigidBody3D = _rig.targets[0] if _rig != null and not _rig.targets.is_empty() else null
	if place == "target" and target != null:
		var out := (target.global_position * Vector3(-1.0, 0.0, -1.0)).normalized()
		return [target.global_position + out * _cfg.target.size_m, out]
	return [Vector3(0.0, 0.0, -_cfg.target.distance_m * 0.5), Vector3.FORWARD]


var _pending := false

## A panel value changed. The weapon and projectile take it at once; a target setting needs new targets.
func _apply_edits(file: Resource = null) -> void:
	if file != null:
		_dirty[file] = true
	ContentRegistry._mounts.clear()   # a size or a default projectile can be new
	var loaded := _projectile
	_resolve()
	if loaded != _projectile and file != null and file == ContentRegistry.get_projectile(loaded):
		_editing = loaded   # its ammo_type changed: keep it in the tabs
		_refresh_panel.call_deferred()
	if _pending:
		return
	_pending = true
	await get_tree().create_timer(0.25).timeout
	_pending = false
	EffectsService.rebuild()
	_player.refresh()
	for r: Resource in _dirty.keys() + [ContentRegistry.get_projectile(_projectile)]:
		if r is ProjectileDefinition:
			r.emit_changed()   # ProjectileManager reads the values again
	await _rebuild(false)


func _scroll() -> ScrollContainer:
	return _panel.get_parent()


func _save() -> void:
	_files.save()
	for r: Resource in _dirty:
		if Files.is_gone(r):
			continue   # deleted
		print("[WeaponLab] save %s: %s" % [r.resource_path, error_string(ResourceSaver.save(r, r.resource_path))])
	_dirty.clear()


## Values from disk, into the objects that the game code holds. References to other files stay the shared objects.
func _reset() -> void:
	_player.stop()
	for r: Resource in _files.reset():
		_dirty.erase(r)
	for r: Resource in _dirty:
		if not ResourceLoader.exists(r.resource_path):
			continue   # a composite that was new and deleted again
		var fresh := ResourceLoader.load(r.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		for p: Dictionary in fresh.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE:
				r.set(p.name, fresh.get(p.name))
		r.emit_changed()
	_dirty.clear()
	EffectsService.rebuild()
	_build_settings()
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
	_effects.select(_effects.slots().find_custom(func(s: Dictionary) -> bool: return s.title == "impact: hull"))
	_boxes["settings"].get_parent().get_child(0).pressed.emit()   # opens the lab settings
	await _picture(dir, "effects_impact")
	var scroll: ScrollContainer = _panel.get_parent()
	await _scroll_to(scroll, 440)
	await _picture(dir, "effects_layer")
	for title: String in ["Tuning", "more values"]:   # the second is in the first
		for head: Button in _effects.find_children("*", "Button", true, false):
			if head.text == title:
				head.pressed.emit()
	await _scroll_to(scroll, 720)
	await _picture(dir, "effects_more_values")
	scroll.scroll_vertical = 0
	await _effect_edit(dir)
	_open_drawer()
	await _picture(dir, "drawer")
	_drawer.hide()
	await _library(dir)
	await _trigger_edit(dir)
	await _composite_edit(dir)
	await _death_pictures(dir)
	get_tree().quit()


## The projectile drawer, a projectile that no weapon takes, a new weapon and the delete question; Reset brings all back.
func _library(dir: String) -> void:
	_show_tab("projectiles")
	_open_projectiles()
	await _picture(dir, "all_projectiles")
	_projectiles.hide()
	var lost: Array = ContentRegistry.projectiles.keys().filter(func(id: String) -> bool: return Files.takers(id).is_empty())
	_load_projectile(lost[0])
	await _picture(dir, "projectile_no_weapon")
	_editing = ""
	_show_tab("weapons")
	_open_drawer()
	(_drawer.find_child("NewId", true, false) as LineEdit).text = "zz-lab-gun"
	(_drawer.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "NEW")[0] as Button).pressed.emit()
	await get_tree().create_timer(0.5).timeout
	await _picture(dir, "new_weapon")
	_reset()
	await get_tree().create_timer(0.5).timeout
	_load_weapon("autocannon-small")
	await get_tree().create_timer(0.5).timeout
	_open_drawer()
	(_drawer.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "DELETE")[0] as Button).pressed.emit()
	await _picture(dir, "weapon_delete")
	_drawer.hide()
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


## The composite view: picker, layers, new composite, play, delete question; Reset brings all back.
func _composite_edit(dir: String) -> void:
	_show_tab("effects")
	_effects.pick_composite.emit("", "", "", _effects.open_composite)
	await _picture(dir, "composite_drawer")
	_composites.picked.emit("explosion_medium")
	_composites.hide()
	_player.place = "target"
	_player.loop = true
	await _picture(dir, "composite_tab")
	var effect := ContentRegistry.get_composite("explosion_medium")
	var before := effect.layers.size()
	for caption: String in ["ADD LAYER", "COPY", "DOWN", "REMOVE"]:
		(_effects.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == caption)[0] as Button).pressed.emit()
		for i in 3:
			await get_tree().process_frame
		print("[WeaponLab] %s: layers %s" % [caption, effect.layers.map(func(l: CompositeLayerResource) -> String: return l.atom.atom_id)])
	(_effects.find_child("NewId", true, false) as LineEdit).text = "zz_lab"
	for caption: String in ["DUPLICATE", "DELETE"]:
		(_effects.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == caption)[0] as Button).pressed.emit()
		for i in 3:
			await get_tree().process_frame
		print("[WeaponLab] %s: open %s, layers %d" % [caption, _player.composite, ContentRegistry.get_composite(_player.composite).layers.size()])
	_effects.open_composite("explosion_small")
	for title: String in ["New, duplicate, delete", "DELETE"]:
		(_effects.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == title)[0] as Button).pressed.emit()
		for i in 3:
			await get_tree().process_frame
	await _picture(dir, "composite_delete")
	await get_tree().create_timer(0.6).timeout
	_reset()
	await get_tree().create_timer(0.6).timeout
	print("[WeaponLab] composite reset: %d layers (before %d), zz_lab %s" % [ContentRegistry.get_composite("explosion_medium").layers.size(),
			before, ContentRegistry.get_composite("zz_lab")])
	_effects.open_composite("")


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
	_player.place = "point"
	for id: String in ContentRegistry.effect_composites:
		if not id.begins_with("explosion_"):
			continue
		_player.composite = id
		_camera.position = _play_place("point")[0] + Vector3.UP * EXPLOSION_VIEW_M
		_player.play()
		await _timed(dir, id)
	_player.composite = ""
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
	_effects.select(0)
	var controls := _panel.find_children("*", "SpinBox", true, false).size()
	var slot := ContentRegistry.get_projectile(_projectile).muzzle_flash
	var layer := ContentRegistry.get_composite(slot.id).layers[0]
	var file := layer.atom.lifetime
	slot.set(&"color", UITokens.ACCENT)
	layer.override.clear(&"lifetime")
	layer.atom.lifetime = 0.5
	_dirty[layer.atom] = true
	_dirty[ContentRegistry.get_composite(slot.id)] = true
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
