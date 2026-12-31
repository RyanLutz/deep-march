@tool
extends Resource
class_name AtomResource

## Abstract base of every atom kind (system-effects.md §3): one visual thing with one job, one Godot node. It knows nothing
## about weapons or other atoms. This Resource has the values; make_node() gives the runtime node. Every node has:
##
##   setup(data)                                one time, builds node and materials
##   play(position, direction, overrides)       overrides: every value and `scale` (EffectsService.layer_values)
##   stop()                                     stops emitting, the tail fades
##   finished                                   signal: back to the pool
##   is_alive(), is_sustained()                 state only

## Identifier; matches the content folder name for shared atoms. Empty for atoms
## defined inline inside a composite.
@export var atom_id: String = ""
## Optional: what it looks like, in a few plain words, for the effects lab.
@export var description: String = ""
## true  = runs until explicitly stopped (engine plume, beam, warp field).
## false = one-shot with a natural end (burst, flash).
@export var sustained: bool = false
## Nodes made at startup for one-shot plays; one more play takes the oldest. 0: only for atoms attached to an owner.
@export var max_copies: int = 0
@export var color: Color = Color.WHITE
## Seconds. Particles: the life of one particle.
@export_range(0.001, 30.0, 0.001, "or_greater") var lifetime: float = 0.5
## Size at the start and at the end of the life. Particles: quad edge (m). Mesh: times the mesh. Light: range (m).
## Distortion: diameter (m).
@export_range(0.0, 100.0, 0.001, "or_greater") var start_size: float = 1.0
@export_range(0.0, 100.0, 0.001, "or_greater") var end_size: float = 1.0
## Way from start_size (0) to end_size (1) over the life. Empty: a straight line.
@export var size_over_life: Curve = null
## Multiplies `color` over the life. Empty: constant.
@export var color_over_life: Gradient = null


## False: a shape that the projectile code draws (body, streak). It uses only the fields of its own values().
func has_node() -> bool:
	return true


## Fields that do nothing do not show and are not saved.
func _validate_property(p: Dictionary) -> void:
	if not has_node() and p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in ["atom_id", "description"] and not values().has(StringName(p.name)):
		p.usage = PROPERTY_USAGE_NONE


## The overridable values of this atom: name -> value (EffectOverride.FIELDS).
func values() -> Dictionary[StringName, Variant]:
	var out: Dictionary[StringName, Variant] = {}
	for f: StringName in EffectOverride.FIELDS:
		if f in self:
			out[f] = get(f)
	return out


## Produce a configured runtime node implementing the interface above. Overridden by every concrete atom type.
func make_node() -> Node3D:
	if has_node():
		push_error("AtomResource.make_node() not overridden for atom_id='%s'" % atom_id)
	return null
