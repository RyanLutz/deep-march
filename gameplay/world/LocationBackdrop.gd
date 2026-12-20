extends Node3D
class_name LocationBackdrop

## Star lights and background layers of one location (system-locations.md §4.5).
## Child of a LocationInstance: lights and meshes live in that instance's World3D.
## Built once; per frame only each layer root follows the camera (parallax).

const _NEBULA_SHADER := preload("res://gameplay/world/backdrop_nebula.gdshader")
const _DEBRIS_SHADER := preload("res://gameplay/world/backdrop_debris.gdshader")
const _BACKDROP_LAYER := 1 << 1   # visual Layer 2: backdrop pass only (system-camera.md)
## Reference rotation of sky layers: the straight-down camera (§4.5, tilt_follow).
const SKY_REF := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))

static var _corona_noise: NoiseTexture2D = null
static var _nebula_noise: NoiseTexture2D = null

var _lights: Array[DirectionalLight3D] = []
var _light_energy: Array[float] = []
## [root: Node3D, parallax: float, tilt_follow: float] per sky layer.
var _layers: Array = []
## [root, parallax, debris material, mean depth, wrap] per asteroid_field layer (height-scaled).
var _fields: Array = []
var _lag: Dictionary = {}   # field root -> Vector2 parallax lag in screen (camera height) units
var _prev_cam := Vector2.INF
## [material, base values] per dust layer: a hazard zone blends them (sites_hazard.md, HazardFeel).
var _dust: Array = []


## Lights and layers for `def` (kind from ContentRegistry; none = lights only).
func build(def: LocationDefinition, cfg: LocationsConfig) -> void:
	PerformanceMonitor.begin("LocationBackdrop.build")
	var kind: LocationKind = ContentRegistry.location_kinds.get(String(def.kind))
	var bd := def.backdrop
	for l: Dictionary in star_lights(bd, kind, cfg, def.system_id):
		var light := DirectionalLight3D.new()
		light.name = "StarLight%d" % _lights.size()
		light.light_color = l.color
		light.light_energy = l.energy
		light.shadow_enabled = false
		light.layers = 1 | _BACKDROP_LAYER   # a camera uses only lights on its own cull layers: the celestial camera sees layer 2 only
		var dir: Vector3 = l.direction
		light.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.999 else Vector3.FORWARD)
		add_child(light)
		_lights.append(light)
		_light_energy.append(l.energy)
	if kind != null:
		for layer: LocationBackgroundLayer in kind.background_layers:
			var root := Node3D.new()
			root.name = "Layer_%s" % layer.source.get_file().get_basename()
			add_child(root)
			var mat := _build_layer(root, layer, def)
			if mat != null:
				var p := layer.params
				_fields.append([root, layer.parallax, mat,
					(float(p.get("depth_min", 1.0)) + float(p.get("depth_max", 4.0))) * 0.5,
					float(p.get("spread", 12.0)) * 2.0])
				if p.has("emission"):
					_dust.append([mat, {"emission": p.get("emission"), "tumble_speed": float(p.get("tumble_speed", 0.0)),
						"glint_power": float(p.get("glint_power", 1.0)), "pixel_size": float(p.get("pixel_size", 0.0)),
						"drift": Vector3.ZERO, "density": 1.0, "twinkle": 0.0}])
			else:
				_layers.append([root, layer.parallax, layer.tilt_follow])
	if not _dust.is_empty() and DisplayServer.get_name() != "headless":
		GameEventBus.hazard_dust_changed.connect(_on_hazard_dust)
	PerformanceMonitor.end("LocationBackdrop.build")


## Dust under a hazard zone: each value goes from its base toward the zone value by `weight` (0 = base).
func _on_hazard_dust(weight: float, values: Dictionary) -> void:
	for d: Array in _dust:
		var mat := d[0] as ShaderMaterial
		for k: String in values:
			var base = d[1].get(k)
			mat.set_shader_parameter(k, values[k] if base == null else lerp(base, values[k], weight))


