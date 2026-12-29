extends Node3D
## Ship Viewer (docs/spec/system-ship_viewer/system-ship_viewer.md): shows any ship the game can build, put
## together by ShipFactory, lit by a star over a stars sky. Developer tool, not loaded by the game.
##
## Command line (after `--`):
##   --class <id>  --faction <id>  --kit <kit:id-id-..>  --seed <n>  --sheet <count>
##   --grey  --overlays  --out <abs folder>      (--out saves top, angle, quarter (three-quarter from above) and rear pictures and quits)

const STARS_SHADER := preload("res://scenes/tools/viewer_stars.gdshader")
const LOCATIONS_CONFIG := preload("res://data/locations_config.tres")
const FACTIONS_DIR := "res://data/factions"
const GIZMO_LENGTH := 0.8
const HULL_COLOR := Color(0.3, 0.8, 1.0, 0.25)
const GREY_COLOR := Color(0.55, 0.55, 0.58)
const OVERLAYS := {
	"joins": "Join empties",
	"hardpoints": "Hardpoints",
	"engines": "Engine points",
	"hulls": "Collision hulls",
}

@export var ambient_energy: float = 0.15
@export var sheet_spacing_factor: float = 2.2
@export var default_light_yaw: float = 150.0

var class_id: String = ""
var faction: String = "sol"
var seed_value: int = 1
var grey: bool = false
var sheet_count: int = 0        # 0 = one ship
var out_dir: String = ""

var _factory: ShipFactory
var _kit_arg: String = ""
var _kit_pickers: Array[OptionButton] = []
var _overlay_on: Dictionary = {}
var _overlay_nodes: Dictionary = {}      # overlay key -> Array of nodes
var _status: Label
var _class_box: OptionButton
var _faction_box: OptionButton
var _variant_box: OptionButton
var _kit_box: VBoxContainer
var _seed_spin: SpinBox
var _env: Environment
var _ship_radius: float = 10.0
var _light_yaw: float = 150.0
var _light_elevation: float = 35.0

@onready var _camera: Camera3D = $ViewerCamera
@onready var _star: DirectionalLight3D = $Star
@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _stage: Node3D = $ShipStage
@onready var _ui: CanvasLayer = $ViewerUI


func _ready() -> void:
	_factory = ShipFactory.new()
	_factory.name = "ShipFactory"
	add_child(_factory)
	for key in OVERLAYS:
		_overlay_on[key] = false
		_overlay_nodes[key] = []
	_parse_args()
	_setup_environment()
	_setup_light()
	_build_ui()
	var ids := _class_ids()
	if class_id == "" and not ids.is_empty():
		class_id = ids[0]
	_select_class(class_id)
	if not out_dir.is_empty():
		get_window().size = Vector2i(1600, 900)
		await _save_pictures()
		get_tree().quit()


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var next: String = args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--class": class_id = next
			"--faction": faction = next
			"--kit": _kit_arg = next
			"--seed": seed_value = int(next)
			"--sheet": sheet_count = int(next)
			"--out": out_dir = next
			"--grey": grey = true
			"--overlays":
				for key in OVERLAYS:
					_overlay_on[key] = true


# ─── Light and background (spec 3a) ─────────────────────────────────────────

func _setup_environment() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = STARS_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_material
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color.WHITE
	_env.ambient_light_energy = ambient_energy
	_world_env.environment = _env


func _setup_light() -> void:
	var cfg: LocationsConfig = LOCATIONS_CONFIG
	_star.light_color = Color.WHITE        # neutral to judge paint; the panel has the game's star colours
	_star.light_energy = cfg.light_energy_scale
	_star.shadow_enabled = false
	_light_yaw = default_light_yaw
	_light_elevation = cfg.light_min_elevation_deg
	_aim_light()


func _aim_light() -> void:
	_star.basis = Basis.from_euler(Vector3(-deg_to_rad(_light_elevation), deg_to_rad(_light_yaw), 0.0))


