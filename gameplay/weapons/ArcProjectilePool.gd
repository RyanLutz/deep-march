extends Node3D
class_name ArcProjectilePool

## Runs and draws the `arc` projectiles of one location instance (system-projectile_data.md §3a). An arc has no body:
## its curve is a function of its age (ProjectileDefinition.arc_point), and the band that is drawn is the band that hits.
## On a client it only draws.

const _EDGE_ALPHA := 0.08   # look: the rim of the band against its middle line

## One live arc.
class Arc:
	var def: ProjectileDefinition
	var start: Vector3
	var drift: Vector3        # ship velocity at launch
	var turn: Basis           # -Z = the aim
	var owner_id: int
	var depth: int
	var scale: float
	var age := 0.0
	var exclude: Array[RID] = []   # the launcher, then each body it hit

	func points(at_age: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in def.arc_segments + 1:
			out.append(start + drift * at_age + turn * def.arc_point(2.0 * i / def.arc_segments - 1.0, at_age))
		return out

var draw_only := false
var _arcs: Array[Arc] = []
var _event_bus: LocationEventBus = null
var _mesh: ImmediateMesh = null


func _ready() -> void:
	_event_bus = LocationEventBus.of(self)
	_event_bus.request_spawn_arc.connect(_on_request_spawn_arc)
	if DisplayServer.get_name() == "headless":
		return
	_mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _on_request_spawn_arc(from: Vector3, ship_velocity: Vector3, depth: int, projectile_id: String, owner_id: int,
		heading: Vector3, scale_by: float) -> void:
	var def := ContentRegistry.get_projectile(projectile_id)
	if def == null:
		return
	var a := Arc.new()
	a.def = def
	a.start = Vector3(from.x, 0.0, from.z)
	a.drift = ship_velocity
	a.turn = Basis(Vector3.UP, atan2(-heading.x, -heading.z))
	a.owner_id = owner_id
	a.depth = depth
	a.scale = scale_by
	var launcher := _event_bus.registry.get_entity(owner_id) as Ship if _event_bus.registry != null else null
	if launcher != null:
		a.exclude.append(launcher.get_rid())
	_arcs.append(a)


func _physics_process(delta: float) -> void:
	if _arcs.is_empty():
		return
	PerformanceMonitor.begin("ProjectileManager.collision_checks")
	for a in _arcs:
		var before := a.age
		a.age = minf(a.age + delta, a.def.life())
		if not draw_only:
			_hit(a, before)
	_arcs = _arcs.filter(func(a: Arc) -> bool: return a.age < a.def.life())
	PerformanceMonitor.end("ProjectileManager.collision_checks")
	if _mesh != null:
		_draw()


## Every body that the band touched since `before`, one time each.
func _hit(a: Arc, before: float) -> void:
	var pool := get_parent().get_node("ProjectileManager")
	var ahead := (a.def.arc_point(0.0, a.age) - a.def.arc_point(0.0, before)).length() + a.drift.length() * (a.age - before)
	var steps := ceili(maxf(ahead / a.def.arc_thickness_at(before), 1.0))   # the band never jumps over an object
	for i in steps:
		var at_age := lerpf(before, a.age, float(i + 1) / steps)
		for found: Array in pool.call(&"BodiesOnLine", a.points(at_age), a.def.arc_thickness_at(at_age) * 0.5, a.exclude):
			a.exclude.append(found[1])
			var out := ((found[2] as Vector3) - a.start - a.drift * at_age).normalized()
			_event_bus.projectile_impact.emit(found[2], a.def.id, a.owner_id, found[0], -out, out * a.def.launch_speed, a.scale, a.depth)


## A band of the hit thickness around each curve, with pointed ends.
func _draw() -> void:
	_mesh.clear_surfaces()
	if _arcs.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in _arcs:
		var line := a.points(a.age)
		var half := a.def.arc_thickness_at(a.age) * 0.5
		line.insert(0, line[0] + line[1].direction_to(line[0]) * half)
		line.append(line[-1] + line[-2].direction_to(line[-1]) * half)
		var color := a.def.look_color
		color.a *= 1.0 - smoothstep(a.def.arc_fade_start, 1.0, a.age / a.def.life())
		var rim := Color(color, color.a * _EDGE_ALPHA)
		for i in line.size() - 1:
			var p := line[i]
			var q := line[i + 1]
			var side_p := Vector3.ZERO if i == 0 else _side(line[i - 1], q) * half
			var side_q := Vector3.ZERO if i == line.size() - 2 else _side(p, line[i + 2]) * half
			for s: float in [1.0, -1.0]:
				for v: Array in [[p, color], [q, color], [q + side_q * s, rim], [p, color], [q + side_q * s, rim], [p + side_p * s, rim]]:
					_mesh.surface_set_color(v[1])
					_mesh.surface_add_vertex(v[0])
	_mesh.surface_end()


static func _side(from: Vector3, to: Vector3) -> Vector3:
	return from.direction_to(to).cross(Vector3.UP)
