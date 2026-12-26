extends Control
class_name OreHover

## Ore type, grade and units of the scan-marked asteroid under the mouse, in Pilot and Tactical mode
## (system-mining.md §4.6). Client UI on the HUD layer; PilotHUD adds it. Reads the shown bodies only.

var _text: String = ""
var _at := Vector2.ZERO
var _map_open: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	GameEventBus.system_map_toggled.connect(func(open: bool) -> void: _map_open = open)
	GameEventBus.galactic_map_toggled.connect(func(open: bool) -> void: _map_open = open)


func _physics_process(_delta: float) -> void:
	hover(get_viewport().get_mouse_position())


## Shows the text of the marked body at screen position `at`.
func hover(at: Vector2) -> void:
	_at = at
	var body := body_at(at)
	var text := body.ore_text() if body != null else ""
	if text != "" or _text != "":
		queue_redraw()   # it follows the mouse
	_text = text


## The marked body under a screen position, or null.
func body_at(at: Vector2) -> SiteBody:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _map_open or PlayerState.docked_at != "" or PlayerState.ore_scans.is_empty():
		return null
	var from := cam.project_ray_origin(at)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(at) * cam.far))
	var body := hit.get("collider") as SiteBody
	return body if body != null and body.is_scanned(PlayerState.ore_scans) else null


func _draw() -> void:
	if _text != "":
		draw_string(UITokens.get_font_data(), get_global_transform_with_canvas().affine_inverse() * _at + Vector2(UITokens.SPACE_LG, -UITokens.SPACE_SM),
				_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA_SMALL, UITokens.TEXT_PRIMARY)
