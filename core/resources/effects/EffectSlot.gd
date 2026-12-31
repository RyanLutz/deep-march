@tool
extends EffectOverride
class_name EffectSlot

## A place that plays an effect, for example the muzzle flash of a projectile: the composite and the values that
## this place overrides on all its layers (system-effects.md §4, Overrides).

const SLOT_FIELDS: Dictionary[StringName, int] = {
	&"color": TYPE_COLOR, &"scale": TYPE_FLOAT, &"brightness": TYPE_FLOAT, &"sustained": TYPE_BOOL,
	&"length": TYPE_FLOAT, &"width": TYPE_FLOAT, &"core_color": TYPE_COLOR, &"rim_color": TYPE_COLOR,   # body and streak only
}

## Composite id. Empty in an `effect` result: the default effect of the surface.
@export var id: String = ""


## The id is a pick list of the composites.
func _validate_property(p: Dictionary) -> void:
	if p.name == "id" and Engine.is_editor_hint():
		p.hint = PROPERTY_HINT_ENUM_SUGGESTION
		p.hint_string = ",".join(Array(ResourceLoader.list_directory("res://content/effects/composites")).map(
				func(d: String) -> String: return d.trim_suffix("/")))


func fields() -> Dictionary[StringName, int]:
	return SLOT_FIELDS


## A slot from plain data (ShipDefinition.effects, signal arguments): an id, or {id, <name>: value}.
static func of(data: Variant, effect_id := "") -> EffectSlot:
	var slot := EffectSlot.new()
	slot.id = effect_id
	if data is String:
		slot.id = data
	elif data is Dictionary:
		for key: String in data:
			if key == "id":
				slot.id = data[key]
			elif slot.fields().has(StringName(key)):
				slot.set(key, data[key])
			else:
				push_warning("[EffectSlot] '%s' has no value '%s'" % [slot.id, key])
	return slot
