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
static var _rock_colors: Dictionary = {}   # "<system>|<seed>" -> Color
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
	_rock_colors.clear()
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
		_material.set_shader_parameter(&"shell_mode", 1 if c.mesher == AsteroidGenConfig.Mesher.RADIAL_TWO_SHELL else 0)
		_material.set_shader_parameter(&"shell_lift", c.metal_amplitude * (c.metal_threshold - c.metal_full) + c.metal_min_offset)
	return _material


## Per-instance look on a MeshInstance3D drawing one of the meshes: type "rock", "ice", "strange" or "crystalline".
## System rock colour (system-asteroids.md): two palette entries mixed and jittered, from the system seed.
static func rock_color(system_id: String, galaxy_seed: int) -> Color:
	var key := "%s|%d" % [system_id, galaxy_seed]
	if _rock_colors.has(key):
		return _rock_colors[key]
	var c := config()
	var out := c.rock_color
	if system_id != "" and not c.rock_palette.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([galaxy_seed, system_id, "/rock_color"])
		var a: Color = c.rock_palette[rng.randi() % c.rock_palette.size()]
		var b: Color = c.rock_palette[rng.randi() % c.rock_palette.size()]
		var m := a.lerp(b, rng.randf())
		var h := fposmod(m.h + rng.randf_range(-1.0, 1.0) * c.rock_hue_jitter, 1.0)
		var s := clampf(m.s * (1.0 + rng.randf_range(-1.0, 1.0) * c.rock_sat_jitter), 0.0, 0.5)
		var v := clampf(m.v * (1.0 + rng.randf_range(-1.0, 1.0) * c.rock_val_jitter), 0.10, 0.34)
		out = Color.from_hsv(h, s, v)
	_rock_colors[key] = out
	return out


## `rock`: the system rock colour for type "rock" (alpha 0 = the config colour).
## Types drawn with the crystal mesh set (the strange set).
static func has_crystals(type: String) -> bool:
	return type == "strange" or type == "crystalline"


static func apply_look(mi: MeshInstance3D, type: String, richness: float, rock: Color = Color(0, 0, 0, 0)) -> void:
	if DisplayServer.get_name() == "headless":
		return   # dedicated server and headless checks draw nothing
	var c := config()
	var col := c.rock_color if rock.a <= 0.0 else rock
	var metal := 1.0
	var gloss := 0.0
	var glow := 0.0
	var vein := c.vein_color
	var crystal_gain := 0.35
	var sink := 0.0
	match type:
		"ice":
			col = c.ice_color
			metal = 0.0
			gloss = 1.0
		"strange":
			col = c.strange_color
			metal = 0.0
			glow = c.vein_glow
		"crystalline":   # plain crystals in the system rock, no glow (system-mining.md §4.5)
			col = col.lerp(c.crystal_color, c.crystal_tint)
			metal = 0.0
			vein = c.crystal_color
			crystal_gain = 1.0
			sink = c.crystal_sink
	mi.set_instance_shader_parameter(&"richness", clampf(richness, 0.0, 1.0))
	mi.set_instance_shader_parameter(&"type_color", col)
	mi.set_instance_shader_parameter(&"metal_gain", metal)
	mi.set_instance_shader_parameter(&"gloss", gloss)
	mi.set_instance_shader_parameter(&"vein_color", vein)
	mi.set_instance_shader_parameter(&"vein_glow", glow)
	mi.set_instance_shader_parameter(&"crystal_gain", crystal_gain)
	mi.set_instance_shader_parameter(&"crystal_sink", sink)


## The drawn surface of a generated mesh at unit radius, as a triangle list: for collision and for
## fitting things to a very large asteroid. The two-shell metal shell is lifted as the shader does it.
static func surface_faces(mesh: ArrayMesh, richness: float) -> PackedVector3Array:
	var a := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var mat := material()
	if int(mat.get_shader_parameter(&"shell_mode")) == 1:
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var lift := float(mat.get_shader_parameter(&"shell_lift")) * richness
		for i in verts.size():
			if col[i].a > 0.5 and col[i].b < 0.5:
				verts[i] += verts[i].normalized() * lift * uv[i].x
	var out := PackedVector3Array()
	for i: int in a[Mesh.ARRAY_INDEX]:
		out.append(verts[i])
	return out


