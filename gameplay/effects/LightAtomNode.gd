class_name LightAtomNode
extends Node3D

## Runtime node for a LightAtomResource (explosion flash, muzzle kick, warp glow).
## Wraps an Omni/Spot light and drives its energy, range and colour over the atom's
## normalized lifetime. Atom interface: system-effects.md §3.

signal finished

var _values: Dictionary = {}   # of the last play()
var _lifetime: float = 0.18
var _age: float = 0.0
var _active: bool = false
var _light: Light3D = null
var _curve: Curve = null
static var _flash: Curve = null


func setup(res: LightAtomResource) -> void:
	_light = SpotLight3D.new() if res.light_type == "spot" else OmniLight3D.new()
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	set_process(false)


func play(at: Vector3, towards: Vector3, overrides: Dictionary) -> void:
	global_transform = EffectsUtils.facing(at, towards)
	_values = overrides
	_lifetime = maxf(0.001, overrides[&"lifetime"])
	_light.visible = true
	_curve = overrides[&"brightness_over_life"] if overrides[&"brightness_over_life"] != null else _default_flash_curve()
	_age = 0.0
	_active = true
	_show(0.0)
	set_process(not is_sustained())


## A light has no tail: it ends at once.
func stop() -> void:
	if not _active:
		return
	_active = false
	_light.visible = false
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
	_show(clampf(_age / _lifetime, 0.0, 1.0))
	if _age >= _lifetime:
		stop()


func _show(t: float) -> void:
	_light.light_color = EffectsUtils.life_color(_values, t)
	_light.light_energy = float(_values[&"brightness"]) * (1.0 if is_sustained() else _curve.sample_baked(t))
	var r := EffectsUtils.life_size(_values, t) * maxf(0.01, _values[&"scale"])
	if _light is OmniLight3D:
		(_light as OmniLight3D).omni_range = r
	else:
		(_light as SpotLight3D).spot_range = r


## Fast attack, quick decay — the default flash shape when no curve is authored.
static func _default_flash_curve() -> Curve:
	if _flash == null:
		_flash = Curve.new()
		_flash.add_point(Vector2(0.0, 0.0))
		_flash.add_point(Vector2(0.12, 1.0))
		_flash.add_point(Vector2(1.0, 0.0))
	return _flash
