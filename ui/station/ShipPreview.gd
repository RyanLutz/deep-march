extends SubViewportContainer
class_name ShipPreview

## Top-down picture of a ship built from its fitted parts (system-loadout.md §9). Client UI only.
## Hover tints a part and labels it; each hardpoint has a marker that can be clicked.

signal part_hovered(position: String)   # "" = none
signal part_clicked(position: String)
signal hardpoint_clicked(hp_id: String)

const CAMERA_HEIGHT := 100.0
const MARGIN := 1.25

var interactive: bool = true
var selected_hardpoint := ""   # its weapon list is open
var _view: SubViewport
var _camera: Camera3D
var _ship: Node3D
var _factory: ShipFactory
var _meshes: Dictionary = {}   # position -> Array[MeshInstance3D]
var _material: StandardMaterial3D
var _mounts: Dictionary = {}   # hardpoint id -> Node3D
var _hover_hp := ""
var _highlight: String = ""
var _overlay: Control


func _ready() -> void:
	stretch = true
	_factory = ShipFactory.new()
	add_child(_factory)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	add_child(_view)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.UP * CAMERA_HEIGHT)
	_view.add_child(_camera)
	for yaw in [-0.7, 2.4]:
		var light := DirectionalLight3D.new()
		light.basis = Basis.from_euler(Vector3(-0.9, yaw, 0.0))
		_view.add_child(light)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = UITokens.PREVIEW_TINT
	_overlay = Control.new()   # leader line and label, over the viewport picture
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_label)
	_overlay.draw.connect(_draw_mounts)
	add_child(_overlay)
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	mouse_exited.connect(func() -> void:
		_hover("")
		highlight_hardpoint(""))
	set_process(interactive)


func _process(_delta: float) -> void:
	_overlay.queue_redraw()   # the markers follow the layout of the container


func highlight_hardpoint(hp_id: String) -> void:
	_hover_hp = hp_id


func show_ship(class_id: String, variant_id: String, faction: String, loadout: Dictionary) -> void:
	if _ship != null:
		_view.remove_child(_ship)
		_ship.queue_free()
	_meshes.clear()
	_mounts.clear()
	_highlight = ""
	_hover_hp = ""
	var def := ContentRegistry.get_ship(class_id)
	_ship = _factory.build_visual(class_id, variant_id, faction, false, loadout)
	if _ship == null or def == null:
		return
	_view.add_child(_ship)
	var box := AABB()
	for node: Node in _ship.find_children("*", "MeshInstance3D", true, false):   # all meshes: older ships have no kit
		var mesh := node as MeshInstance3D
		var bounds: AABB = mesh.global_transform * mesh.get_aabb()
		box = bounds if box.size == Vector3.ZERO else box.merge(bounds)
	var parts := Fit.parts(def, loadout)
	for position: String in parts:
		var list: Array[MeshInstance3D] = []
		for node_name: String in parts[position].values():
			var part := _ship.find_child(node_name, true, false)
			if part == null:
				continue
			for mesh: Node in [part] + part.find_children("*", "MeshInstance3D", true, false):
				if mesh is MeshInstance3D:
					list.append(mesh)
		_meshes[position] = list
	var mounts := Fit.hardpoints(def, loadout)
	for node: Node in _ship.find_children("HardpointEmpty_*", "Node3D", true, false):
		var hp_id: String = _factory._parse_hardpoint_name(node.name)["id"]
		if mounts.has(hp_id):
			_mounts[hp_id] = node
	if box.size != Vector3.ZERO:
		var centre := box.get_center()
		_camera.transform.origin = Vector3(centre.x, CAMERA_HEIGHT, centre.z)
		_camera.size = maxf(box.size.x, box.size.z) * MARGIN
	_overlay.queue_redraw()


## Tint and label on one part (from the parts list or the mouse).
func highlight(position: String) -> void:
	if position == _highlight:
		return
	for p: String in _meshes:
		for mesh: MeshInstance3D in _meshes[p]:
			mesh.material_overlay = _material if interactive and p == position else null
	_highlight = position
	_overlay.queue_redraw()


