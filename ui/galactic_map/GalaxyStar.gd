class_name GalaxyStar
extends Area3D

## Pick target for a billboard-rendered galaxy star (system-galaxy_map.md §6).
## The GalaxyBillboardField draws the star; GalaxyMapUI draws its markers in screen space.
## This node only gives hover and click a collision sphere.

## Collision sphere larger than the billboard so hovering is comfortable: at most this × the star radius.
const HOVER_SPHERE_FACTOR := 6.0
## Sphere radius per unit of focus depth, so it keeps its screen size when zoomed in (§6).
const HOVER_RADIUS_PER_DEPTH := 0.06

var star_record: SFStarRecord

static var _config_loaded: bool = false
static var _mesh_star_radius: float = 0.5
static var _shape: SphereShape3D   # shared by every GalaxyStar; radius follows the zoom


func _ready() -> void:
	if not _config_loaded:
		var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
		if world_cfg != null and world_cfg.galaxy_scene != null:
			_mesh_star_radius = world_cfg.galaxy_scene.mesh_star_radius
		_config_loaded = true
	if _shape == null:
		_shape = SphereShape3D.new()
		_shape.radius = _mesh_star_radius * HOVER_SPHERE_FACTOR
	$CollisionShape3D.shape = _shape


## Called by GalaxyContainer each frame in the map with the focus depth.
static func set_focus_depth(depth: float) -> void:
	if _shape != null:
		_shape.radius = minf(depth * HOVER_RADIUS_PER_DEPTH, _mesh_star_radius * HOVER_SPHERE_FACTOR)


func setup(record: SFStarRecord) -> void:
	star_record = record
