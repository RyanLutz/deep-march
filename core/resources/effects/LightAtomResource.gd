@tool
extends AtomResource
class_name LightAtomResource

## An OmniLight3D / SpotLight3D atom: explosion flashes, muzzle light kicks, warp
## glow, ambient pulses. Explosions read flat without a light kick.
## See docs/spec/system-vfx/system-effects.md §4.

## The range is start_size to end_size.
@export_enum("omni", "spot") var light_type: String = "omni"
## Peak brightness the curve is multiplied by.
@export_range(0.0, 100.0, 0.1, "or_greater") var brightness: float = 8.0
## Energy over the life (0..1). Empty: a fast attack and a quick decay.
@export var brightness_over_life: Curve = null


func make_node() -> Node3D:
	var node := LightAtomNode.new()
	node.setup(self)
	return node
