class_name AsteroidFieldGen
extends RefCounted

## Rocks of an asteroid field site (system-asteroids/system-asteroid_fields.md §3, §4). Pure: the same inputs give
## the same rocks on every peer. Placement is a jittered grid whose cell is the exclusion diameter, so rocks never
## overlap; a noise map and an edge fall-off set the chance of a rock in each cell.

const CONFIG_PATH := "res://data/asteroid_field_config.tres"

static var _config: AsteroidFieldConfig = null
static var _cache: Dictionary = {}   # "<key>/<radius>/<density>" -> rocks


static func config() -> AsteroidFieldConfig:
	if _config == null:
		_config = ResourceLoader.load(CONFIG_PATH) if ResourceLoader.exists(CONFIG_PATH) else AsteroidFieldConfig.new()
	return _config


static func clear() -> void:
	_config = null
	_cache.clear()


## Cell id of grid cell (i, j), the object index of its rock.
static func cell_id(i: int, j: int) -> int:
	return ((i + 32768) << 16) | (j + 32768)


static func cell_ij(id: int) -> Vector2i:
	return Vector2i((id >> 16) - 32768, (id & 0xFFFF) - 32768)


## Radius and density of a site (§3): rolled from `key` (own hash, not the generation stream) inside the
## ranges of `field` (`params.field`); `field.radius` and `field.density` override the roll.
static func roll(key: String, galaxy_seed: int, field: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([galaxy_seed, key, "field"])
	var radius := rng.randf_range(float(field.get("radius_min", 500.0)), float(field.get("radius_max", 2000.0)))
	var density := rng.randf_range(float(field.get("density_min", 0.0)), float(field.get("density_max", 1.0)))
	return {"radius": float(field.get("radius", radius)), "density": float(field.get("density", density))}


## The rocks of the site `site_key`: Array of {cell, x, z (metres from the site centre), yaw, tier, diameter,
## pick (the hash that picks the shared mesh and the size step), rank}. `rank` is 0..n-1 (lowest returns first).
static func rocks(site_key: String, radius: float, density: float, size_weights: Dictionary,
		world_cfg: WorldConfig, cfg: AsteroidFieldConfig = null) -> Array:
	if cfg == null:
		cfg = config()
	var ck := "%s/%.2f/%.4f" % [site_key, radius, density]
	if _cache.has(ck):
		return _cache[ck]
	var out: Array = []
	if radius <= 0.0 or density <= 0.0:
		_cache[ck] = out
		return out
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = cfg.noise_octaves
	noise.frequency = cfg.noise_freq
	noise.seed = hash(site_key + "/field_noise") & 0x7fffffff
	var c: float = cfg.cell_m
	var n := int(ceil(radius / c))
	var ranks: Array = []
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var cx := (float(i) + 0.5) * c
			var cz := (float(j) + 0.5) * c
			var d := Vector2(cx, cz).length()
			if d > radius:
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([site_key, i, j])
			var u_exist := rng.randf()
			var u_rank := rng.randf()
			var tier := _pick(rng, size_weights)
			var fx := rng.randf()
			var fz := rng.randf()
			var yaw := rng.randf() * TAU
			var t := clampf((1.0 - d / radius) / cfg.edge_falloff, 0.0, 1.0)
			var edge := t * t * (3.0 - 2.0 * t)
			var n01 := 0.5 + 0.5 * noise.get_noise_2d(cx, cz)
			var p := density * cfg.p_max * lerpf(1.0 - cfg.noise_depth, 1.0, clampf(n01, 0.0, 1.0)) * edge
			if u_exist >= p:
				continue
			var id := cell_id(i, j)
			var pick := hash([site_key, id])
			var dia: float = world_cfg.asteroid_diameter(tier, pick)
			var r: float = dia * 0.5
			var lo: float = r + cfg.gap_m * 0.5
			var hi: float = c - r - cfg.gap_m * 0.5
			if hi < lo:
				lo = c * 0.5
				hi = lo
			out.append({"cell": id, "x": float(i) * c + lerpf(lo, hi, fx), "z": float(j) * c + lerpf(lo, hi, fz),
					"yaw": yaw, "tier": tier, "diameter": dia, "pick": pick, "rank": 0})
			ranks.append(u_rank)
	var order := range(out.size())
	order.sort_custom(func(a: int, b: int) -> bool: return ranks[a] < ranks[b])
	for k in order.size():
		out[order[k]]["rank"] = k
	_cache[ck] = out
	return out


static func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for v in weights.values():
		total += float(v)
	if total <= 0.0:
		return "medium"
	var roll := rng.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return String(k)
	return String(weights.keys()[-1])
