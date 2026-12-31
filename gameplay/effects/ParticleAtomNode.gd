class_name ParticleAtomNode
extends GPUParticles3D

## Runtime node of a ParticleAtomResource. Atom interface: system-effects.md §3. `finished` is the signal of the engine
## node; it can come late, so EffectPool also asks is_alive().
##
## Materials and textures are built once and edited in place per spawn: new ones per spawn left the GPU
## uniform set null ("uniform_set is null" spam, audit_findings.md N-18).

## Attractors and colliders act only on particles that are on this render layer too.
const FORCE_LAYER := 1 << 19
## Emitters whose particles collide now (ParticleColliders).
const COLLIDING := &"colliding_particles"
const _CURVE_POINTS := 12
const _BUILT_IN := preload("res://content/effects/materials/additive_square.tres")

## How far a particle gets from the emitter (m).
var reach: float = 0.0
var _values: Dictionary = {}   # applied now
var _materials: Dictionary[Material, Material] = {}   # material of the data -> copy of this node, which holds its colour
var _face_camera: bool = true
var _age: float = 0.0
var _end: float = INF          # age at which the last particle is gone
var _active: bool = false
var _size_curve: CurveTexture = null
var _ramp: GradientTexture1D = null
var _attractor: GPUParticlesAttractorSphere3D = null


func setup(res: ParticleAtomResource) -> void:
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	process_material = ParticleProcessMaterial.new()
	_face_camera = res.face_camera
	draw_pass_1 = QuadMesh.new()
	var values := res.values()
	values[&"scale"] = 1.0
	_apply(1.0, values)
	set_process(false)


func play(at: Vector3, towards: Vector3, overrides: Dictionary) -> void:
	global_transform = EffectsUtils.facing(at, towards)
	if overrides != _values:
		_apply(maxf(0.01, overrides[&"scale"]), overrides)
	_age = 0.0
	_end = INF if is_sustained() else lifetime * (2.0 - explosiveness)   # the last particle starts late when they are spread
	_active = true
	emitting = true
	if overrides[&"collides"]:
		add_to_group(COLLIDING)
	restart()
	set_process(true)


## Share (0..1) of the particles that a sustained atom emits.
func set_rate(share: float) -> void:
	amount_ratio = share
	emitting = _active and share > 0.02


## The effect scale multiplies each length here, not the node: local particles, attractors and colliders then
## all work in metres.
func _apply(by: float, v: Dictionary) -> void:
	_values = v
	one_shot = not v[&"sustained"]
	explosiveness = 0.0 if v[&"sustained"] else clampf(v[&"burst"], 0.0, 1.0)
	local_coords = v[&"follow_source"]
	lifetime = maxf(0.001, v[&"lifetime"])
	var count := maxi(1, v[&"particle_count"])
	var room := maxi(count, v.get(&"particle_max", 0))   # another amount makes a new particle buffer: not for each random count
	if amount != room:
		amount = room
	amount_ratio = float(count) / room
	use_fixed_seed = v.has(&"seed")
	if use_fixed_seed:
		seed = v[&"seed"]
	visibility_aabb = AABB(Vector3.ONE * -50.0 * maxf(by, 1.0), Vector3.ONE * 100.0 * maxf(by, 1.0))
	reach = by * (float(v[&"start_radius"]) + float(v[&"speed_max"]) * lifetime)
	var pull: EffectAttractor = v.get(&"attractor")
	layers = 1 | FORCE_LAYER if pull != null or v[&"collides"] else 1
	var col: Color = v[&"color"]
	var mat := own_material(v[&"material"])
	(draw_pass_1 as QuadMesh).material = mat
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("color", col)
	else:
		(mat as StandardMaterial3D).albedo_color = col
		(mat as StandardMaterial3D).emission = Color(col.r, col.g, col.b)

	var pm := process_material as ParticleProcessMaterial
	pm.color = Color.WHITE if mat is ShaderMaterial else col
	pm.gravity = v[&"gravity"] * by
	pm.initial_velocity_min = 0.0   # the engine keeps min <= max: lower the minimum first
	pm.initial_velocity_max = v[&"speed_max"] * by
	pm.initial_velocity_min = v[&"speed_min"] * by
	pm.direction = v[&"direction"]
	pm.spread = v[&"spread"]
	pm.angle_max = 360.0 if v.get(&"spin", false) else 0.0
	var shape := ParticleProcessMaterial.EMISSION_SHAPE_POINT
	var radius: float = v[&"start_radius"] * by
	if radius > 0.0 and v[&"start_shape"] == "ring":
		shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = radius
		pm.emission_ring_inner_radius = radius * 0.9
	elif radius > 0.0:
		shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = radius
	if pm.emission_shape != shape:
		pm.emission_shape = shape
	_apply_life(pm, v, 1.0 if v[&"fixed_size"] else by)

	pm.turbulence_enabled = v[&"turbulence"] > 0.0
	if pm.turbulence_enabled:
		pm.turbulence_noise_strength = v[&"turbulence"]
		pm.turbulence_noise_scale = v[&"turbulence_scale"]
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID if v[&"collides"] else ParticleProcessMaterial.COLLISION_DISABLED
	pm.collision_bounce = v[&"bounce"]
	pm.collision_friction = 0.0
	pm.attractor_interaction_enabled = pull != null
	_apply_attractor(pull, by)