## Smallest part under the point, so a small part on the hull can be picked.
func _part_at(at: Vector2) -> String:
	var best := ""
	var area := INF
	for position: String in _meshes:
		for mesh: MeshInstance3D in _meshes[position]:
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			var r := Rect2(_camera.unproject_position(box.position), Vector2.ZERO).expand(_camera.unproject_position(box.end))
			if r.has_point(at) and r.get_area() < area:
				area = r.get_area()
				best = position
	return best


func _mount_at(at: Vector2) -> String:
	var best := ""
	var near := UITokens.PREVIEW_MARKER_HIT_PX
	for hp_id: String in _mounts:
		var d := _camera.unproject_position((_mounts[hp_id] as Node3D).global_position).distance_to(at)
		if d <= near:
			near = d
			best = hp_id
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		highlight_hardpoint(_mount_at(event.position))
		_hover("" if _hover_hp != "" else _part_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hp_id := _mount_at(event.position)
		var p := _part_at(event.position)
		if hp_id != "":
			hardpoint_clicked.emit(hp_id)
		elif p != "":
			part_clicked.emit(p)


## Dim marker on each hardpoint; bright with its name when hovered or selected.
func _draw_mounts() -> void:
	if not interactive:
		return
	var font := _overlay.get_theme_default_font()
	for hp_id: String in _mounts:
		var mount := _mounts[hp_id] as Node3D
		var at := _camera.unproject_position(mount.global_position)
		var aim := (_camera.unproject_position(mount.global_position - mount.global_basis.z) - at).normalized()
		var on := hp_id == _hover_hp or hp_id == selected_hardpoint
		_overlay.draw_arc(at, UITokens.PREVIEW_MARKER_PX, 0.0, TAU, 24,
				UITokens.PREVIEW_MARKER if on else UITokens.PREVIEW_MARKER_DIM, UITokens.PREVIEW_MARKER_LINE_PX, true)
		var from := UITokens.PREVIEW_MARKER_PX * (1.8 if on else 1.0)   # outside the ring
		_overlay.draw_line(at + aim * from, at + aim * (from + UITokens.PREVIEW_AIM_PX),
				UITokens.PREVIEW_MARKER if on else UITokens.PREVIEW_MARKER_DIM, UITokens.PREVIEW_MARKER_LINE_PX, true)
		if not on:
			continue
		_overlay.draw_circle(at, UITokens.PREVIEW_MARKER_PX * 0.5, UITokens.PREVIEW_MARKER)
		_overlay.draw_arc(at, UITokens.PREVIEW_MARKER_PX * 1.8, 0.0, TAU, 32, UITokens.PREVIEW_MARKER, UITokens.PREVIEW_MARKER_LINE_PX, true)
		_overlay.draw_string(font, at + Vector2(UITokens.PREVIEW_MARKER_PX * 2.2, UITokens.SPACE_XS),
				hp_id.replace("_", " ").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA_SMALL, UITokens.TEXT_PRIMARY)


func _hover(position: String) -> void:
	if position != _highlight:
		highlight(position)
		part_hovered.emit(position)


func _draw_label() -> void:
	if _highlight == "" or not interactive:
		return
	var meshes: Array = _meshes.get(_highlight, [])
	if meshes.is_empty():
		return
	var mesh: MeshInstance3D = meshes[0]   # one side of a pair: the middle of both is the hull
	var from := _camera.unproject_position((mesh.global_transform * mesh.get_aabb()).get_center())
	var to := Vector2(UITokens.SPACE_MD, UITokens.SPACE_MD + UITokens.SIZE_DATA)
	var font := _overlay.get_theme_default_font()
	var text := _highlight.replace("_l", "").to_upper()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA).x
	_overlay.draw_string(font, to, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA, UITokens.TEXT_PRIMARY)
	_overlay.draw_line(to + Vector2(width + UITokens.SPACE_SM, -UITokens.SPACE_XS), from, UITokens.ACCENT, 1.0, true)