## One entry per star: { direction (light travel, unit), energy, color }. Pure (§4.5).
static func star_lights(bd: Dictionary, kind: LocationKind, cfg: LocationsConfig,
		system_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var elev := cfg.light_min_elevation_deg
	if kind != null and kind.override_light_elevation:
		elev = kind.light_min_elevation_deg
	elev = deg_to_rad(minf(elev, 89.0))
	var stars: Array = bd.get("stars", [])
	for i in stars.size():
		var s: Dictionary = stars[i]
		var to_star := _star_offset(bd, s)
		var d := to_star.length()
		var yaw_dir := to_star / d if d > 0.001 else Vector3.FORWARD
		var falloff := 1.0
		if d > cfg.light_reference_distance:
			falloff = maxf(cfg.light_floor, pow(cfg.light_reference_distance / d, 2.0))
		var color := _star_color(s, i, cfg, system_id).lerp(Color.WHITE, cfg.light_color_white_mix)
		out.append({
			"direction": -(yaw_dir * cos(elev) + Vector3.UP * sin(elev)),
			"energy": float(s.get("light_energy", 1.0)) * cfg.light_energy_scale * falloff,
			"color": color,
		})
	return out


## Star position relative to the location origin, map plane.
static func _star_offset(bd: Dictionary, s: Dictionary) -> Vector3:
	var c: Array = bd.get("center", [0.0, 0.0])
	var off: Array = s.get("position_offset", [0.0, 0.0, 0.0])
	return Vector3(float(c[0]) + float(off[0]), 0.0, float(c[1]) + float(off[2]))


static func _star_color(s: Dictionary, index: int, cfg: LocationsConfig, system_id: StringName) -> Color:
	if index == 0:
		for rec: SFStarRecord in StarField.get_destinations():
			if rec.system_id == system_id:
				var t: Dictionary = StarField.get_config().star_types.get(String(rec.star_type), {})
				if t.has("color"):
					return StarFieldAutoload._arr_to_color(t["color"])
				break
	return cfg.star_light_colors.get(String(s.get("star_type", "")), Color.WHITE)


## Builds one layer under `root`. Returns the debris material for an asteroid_field, else null.
func _build_layer(root: Node3D, layer: LocationBackgroundLayer, def: LocationDefinition) -> ShaderMaterial:
	var p := layer.params
	match layer.source:
		"asteroid_field":
			return _asteroid_field(root, p, layer.scale, hash(String(def.id) + ("/dust" if p.has("emission") else "/debris")),
					String(LocationDirectory.system_of(def.id)))
		_:
			if layer.source.begins_with("res://") and ResourceLoader.exists(layer.source):
				var scene := ResourceLoader.load(layer.source) as PackedScene
				if scene != null:
					root.add_child(scene.instantiate())
					return null
			push_warning("[LocationBackdrop] Unknown background layer source '%s'" % layer.source)
	return null


## The system nebula under `root` (same seed for the whole system; SystemSky, system-locations.md
## §4.7). False if it rolled none.
static func build_nebula(root: Node3D, layer: LocationBackgroundLayer, system_id: StringName) -> bool:
	var p := layer.params
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(StarField.get_galaxy_seed()) + String(system_id) + "/nebula")
	if rng.randf() >= float(p.get("chance", 1.0)):
		return false
	var colors: Array = StarField.get_config().nebula_colors
	var col := StarFieldAutoload._arr_to_color(colors[rng.randi() % colors.size()]) \
		if not colors.is_empty() else Color.WHITE
	col.a = rng.randf_range(float(p.get("opacity_min", 0.3)), float(p.get("opacity_max", 0.6)))
	var yaw := rng.randf() * TAU
	var mat := ShaderMaterial.new()
	mat.shader = _NEBULA_SHADER
	mat.set_shader_parameter("nebula_color", col)
	mat.set_shader_parameter("noise_offset", Vector2(rng.randf(), rng.randf()))
	mat.set_shader_parameter("noise_tex", sky_noise(false))
	_sky_quad(root, Vector3(cos(yaw), 0.0, sin(yaw)), p,
		deg_to_rad(float(p.get("angular_radius_deg", 50.0))) * layer.scale, mat)
	return true


## Direction of a sky body in the layer root's space (the root carries the camera basis,
## so this is view space): `offset_deg` from the screen centre, toward the screen side of
## the map yaw (+X = right, -Z = up). Stays on screen at every zoom; never moves.
static func _sky_dir(toward: Vector3, p: Dictionary) -> Vector3:
	var h := Vector3(toward.x, 0.0, toward.z)
	h = h.normalized() if h.length_squared() > 0.000001 else Vector3.FORWARD
	var o := deg_to_rad(float(p.get("offset_deg", 20.0)))
	return Vector3(h.x * sin(o), -h.z * sin(o), -cos(o))


## Quad on the sky sphere, facing the camera.
static func _sky_quad(root: Node3D, toward: Vector3, p: Dictionary, ang_radius: float, mat: Material) -> void:
	var dist := float(p.get("distance", 1.0e6))
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	var size := 2.0 * dist * tan(minf(ang_radius, deg_to_rad(80.0)))
	quad.size = Vector2(size, size)
	mi.mesh = quad
	mi.material_override = mat
	mi.layers = _BACKDROP_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir := _sky_dir(toward, p)
	mi.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), dir * dist)   # faces the camera
	root.add_child(mi)