func _apply_life(pm: ParticleProcessMaterial, v: Dictionary, by: float) -> void:
	var over: Gradient = v[&"color_over_life"]
	if over != null:
		if _ramp == null:
			_ramp = GradientTexture1D.new()
			_ramp.use_hdr = true   # colors above 1 glow; without it the texture cuts them at 1
		if _ramp.gradient != over:
			_ramp.gradient = over
	pm.color_ramp = _ramp if over != null else null
	# The curve holds shares of the largest size: a curve goes from 0 to 1.
	var largest := maxf(maxf(v[&"start_size"], v[&"end_size"]), 0.0001)
	pm.scale_min = 0.0
	pm.scale_max = largest * by
	pm.scale_min = largest * by * (1.0 - float(v[&"size_random"]))
	var changes: bool = v[&"start_size"] != v[&"end_size"]
	if changes:
		if _size_curve == null:
			_size_curve = CurveTexture.new()
			_size_curve.curve = Curve.new()
			for i in _CURVE_POINTS:
				_size_curve.curve.add_point(Vector2(float(i) / (_CURVE_POINTS - 1), 0.0), 0.0, 0.0,
						Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
		var size_over: Curve = v[&"size_over_life"]
		for i in _CURVE_POINTS:
			var t := float(i) / (_CURVE_POINTS - 1)
			var share := size_over.sample(t) if size_over != null else t
			_size_curve.curve.set_point_value(i, clampf(lerpf(v[&"start_size"], v[&"end_size"], share) / largest, 0.0, 1.0))
	pm.scale_curve = _size_curve if changes else null


func _apply_attractor(pull: EffectAttractor, by: float) -> void:
	if pull != null and _attractor == null:
		_attractor = GPUParticlesAttractorSphere3D.new()
		_attractor.cull_mask = FORCE_LAYER
		add_child(_attractor)
	if _attractor == null:
		return
	_attractor.visible = pull != null
	if pull != null:
		_attractor.strength = pull.strength * by
		_attractor.radius = pull.radius * by
		_attractor.attenuation = pull.falloff
		_attractor.position = pull.offset * by


## The particles that are out live to their end.
func stop() -> void:
	if not _active:
		return
	emitting = false
	_end = minf(_end, _age + lifetime)


func _finish() -> void:
	emitting = false
	_active = false
	if is_in_group(COLLIDING):
		remove_from_group(COLLIDING)
	set_process(false)
	finished.emit()


func is_alive() -> bool:
	return _active


func is_sustained() -> bool:
	return _values.get(&"sustained", false)


func _process(delta: float) -> void:
	if not _active:   # the engine turns processing on when the node gets ready
		set_process(false)
		return
	_age += delta
	if _age >= _end:
		_finish()


## The copy of `material` (null: built-in) that this node colours. EffectPool asks for each one at startup, so a play
## makes no new material.
func own_material(material: Material) -> Material:
	if not _materials.has(material):
		var copy: Material = (material if material != null else _BUILT_IN).duplicate()
		if material == null and not _face_camera:
			(copy as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		_materials[material] = copy
	return _materials[material]
