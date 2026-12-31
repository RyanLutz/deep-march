@tool
extends Resource
class_name EffectOverride

## Values that replace the values of the level below (system-effects.md §4, Overrides). On an effect layer it
## replaces atom values. Only an overridden value is stored: has() is false for every other one.

## Every atom value that a layer can replace: name -> type. The atoms use the same names.
const FIELDS: Dictionary[StringName, int] = {
	&"color": TYPE_COLOR, &"color_over_life": TYPE_OBJECT, &"lifetime": TYPE_FLOAT,
	&"start_size": TYPE_FLOAT, &"end_size": TYPE_FLOAT, &"size_over_life": TYPE_OBJECT, &"sustained": TYPE_BOOL,
	&"brightness": TYPE_FLOAT, &"brightness_over_life": TYPE_OBJECT,
	&"particle_count": TYPE_INT, &"speed_min": TYPE_FLOAT, &"speed_max": TYPE_FLOAT,
	&"start_shape": TYPE_STRING, &"start_radius": TYPE_FLOAT, &"direction": TYPE_VECTOR3, &"spread": TYPE_FLOAT,
	&"gravity": TYPE_VECTOR3, &"size_random": TYPE_FLOAT, &"fixed_size": TYPE_BOOL,
	&"burst": TYPE_FLOAT, &"follow_source": TYPE_BOOL,
	&"turbulence": TYPE_FLOAT, &"turbulence_scale": TYPE_FLOAT, &"collides": TYPE_BOOL, &"bounce": TYPE_FLOAT,
	&"face_forward": TYPE_BOOL, &"material": TYPE_OBJECT,
	&"strength": TYPE_FLOAT, &"ripples": TYPE_FLOAT, &"ripple_speed": TYPE_FLOAT,
	&"length": TYPE_FLOAT, &"width": TYPE_FLOAT, &"core_color": TYPE_COLOR, &"rim_color": TYPE_COLOR,
}
## Inspector hints: pick lists and resource kinds.
const HINTS: Dictionary[StringName, Array] = {
	&"start_shape": [PROPERTY_HINT_ENUM, "sphere,ring"],
	&"color_over_life": [PROPERTY_HINT_RESOURCE_TYPE, "Gradient"],
	&"size_over_life": [PROPERTY_HINT_RESOURCE_TYPE, "Curve"],
	&"brightness_over_life": [PROPERTY_HINT_RESOURCE_TYPE, "Curve"],
	&"material": [PROPERTY_HINT_RESOURCE_TYPE, "ShaderMaterial,StandardMaterial3D"],
}

var _values: Dictionary[StringName, Variant] = {}


## Name -> type of the values that this resource can hold.
func fields() -> Dictionary[StringName, int]:
	return FIELDS


func has(field: StringName) -> bool:
	return _values.has(field)


func value(field: StringName, fallback: Variant) -> Variant:
	return _values.get(field, fallback)


## Back to the value of the level below.
func clear(field: StringName) -> void:
	_values.erase(field)


## The overridden values only.
func values() -> Dictionary[StringName, Variant]:
	return _values.duplicate()


func _get(property: StringName) -> Variant:
	return _values.get(property)


## null: not overridden (the Inspector check box is off).
func _set(property: StringName, v: Variant) -> bool:
	if not fields().has(property):
		return false
	if v == null:
		clear(property)
	else:
		_values[property] = v if v is Resource else type_convert(v, fields()[property])
	emit_changed()
	return true


func _get_property_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: StringName in fields():
		var usage := PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_CHECKABLE
		if has(f):
			usage |= PROPERTY_USAGE_CHECKED | PROPERTY_USAGE_STORAGE
		out.append({"name": f, "type": fields()[f], "usage": usage,
				"hint": HINTS.get(f, [PROPERTY_HINT_NONE])[0], "hint_string": HINTS[f][1] if HINTS.has(f) else ""})
	return out