## Rocks in camera-height units (the root is scaled by the camera height each frame, so the
## field looks the same at every zoom): `depth_min`..`depth_max` below the play plane, in a
## square of side 2 × `spread` that wraps around the camera (debris shader).
func _asteroid_field(root: Node3D, p: Dictionary, scale_mult: float, seed_value: int, system_id: String = "") -> ShaderMaterial:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := int(p.get("count", 300))
	var spread := float(p.get("spread", 12.0))
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = int(p.get("segments", 6))   # one cheap sphere for every rock (system-locations.md §4.5)
	sphere.rings = int(p.get("rings", 3))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var dust := p.has("emission")   # space dust: one flat triangle per speck, facing the camera
	var rock_col: Color = p.get("color", Color(0.22, 0.2, 0.18))
	var mesh: Mesh = sphere
	if not dust and DisplayServer.get_name() != "headless":   # the generated rock of the system, the same maker as the play plane
		var gs: int = StarField.get_galaxy_seed() if StarField != null else 0
		var list := AsteroidMeshBuilder.meshes(system_id, gs, false)
		if not list.is_empty():
			mesh = list[0]
		rock_col = AsteroidMeshBuilder.rock_color(system_id, gs)
	mm.mesh = _dust_triangle() if dust else mesh
	mm.instance_count = count
	for i in count:
		var sz := rng.randf_range(float(p.get("size_min", 0.05)), float(p.get("size_max", 0.3))) * scale_mult
		var b: Basis
		if dust:
			b = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sz)
		else:
			b = Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
			b = b * Basis.from_scale(Vector3(sz * rng.randf_range(0.6, 1.4), sz * rng.randf_range(0.5, 1.0), sz))
		# Root sits at the camera: 1 height unit down is the play plane.
		var pos := Vector3(rng.randf_range(-spread, spread),
			-1.0 - rng.randf_range(float(p.get("depth_min", 1.0)), float(p.get("depth_max", 4.0))),
			rng.randf_range(-spread, spread))
		mm.set_instance_transform(i, Transform3D(b, pos))
	var mat := ShaderMaterial.new()
	mat.shader = _DEBRIS_SHADER
	mat.set_shader_parameter("albedo", rock_col if not dust else p.get("color", Color(0.35, 0.33, 0.31)))
	mat.set_shader_parameter("emission", p.get("emission", Color.BLACK))
	mat.set_shader_parameter("tumble_speed", float(p.get("tumble_speed", 0.0)))
	mat.set_shader_parameter("glint_power", float(p.get("glint_power", 1.0)))
	mat.set_shader_parameter("pixel_size", float(p.get("pixel_size", 0.0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = _BACKDROP_LAYER
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Never culled: the shader moves rocks around the camera, outside the multimesh AABB.
	mmi.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	root.add_child(mmi)
	return mat


## One triangle in the XZ plane, front face up (toward the top-down camera), unit radius.
static func _dust_triangle() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0.0, 0.0, -1.0),
		Vector3(0.866, 0.0, 0.5), Vector3(-0.866, 0.0, 0.5)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Shared noise textures: high frequency for coronae, low for nebulae.
static func sky_noise(corona: bool) -> NoiseTexture2D:
	var cached := _corona_noise if corona else _nebula_noise
	if cached != null:
		return cached
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = 0.5 if corona else 0.012
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4 if corona else 5
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = n
	if corona:
		_corona_noise = tex
	else:
		_nebula_noise = tex
	return tex


## Layer roots follow the camera while this instance is shown (§4.5): parallax 0 = sky
## (position and rotation of the camera: static on screen), 1 = world. asteroid_field roots are also scaled by the camera height; their XZ lag is set
## so rocks move on screen at `parallax` × the play plane's speed.
func _process(_delta: float) -> void:
	if get_tree().root.world_3d != get_world_3d():
		_prev_cam = Vector2.INF   # not shown: no jump when it is shown again
		return
	var cam := get_tree().root.get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var cb := cam.global_basis.orthonormalized()
	for l: Array in _layers:
		(l[0] as Node3D).global_transform = Transform3D(sky_basis(cb, float(l[2])), cp * (1.0 - float(l[1])))
	var h := maxf(cp.y, 1.0)
	var cxz := Vector2(cp.x, cp.z)
	var dc := Vector2.ZERO if _prev_cam == Vector2.INF else cxz - _prev_cam
	_prev_cam = cxz
	for f: Array in _fields:
		var k := minf(float(f[1]) * (1.0 + float(f[3])), 1.0)
		var root := f[0] as Node3D
		var wrap := float(f[4])
		# Lag in screen units: zoom never moves the rocks, panning moves them opposite to the camera.
		var lag: Vector2 = _lag.get(root, Vector2.ZERO) - dc * (k / h)
		lag = Vector2(fposmod(lag.x + wrap * 0.5, wrap) - wrap * 0.5, fposmod(lag.y + wrap * 0.5, wrap) - wrap * 0.5)
		_lag[root] = lag
		root.global_position = Vector3(cp.x + lag.x * h, cp.y, cp.z + lag.y * h)
		root.scale = Vector3.ONE * h
		(f[2] as ShaderMaterial).set_shader_parameter("wrap_size", wrap * h)


## Sky-layer root rotation (§4.5): between the straight-down reference (0, world-fixed like the
## stars) and the camera rotation (1, fixed on screen).
static func sky_basis(camera_basis: Basis, tilt_follow: float) -> Basis:
	return SKY_REF.slerp(camera_basis, clampf(tilt_follow, 0.0, 1.0))


## Galaxy-map crossfade hook (GameCamera._set_sun_alpha): 1 = fully lit, 0 = dark.
func set_fade_alpha(a: float) -> void:
	for i in _lights.size():
		_lights[i].light_energy = _light_energy[i] * clampf(a, 0.0, 1.0)
