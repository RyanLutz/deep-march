extends RefCounted
class_name AsteroidMeshBuilder

## Asteroid meshes from a signed distance field (system-asteroids.md). Pure: seed -> mesh arrays, with
## surface nets on the CPU. The meshes of a system are built once on the WorkerThreadPool and cached by
## system id + galaxy seed + variant. Server and clients build the same shapes from the same seed.
## Unit radius 1 (bounding sphere). Vertex colour: R = metal_mask, G = vein_mask, B = crystal (strange).

const CONFIG_PATH := "res://data/asteroid_gen.tres"
const SHADER_PATH := "res://gameplay/world/asteroid_rock.gdshader"

## Surface nets: the 12 edges of a cell as corner index pairs; corners are x + 2y + 4z.
const _EDGES: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(2, 3), Vector2i(4, 5), Vector2i(6, 7),
	Vector2i(0, 2), Vector2i(1, 3), Vector2i(4, 6), Vector2i(5, 7),
	Vector2i(0, 4), Vector2i(1, 5), Vector2i(2, 6), Vector2i(3, 7)]

static var _config: AsteroidGenConfig
static var _material: ShaderMaterial
static var _cache: Dictionary = {}   # key -> entry {arrays, meshes, group, count, done, done_ms, t0_ms, mutex}
static var _shapes: Dictionary = {}  # "<mesh id>/<size>" -> ConvexPolygonShape3D
## Wall time of the last finished build (request to last mesh), for the lab and checks.
static var last_build_ms: float = 0.0
static var last_tris: int = 0


static func config() -> AsteroidGenConfig:
	if _config == null:
		_config = ResourceLoader.load(CONFIG_PATH) if ResourceLoader.exists(CONFIG_PATH) else AsteroidGenConfig.new()
	return _config


## Reads the config file again (lab: edited in the inspector and saved) and drops every cache.
static func reload_config() -> void:
	clear()
	_config = ResourceLoader.load(CONFIG_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) if ResourceLoader.exists(CONFIG_PATH) \
			else AsteroidGenConfig.new()


static func clear() -> void:
	wait_all()
	_cache.clear()
	_shapes.clear()
	_material = null


## The one shared material (look values from the config; per-instance values: apply_look).
static func material() -> ShaderMaterial:
	if _material == null:
		var c := config()
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH)
		for k in ["metal_color", "rock_roughness", "ice_roughness", "metal_roughness", "metal_metallic",
				"metal_edge", "metal_full", "detail_scale", "detail_strength", "bump_strength"]:
			_material.set_shader_parameter(k, c.get(k))
	return _material


## Per-instance look on a MeshInstance3D drawing one of the meshes: type "rock", "ice" or "strange".
static func apply_look(mi: MeshInstance3D, type: String, richness: float) -> void:
	if DisplayServer.get_name() == "headless":
		return   # dedicated server and headless checks draw nothing
	var c := config()
	var col := c.rock_color
	var metal := 1.0
	var gloss := 0.0
	var glow := 0.0
	match type:
		"ice":
			col = c.ice_color
			metal = 0.0
			gloss = 1.0
		"strange":
			col = c.strange_color
			metal = 0.0
			glow = c.vein_glow
	mi.set_instance_shader_parameter(&"richness", clampf(richness, 0.0, 1.0))
	mi.set_instance_shader_parameter(&"type_color", col)
	mi.set_instance_shader_parameter(&"metal_gain", metal)
	mi.set_instance_shader_parameter(&"gloss", gloss)
	mi.set_instance_shader_parameter(&"vein_color", c.vein_color)
	mi.set_instance_shader_parameter(&"vein_glow", glow)


# ─── Cache and worker threads ────────────────────────────────────────────────

static func mesh_seed(galaxy_seed: int, system_id: String, i: int) -> int:
	return hash([galaxy_seed, system_id, "/asteroid_meshes", i]) & 0x7fffffff