# ─── Cache and worker threads ────────────────────────────────────────────────

static func mesh_seed(galaxy_seed: int, system_id: String, i: int) -> int:
	return hash([galaxy_seed, system_id, "/asteroid_meshes", i]) & 0x7fffffff


## Starts the build of the system's meshes (a no-op when cached or running).
static func request(system_id: String, galaxy_seed: int, strange: bool = false) -> void:
	var c := config()
	var seeds: Array = []
	for i in c.mesh_count:
		seeds.append(mesh_seed(galaxy_seed, system_id, i))
	_request("%s|%d|%s" % [system_id, galaxy_seed, "strange" if strange else "normal"], seeds, false, strange)


## Warp started toward `system_id`: builds its meshes during the charge so the arrival does not wait.
## Both sets: rocks with crystalline ore use the crystal set (system-mining.md §4.5).
static func prefetch(system_id: String, galaxy_seed: int) -> void:
	request(system_id, galaxy_seed, false)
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
	_request(key, [hash([galaxy_seed, site_key]) & 0x7fffffff], true, strange)
	return _collect(key)[0]


static func _request(key: String, seeds: Array, large: bool, strange: bool) -> void:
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
		var d := build_data(int(seeds[i]), cfg, strange, large)
		var arrays: Array = entry.arrays
		arrays[i] = d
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
		for d: Dictionary in entry.arrays:
			var a: Array = d.arrays
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], d.lods)
			m.surface_set_material(0, material())
			if not (d.hull as PackedVector3Array).is_empty():
				m.set_meta(&"hull", d.hull)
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
## shared by the bodies (physics shapes do not scale). Hull of at most hull_points_max support points;
## `full` (or hull_points_max 0): the full convex hull of the mesh.
static func shape_for(mesh: ArrayMesh, size: float, full: bool = false) -> ConvexPolygonShape3D:
	var key := "%d/%f/%s" % [mesh.get_instance_id(), size, full]
	if not _shapes.has(key):
		var pts: PackedVector3Array
		if not full and mesh.has_meta(&"hull"):
			pts = mesh.get_meta(&"hull")
		else:
			pts = (mesh.create_convex_shape(true, config().convex_simplify and not full) as ConvexPolygonShape3D).points
		var s := ConvexPolygonShape3D.new()
		pts = pts.duplicate()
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
	var rock_a: FastNoiseLite
	var rock_b: FastNoiseLite
	var metal_a: FastNoiseLite
	var metal_b: FastNoiseLite
	var n_vein := FastNoiseLite.new()
	var use_spikes := true   # false: the SDF has no spikes (two-shell crystals are their own shell)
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
		var sd := func(k: int) -> int: return (mesh_seed + k * 7919) & 0x7fffffff
		rock_a = c.rock_noise.layer_a.make_noise(sd.call(1))
		rock_b = c.rock_noise.layer_b.make_noise(sd.call(2))
		metal_a = c.metal_noise.layer_a.make_noise(sd.call(3))
		metal_b = c.metal_noise.layer_b.make_noise(sd.call(5))
		n_vein.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n_vein.frequency = c.vein_scale
		n_vein.seed = sd.call(4)
		margin = c.rock_noise.bound() + 2.0 * cell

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
			d += cfg.rock_noise.value(p, rock_a, rock_b)
		if use_spikes and not spikes.is_empty():
			d = smin(d, spike_d(p), cfg.lump_smooth * 0.5)
		return d

	## Metal height 0..1 at p (metal noise shell, contrast).
	func metal_at(p: Vector3) -> float:
		return clampf(0.5 + cfg.metal_noise.value(p, metal_a, metal_b) * 0.5 * cfg.metal_contrast, 0.0, 1.0)

	func gradient(p: Vector3, e: float) -> Vector3:
		return Vector3(
			sdf(p + Vector3(e, 0, 0)) - sdf(p - Vector3(e, 0, 0)),
			sdf(p + Vector3(0, e, 0)) - sdf(p - Vector3(0, e, 0)),
			sdf(p + Vector3(0, 0, e)) - sdf(p - Vector3(0, 0, e))).normalized()


