extends SpaceBody
class_name Asteroid

## A destructible asteroid. Extends SpaceBody (RigidBody3D) with Jolt axis locks
## to stay on the XZ play plane. Created in code by LocationSpawner (spawn tables) — no .tscn needed.
## apply_damage signature matches Ship so the projectile hit pipeline works without branching.

const _DEBRIS_SCENE: PackedScene = preload("res://gameplay/world/Debris.tscn")
const _BALANCE = preload("res://core/resources/default_balance.tres")

var hull_hp: float = 100.0
var hull_max: float = 100.0
var size_tier: String = "medium"
## Obstacle radius for group paths and follower avoidance (F4; = collision radius).
var nav_radius: float = 0.0

# Debris config — set by LocationSpawner from world_config.tres
var _debris_count_min: int = 2
var _debris_count_max: int = 5
var _debris_speed_min: float = 40.0
var _debris_speed_max: float = 160.0
var _debris_lifetime: float = 3.5

var _event_bus: Node
var _mesh: MeshInstance3D
## False: no slow random spin (asteroid field rocks: the drawn rock and the body must agree).
var spin_enabled: bool = true


func _ready() -> void:
	# Jolt axis locks — stay on XZ play plane
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true

	# Random slow yaw spin for visual variety
	if spin_enabled:
		var spin: float = _BALANCE.asteroid_spin_max
		angular_velocity = Vector3(0.0, randf_range(-spin, spin), 0.0)

	add_to_group("asteroids")
	add_to_group("physics_bodies")
	EntityRegistry.of(self).register(self, &"asteroid")

	_event_bus = LocationEventBus.of(self)


func _physics_process(_delta: float) -> void:
	enforce_play_plane()


func apply_damage(amount: float, attacker_id: int = -1) -> void:
	hull_hp = maxf(0.0, hull_hp - amount)
	if hull_hp <= 0.0:
		_destroy()


## Generated mesh (system-asteroids.md): a shared mesh of the system at size 5 x tier scale, convex collision.
func setup_mesh(scale_factor: float) -> void:
	_build_generated(scale_factor, "rock", AsteroidMeshBuilder.config().plain_richness, "")


## One of the system's shared meshes (or, with `unique_key`, the unique mesh of that key) at world radius
## 5 x `scale_factor`. `type`: rock, ice or strange. nav_radius = that radius (the mesh has bounding radius 1).
func _build_generated(scale_factor: float, type: String, richness: float, unique_key: String) -> void:
	var galaxy_seed: int = StarField.get_galaxy_seed() if StarField != null else 0
	var strange := type == "strange"
	var mesh: ArrayMesh
	if unique_key != "":
		mesh = AsteroidMeshBuilder.large_mesh(unique_key, galaxy_seed, strange)
	else:
		var list := AsteroidMeshBuilder.meshes(_system_id(), galaxy_seed, strange)
		mesh = list[posmod(_mesh_pick(), list.size())]
	var radius := 5.0 * scale_factor
	_mesh = MeshInstance3D.new()
	_mesh.name = "MeshInstance3D"
	_mesh.mesh = mesh
	_mesh.scale = Vector3.ONE * radius
	AsteroidMeshBuilder.apply_look(_mesh, type, richness, AsteroidMeshBuilder.rock_color(_system_id(), galaxy_seed))
	add_child(_mesh)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = AsteroidMeshBuilder.shape_for(mesh, radius)
	nav_radius = radius
	add_child(collision)
	mass = 10.0 * scale_factor * scale_factor


## The placeholder sphere (tinted site bodies that keep their own look).
func _build_sphere(scale_factor: float) -> void:
	_mesh = MeshInstance3D.new()
	_mesh.name = "MeshInstance3D"
	var sphere := SphereMesh.new()
	sphere.radius = 5.0 * scale_factor
	sphere.height = 10.0 * scale_factor
	_mesh.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.4, 0.35)
	material.roughness = 0.9
	_mesh.material_override = material
	add_child(_mesh)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := SphereShape3D.new()
	shape.radius = 5.0 * scale_factor
	nav_radius = shape.radius
	collision.shape = shape
	add_child(collision)
	mass = 10.0 * scale_factor * scale_factor


## Id of the system this body is in ("" outside a location instance, e.g. a bare test scene).
func _system_id() -> String:
	var n := get_parent()
	while n != null:
		if n is LocationInstance and (n as LocationInstance).definition != null:
			return String(LocationDirectory.system_of((n as LocationInstance).definition.id))
		n = n.get_parent()
	return ""


## Picks the shared mesh: a hash that is the same on every peer (here the spawn position).
func _mesh_pick() -> int:
	return hash(Vector2i(roundi(position.x), roundi(position.z)))


func _destroy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_usec()

	var debris_count := rng.randi_range(_debris_count_min, _debris_count_max)

	for _i in range(debris_count):
		var debris: Node3D = _DEBRIS_SCENE.instantiate()
		var angle := rng.randf() * TAU
		var speed := rng.randf_range(_debris_speed_min, _debris_speed_max)
		debris.velocity = Vector3(cos(angle), 0.0, sin(angle)) * speed \
						+ linear_velocity * 0.3
		debris.velocity.y = 0.0
		debris.lifetime = _debris_lifetime
		debris.global_position = global_position
		# Add as sibling (under the location instance)
		get_parent().add_child(debris)

	if _event_bus:
		# Dedicated VFX request — EffectsService spawns the tier-matched explosion
		# composite. Mirrors how missiles emit missile_detonated for their VFX.
		_event_bus.effect_requested.emit(
			_explosion_effect_by_tier(), global_position, {})
		# Generic broadcast for future audio / physics-impulse consumers.
		_event_bus.explosion_triggered.emit(
			global_position, _explosion_radius_by_tier(), 0.6)

	queue_free()


func _explosion_effect_by_tier() -> String:
	match size_tier:
		"small", "medium", "large":
			return "explosion_%s" % size_tier
	return "explosion_medium"


func _explosion_radius_by_tier() -> float:
	match size_tier:
		"small":
			return 8.0
		"medium":
			return 15.0
		"large":
			return 25.0
	return 15.0
