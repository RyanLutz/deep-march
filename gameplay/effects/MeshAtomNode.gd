class_name MeshAtomNode
extends MeshInstance3D

## Runtime node for a mesh or distortion atom (shockwave rings, warp shells, muzzle glow, heat haze).
## Atom interface: system-effects.md §3.
## One-shot atoms take their size and colour over their lifetime; sustained atoms live until stop().

signal finished

## Values that an own material gets as shader parameters, next to `color`.
const _SHADER_VALUES: Array[StringName] = [&"strength", &"ripples", &"ripple_speed"]

var _values: Dictionary = {}   # of the last play()
var _materials: Dictionary[Material, Material] = {}   # material of the data -> copy of this node, which holds its colour
var _face_camera: bool = false
var _lifetime: float = 0.5
var _age: float = 0.0
var _active: bool = false
var _base_scale: float = 1.0


## `data`: a MeshAtomResource or a DistortionAtomResource.
func setup(data: AtomResource) -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	if data is DistortionAtomResource:
		mesh = QuadMesh.new()
		material_override = DistortionAtomResource.make_material()
	else:
		var res := data as MeshAtomResource
		mesh = res.mesh
		_face_camera = res.face_camera
		material_override = own_material(res.material)
	set_process(false)


func play(at: Vector3, towards: Vector3, overrides: Dictionary) -> void:
	_values = overrides
	_lifetime = maxf(0.001, overrides[&"lifetime"])
	_base_scale = maxf(0.01, overrides[&"scale"])
	var t := EffectsUtils.facing(at, towards)
	if overrides.get(&"face_forward", false):
		t.basis = t.basis * EffectsUtils.Y_TO_Z
	global_transform = t
	_age = 0.0
	_active = true
	visible = true
	if overrides.has(&"material"):
		material_override = own_material(overrides[&"material"])
	if material_override is ShaderMaterial:
		for f in _SHADER_VALUES:
			if overrides.has(f):
				(material_override as ShaderMaterial).set_shader_parameter(f, overrides[f])
	_show(0.0, 1.0)
	set_process(true)


## A mesh has no tail: it ends at once.
func stop() -> void:
	if not _active:
		return
	_active = false
	visible = false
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
	if is_sustained():
		# Subtle energy throb while sustained (e.g. laser muzzle glow)
		_show(0.0, 1.0 + 0.15 * sin(_age * 30.0))
		return
	_show(clampf(_age / _lifetime, 0.0, 1.0), 1.0)
	if _age >= _lifetime:
		stop()


func _show(t: float, pulse: float) -> void:
	var s := maxf(EffectsUtils.life_size(_values, t), 0.001) * _base_scale * pulse
	var xf := global_transform
	xf.basis = xf.basis.orthonormalized().scaled(Vector3.ONE * s)
	global_transform = xf
	var col := EffectsUtils.life_color(_values, t)
	if material_override is ShaderMaterial:
		(material_override as ShaderMaterial).set_shader_parameter("color", col)
	else:
		var mat := material_override as StandardMaterial3D
		mat.albedo_color = Color(col, col.a * pulse)
		mat.emission = Color(col.r, col.g, col.b)


## The copy of `material` (null: built-in) that this node colours. EffectPool asks for each one at startup, so a play
## makes no new material.
func own_material(material: Material) -> Material:
	if not _materials.has(material):
		_materials[material] = material.duplicate() if material != null else _build_material(_face_camera)
	return _materials[material]


func _build_material(billboard: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 2.0
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return mat
