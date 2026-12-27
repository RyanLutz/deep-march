extends MeshInstance3D
class_name DisruptionArcs

## Electric arcs over the hull of a disrupted ship (system-tethers_and_disruption.md §10).
## Pure visual: reads the disruption state of its parent Ship, writes nothing to it.

const _SEGMENTS := 6

var _ship: Ship
var _points := PackedVector3Array()   # hull vertices in ship space
var _length := 1.0
var _wait := 0.0
var _arcs := ImmediateMesh.new()


func _ready() -> void:
	_ship = get_parent() as Ship
	mesh = _arcs
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = _ship.systems.cfg.arc_color
	material_override = mat
	var box := AABB()
	var to_ship := _ship.global_transform.affine_inverse()
	for part: MeshInstance3D in _ship.find_children("*", "MeshInstance3D", true, false):
		if part == self or part is EngineStreamer or part.mesh == null or not part.is_visible_in_tree() \
				or not part.mesh is ArrayMesh:   # skips halo and shield primitives
			continue
		var xform := to_ship * part.global_transform
		for v: Vector3 in part.mesh.get_faces():
			_points.append(xform * v)
		box = box.merge(xform * part.get_aabb())
	_length = maxf(box.size.x, box.size.z)
	var mid := box.get_center().y   # the camera looks down: arcs on the lower hull stay hidden
	var top := PackedVector3Array()
	for v in _points:
		if v.y >= mid:
			top.append(v + Vector3.UP * _length * _ship.systems.cfg.arc_width_frac)
	_points = top


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var cfg := _ship.systems.cfg
	_wait = cfg.arc_refresh_sec
	_arcs.clear_surfaces()
	var total := 0.0
	for system in SystemDisruption.SYSTEMS:
		if _ship.systems.state(system) != SystemDisruption.NORMAL:
			total += _ship.systems.level(system)
	if total <= 0.0 or _points.is_empty():
		return
	_arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ceili(cfg.arc_count_max * minf(total / 2.0, 1.0)):
		_add_arc(cfg)
	_arcs.surface_end()


## One jagged ribbon from a hull point to a near hull point, flat to the camera above.
func _add_arc(cfg: DisruptionConfig) -> void:
	var from := _points[randi() % _points.size()]
	var to := from
	for tries in 8:   # ponytail: random picks, a spatial index if ships get very dense
		var pick := _points[randi() % _points.size()]
		if pick.distance_to(from) <= _length * cfg.arc_length_frac:
			to = pick
			if pick.distance_to(from) > _length * cfg.arc_length_frac * 0.3:
				break
	var jitter := _length * cfg.arc_jitter_frac
	var last := from
	for s in range(1, _SEGMENTS + 1):
		var next := from.lerp(to, float(s) / _SEGMENTS)
		if s < _SEGMENTS:
			next += Vector3(randf_range(-jitter, jitter), randf_range(0.0, jitter), randf_range(-jitter, jitter))
		var side := (next - last).cross(Vector3.UP).normalized() * (_length * cfg.arc_width_frac * 0.5)
		for v: Vector3 in [last - side, last + side, next + side, last - side, next + side, next - side]:
			_arcs.surface_add_vertex(v)
		last = next