# ─── Panel ──────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.anchor_bottom = 1.0
	panel.offset_right = 330.0
	_ui.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 310.0
	scroll.add_child(box)

	_add_label(box, "Class")
	_class_box = OptionButton.new()
	for id in _class_ids():
		_class_box.add_item(id)
	_class_box.item_selected.connect(func(i: int) -> void: _select_class(_class_box.get_item_text(i)))
	box.add_child(_class_box)

	_add_label(box, "Faction")
	_faction_box = OptionButton.new()
	var factions := _faction_ids()
	for id in factions:
		_faction_box.add_item(id)
	if factions.has(faction):
		_faction_box.select(factions.find(faction))
	_faction_box.item_selected.connect(func(i: int) -> void:
		faction = _faction_box.get_item_text(i)
		_rebuild())
	box.add_child(_faction_box)

	_add_label(box, "Named variant")
	_variant_box = OptionButton.new()
	_variant_box.item_selected.connect(func(_i: int) -> void: _pick_named())
	box.add_child(_variant_box)

	_add_label(box, "Kit parts")
	_kit_box = VBoxContainer.new()
	box.add_child(_kit_box)

	var seed_row := HBoxContainer.new()
	_seed_spin = SpinBox.new()
	_seed_spin.min_value = 0
	_seed_spin.max_value = 2147483647
	_seed_spin.value = seed_value
	_seed_spin.value_changed.connect(func(v: float) -> void: seed_value = int(v))
	seed_row.add_child(_seed_spin)
	var random_button := Button.new()
	random_button.text = "Random from seed"
	random_button.pressed.connect(_random_kit)
	seed_row.add_child(random_button)
	box.add_child(seed_row)

	var sheet_button := Button.new()
	sheet_button.text = "Sheet of 4 (seed .. seed+3)"
	sheet_button.pressed.connect(func() -> void:
		sheet_count = 4
		_rebuild())
	box.add_child(sheet_button)

	box.add_child(HSeparator.new())
	_add_check(box, "Grey (no faction colour)", grey, func(on: bool) -> void:
		grey = on
		_rebuild())
	for key in OVERLAYS:
		_add_check(box, OVERLAYS[key], _overlay_on[key], func(on: bool) -> void:
			_overlay_on[key] = on
			_apply_overlay_visibility())

	box.add_child(HSeparator.new())
	_add_label(box, "Star light")
	var star_box := OptionButton.new()
	star_box.add_item("white")
	for key in LOCATIONS_CONFIG.star_light_colors:
		star_box.add_item(String(key))
	star_box.item_selected.connect(func(i: int) -> void:
		var name := star_box.get_item_text(i)
		var cfg: LocationsConfig = LOCATIONS_CONFIG
		_star.light_color = Color.WHITE if name == "white" else \
			(cfg.star_light_colors[name] as Color).lerp(Color.WHITE, cfg.light_color_white_mix))
	box.add_child(star_box)
	_add_slider(box, "Yaw", 0.0, 360.0, _light_yaw, func(v: float) -> void:
		_light_yaw = v
		_aim_light())
	_add_slider(box, "Elevation", 0.0, 89.0, _light_elevation, func(v: float) -> void:
		_light_elevation = v
		_aim_light())
	_add_slider(box, "Energy", 0.0, 4.0, _star.light_energy, func(v: float) -> void: _star.light_energy = v)
	_add_slider(box, "Ambient", 0.0, 1.0, ambient_energy, func(v: float) -> void: _env.ambient_light_energy = v)
	_add_check(box, "Shadows", false, func(on: bool) -> void: _star.shadow_enabled = on)

	box.add_child(HSeparator.new())
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)