# ─── Surface nets ────────────────────────────────────────────────────────────

## Cells per side of the surface nets meshers (large: a very large asteroid).
static func grid_for(cfg: AsteroidGenConfig, large: bool) -> int:
	if large:
		return cfg.grid_n_large
	return cfg.grid_n_lod if cfg.mesher == AsteroidGenConfig.Mesher.SURFACE_NETS_LOD else cfg.grid_n


## Mesh arrays (ARRAY_VERTEX, NORMAL, COLOR, INDEX; two-shell also TEX_UV) of the asteroid of `mesh_seed`,
## by cfg.mesher. `n`: surface nets cells (-1 = from the config). Pure and thread safe.
static func build_arrays(mesh_seed: int, cfg: AsteroidGenConfig, strange: bool, n: int = -1, large: bool = false) -> Array:
	return _build(mesh_seed, cfg, strange, n, large).arrays


## Everything one mesh needs: {arrays, lods (key -> index array), hull (collision points, empty = full hull),
## envelope (the points the hull is taken from)}. Pure and thread safe.
static func build_data(mesh_seed: int, cfg: AsteroidGenConfig, strange: bool, large: bool = false) -> Dictionary:
	var d := _build(mesh_seed, cfg, strange, -1, large)
	d["lods"] = {} if cfg.mesher == AsteroidGenConfig.Mesher.SURFACE_NETS else make_lods(d.arrays, cfg)
	d["hull"] = hull_points(d.envelope, cfg.hull_points_max)
	return d


static func _build(mesh_seed: int, cfg: AsteroidGenConfig, strange: bool, n: int, large: bool) -> Dictionary:
	match cfg.mesher:
		AsteroidGenConfig.Mesher.RADIAL_LOD:
			return _build_radial(mesh_seed, cfg, strange, false, large)
		AsteroidGenConfig.Mesher.RADIAL_TWO_SHELL:
			return _build_radial(mesh_seed, cfg, strange, true, large)
	var a := _build_nets(mesh_seed, cfg, strange, grid_for(cfg, large) if n < 0 else n)
	return {"arrays": a, "envelope": a[Mesh.ARRAY_VERTEX]}


static func _build_nets(mesh_seed: int, cfg: AsteroidGenConfig, strange: bool, n: int) -> Array:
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
		colors[k] = _vertex_color(f, p, cfg, strange, 1.0)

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


## Vertex colour: R metal mask, G vein, B crystal, A shell id (1 outside the two-shell mesher).
static func _vertex_color(f: Field, p: Vector3, cfg: AsteroidGenConfig, strange: bool, shell: float) -> Color:
	var metal := f.metal_at(p)
	var vein := 0.0
	var crystal := 0.0
	if strange:
		vein = 1.0 - smoothstep(0.0, cfg.vein_width, absf(f.n_vein.get_noise_3dv(p)))
		if not f.spikes.is_empty() and f.use_spikes:
			crystal = clampf((f.body(p) - f.spike_d(p)) * cfg.crystal_blend, 0.0, 1.0)
	return Color(metal, vein, crystal, shell)


# ─── Radial meshers (radial_lod, radial_two_shell) ───────────────────────────

const _TRACE_STEP := 0.8      # sphere tracing: fraction of the distance taken per step
const _TRACE_EPS := 0.0005    # a ray point this close to the surface is on it
const _TRACE_ITER := 48
const _NEWTON_ITER := 8
const _GRAD_EPS := 0.03


## Radius where the ray of `dir` meets the surface (the outermost crossing). r0 > 0: Newton steps from there
## first (neighbour estimate), then sphere tracing from outside.
static func _trace(f: Field, dir: Vector3, r0: float = -1.0) -> float:
	if r0 > 0.0:
		var r := r0
		for i in _NEWTON_ITER:
			var d := f.sdf(dir * r)
			if absf(d) < _TRACE_EPS:
				return r
			r = maxf(r - d, 0.05)
	var start := f.cfg.domain * 0.87
	var r := start
	var prev := start
	var d := 0.0
	for i in _TRACE_ITER:
		d = f.sdf(dir * r)
		if d < _TRACE_EPS:
			break
		prev = r
		r = maxf(r - d * _TRACE_STEP, 0.05)
	if d < -_TRACE_EPS:   # overshot into the body: bisect between the last outside point and this one
		var lo := r
		var hi := prev
		for i in 10:
			var mid := (lo + hi) * 0.5
			if f.sdf(dir * mid) < 0.0:
				lo = mid
			else:
				hi = mid
		r = (lo + hi) * 0.5
	return r


