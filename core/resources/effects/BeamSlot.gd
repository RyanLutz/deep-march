@tool
extends EffectSlot
class_name BeamSlot

## The `beam` slot of an `instant` projectile. BeamRenderer has the defaults of width, flicker and linger.

const BEAM_FIELDS: Dictionary[StringName, int] = {
	&"color": TYPE_COLOR, &"width": TYPE_FLOAT, &"flicker_hz": TYPE_FLOAT, &"flicker_intensity": TYPE_FLOAT, &"linger": TYPE_FLOAT,
}


func fields() -> Dictionary[StringName, int]:
	return BEAM_FIELDS
