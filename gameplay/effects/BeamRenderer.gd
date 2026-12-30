extends Node3D
class_name BeamRenderer

## Local beam renderer. Attached as a child of WeaponModel by ShipFactory.
## WeaponComponent calls update(from, to) every physics frame while firing and
## stop() when done. A beam is a sustained mesh stretched along its length —
## it is driven per-frame here rather than through the compositor (the compositor
## is fire-and-forget). Colour and start size: the joined values of the beam composite and the slot
## (EffectsService.layer_values). Width, flicker and linger: the slot, else the defaults here.
## See docs/spec/system-vfx/system-effects.md §6.

const SHADER := preload("res://assets/shaders/beam_core.gdshader")
const _WIDTH_CORE := 0.08
const _WIDTH_GLOW := 0.35
const _NO_EFFECT_COLOR := Color(0.55, 0.85, 1.0, 1.0)
## Values of a beam whose slot does not override them.
const DEFAULTS: Dictionary[StringName, float] = {&"width": 1.0, &"flicker_hz": 14.0, &"flicker_intensity": 0.15, &"linger": 0.15}

## Both before add_child(): _ready() builds the segments.
var slot: BeamSlot = null
## > 0: the glow is this wide (m), whatever the slot says.
var width_m: float = 0.0
var _core: MeshInstance3D = null
var _glow: MeshInstance3D = null
var _haze: MeshInstance3D = null   # a distortion layer of the beam composite
var _active: bool = false
var _linger_timer: float = 0.0
var _linger_duration: float = 0.15
var _hit_flash_timer: float = 0.0


func _ready() -> void:
	if slot == null:
		slot = BeamSlot.new()
	_linger_duration = _look(&"linger")
	_build_beam(_beam_color())


func _process(delta: float) -> void:
	if _linger_timer > 0.0:
		_linger_timer -= delta
		var progress := clampf(_linger_timer / _linger_duration, 0.0, 1.0)
		_core.visible = progress > 0.0
		_glow.visible = progress > 0.0
		_fade_haze(progress)
		_set_param("u_linger_progress", progress)
		if _linger_timer <= 0.0:
			_active = false
			_core.visible = false
			_glow.visible = false
			_fade_haze(0.0)

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_set_param("u_hit_intensity", 0.0)


func update(from: Vector3, to: Vector3) -> void:
	if _core == null:
		return
	var length := from.distance_to(to)
	if length < 0.001:
		return
	_active = true
	_core.visible = true
	_glow.visible = true
	var midpoint := (from + to) * 0.5
	global_position = midpoint
	look_at(to, Vector3.UP)
	_core.scale.z = length
	_glow.scale.z = length
	if _haze != null:
		_haze.scale.z = length
		_fade_haze(1.0)
	_linger_timer = 0.0
	_set_param("u_linger_progress", 1.0)


func stop() -> void:
	if not _active:
		return
	_active = false
	_linger_timer = _linger_duration   # _process fades it out


func trigger_hit_flash(duration: float = 0.1) -> void:
	_hit_flash_timer = duration
	_set_param("u_hit_intensity", 1.0)


# ── Construction ────────────────────────────────────────────────────────────────

func _look(field: StringName) -> float:
	return slot.value(field, DEFAULTS[field])


func _beam_color() -> Color:
	var composite := ContentRegistry.get_composite(slot.id)
	if composite != null:
		for layer in composite.layers:
			if layer != null and layer.atom is MeshAtomResource:
				return EffectsService.layer_values(layer, slot)[&"color"]
	return slot.value(&"color", _NO_EFFECT_COLOR)


func _build_beam(color: Color) -> void:
	var width := maxf(0.1, width_m / _WIDTH_GLOW if width_m > 0.0 else _look(&"width"))
	var composite := ContentRegistry.get_composite(slot.id)
	for layer in composite.layers if composite != null else []:
		if layer != null and layer.atom is MeshAtomResource:
			var v := EffectsService.layer_values(layer, slot)
			width *= v[&"start_size"] * v[&"scale"]
			break
	_core = _make_segment(_WIDTH_CORE * width, color)
	add_child(_core)
	_glow = _make_segment(_WIDTH_GLOW * width, Color(color.r, color.g, color.b, color.a * 0.4))
	add_child(_glow)
	for layer in composite.layers if composite != null else []:
		if layer != null and layer.atom is DistortionAtomResource:
			_haze = _make_haze(layer, _WIDTH_GLOW * width)
			add_child(_haze)


## A flat band; its start_size is a multiple of the glow width.
func _make_haze(layer: CompositeLayerResource, glow_width: float) -> MeshInstance3D:
	var v := EffectsService.layer_values(layer)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mat := DistortionAtomResource.make_material()
	mat.set_shader_parameter("band", true)
	for f: StringName in [&"color", &"strength", &"ripples", &"ripple_speed"]:
		mat.set_shader_parameter(f, v[f])
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.scale.x = glow_width * float(v[&"start_size"]) * v[&"scale"]
	mi.visible = false
	mi.set_meta(&"color", v[&"color"])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _fade_haze(progress: float) -> void:
	if _haze == null:
		return
	_haze.visible = progress > 0.0
	var color: Color = _haze.get_meta(&"color")
	_material(_haze).set_shader_parameter("color", Color(color, color.a * progress))


func _make_segment(width: float, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, width, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("beam_color", color)
	mat.set_shader_parameter("flicker_hz", _look(&"flicker_hz"))
	mat.set_shader_parameter("flicker_intensity", _look(&"flicker_intensity"))
	mat.set_shader_parameter("u_linger_progress", 0.0)
	mat.set_shader_parameter("u_hit_intensity", 0.0)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _material(mi: MeshInstance3D) -> ShaderMaterial:
	if mi == null or mi.mesh == null:
		return null
	return mi.mesh.material as ShaderMaterial


func _set_param(param_name: String, value: Variant) -> void:
	for mi in [_core, _glow]:
		var mat := _material(mi)
		if mat != null:
			mat.set_shader_parameter(param_name, value)