## Icosphere of `level` subdivisions: {dirs, tris}. Triangles are clockwise seen from outside (Godot front).
static func _icosphere(level: int) -> Dictionary:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var dirs := PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in dirs.size():
		dirs[i] = dirs[i].normalized()
	var tris := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2,
			10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	if (dirs[tris[1]] - dirs[tris[0]]).cross(dirs[tris[2]] - dirs[tris[0]]).dot(dirs[tris[0]]) > 0.0:
		for k in tris.size() / 3:   # counter clockwise from outside: turn them
			var tmp := tris[k * 3 + 1]
			tris[k * 3 + 1] = tris[k * 3 + 2]
			tris[k * 3 + 2] = tmp
	for l in level:
		var cache: Dictionary = {}
		var out := PackedInt32Array()
		for k in tris.size() / 3:
			var v: Array[int] = [tris[k * 3], tris[k * 3 + 1], tris[k * 3 + 2]]
			var m: Array[int] = [0, 0, 0]
			for e in 3:
				var a := v[e]
				var b := v[(e + 1) % 3]
				var key := (mini(a, b) << 20) | maxi(a, b)
				if not cache.has(key):
					cache[key] = dirs.size()
					dirs.append((dirs[a] + dirs[b]).normalized())
				m[e] = cache[key]
			out.append_array([v[0], m[0], m[2], m[0], v[1], m[1], m[2], m[1], v[2], m[0], m[1], m[2]])
		tris = out
	return {"dirs": dirs, "tris": tris}


## A radial shell: icosphere of `level`, each vertex on the surface along its ray, then adaptive refinement:
## an edge whose midpoint (moved to the surface) is further than adapt_tolerance from the linear midpoint is
## split, up to adapt_max_level times or `tri_cap` triangles. {dirs, pos, tris}
static func _radial_shell(f: Field, cfg: AsteroidGenConfig, level: int, tri_cap: int) -> Dictionary:
	var ico := _icosphere(level)
	var dirs: PackedVector3Array = ico.dirs
	var tris: PackedInt32Array = ico.tris
	var pos := PackedVector3Array()
	pos.resize(dirs.size())
	for i in dirs.size():
		pos[i] = dirs[i] * _trace(f, dirs[i])
	for round in cfg.adapt_max_level:
		if tris.size() / 3 > tri_cap:
			break
		var split: Dictionary = {}   # edge key -> new vertex, or -1 (kept)
		var any := false
		for k in tris.size():
			var a := tris[k]
			var b := tris[k - k % 3 + (k % 3 + 1) % 3]
			var key := (mini(a, b) << 20) | maxi(a, b)
			if split.has(key):
				continue
			var md := (dirs[a] + dirs[b]).normalized()
			var lin := (pos[a] + pos[b]) * 0.5
			var p := md * _trace(f, md, lin.length())
			if (p - lin).length() > cfg.adapt_tolerance:
				split[key] = dirs.size()
				dirs.append(md)
				pos.append(p)
				any = true
			else:
				split[key] = -1
		if not any:
			break
		var out := PackedInt32Array()
		for k in tris.size() / 3:
			var v0 := tris[k * 3]
			var v1 := tris[k * 3 + 1]
			var v2 := tris[k * 3 + 2]
			var m0: int = split[(mini(v0, v1) << 20) | maxi(v0, v1)]
			var m1: int = split[(mini(v1, v2) << 20) | maxi(v1, v2)]
			var m2: int = split[(mini(v2, v0) << 20) | maxi(v2, v0)]
			match int(m0 >= 0) | (int(m1 >= 0) << 1) | (int(m2 >= 0) << 2):
				0: out.append_array([v0, v1, v2])
				1: out.append_array([v0, m0, v2, m0, v1, v2])
				2: out.append_array([v0, v1, m1, v0, m1, v2])
				4: out.append_array([v0, v1, m2, m2, v1, v2])
				3: out.append_array([m0, v1, m1, v0, m0, m1, v0, m1, v2])
				5: out.append_array([v0, m0, m2, m0, v1, v2, m0, v2, m2])
				6: out.append_array([m1, v2, m2, v0, v1, m1, v0, m1, m2])
				_: out.append_array([v0, m0, m2, m0, v1, m1, m2, m1, v2, m0, m1, m2])
		tris = out
	return {"dirs": dirs, "pos": pos, "tris": tris}


