extends Control
class_name SpreadReticle

## Four hairs around an aim point. Their distance from the centre shows the spread of the weapon.

const HAIR_PX := 10.0
const MIN_GAP_PX := 4.0
const WIDTH_PX := 2.0

var _at := Vector2.ZERO
var _gap := MIN_GAP_PX


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## `muzzle` and `aim` in the world, `spread` in degrees (the full width of the cone).
func show_spread(camera: Camera3D, muzzle: Vector3, aim: Vector3, spread: float) -> void:
	var line := aim - muzzle
	var half := line.cross(Vector3.UP).normalized() * line.length() * tan(deg_to_rad(spread * 0.5))
	_at = camera.unproject_position(aim)
	_gap = maxf(camera.unproject_position(aim + half).distance_to(_at), MIN_GAP_PX)
	queue_redraw()


## Place for a text next to the hairs.
func label_place() -> Vector2:
	return _at + Vector2.ONE * (_gap + HAIR_PX)


func _draw() -> void:
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(_at + dir * _gap, _at + dir * (_gap + HAIR_PX), UITokens.ACCENT, WIDTH_PX)
