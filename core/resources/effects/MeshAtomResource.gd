@tool
extends AtomResource
class_name MeshAtomResource

## A MeshInstance3D atom: shockwave rings, warp shells, beam bodies, brightness domes (system-effects.md §4).

## The geometry — shockwave ring/torus, sphere shell, quad, beam box, etc.
@export var mesh: Mesh = null
## Turn a mesh that runs along Y, or a flat ring, to the forward direction.
@export var face_forward: bool = false

@export_group("Materials")
## Whether the mesh faces the camera (built-in material only).
@export var face_camera: bool = false
## Own material; a ShaderMaterial gets the colour in its `color` parameter. Null = a built-in additive one.
@export var material: Material = null


func make_node() -> Node3D:
	var node := MeshAtomNode.new()
	node.setup(self)
	return node
