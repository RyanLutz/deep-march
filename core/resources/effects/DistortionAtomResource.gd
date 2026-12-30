@tool
extends AtomResource
class_name DistortionAtomResource

## Heat haze: a disc that faces the camera and shows the screen behind it with moving ripples (system-effects.md §4).

const SHADER := preload("res://assets/shaders/heat_distortion.gdshader")
const PRIORITY := -20   # before the other transparent objects: glows stay on top

## Largest shift of the picture, as a share of the disc size.
@export_range(0.0, 0.5, 0.001) var strength: float = 0.03
## Waves across the disc.
@export_range(0.0, 20.0, 0.1) var ripples: float = 4.0
## Speed of the waves (1/s).
@export_range(0.0, 10.0, 0.1) var ripple_speed: float = 1.0


func make_node() -> Node3D:
	var node := MeshAtomNode.new()
	node.setup(self)
	return node


static func make_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = PRIORITY
	return mat
