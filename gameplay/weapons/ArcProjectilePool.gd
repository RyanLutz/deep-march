extends Node3D
class_name ArcProjectilePool

## Runs and draws the `arc` projectiles of one location instance (system-projectile_data.md §3a). An arc has no body:
## its curve is a function of its age (ProjectileDefinition.arc_point), and the band that is drawn is the band that hits.
## On a client it only draws.


## The `trail` effect of one arc: a carrier and a handle for each place along the band. The next arc uses it again.
class Trail:
	var carriers: Array[Node3D] = []
	var handles: Array[EffectsService.SustainedHandle] = []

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
	var trail: Trail = null

	## `u`: -1 to 1, from end to end.
	func point(u: float, at_age: float) -> Vector3:
		return start + drift * at_age + turn * def.arc_point(u, at_age)

	func points(at_age: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in def.arc_segments + 1:
			out.append(point(2.0 * i / def.arc_segments - 1.0, at_age))
		return out

	func carrier_u(i: int) -> float:
		return 2.0 * i / maxi(def.arc_effect_points - 1, 1) - 1.0

var draw_only := false
var _arcs: Array[Arc] = []
var _event_bus: LocationEventBus = null
var _mesh: ImmediateMesh = null
var _idle_trails: Dictionary = {}   # ProjectileDefinition -> Array of Trail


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
	if _mesh != null:
		_play_trail(a)


func _physics_process(delta: float) -> void:
	if _arcs.is_empty():
		return
	PerformanceMonitor.begin("ProjectileManager.collision_checks")
	for a in _arcs:
		var before := a.age
		a.age = minf(a.age + delta, a.def.life())
		if not draw_only:
			_hit(a, before)
	for a in _arcs:
		if a.age >= a.def.life() and a.trail != null:
			for h in a.trail.handles:
				h.stop()
			_idle_trails.get_or_add(a.def, []).append(a.trail)
	_arcs = _arcs.filter(func(a: Arc) -> bool: return a.age < a.def.life())
	PerformanceMonitor.end("ProjectileManager.collision_checks")
	if _mesh != null:
		_draw()
		for a in _arcs:
			for i in a.trail.carriers.size() if a.trail != null else 0:
				a.trail.carriers[i].position = a.point(a.carrier_u(i), a.age)


## The `trail` effect along the band (system-effects.md §6, Arc trail). Sizes are shares of the band thickness.
func _play_trail(a: Arc) -> void:
	if a.def.trail == null or a.def.trail.id == "":
		return
	var idle: Array = _idle_trails.get(a.def, [])
	var used: Trail = idle.pop_back()
	a.trail = used if used != null else Trail.new()
	var slot: EffectSlot = null
	for i in a.def.arc_effect_points:
		if used == null:
			var carrier := Node3D.new()
			add_child(carrier)
			a.trail.carriers.append(carrier)
		var out := Basis(Vector3.UP, a.carrier_u(i) * deg_to_rad(a.def.arc_degrees) * 0.5)
		a.trail.carriers[i].transform = Transform3D(a.turn * out, a.point(a.carrier_u(i), a.age))
		if used != null:
			a.trail.handles[i].play()
			continue
		if slot == null:
			slot = a.def.trail.duplicate()
			slot.set(&"scale", float(slot.value(&"scale", 1.0)) * a.def.arc_thickness_end)
		a.trail.handles.append(EffectsService.spawn_attached(slot.id, a.trail.carriers[i], slot))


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
	var looks := {}   # ProjectileDefinition -> EffectsService.body_look
	for a in _arcs:
		if not looks.has(a.def):
			looks[a.def] = EffectsService.body_look(a.def.body)
		if looks[a.def].is_empty():
			continue
		var line := a.points(a.age)
		var half := a.def.arc_thickness_at(a.age) * 0.5
		line.insert(0, line[0] + line[1].direction_to(line[0]) * half)
		line.append(line[-1] + line[-2].direction_to(line[-1]) * half)
		var left := 1.0 - smoothstep(a.def.arc_fade_start, 1.0, a.age / a.def.life())
		var color: Color = looks[a.def][&"core_color"]
		var rim: Color = looks[a.def][&"rim_color"]
		color.a *= left
		rim.a *= left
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