## Area weighted vertex normals of an outward facing (clockwise) triangle list.
static func _face_normals(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(verts.size())
	for t in idx.size() / 3:
		var i0 := idx[t * 3]
		var i1 := idx[t * 3 + 1]
		var i2 := idx[t * 3 + 2]
		var fn := -(verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
		n[i0] += fn
		n[i1] += fn
		n[i2] += fn
	for i in n.size():
		n[i] = n[i].normalized() if n[i].length() > 0.0 else Vector3.UP
	return n


## A closed cone from base centre `a` to apex `b` (sides + base cap): appends to verts / idx, wound outward.
static func _cone(verts: PackedVector3Array, idx: PackedInt32Array, a: Vector3, b: Vector3, radius: float, sides: int) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := axis.cross(u)
	var base := verts.size()
	for i in sides:
		var th := TAU * i / sides
		verts.append(a + (u * cos(th) + w * sin(th)) * radius)
	verts.append(b)
	verts.append(a)
	var centre := (a + b) * 0.5
	var tris: Array[int] = []
	for i in sides:
		var j := (i + 1) % sides
		tris.append_array([base + i, base + j, base + sides])
		tris.append_array([base + j, base + i, base + sides + 1])
	for t in tris.size() / 3:
		var v0 := verts[tris[t * 3]]
		var v1 := verts[tris[t * 3 + 1]]
		var v2 := verts[tris[t * 3 + 2]]
		var inward := (v1 - v0).cross(v2 - v0).dot((v0 + v1 + v2) / 3.0 - centre) > 0.0   # clockwise = cross points in
		idx.append(tris[t * 3])
		idx.append(tris[t * 3 + (2 if inward else 1)])
		idx.append(tris[t * 3 + (1 if inward else 2)])


static func _build_radial(mesh_seed: int, cfg: AsteroidGenConfig, strange: bool, two_shell: bool, large: bool) -> Dictionary:
	var f := Field.new(cfg, mesh_seed, strange, cfg.domain / cfg.grid_n)
	var bump := 1 if large else 0
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var shell_start: Array[int] = []   # first vertex of each extra shell (metal or crystals)
	var lift_max := cfg.metal_amplitude * (cfg.metal_threshold - cfg.metal_full) + cfg.metal_min_offset
	var metal_from := -1
	var metal_to := -1

	f.use_spikes = not two_shell
	var rock := _radial_shell(f, cfg, (cfg.rock_level_c if two_shell else cfg.ico_level) + bump,
			cfg.tri_max / 2 if two_shell else cfg.tri_max)
	var rpos: PackedVector3Array = rock.pos
	verts.append_array(rpos)
	idx.append_array(rock.tris)
	for p in rpos:
		normals.append(f.gradient(p, _GRAD_EPS))
		colors.append(_vertex_color(f, p, cfg, strange, 0.0))

	if two_shell and not strange:
		var ico := _icosphere(cfg.metal_level_c + bump)
		var dirs: PackedVector3Array = ico.dirs
		var mpos := PackedVector3Array()
		var mcol := PackedColorArray()
		for d in dirs:
			var r := _trace(f, d)
			var h := f.metal_at(d * r)
			mpos.append(d * maxf(r + (h - cfg.metal_threshold) * cfg.metal_amplitude - cfg.metal_min_offset, 0.05))
			mcol.append(Color(h, 0.0, 0.0, 1.0))
		metal_from = verts.size()
		var mtris: PackedInt32Array = ico.tris
		var mn := _face_normals(mpos, mtris)
		for t in mtris.size():
			idx.append(mtris[t] + metal_from)
		verts.append_array(mpos)
		normals.append_array(mn)
		colors.append_array(mcol)
		metal_to = verts.size()
	elif two_shell:
		var cverts := PackedVector3Array()
		var cidx := PackedInt32Array()
		for s: Array in f.spikes:
			_cone(cverts, cidx, s[0], s[1], float(s[2]), cfg.crystal_sides)
		var cn := _face_normals(cverts, cidx)
		var base := verts.size()
		for t in cidx.size():
			idx.append(cidx[t] + base)
		verts.append_array(cverts)
		normals.append_array(cn)
		for i in cverts.size():
			colors.append(Color(0.0, 0.0, 1.0, 1.0))

	# Centre on the rock vertex mean, scale so the envelope (metal lifted at richness 1) has radius 1.
	var mean := Vector3.ZERO
	for p in rpos:
		mean += p
	mean /= maxf(rpos.size(), 1)
	var rmax := 0.0001
	for k in verts.size():
		verts[k] -= mean
		var len := verts[k].length()
		rmax = maxf(rmax, len + (lift_max if k >= metal_from and k < metal_to and metal_from >= 0 else 0.0))
	var s := 1.0 / rmax
	var envelope := PackedVector3Array()
	for k in verts.size():
		verts[k] *= s
		var v := verts[k]
		if metal_from >= 0 and k >= metal_from and k < metal_to:
			v += v.normalized() * lift_max * s
		envelope.append(v)
	var uv := PackedVector2Array()
	uv.resize(verts.size())
	uv.fill(Vector2(s, 0.0))

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	if two_shell:
		arrays[Mesh.ARRAY_TEX_UV] = uv
	return {"arrays": arrays, "envelope": envelope}


# ─── LOD and hull ────────────────────────────────────────────────────────────

## LOD index arrays by ImporterMesh.generate_lods (meshoptimizer, the same call as the model importer): only
## indices change, so every vertex keeps its colour, shell id and normal. Key = the size the engine gives the
## level x lod_key_scale; the first `lod_levels` levels are kept.
static func make_lods(arrays: Array, cfg: AsteroidGenConfig) -> Dictionary:
	var out := {}
	if cfg.lod_levels <= 0:
		return out
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	im.generate_lods(cfg.lod_normal_merge_angle, 0.0, [])
	var prev := (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	for l in mini(cfg.lod_levels, im.get_surface_lod_count(0)):
		var lod := im.get_surface_lod_indices(0, l)
		if lod.size() < 3 or lod.size() >= prev:
			continue
		out[im.get_surface_lod_size(0, l) * cfg.lod_key_scale] = lod
		prev = lod.size()
	return out


## At most `k` support points of `verts` (the farthest vertex along k directions spread evenly over the
## sphere): a convex hull of about k points that contains the mesh within `hull_error`. k <= 0: empty (use the full hull).
static func hull_points(verts: PackedVector3Array, k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if k <= 0:
		return out
	var seen: Dictionary = {}
	for d in _sphere_dirs(k):
		var best := 0
		var best_dot := -1e9
		for i in verts.size():
			var dd := verts[i].dot(d)
			if dd > best_dot:
				best_dot = dd
				best = i
		if not seen.has(best):
			seen[best] = true
			out.append(verts[best])
	return out


## Largest gap between the convex hull of `verts` and the hull of `pts` (Hausdorff distance of two convex
## bodies = largest difference of their support values), over `n` directions. Unit radius mesh = fraction of radius.
static func hull_error(verts: PackedVector3Array, pts: PackedVector3Array, n: int = 1500) -> float:
	var worst := 0.0
	for d in _sphere_dirs(n):
		var a := -1e9
		for v in verts:
			a = maxf(a, v.dot(d))
		var b := -1e9
		for v in pts:
			b = maxf(b, v.dot(d))
		worst = maxf(worst, a - b)
	return worst


static func _sphere_dirs(k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ga := PI * (3.0 - sqrt(5.0))
	for i in k:
		var y := 1.0 - 2.0 * (i + 0.5) / k
		var rr := sqrt(maxf(1.0 - y * y, 0.0))
		out.append(Vector3(cos(ga * i) * rr, y, sin(ga * i) * rr))
	return out
