extends MeshInstance3D
class_name EngineStreamer

## World-space ribbon behind one EngineEmpty_* marker (system-effects.md §6 Engine streamer).
## Pure visual: reads the marker's position, writes no ship state. Added by ShipFactory.

const _BALANCE = preload("res://core/resources/default_balance.tres")

## Faction engine colour, set by ShipFactory with the ship material.
var color: Color = Color(0.5, 0.75, 1.0)

static var _material: StandardMaterial3D
static var _halo_materials: Dictionary = {}   # Color -> StandardMaterial3D

var _marker: Node3D
var _ship: Ship
var _throttles := PackedFloat32Array()   # throttle when each point was added
var _points := PackedVector3Array()
var _times := PackedFloat64Array()
var _ribbon := ArrayMesh.new()
var _halo := MeshInstance3D.new()
var _perf: Node


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)   # _process can run before the free; _marker is not set
		queue_free()   # dedicated server: nothing to draw
		return
	_marker = get_parent() as Node3D
	var node := _marker.get_parent()
	while node != null and not node is Ship:
		node = node.get_parent()
	_ship = node as Ship
	_perf = PerformanceMonitor
	top_level = true
	global_transform = Transform3D.IDENTITY   # ribbon vertices are in world space
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _ribbon
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.vertex_color_use_as_albedo = true
	material_override = _material
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * _BALANCE.engine_halo_size
	_halo.mesh = quad
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.material_override = _halo_material(color)
	add_child(_halo)


static func _halo_material(c: Color) -> StandardMaterial3D:
	if not _halo_materials.has(c):
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = fade
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		var m := _material.duplicate() as StandardMaterial3D
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.vertex_color_use_as_albedo = false
		m.albedo_texture = tex
		m.albedo_color = Color(c, _BALANCE.engine_halo_alpha)
		_halo_materials[c] = m
	return _halo_materials[c]


func _process(_delta: float) -> void:
	if not _marker.is_visible_in_tree():   # non-shown instance
		if not _points.is_empty():
			_points.clear(); _times.clear(); _throttles.clear(); _ribbon.clear_surfaces()
		return
	_perf.begin("EngineStreamer.update")
	var now := Time.get_ticks_msec() * 0.001
	var head := _marker.global_position
	if not _points.is_empty() and _points[_points.size() - 1].distance_to(head) > GameCamera.JUMP_M:
		_points.clear(); _times.clear(); _throttles.clear()   # folded (AncientFold): no ribbon across the gap
	var throttle: float = _ship.throttle if _ship else 0.0
	_halo.visible = throttle > 0.0
	_halo.transparency = 1.0 - throttle
	(_marker.get_parent() as GeometryInstance3D).set_instance_shader_parameter(&"engine_throttle", throttle)
	_halo.position = head - _marker.global_basis.z * (_BALANCE.engine_halo_size * 0.25)
	if _points.is_empty() or head.distance_to(_points[-1]) >= _BALANCE.streamer_sample_distance:
		_points.append(head)
		_times.append(now)
		_throttles.append(throttle)
	var drop := 0
	while drop < _times.size() and now - _times[drop] > _BALANCE.streamer_lifetime:
		drop += 1
	drop = maxi(drop, _points.size() - _BALANCE.streamer_max_points)
	if drop > 0:
		_points = _points.slice(drop)
		_times = _times.slice(drop)
		_throttles = _throttles.slice(drop)
	_rebuild(head, throttle)
	_perf.end("EngineStreamer.update")


func _rebuild(head: Vector3, throttle: float) -> void:
	_ribbon.clear_surfaces()
	var pts := _points.duplicate()
	var levels := _throttles.duplicate()
	if pts.is_empty() or pts[-1] != head:
		pts.append(head)   # the ribbon always reaches the nozzle
		levels.append(throttle)
	var n := pts.size()
	if n < 2:
		return
	var verts := PackedVector3Array(); verts.resize(n * 2)
	var cols := PackedColorArray(); cols.resize(n * 2)
	for i in n:
		var t := float(i) / float(n - 1)   # 0 tail, 1 head
		var dir := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		var side := dir.cross(Vector3.UP).normalized() * (_BALANCE.streamer_width * 0.5 * t * levels[i])
		verts[i * 2] = pts[i] + side
		verts[i * 2 + 1] = pts[i] - side
		var c := Color(color, _BALANCE.streamer_alpha * t * levels[i])
		cols[i * 2] = c
		cols[i * 2 + 1] = c
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	_ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