## Starts the build of the system's meshes (a no-op when cached or running).
static func request(system_id: String, galaxy_seed: int, strange: bool = false) -> void:
	var c := config()
	var seeds: Array = []
	for i in c.mesh_count:
		seeds.append(mesh_seed(galaxy_seed, system_id, i))
	_request("%s|%d|%s" % [system_id, galaxy_seed, "strange" if strange else "normal"], seeds, c.grid_n, strange)


## Warp started toward `system_id`: builds its meshes during the charge so the arrival does not wait.
## The strange set only when the system has a strange planet (it is built on first use otherwise).
static func prefetch(system_id: String, galaxy_seed: int) -> void:
	request(system_id, galaxy_seed, false)
	if SiteGenerator.has_strange_planet(system_id):
		request(system_id, galaxy_seed, true)


## Waits for the builds of one system only (a prefetch of another system keeps running).
static func wait_system(system_id: String) -> void:
	for k: String in _cache.keys():
		if k.begins_with(system_id + "|"):
			_collect(k)


## The system's shared meshes (waits for the build; starts it when needed).
static func meshes(system_id: String, galaxy_seed: int, strange: bool = false) -> Array:
	request(system_id, galaxy_seed, strange)
	return _collect("%s|%d|%s" % [system_id, galaxy_seed, "strange" if strange else "normal"])


## The unique mesh of a very large asteroid: own seed hash(site_key), larger grid.
static func large_mesh(site_key: String, galaxy_seed: int, strange: bool = false) -> ArrayMesh:
	var key := "large|%s|%d|%s" % [site_key, galaxy_seed, "strange" if strange else "normal"]
	_request(key, [hash([galaxy_seed, site_key]) & 0x7fffffff], config().grid_n_large, strange)
	return _collect(key)[0]


static func _request(key: String, seeds: Array, grid: int, strange: bool) -> void:
	if _cache.has(key):
		return
	var cfg := config()
	var entry := {"arrays": [], "meshes": [], "group": -1, "count": seeds.size(), "done": 0,
			"done_ms": 0, "t0_ms": Time.get_ticks_msec(), "mutex": Mutex.new()}
	(entry.arrays as Array).resize(seeds.size())
	_cache[key] = entry
	if PerformanceMonitor != null:
		PerformanceMonitor.begin("Asteroids.build_meshes")
	entry.group = WorkerThreadPool.add_group_task(func(i: int) -> void:
		var a := build_arrays(int(seeds[i]), cfg, strange, grid)
		var arrays: Array = entry.arrays
		arrays[i] = a
		var m: Mutex = entry.mutex
		m.lock()
		entry.done += 1
		if entry.done == entry.count:
			entry.done_ms = Time.get_ticks_msec()
		m.unlock(), seeds.size(), -1, false, "AsteroidMeshes")


static func _collect(key: String) -> Array:
	var entry: Dictionary = _cache[key]
	if entry.group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(entry.group)
		entry.group = -1
		var tris := 0
		for a: Array in entry.arrays:
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			m.surface_set_material(0, material())
			entry.meshes.append(m)
			tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		last_build_ms = float(entry.done_ms - entry.t0_ms)
		last_tris = tris
		entry.arrays = []
		if PerformanceMonitor != null:
			PerformanceMonitor.end("Asteroids.build_meshes")
	return entry.meshes


## Waits for every running build.
static func wait_all() -> void:
	for k: String in _cache.keys():
		_collect(k)


## Convex collision shape of `mesh` at world size `size` (mesh radius 1 x size), one per (mesh, size),
## shared by the bodies (physics shapes do not scale).
static func shape_for(mesh: ArrayMesh, size: float) -> ConvexPolygonShape3D:
	var key := "%d/%f" % [mesh.get_instance_id(), size]
	if not _shapes.has(key):
		var base := mesh.create_convex_shape(true, config().convex_simplify) as ConvexPolygonShape3D
		var s := ConvexPolygonShape3D.new()
		var pts := base.points
		for i in pts.size():
			pts[i] *= size
		s.points = pts
		_shapes[key] = s
	return _shapes[key]


