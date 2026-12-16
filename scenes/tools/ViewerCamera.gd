extends Camera3D
## Orbit camera of the Ship Viewer. Right mouse orbits, the wheel zooms, middle mouse pans.

@export var orbit_distance: float = 30.0
@export var orbit_yaw: float = 145.0     # 0 = behind the ship (+Z), 180 = in front of the nose
@export var orbit_pitch: float = 25.0
@export var min_distance: float = 2.0
@export var max_distance: float = 800.0
@export var orbit_speed: float = 0.4
@export var zoom_step: float = 0.1       # share of the distance per wheel click

var target: Vector3 = Vector3.ZERO
var _is_orbiting: bool = false
var _is_panning: bool = false


func _ready() -> void:
	_update_camera()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				_is_orbiting = event.pressed
			MOUSE_BUTTON_MIDDLE:
				_is_panning = event.pressed
			MOUSE_BUTTON_WHEEL_UP:
				orbit_distance = maxf(min_distance, orbit_distance * (1.0 - zoom_step))
				_update_camera()
			MOUSE_BUTTON_WHEEL_DOWN:
				orbit_distance = minf(max_distance, orbit_distance * (1.0 + zoom_step))
				_update_camera()
	if event is InputEventMouseMotion:
		if _is_orbiting:
			orbit_yaw -= event.relative.x * orbit_speed
			orbit_pitch = clampf(orbit_pitch + event.relative.y * orbit_speed, -89.0, 89.0)
			_update_camera()
		elif _is_panning:
			var k := orbit_distance * 0.0015
			target += (-global_transform.basis.x * event.relative.x + global_transform.basis.y * event.relative.y) * k
			_update_camera()


func _update_camera() -> void:
	var yaw := deg_to_rad(orbit_yaw)
	var pitch := deg_to_rad(orbit_pitch)
	position = target + Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) * orbit_distance
	look_at(target, Vector3.UP)


## Look at `centre` from far enough to see a box of half width `half_width` and half height `half_height`.
func frame(centre: Vector3, half_width: float, half_height: float) -> void:
	target = centre
	var tan_half := tan(deg_to_rad(fov) * 0.5)
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(1.0, size.y)
	orbit_distance = clampf(maxf(half_width / (tan_half * aspect), half_height / tan_half) * 1.2, min_distance, max_distance)
	_update_camera()


func set_view(yaw: float, pitch: float) -> void:
	orbit_yaw = yaw
	orbit_pitch = clampf(pitch, -89.0, 89.0)
	_update_camera()
