extends Control
class_name ShipPips

## Client ship pips: a small dot on every ship in the shown location when the camera
## is zoomed out far enough that ship models become hard to see. Colour by relation:
## own ship, own fleet, hostile, other. Polls the "ships" group (client view only).
## Q6: a ring around the pip of each tactical-selected ship (tactical_selection_changed),
## and the tactical drag box with preview rings (tactical_drag_box_changed).
## F4: in Tactical, the planned path of each own group leader (group_path_changed).

## Camera height (m) where pips start to fade in, and where they are fully opaque.
@export var fade_start_height: float = 350.0
@export var fade_full_height: float = 900.0
@export var pip_radius: float = 3.0
@export var own_pip_radius: float = 4.0
## Selection / preview ring radius and line width (UI px).
@export var ring_radius: float = 7.0
@export var ring_width: float = 1.5
@export var drag_box_border_width: float = 1.0

var _alpha := 0.0
var _selected := {}         # ship id -> true (tactical selection)
var _preview := {}          # ship id -> true (inside the drag box)
var _drag_rect := Rect2()   # zero size = no drag
var _additive := false      # Shift-drag: the current selection stays
var _paths := {}            # leader ship (Node3D) -> Array[Vector3] remaining waypoints
var _tactical := false
var _galaxy := false        # galaxy map: its camera is far above the play plane; no pips
var _commands := {}         # command ship (Node3D) -> [label, expiry msec] (system-pilots.md §7)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameEventBus.tactical_selection_changed.connect(_on_selection_changed)
	GameEventBus.tactical_drag_box_changed.connect(_on_drag_box_changed)
	GameEventBus.group_path_changed.connect(_on_group_path_changed)
	GameEventBus.command_ship_spotted.connect(func(_v: Node, ship: Node, pilot_name: String, level: String) -> void:
		if ship is Node3D:   # sent again every think of the commander
			_commands[ship] = [UITokens.PILOT_TEXT_MARK % [pilot_name.to_upper(), level.to_upper()], Time.get_ticks_msec() + 2500])
	GameEventBus.game_mode_changed.connect(func(_o: String, n: String) -> void:
		_tactical = n == "tactical"
		_galaxy = n == "galaxy_map"
		queue_redraw())


func _on_group_path_changed(ship: Node, path: Array) -> void:
	if path.is_empty():
		_paths.erase(ship)
	elif ship is Node3D:
		_paths[ship] = path
	queue_redraw()


func _on_selection_changed(ids: Array) -> void:
	_selected.clear()
	for id: int in ids:
		_selected[id] = true
	queue_redraw()


func _on_drag_box_changed(rect: Rect2, ids: Array, additive: bool) -> void:
	_drag_rect = rect
	_additive = additive
	_preview.clear()
	for id: int in ids:
		_preview[id] = true
	queue_redraw()


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var a := 0.0
	if cam and not _galaxy:
		a = clampf(inverse_lerp(fade_start_height, fade_full_height, cam.global_position.y), 0.0, 1.0)
	if a > 0.0 or _alpha > 0.0 or (_tactical and not _paths.is_empty()) or not _commands.is_empty():
		queue_redraw()
	_alpha = a


func _draw() -> void:
	var dragging := _drag_rect.has_area()
	if dragging:
		draw_rect(_drag_rect, UITokens.TAC_ACCENT_FAINT)
		draw_rect(_drag_rect, UITokens.TAC_ACCENT_DIM, false, drag_box_border_width)
	if _tactical:
		_draw_paths()
	_draw_commands()
	if _alpha <= 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	var world := get_viewport().find_world_3d()
	if cam == null:
		return
	var own := PlayerState.get_active_ship()
	if own == null:
		return
	# The shown instance's registry (same lookup as Radar), not a scene-tree group (A-6).
	for s: Node in EntityRegistry.of(own).query(&"ship"):
		var ship := s as Node3D
		if ship == null or not ship.is_inside_tree() or ship.get_world_3d() != world:
			continue
		if cam.is_position_behind(ship.global_position):
			continue
		var col: Color
		var r := pip_radius
		if ship == PlayerState.get_active_ship():
			col = UITokens.TEXT_PRIMARY
			r = own_pip_radius
		elif ship.is_in_group("player_fleet") or ship.is_in_group("team_ally"):
			col = UITokens.TAC_ACCENT
		elif PlayerState.jam_masked(ship):
			col = UITokens.JAM_UNKNOWN
		elif ship.is_in_group("enemies"):
			col = UITokens.STATUS_DANGER
		else:
			col = UITokens.TEXT_SECONDARY
		col.a *= _alpha
		var p := cam.unproject_position(ship.global_position)
		draw_circle(p, r, col)
		# Ring: selected (kept while dragging only if Shift adds), else preview if in the box.
		var id := EntityRegistry.id_of(ship)
		var ring := Color.TRANSPARENT
		if _selected.has(id) and (not dragging or _additive or _preview.has(id)):
			ring = UITokens.TAC_ACCENT
		elif dragging and _preview.has(id):
			ring = UITokens.TAC_ACCENT_DIM
		if ring.a > 0.0:
			ring.a *= _alpha
			draw_arc(p, ring_radius, 0.0, TAU, 32, ring, ring_width, true)
	for w: Vector3 in PlayerState.jam_decoys():   # system-jamming.md §7
		if not cam.is_position_behind(w):
			var dc := UITokens.JAM_UNKNOWN
			dc.a *= _alpha
			draw_circle(cam.unproject_position(w), pip_radius, dc)


## The command ship that the own scanner marks, at any zoom.
func _draw_commands() -> void:
	var cam := get_viewport().get_camera_3d()
	for ship: Variant in _commands.keys():
		if not is_instance_valid(ship) or not (ship as Node3D).is_inside_tree() or Time.get_ticks_msec() > int(_commands[ship][1]):
			_commands.erase(ship)
			continue
		if cam == null or _galaxy or cam.is_position_behind((ship as Node3D).global_position):
			continue
		var p := cam.unproject_position((ship as Node3D).global_position)
		draw_arc(p, ring_radius * 2.0, 0.0, TAU, 32, UITokens.STATUS_WARNING, ring_width, true)
		draw_string(UITokens.get_font_data(), p + Vector2(ring_radius * 2.5, 0.0), String(_commands[ship][0]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA_SMALL, UITokens.STATUS_WARNING)


## F4: leader → remaining waypoints → destination, full opacity at any zoom.
func _draw_paths() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for ship in _paths.keys():
		if not is_instance_valid(ship) or not (ship as Node3D).is_inside_tree():
			_paths.erase(ship)
			continue
		var pts := PackedVector2Array()   # screen space
		var world: Array = [(ship as Node3D).global_position]
		world.append_array(_paths[ship])
		for w: Vector3 in world:
			if cam.is_position_behind(w):
				break
			pts.append(cam.unproject_position(w))
		if pts.size() < 2:
			continue
		draw_polyline(pts, UITokens.TAC_ACCENT_DIM, UITokens.GROUP_PATH_WIDTH, true)
		for i in range(1, pts.size() - 1):
			draw_circle(pts[i], UITokens.GROUP_PATH_DOT_RADIUS, UITokens.TAC_ACCENT)
		draw_arc(pts[pts.size() - 1], UITokens.GROUP_PATH_DEST_RADIUS, 0.0, TAU, 24,
			UITokens.TAC_ACCENT, UITokens.GROUP_PATH_WIDTH, true)
