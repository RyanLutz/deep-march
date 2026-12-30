extends Node3D
class_name ParticleColliders

## Lets the particles of layers with `collides` bounce off ships and rocks (system-effects.md §6). Visual only: it
## reads the shown physics world and puts particle colliders on the collision shapes near those emitters. It does no
## work when no such emitter is alive. Child of EffectsService.

const MAX_COLLIDERS := 24   # the engine uses at most 32 for each emitter

var _spheres: Array[GPUParticlesCollision3D] = []
var _boxes: Array[GPUParticlesCollision3D] = []
var _bounds: Dictionary = {}   # Shape3D -> AABB
var _live := false
var _query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	_query.shape = SphereShape3D.new()


func _physics_process(_delta: float) -> void:
	var emitters := get_tree().get_nodes_in_group(ParticleAtomNode.COLLIDING)
	if emitters.is_empty() and not _live:
		return
	var found: Dictionary = {}   # CollisionShape3D -> true
	var world := get_world_3d()
	for e: ParticleAtomNode in emitters:
		if e.get_world_3d() != world:
			continue   # an instance that is not shown
		(_query.shape as SphereShape3D).radius = maxf(e.reach, 0.1)
		_query.transform = Transform3D(Basis(), e.global_position)
		for hit in world.direct_space_state.intersect_shape(_query, MAX_COLLIDERS):
			var body := hit.collider as CollisionObject3D
			var shape := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape3D if body != null else null
			if shape != null and not shape.shape is ConcavePolygonShape3D:
				found[shape] = true
	_live = not found.is_empty()
	var used := {true: 0, false: 0}   # is a sphere -> colliders in use
	for shape: CollisionShape3D in found.keys().slice(0, MAX_COLLIDERS):
		var round_one := shape.shape is SphereShape3D
		var pool := _spheres if round_one else _boxes
		if used[round_one] == pool.size():
			pool.append(_make(round_one))
		_fit(pool[used[round_one]], shape)
		used[round_one] += 1
	for i in range(used[true], _spheres.size()):
		_spheres[i].hide()
	for i in range(used[false], _boxes.size()):
		_boxes[i].hide()


func _make(round_one: bool) -> GPUParticlesCollision3D:
	var c: GPUParticlesCollision3D = GPUParticlesCollisionSphere3D.new() if round_one else GPUParticlesCollisionBox3D.new()
	c.cull_mask = ParticleAtomNode.FORCE_LAYER
	add_child(c)
	return c


func _fit(c: GPUParticlesCollision3D, shape: CollisionShape3D) -> void:
	c.show()
	if shape.shape is SphereShape3D:
		(c as GPUParticlesCollisionSphere3D).radius = (shape.shape as SphereShape3D).radius
		c.global_transform = shape.global_transform
		return
	if not _bounds.has(shape.shape):
		_bounds[shape.shape] = shape.shape.get_debug_mesh().get_aabb()
	var box: AABB = _bounds[shape.shape]
	(c as GPUParticlesCollisionBox3D).size = box.size
	c.global_transform = shape.global_transform.translated_local(box.get_center())


func clear() -> void:
	_bounds.clear()