func _add_label(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	parent.add_child(label)


func _add_check(parent: Control, text: String, on: bool, callback: Callable) -> void:
	var check := CheckBox.new()
	check.text = text
	check.button_pressed = on
	check.toggled.connect(callback)
	parent.add_child(check)


func _add_slider(parent: Control, text: String, lo: float, hi: float, value: float, callback: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 80.0
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 0.01 * (hi - lo)
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(callback)
	row.add_child(slider)
	parent.add_child(row)


# ─── Content ────────────────────────────────────────────────────────────────

func _class_ids() -> Array:
	var ids: Array = ContentRegistry.get_all_ids("ships")
	ids.sort()
	return ids


func _faction_ids() -> Array[String]:
	var ids: Array[String] = []
	for file in ResourceLoader.list_directory(FACTIONS_DIR):
		if file.ends_with(".tres"):
			ids.append(file.get_basename())
	ids.sort()
	return ids


func _select_class(id: String) -> void:
	var def: ShipDefinition = ContentRegistry.get_ship(id)
	if def == null:
		_set_status("Unknown class '%s'." % id)
		return
	class_id = id
	_class_box.select(maxi(0, _class_ids().find(id)))
	_variant_box.clear()
	for vid in def.variants:
		_variant_box.add_item(vid)
	for child in _kit_box.get_children():
		child.queue_free()
	_kit_pickers.clear()
	for slot in def.kit.get("slots", []):
		var part_names := ", ".join((slot["parts"] as Dictionary).keys())
		var picker := OptionButton.new()
		picker.tooltip_text = part_names
		for part_id in slot["ids"]:
			picker.add_item("%s  (%s)" % [part_id, part_names])
			picker.set_item_metadata(picker.item_count - 1, part_id)
		picker.item_selected.connect(func(_i: int) -> void:
			sheet_count = 0
			_rebuild())
		_kit_box.add_child(picker)
		_kit_pickers.append(picker)
	if _kit_arg != "":
		_set_kit_from_id(_kit_arg)
	elif not def.kit.is_empty() and not def.variants.is_empty():
		_set_kit_from_id(String((def.variants[def.variants.keys()[0]] as Dictionary).get("kit_id", "")))
	_rebuild()


func _pick_named() -> void:
	var def: ShipDefinition = ContentRegistry.get_ship(class_id)
	if def != null and not def.kit.is_empty():
		var named: Dictionary = def.variants.get(_variant_box.get_item_text(_variant_box.selected), {})
		_set_kit_from_id(String(named.get("kit_id", "")))
	sheet_count = 0
	_rebuild()


func _set_kit_from_id(kit_id: String) -> void:
	if not kit_id.begins_with("kit:"):
		return
	var ids := kit_id.trim_prefix("kit:").split("-")
	for i in mini(ids.size(), _kit_pickers.size()):
		for j in _kit_pickers[i].item_count:
			if _kit_pickers[i].get_item_metadata(j) == ids[i]:
				_kit_pickers[i].select(j)


func _current_kit_id() -> String:
	var ids := PackedStringArray()
	for picker in _kit_pickers:
		ids.append(String(picker.get_item_metadata(maxi(0, picker.selected))))
	return "kit:" + "-".join(ids)


func _random_kit() -> void:
	var def: ShipDefinition = ContentRegistry.get_ship(class_id)
	if def == null or def.kit.is_empty():
		return
	sheet_count = 0
	_set_kit_from_id(def.kit_variant_id(seed_value))
	_rebuild()


# ─── Building ───────────────────────────────────────────────────────────────

func _rebuild() -> void:
	var def: ShipDefinition = ContentRegistry.get_ship(class_id)
	if def == null:
		return
	for child in _stage.get_children():
		_stage.remove_child(child)
		child.queue_free()
	for key in OVERLAYS:
		_overlay_nodes[key] = []
	var ids: Array[String] = []
	if def.kit.is_empty():
		if _variant_box.item_count > 0:
			ids.append(_variant_box.get_item_text(maxi(0, _variant_box.selected)))
	elif sheet_count > 0:
		for i in sheet_count:
			ids.append(def.kit_variant_id(seed_value + i))
	else:
		ids.append(_current_kit_id())
	var ships: Array[Node3D] = []
	_ship_radius = 1.0
	for vid in ids:
		var ship := _factory.build_visual(class_id, vid, faction, true, {}, true)
		if ship == null:
			_set_status("Cannot build %s %s." % [class_id, vid])
			continue
		ship.set_meta("variant_id", vid)
		_stage.add_child(ship)
		ships.append(ship)
		_ship_radius = maxf(_ship_radius, _radius_of(ship))
	var spacing := _ship_radius * sheet_spacing_factor
	for i in ships.size():
		var ship := ships[i]
		ship.position.x = (i - (ships.size() - 1) * 0.5) * spacing
		_decorate(ship)
		if grey:
			_make_grey(ship)
		if ships.size() > 1:
			var label := Label3D.new()
			label.text = String(ship.get_meta("variant_id"))
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.pixel_size = _ship_radius * 0.0025
			label.position = Vector3(0.0, 0.0, _ship_radius * 1.2)   # behind the tail
			ship.add_child(label)
	_apply_overlay_visibility()
	_camera.frame(Vector3.ZERO, spacing * (ships.size() - 1) * 0.5 + _ship_radius, _ship_radius)
	var summary := "%s, %s: %d ship(s), radius %.1f m." % [class_id, faction, ships.size(), _ship_radius]
	_set_status(summary + "\n" + "\n".join(ids))


func _radius_of(root: Node3D) -> float:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var part_box := mi.global_transform * mi.get_aabb()
		box = part_box if first else box.merge(part_box)
		first = false
	return maxf(1.0, box.size.length() * 0.5)


func _make_grey(ship: Node3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = GREY_COLOR
	material.roughness = 0.8
	for mi: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_in_group("viewer_overlay"):
			mi.material_override = material


# ─── Overlays (spec 4) ──────────────────────────────────────────────────────

func _decorate(ship: Node3D) -> void:
	var joins := 0
	for node: Node3D in ship.find_children("*", "Node3D", true, false):
		var n := String(node.name)
		if n.begins_with("Mount_"):
			joins += 1
			_add_gizmo(node, "joins", Color(1.0, 0.9, 0.2), true)
		elif n.begins_with("HardpointEmpty_"):
			var size := Fit.HARDPOINT_SIZES.from_name(n.get_slice("__", 0).split("_")[-1])
			var small := float(Fit.HARDPOINT_SIZES.mount_diameters.get(String(size), 0.0)) < 2.0
			_add_gizmo(node, "hardpoints", Color(0.2, 1.0, 1.0) if small else Color(1.0, 0.5, 0.1), false)
			if size == &"":
				push_warning("ShipViewer: hardpoint without size: %s" % n)
		elif n.begins_with("EngineEmpty_"):
			_add_gizmo(node, "engines", Color(1.0, 0.3, 0.9), false)
	var hulls: Array = ship.get_meta("hulls", [])
	if joins == 0 and hulls.size() > 1:
		push_warning("ShipViewer: no join empties (Mount_*) found on %s" % ship.get_meta("variant_id", ""))
	for h: Dictionary in hulls:
		var mi := MeshInstance3D.new()
		mi.mesh = (h["shape"] as Shape3D).get_debug_mesh()
		mi.transform = h["xform"]
		var material := StandardMaterial3D.new()
		material.albedo_color = HULL_COLOR
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = material
		mi.add_to_group("viewer_overlay")
		ship.add_child(mi)
		_overlay_nodes["hulls"].append(mi)


func _add_gizmo(node: Node3D, kind: String, color: Color, named: bool) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_set_color(color)
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		mesh.surface_add_vertex(-axis * GIZMO_LENGTH * 0.4)
		mesh.surface_add_vertex(axis * GIZMO_LENGTH)
	mesh.surface_add_vertex(Vector3.ZERO)               # forward (muzzle) is -Z
	mesh.surface_add_vertex(Vector3.FORWARD * GIZMO_LENGTH * 1.4)
	mesh.surface_end()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.add_to_group("viewer_overlay")
	node.add_child(mi)
	_overlay_nodes[kind].append(mi)
	if named:
		var label := Label3D.new()
		label.text = String(node.name).get_slice("__", 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.pixel_size = 0.004 * maxf(1.0, _ship_radius * 0.15)
		label.modulate = color
		label.position = Vector3(0.0, GIZMO_LENGTH * 0.5, 0.0)
		node.add_child(label)
		_overlay_nodes[kind].append(label)


func _apply_overlay_visibility() -> void:
	for key in _overlay_nodes:
		for node in _overlay_nodes[key]:
			if is_instance_valid(node):
				(node as Node3D).visible = _overlay_on[key]


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text
	print("[ShipViewer] ", text.replace("\n", " | "))


# ─── Pictures (spec 5) ──────────────────────────────────────────────────────

func _save_pictures() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	_ui.visible = false
	var tag := "%s_%s" % [class_id, "sheet" if sheet_count > 0 else "ship"]
	for view in [["top", 0.0, 89.0], ["angle", 180.0, 24.0], ["quarter", 140.0, 38.0], ["rear", 0.0, 12.0]]:
		_camera.set_view(view[1], view[2])
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, tag, view[0]])
	print("[ShipViewer] pictures saved to ", out_dir)
