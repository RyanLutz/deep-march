extends Resource
class_name EffectAttractor

## A point that pulls the particles of one effect layer (system-effects.md §4). The effect scale multiplies
## strength, radius and offset.

## Pull (m/s²). Negative: pushes.
@export var strength: float = 10.0
## Reach (m).
@export_range(0.01, 100.0, 0.01, "or_greater") var radius: float = 1.0
## How fast the pull gets weaker with distance.
@export_exp_easing("falloff") var falloff: float = 1.0
## Place, from the emitter.
@export var offset: Vector3 = Vector3.ZERO