# ─── The field ───────────────────────────────────────────────────────────────

class Field extends RefCounted:
	var cfg: AsteroidGenConfig
	var radii := Vector3.ONE
	var lumps: Array = []     # [centre, radii]
	var craters: Array = []   # [centre, radius]
	var spikes: Array = []    # [a, b, radius]
	var n_coarse := FastNoiseLite.new()
	var n_fine := FastNoiseLite.new()
	var n_metal := FastNoiseLite.new()
	var n_vein := FastNoiseLite.new()
	var margin := 0.0   # beyond this distance the noise cannot change the sign

	func _init(c: AsteroidGenConfig, mesh_seed: int, strange: bool, cell: float) -> void:
		cfg = c
		var rng := RandomNumberGenerator.new()
		rng.seed = mesh_seed
		var r := Vector3(1.0, 1.0 / rng.randf_range(1.0, c.axis_ratio_max), 1.0 / rng.randf_range(1.0, c.axis_ratio_max))
		var perm := [r.x, r.y, r.z]
		for i in 3:   # shuffle the axes
			var j := rng.randi_range(i, 2)
			var tmp: float = perm[i]
			perm[i] = perm[j]
			perm[j] = tmp
		radii = Vector3(perm[0], perm[1], perm[2]) * c.base_radius
		var lump_n := rng.randi_range(1, c.lump_max) if c.lump_max > 0 else 0
		for i in lump_n:
			var dir := _dir(rng)
			var lr := c.base_radius * rng.randf_range(c.lump_radius_min, c.lump_radius_max)
			lumps.append([_on_ellipsoid(dir) * rng.randf_range(c.lump_offset_min, c.lump_offset_max),
					Vector3(lr, lr * rng.randf_range(0.7, 1.0), lr * rng.randf_range(0.7, 1.0))])
		for i in c.crater_count:
			craters.append([_on_ellipsoid(_dir(rng)), c.base_radius * rng.randf_range(c.crater_radius_min, c.crater_radius_max)])
		if strange:
			for i in c.spike_count:
				var dir := _dir(rng)
				var a := _on_ellipsoid(dir) * 0.8
				spikes.append([a, a + dir * rng.randf_range(c.spike_length_min, c.spike_length_max), c.spike_radius])
		for n: Array in [[n_coarse, c.noise_scale, 1], [n_fine, c.noise_scale_fine, 2], [n_metal, c.metal_scale, 3], [n_vein, c.vein_scale, 4]]:
			var fn: FastNoiseLite = n[0]
			fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			fn.frequency = float(n[1])
			fn.seed = (mesh_seed + int(n[2]) * 7919) & 0x7fffffff
		n_metal.fractal_type = FastNoiseLite.FRACTAL_FBM
		n_metal.fractal_octaves = 2
		margin = c.noise_amp + c.noise_amp_fine + 2.0 * cell

	static func _dir(rng: RandomNumberGenerator) -> Vector3:
		var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn())
		return v.normalized() if v.length() > 0.001 else Vector3.UP

	## The point of the base ellipsoid along `dir`.
	func _on_ellipsoid(dir: Vector3) -> Vector3:
		return dir / (dir / radii).length()

	static func ellipsoid(p: Vector3, r: Vector3) -> float:
		var k0 := (p / r).length()
		var k1 := (p / (r * r)).length()
		return k0 * (k0 - 1.0) / maxf(k1, 0.0001)

	static func smin(a: float, b: float, k: float) -> float:
		var h := maxf(k - absf(a - b), 0.0) / k
		return minf(a, b) - h * h * k * 0.25

	## Body without noise: base, lumps, craters.
	func body(p: Vector3) -> float:
		var d := ellipsoid(p, radii)
		for l: Array in lumps:
			d = smin(d, ellipsoid(p - (l[0] as Vector3), l[1] as Vector3), cfg.lump_smooth)
		for c: Array in craters:
			d = -smin(-d, (p - (c[0] as Vector3)).length() - float(c[1]), cfg.crater_smooth)
		return d

	func spike_d(p: Vector3) -> float:
		var d := 1e9
		for s: Array in spikes:
			var a: Vector3 = s[0]
			var ba: Vector3 = (s[1] as Vector3) - a
			var pa := p - a
			var t := clampf(pa.dot(ba) / ba.length_squared(), 0.0, 1.0)
			# a cone: the radius shrinks to a fifth at the tip
			d = minf(d, (pa - ba * t).length() - float(s[2]) * (1.0 - 0.8 * t))
		return d

	## Surface distance. Noise only near the surface (the sign is safe beyond `margin`).
	func sdf(p: Vector3) -> float:
		var d := body(p)
		if absf(d) < margin:
			d += n_coarse.get_noise_3dv(p) * cfg.noise_amp + n_fine.get_noise_3dv(p) * cfg.noise_amp_fine
		if not spikes.is_empty():
			d = smin(d, spike_d(p), cfg.lump_smooth * 0.5)
		return d

	func gradient(p: Vector3, e: float) -> Vector3:
		return Vector3(
			sdf(p + Vector3(e, 0, 0)) - sdf(p - Vector3(e, 0, 0)),
			sdf(p + Vector3(0, e, 0)) - sdf(p - Vector3(0, e, 0)),
			sdf(p + Vector3(0, 0, e)) - sdf(p - Vector3(0, 0, e))).normalized()


