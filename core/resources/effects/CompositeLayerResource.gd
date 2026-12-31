extends Resource
class_name CompositeLayerResource

## One atom slot inside a composite effect: the atom plus its timing and transform
## within the effect. The atom may be a shared .tres or defined inline here.
## See docs/spec/system-vfx/system-effects.md §4.

## The atom this layer fires. Any AtomResource subclass.
@export var atom: AtomResource = null
## Atom values that this layer replaces. Empty: all values come from the atom.
@export var override: EffectOverride = null
## Optional: pulls the particles of this layer.
@export var attractor: EffectAttractor = null
## Seconds after effect start before this layer fires.
@export var delay: float = 0.0
## Scale multiplier applied to this layer's atom instance.
@export var scale: float = 1.0
## Local positional offset from the effect's spawn position. Y is forced to 0 for
## world-space effects by the compositor.
@export var offset: Vector3 = Vector3.ZERO
## For a sustained layer: seconds after its own start (after `delay`) to stop it.
## 0 = until the effect is stopped.
@export var stop_at: float = 0.0

@export_group("Random per play")
## Percent of the plays that show this layer.
@export_range(0, 100) var chance: int = 100
## ± around the value of the same name. 0: the same at each play.
@export var delay_random: float = 0.0
@export var scale_random: float = 0.0
@export var lifetime_random: float = 0.0
## Radius (m) of the circle around `offset` in which the layer lands, in the play plane.
@export var offset_random: float = 0.0
## Particles only. Speed: moves the smallest and the largest speed together.
@export var count_random: int = 0
@export var speed_random: float = 0.0
## Particles only: each one starts at a random angle.
@export var spin: bool = false


## Plays of this layer differ in more than their particles.
func is_random() -> bool:
	return chance < 100 or delay_random != 0.0 or scale_random != 0.0 or lifetime_random != 0.0 or offset_random != 0.0 \
			or count_random != 0 or speed_random != 0.0
