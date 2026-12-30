@tool
extends AtomResource
class_name ParticleAtomResource

## A GPUParticles3D atom: bursts, plumes, sparks, exhaust, debris (system-effects.md §4).
## The fields always apply. Own materials give the look that has no field.

@export_range(1, 512, 1, "or_greater") var particle_count: int = 16
@export var speed_min: float = 20.0
@export var speed_max: float = 60.0
## Where the particles start.
@export_enum("sphere", "ring") var start_shape: String = "sphere"
## Radius of that shape (m). 0: one point.
@export_range(0.0, 100.0, 0.001, "or_greater") var start_radius: float = 0.05
## Middle of the cone of start directions. (0, 0, -1) is forward: the direction of the effect.
@export var direction: Vector3 = Vector3.FORWARD
## Degrees from `direction`. 180: to all sides.
@export_range(0.0, 180.0) var spread: float = 180.0
@export var gravity: Vector3 = Vector3.ZERO
## A particle is smaller by a random share, up to this one.
@export_range(0.0, 1.0) var size_random: float = 0.0
## The effect scale does not change the particle size.
@export var fixed_size: bool = false
## 1: all particles at once. 0: spread over one lifetime. A sustained atom always spreads them.
@export_range(0.0, 1.0) var burst: float = 1.0
## Particles move with the emitter.
@export var follow_source: bool = false
## Strength of the turbulence noise. 0: off.
@export_range(0.0, 20.0, 0.01) var turbulence: float = 0.0
@export_range(0.1, 10.0, 0.01) var turbulence_scale: float = 1.0
## Particles bounce off ships and rocks (visual only, ParticleColliders).
@export var collides: bool = false
@export_range(0.0, 1.0) var bounce: float = 0.3

@export_group("Materials")
## Quad faces the camera (built-in draw material only).
@export var face_camera: bool = true
## Empty: additive_square. A ShaderMaterial gets `color` in its `color` parameter; it must multiply by COLOR for
## the colour over life.
@export var material: Material = null


func make_node() -> Node3D:
	var node := ParticleAtomNode.new()
	node.setup(self)
	return node