# ─── Surface nets ────────────────────────────────────────────────────────────

## Mesh arrays (ARRAY_VERTEX, NORMAL, COLOR, INDEX) of the asteroid of `mesh_seed`. Pure and thread safe.
static func build_arrays(mesh_seed: int, cfg: AsteroidGenConfig, strange: bool, n: int) -> Array:
	var h := cfg.domain / n
	var org := -0.5 * cfg.domain
	var f := Field.new(cfg, mesh_seed, strange, h)
	var m := n + 1
	var vals := PackedFloat32Array()
	vals.resize(m * m * m)
	var i := 0
	for z in m:
		for y in m:
			for x in m:
				vals[i] = f.sdf(Vector3(org + x * h, org + y * h, org + z * h))
				i += 1

	var cell_vert := PackedInt32Array()
	cell_vert.resize(n * n * n)
	cell_vert.fill(-1)
	var verts := PackedVector3Array()
	var cv: Array[float] = [0, 0, 0, 0, 0, 0, 0, 0]
	for z in n:
		for y in n:
			for x in n:
				var mask := 0
				for c in 8:
					var v := vals[(x + (c & 1)) + m * ((y + ((c >> 1) & 1)) + m * (z + ((c >> 2) & 1)))]
					cv[c] = v
					if v < 0.0:
						mask |= 1 << c
				if mask == 0 or mask == 255:
					continue
				var sum := Vector3.ZERO
				var cnt := 0
				for e in _EDGES:
					var a := cv[e.x]
					var b := cv[e.y]
					if (a < 0.0) != (b < 0.0):
						var t := a / (a - b)
						var ca := Vector3(e.x & 1, (e.x >> 1) & 1, (e.x >> 2) & 1)
						var cb := Vector3(e.y & 1, (e.y >> 1) & 1, (e.y >> 2) & 1)
						sum += ca.lerp(cb, t)
						cnt += 1
				cell_vert[x + n * (y + n * z)] = verts.size()
				verts.append(Vector3(org + x * h, org + y * h, org + z * h) + sum / cnt * h)

	var idx := PackedInt32Array()
	for z in range(1, n):
		for y in range(1, n):
			for x in range(0, n):   # edge along +X
				_quad(vals, m, x, y, z, 0, n, cell_vert, verts, idx)
	for z in range(1, n):
		for y in range(0, n):
			for x in range(1, n):   # edge along +Y
				_quad(vals, m, x, y, z, 1, n, cell_vert, verts, idx)
	for z in range(0, n):
		for y in range(1, n):
			for x in range(1, n):   # edge along +Z
				_quad(vals, m, x, y, z, 2, n, cell_vert, verts, idx)

	# Normals from the gradient, material masks.
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	normals.resize(verts.size())
	colors.resize(verts.size())
	for k in verts.size():
		var p := verts[k]
		normals[k] = f.gradient(p, h * 0.5)
		var metal := clampf(0.5 + f.n_metal.get_noise_3dv(p) * 0.5 * cfg.metal_contrast, 0.0, 1.0)
		var vein := 0.0
		var crystal := 0.0
		if strange:
			vein = 1.0 - smoothstep(0.0, cfg.vein_width, absf(f.n_vein.get_noise_3dv(p)))
			if not f.spikes.is_empty():
				crystal = clampf((f.body(p) - f.spike_d(p)) * cfg.crystal_blend, 0.0, 1.0)
		colors[k] = Color(metal, vein, crystal, 1.0)

	# A twisted quad can leave one triangle facing inward (a hole when back faces are culled): turn each
	# triangle to face along the mean of its vertex normals.
	for t in idx.size() / 3:
		var i0 := idx[t * 3]
		var i1 := idx[t * 3 + 1]
		var i2 := idx[t * 3 + 2]
		if (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0]).dot(normals[i0] + normals[i1] + normals[i2]) > 0.0:
			idx[t * 3 + 1] = i2
			idx[t * 3 + 2] = i1

	# Centre on the vertex mean, scale to bounding radius 1.
	var mean := Vector3.ZERO
	for p in verts:
		mean += p
	mean /= maxf(verts.size(), 1)
	var rmax := 0.0001
	for k in verts.size():
		verts[k] -= mean
		rmax = maxf(rmax, verts[k].length())
	for k in verts.size():
		verts[k] /= rmax

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


