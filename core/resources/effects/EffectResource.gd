extends Resource
class_name EffectResource

## A composite effect: an ordered list of atom layers fired in time. This is the
## authored unit gameplay systems reference (by id, resolved via ContentRegistry).
##
## It runs until it is stopped when one of its layers is sustained (EffectsService.is_sustained).
## A composite is never pooled directly — pooling happens at the atom layer, so
## one shared atom pool is reused across every composite that references it.
## See docs/spec/system-vfx/system-effects.md §4.

## Identifier; matches the content folder name.
@export var effect_id: String = ""
## Optional: one short line in plain words, for the effects lab. The game does not read it.
@export var description: String = ""
## Ordered layers, fired by the compositor with per-layer delay, scale, offset.
@export var layers: Array[CompositeLayerResource] = []