## A quad around the grid edge from sample (x,y,z) along `axis` when the surface crosses it.
static func _quad(vals: PackedFloat32Array, m: int, x: int, y: int, z: int, axis: int, n: int,
		cell_vert: PackedInt32Array, verts: PackedVector3Array, idx: PackedInt32Array) -> void:
	var a := vals[x + m * (y + m * z)]
	var b: float
	var c: Array   # the four cells around the edge
	match axis:
		0:
			b = vals[(x + 1) + m * (y + m * z)]
			c = [cell_vert[x + n * ((y - 1) + n * (z - 1))], cell_vert[x + n * (y + n * (z - 1))],
					cell_vert[x + n * (y + n * z)], cell_vert[x + n * ((y - 1) + n * z)]]
		1:
			b = vals[x + m * ((y + 1) + m * z)]
			c = [cell_vert[(x - 1) + n * (y + n * (z - 1))], cell_vert[(x - 1) + n * (y + n * z)],
					cell_vert[x + n * (y + n * z)], cell_vert[x + n * (y + n * (z - 1))]]
		_:
			b = vals[x + m * (y + m * (z + 1))]
			c = [cell_vert[(x - 1) + n * ((y - 1) + n * z)], cell_vert[x + n * ((y - 1) + n * z)],
					cell_vert[x + n * (y + n * z)], cell_vert[(x - 1) + n * (y + n * z)]]
	if (a < 0.0) == (b < 0.0):
		return
	for v: int in c:
		if v < 0:
			return
	var outward := Vector3.ZERO
	outward[axis] = 1.0 if a < 0.0 else -1.0
	var v0: Vector3 = verts[c[0]]
	# Godot front faces are clockwise: the triangle normal points against the outward direction.
	var flip := (verts[c[1]] - v0).cross(verts[c[2]] - v0).dot(outward) > 0.0
	if flip:
		idx.append_array([c[0], c[2], c[1], c[0], c[3], c[2]])
	else:
		idx.append_array([c[0], c[1], c[2], c[0], c[2], c[3]])
