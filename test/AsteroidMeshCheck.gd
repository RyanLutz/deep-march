extends Node

## Asteroid generator (system-asteroids.md "Build checks"). Headless, prints [AsteroidMeshCheck] lines and RESULT.
## Same seed same mesh, mesh_count in range, closed meshes under tri_max, convex shape size, metal_mask covers
## 0..1, build time, site richness repeatable, drops rise with richness, strange system gives strange asteroids.
## Godot --headless --path . res://test/AsteroidMeshCheck.tscn

const CONVEX_POINTS_MAX := 600
const BUILD_BUDGET_MS := 500.0   # spec: 12 meshes on worker threads
const TEST_COUNT := 12

var _fail: int = 0


func _ready() -> void:
	var cfg := AsteroidMeshBuilder.config()
	_expect(cfg.mesh_count >= 8 and cfg.mesh_count <= 12, "mesh_count %d in 8..12" % cfg.mesh_count)

	var a1 := AsteroidMeshBuilder.build_arrays(4242, cfg, false, cfg.grid_n)
	var a2 := AsteroidMeshBuilder.build_arrays(4242, cfg, false, cfg.grid_n)
	_expect(hash(a1[Mesh.ARRAY_VERTEX]) == hash(a2[Mesh.ARRAY_VERTEX]) and hash(a1[Mesh.ARRAY_INDEX]) == hash(a2[Mesh.ARRAY_INDEX]),
			"same seed, same vertex hash")
	var a3 := AsteroidMeshBuilder.build_arrays(4243, cfg, false, cfg.grid_n)
	_expect(hash(a1[Mesh.ARRAY_VERTEX]) != hash(a3[Mesh.ARRAY_VERTEX]), "other seed, other shape")

	# Build the system set on the workers; time it with TEST_COUNT meshes.
	var keep := cfg.mesh_count
	cfg.mesh_count = TEST_COUNT
	AsteroidMeshBuilder.clear()
	AsteroidMeshBuilder.request("check_sys", 99, false)
	var meshes := AsteroidMeshBuilder.meshes("check_sys", 99, false)
	cfg.mesh_count = keep
	var wall := AsteroidMeshBuilder.last_build_ms
	_expect(meshes.size() == TEST_COUNT, "%d meshes built" % TEST_COUNT)
	_expect(wall <= BUILD_BUDGET_MS, "build time of %d meshes on workers: %.0f ms (budget %.0f)" % [TEST_COUNT, wall, BUILD_BUDGET_MS])
	var mn := 1.0
	var mx := 0.0
	var bad := 0
	var open := 0
	var worst_pts := 0
	var tris_max := 0
	for m: ArrayMesh in meshes:
		var arr := m.surface_get_arrays(0)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var tris := idx.size() / 3
		tris_max = maxi(tris_max, tris)
		if tris > cfg.tri_max:
			bad += 1
		var edges: Dictionary = {}
		for t in tris:
			for e in 3:
				var a := idx[t * 3 + e]
				var b := idx[t * 3 + (e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				edges[key] = int(edges.get(key, 0)) + 1
		for c: int in edges.values():
			if c < 2:   # (an edge in four triangles is a surface nets pinch, not a hole)
				open += 1
				break
		for col: Color in arr[Mesh.ARRAY_COLOR]:
			mn = minf(mn, col.r)
			mx = maxf(mx, col.r)
		var pts := AsteroidMeshBuilder.shape_for(m, 5.0).points.size()
		worst_pts = maxi(worst_pts, pts)
		for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			if v.length() > 1.001:
				bad += 1
				break
	_expect(bad == 0, "every mesh under tri_max %d (max %d) and inside radius 1" % [cfg.tri_max, tris_max])
	_expect(open == 0, "every mesh is closed (no boundary edge)")
	_expect(worst_pts <= CONVEX_POINTS_MAX, "convex shape points %d <= %d" % [worst_pts, CONVEX_POINTS_MAX])
	_expect(mn < 0.1 and mx > 0.9, "metal_mask covers 0..1 (%.2f .. %.2f)" % [mn, mx])
	_expect(AsteroidMeshBuilder.shape_for(meshes[0], 5.0) == AsteroidMeshBuilder.shape_for(meshes[0], 5.0), "convex shape cached per mesh and size")

	var strange := AsteroidMeshBuilder.build_arrays(7, cfg, true, cfg.grid_n)
	var vmax := 0.0
	for c: Color in strange[Mesh.ARRAY_COLOR]:
		vmax = maxf(vmax, c.g)
	_expect(vmax > 0.9, "strange variant has vein_mask (max %.2f)" % vmax)

	# Richness and types of the authored test systems.
	var hub := _objects("test_hub")
	var gates := _objects("test_gates")
	_expect(not hub.is_empty() and not gates.is_empty(), "test systems have asteroid sites (%d, %d bodies)" % [hub.size(), gates.size()])
	_expect(SiteGenerator.has_strange_planet("test_hub") and not SiteGenerator.has_strange_planet("test_gates"),
			"test_hub has a strange planet, test_gates has none")
	var again := _objects("test_hub")
	var same := hub.size() == again.size()
	for i in hub.size():
		same = same and is_equal_approx(float(hub[i].richness), float(again[i].richness)) and hub[i].asteroid_type == again[i].asteroid_type
	_expect(same, "richness and type are the same on two builds")
	var rmin := 1.0
	var rmax := 0.0
	for l: Dictionary in hub:
		rmin = minf(rmin, float(l.richness))
		rmax = maxf(rmax, float(l.richness))
	_expect(rmax > rmin, "richness varies (%.2f .. %.2f)" % [rmin, rmax])
	var n_strange := hub.filter(func(l: Dictionary) -> bool: return l.asteroid_type == "strange").size()
	_expect(n_strange > 0, "strange system: %d of %d asteroids strange" % [n_strange, hub.size()])
	_expect(gates.filter(func(l: Dictionary) -> bool: return l.asteroid_type == "strange").is_empty(), "normal system: no strange asteroid")

	# Drops rise with richness.
	var poor := _drops(0.0)
	var rich := _drops(1.0)
	_expect(poor < rich and rich == 4 and poor >= 1, "drops of a large asteroid: %d at richness 0, %d at 1" % [poor, rich])

	_check_meshers(cfg)
	_check_noise(cfg)
	_check_size()

	# System rock colour (system-asteroids.md): repeatable, natural, different between systems.
	var seen := {}
	var natural := true
	for i in 300:
		var col := AsteroidMeshBuilder.rock_color("sys_%d" % i, 8675309)
		natural = natural and col.s < 0.5 and col.v >= 0.099 and col.v <= 0.341 \
				and (col.s <= 0.1 or col.h <= 0.14 or (col.h >= 0.5 and col.h <= 0.68))
		natural = natural and col == AsteroidMeshBuilder.rock_color("sys_%d" % i, 8675309)
		seen[col.to_html()] = true
	_expect(natural, "rock colour: same seed same colour, saturation, value and hue inside the natural limits (300 systems)")
	_expect(seen.size() > 100, "rock colour differs between systems (%d of 300 distinct)" % seen.size())

	print("[AsteroidMeshCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## Looks of every generated asteroid of the system's locations.
func _objects(system: String) -> Array:
	var out: Array = []
	for def in LocationDirectory.get_system(StringName(system)):
		for e: Dictionary in LocationSpawner.site_objects_of(def):
			for o: Dictionary in e.objects:
				if (o.look as Dictionary).has("asteroid_type"):
					out.append(o.look)
		for e: Dictionary in LocationSpawner.fields_of(def):   # field rocks: richness and type of each cell
			var f := AsteroidField.new()
			f.setup(e, load("res://data/world_config.tres"), true)
			for r: Dictionary in f._rocks:
				out.append({"richness": r["richness"], "asteroid_type": r["type"]})
			f.free()
	return out


func _drops(richness: float) -> int:
	var b := SiteBody.new()
	b.size_tier = "large"
	b.look = {"drops": {"large": 4}, "richness": richness}
	var n := b.drop_units()
	b.free()
	return n


## Every mesher (surface_nets, surface_nets_lod, radial_lod, radial_two_shell), rock and strange: same seed
## same data, mesh_count meshes on the workers, triangles under tri_max, closed shells, hull points under
## the limit, LOD arrays valid (fewer indices each level, indices in range, one shell per triangle).
func _check_meshers(cfg: AsteroidGenConfig) -> void:
	var keep_mesher := cfg.mesher
	for mi in AsteroidGenConfig.Mesher.size():
		cfg.mesher = mi as AsteroidGenConfig.Mesher
		var name: String = AsteroidGenConfig.Mesher.keys()[mi]
		AsteroidMeshBuilder.clear()
		for strange in [false, true]:
			var tag := "%s %s" % [name, "strange" if strange else "rock"]
			var d1: Dictionary = AsteroidMeshBuilder.build_data(4242, cfg, strange)
			var d2: Dictionary = AsteroidMeshBuilder.build_data(4242, cfg, strange)
			_expect(hash(d1.arrays[Mesh.ARRAY_VERTEX]) == hash(d2.arrays[Mesh.ARRAY_VERTEX]) and hash(d1.arrays[Mesh.ARRAY_INDEX]) == hash(d2.arrays[Mesh.ARRAY_INDEX])
					and hash(d1.lods.keys()) == hash(d2.lods.keys()), "%s: deterministic" % tag)
			var verts: PackedVector3Array = d1.arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = d1.arrays[Mesh.ARRAY_INDEX]
			var cols: PackedColorArray = d1.arrays[Mesh.ARRAY_COLOR]
			var tris := idx.size() / 3
			_expect(tris <= cfg.tri_max, "%s: %d triangles <= tri_max %d" % [tag, tris, cfg.tri_max])
			_expect(_open_edges(idx) == 0, "%s: closed (no boundary edge)" % tag)
			var rmax := 0.0
			for v in d1.envelope:
				rmax = maxf(rmax, v.length())
			_expect(rmax <= 1.001, "%s: envelope inside radius 1 (%.3f)" % [tag, rmax])
			var hull: PackedVector3Array = d1.hull
			var err := AsteroidMeshBuilder.hull_error(d1.envelope, hull) if cfg.hull_points_max > 0 else 0.0
			_expect(hull.size() <= cfg.hull_points_max or cfg.hull_points_max == 0,
					"%s: hull %d points <= %d, gap to the full hull %.3f of the radius" % [tag, hull.size(), cfg.hull_points_max, err])
			var prev := idx.size()
			var prev_key := 0.0
			var ok := true
			for key: float in d1.lods.keys():
				var lod: PackedInt32Array = d1.lods[key]
				ok = ok and lod.size() < prev and lod.size() % 3 == 0 and key > prev_key
				prev = lod.size()
				prev_key = key
				for t in lod.size() / 3:
					var a := lod[t * 3]
					var b := lod[t * 3 + 1]
					var c := lod[t * 3 + 2]
					ok = ok and a < verts.size() and b < verts.size() and c < verts.size() and a >= 0 and b >= 0 and c >= 0
					if mi == AsteroidGenConfig.Mesher.RADIAL_TWO_SHELL and ok:
						ok = is_equal_approx(cols[a].a, cols[b].a) and is_equal_approx(cols[b].a, cols[c].a)
			var lod_n: int = d1.lods.size()
			_expect(ok and (lod_n == 0) == (mi == AsteroidGenConfig.Mesher.SURFACE_NETS or cfg.lod_levels == 0),
					"%s: %d LOD arrays valid (%s)" % [tag, lod_n, _lod_sizes(d1.lods, idx.size())])
			if mi == AsteroidGenConfig.Mesher.RADIAL_TWO_SHELL:
				var a0 := 0
				var a1 := 0
				for c in cols:
					if c.a > 0.5:
						a1 += 1
					else:
						a0 += 1
				_expect(a0 > 0 and a1 > 0, "%s: both shells present (%d rock, %d second shell vertices)" % [tag, a0, a1])
		# The set on the worker threads: mesh_count meshes, LODs in the mesh.
		var keep := cfg.mesh_count
		AsteroidMeshBuilder.request("mesher_%d" % mi, 5, false)
		var set := AsteroidMeshBuilder.meshes("mesher_%d" % mi, 5, false)
		_expect(set.size() == keep, "%s: mesh_count %d meshes" % [name, set.size()])
		var pts := AsteroidMeshBuilder.shape_for(set[0], 5.0).points.size()
		_expect(cfg.hull_points_max == 0 or pts <= cfg.hull_points_max, "%s: shape points %d" % [name, pts])
	cfg.mesher = keep_mesher
	AsteroidMeshBuilder.clear()


# Triangle counts before the noise layers existed (seeds 1..3, [rock, strange] per mesher), from the old noise_* settings.
const OLD_TRIS: Array = [   # mesher: [rock s1, s2, s3, strange s1, s2, s3]
	[1972, 1776, 1812, 2232, 2020, 2028], [976, 896, 924, 1128, 1044, 1024],
	[1630, 2158, 1848, 2130, 2748, 2362], [2094, 2296, 2214, 910, 1112, 1030]]
const NOISE_SEED := 4242


## Noise layers: defaults give the old triangle counts; new noise types and every blend build closed,
## deterministic meshes under tri_max; shell displacement stays inside the margin bound.
func _check_noise(cfg: AsteroidGenConfig) -> void:
	var keep := cfg.mesher
	for mi in OLD_TRIS.size():
		cfg.mesher = mi as AsteroidGenConfig.Mesher
		var got: Array = []
		for strange in [false, true]:
			for sd in [1, 2, 3]:
				got.append((AsteroidMeshBuilder.build_data(sd, cfg, strange).arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		_expect(got == OLD_TRIS[mi], "noise defaults: mesher %d triangles %s equal the old %s" % [mi, got, OLD_TRIS[mi]])
	cfg.mesher = AsteroidGenConfig.Mesher.RADIAL_TWO_SHELL
	var L := AsteroidNoiseLayer
	var variants: Array = [
		["cellular edge (distance2_sub)", func(c: AsteroidGenConfig) -> void:
			c.rock_noise.layer_b.noise_type = L.NoiseType.CELLULAR
			c.rock_noise.layer_b.cellular_return = L.CellularReturn.DISTANCE2_SUB
			c.rock_noise.layer_b.frequency = 3.0],
		["ridged fbm", func(c: AsteroidGenConfig) -> void:
			c.rock_noise.layer_a.fractal = L.Fractal.RIDGED
			c.rock_noise.layer_a.shaping = L.Shaping.RIDGE],
		["value + billow", func(c: AsteroidGenConfig) -> void:
			c.rock_noise.layer_a.noise_type = L.NoiseType.VALUE
			c.rock_noise.layer_a.shaping = L.Shaping.BILLOW],
		["metal cellular", func(c: AsteroidGenConfig) -> void:
			c.metal_noise.layer_a.noise_type = L.NoiseType.CELLULAR
			c.metal_noise.layer_a.cellular_return = L.CellularReturn.DISTANCE],
		["blend add", func(c: AsteroidGenConfig) -> void: c.rock_noise.blend = AsteroidNoiseShell.Blend.ADD],
		["blend multiply", func(c: AsteroidGenConfig) -> void: c.rock_noise.blend = AsteroidNoiseShell.Blend.MULTIPLY],
		["blend max", func(c: AsteroidGenConfig) -> void: c.rock_noise.blend = AsteroidNoiseShell.Blend.MAX],
		["blend min", func(c: AsteroidGenConfig) -> void: c.rock_noise.blend = AsteroidNoiseShell.Blend.MIN],
	]
	for v: Array in variants:
		var c := cfg.duplicate(true) as AsteroidGenConfig
		(v[1] as Callable).call(c)
		for strange in [false, true]:
			var tag := "noise %s %s" % [v[0], "strange" if strange else "rock"]
			var d1: Dictionary = AsteroidMeshBuilder.build_data(NOISE_SEED, c, strange)
			var d2: Dictionary = AsteroidMeshBuilder.build_data(NOISE_SEED, c, strange)
			var idx: PackedInt32Array = d1.arrays[Mesh.ARRAY_INDEX]
			_expect(hash(d1.arrays[Mesh.ARRAY_VERTEX]) == hash(d2.arrays[Mesh.ARRAY_VERTEX]) and hash(idx) == hash(d2.arrays[Mesh.ARRAY_INDEX]),
					"%s: deterministic" % tag)
			_expect(idx.size() / 3 <= c.tri_max and _open_edges(idx) == 0, "%s: %d triangles under tri_max, closed" % [tag, idx.size() / 3])
		var f := AsteroidMeshBuilder.Field.new(c, NOISE_SEED, false, 0.1)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		var worst := 0.0
		for i in 3000:
			var p := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			worst = maxf(worst, absf(c.rock_noise.value(p, f.rock_a, f.rock_b)))
		_expect(worst <= c.rock_noise.bound() + 1e-6 and f.margin >= c.rock_noise.bound(),
				"noise %s: displacement %.3f within bound %.3f" % [v[0], worst, c.rock_noise.bound()])
	cfg.mesher = keep
	AsteroidMeshBuilder.clear()


## Edges used by fewer than two triangles (an edge in four is a surface nets pinch, not a hole).
func _open_edges(idx: PackedInt32Array) -> int:
	var edges: Dictionary = {}
	for t in idx.size() / 3:
		for e in 3:
			var a := idx[t * 3 + e]
			var b := idx[t * 3 + (e + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			edges[key] = int(edges.get(key, 0)) + 1
	var open := 0
	for c: int in edges.values():
		if c < 2:
			open += 1
	return open


func _lod_sizes(lods: Dictionary, base: int) -> String:
	var s := "%d" % (base / 3)
	for k: float in lods.keys():
		s += " > %d" % ((lods[k] as PackedInt32Array).size() / 3)
	return s


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[AsteroidMeshCheck] %s: %s" % ["ok  " if ok else "FAIL", what])


## Size per asteroid (system-asteroids.md "Size"): ranges, steps, health.
func _check_size() -> void:
	var wc: WorldConfig = load("res://data/world_config.tres")
	var ranges := {"small": [10.0, 20.0], "medium": [20.0, 40.0], "large": [40.0, 80.0]}   # doubled 2026-12-20
	for tier: String in ranges:
		var lo: float = ranges[tier][0]
		var hi: float = ranges[tier][1]
		var seen := {}
		var in_range := true
		for i in 400:
			var d := wc.asteroid_diameter(tier, i)
			seen[snappedf(d, 0.001)] = true
			in_range = in_range and d >= lo - 0.001 and d <= hi + 0.001
			in_range = in_range and wc.asteroid_diameter(tier, i) == d
		_expect(in_range, "%s: diameter in %.0f..%.0f and the same on a second call" % [tier, lo, hi])
		_expect(seen.size() == wc.asteroid_size_steps, "%s: %d size steps used (%d)" % [tier, seen.size(), wc.asteroid_size_steps])
		var mid := (lo + hi) * 0.5
		_expect(absf(wc.asteroid_health(tier, mid) - float(wc.asteroid_hp[tier])) < 0.001, "%s: health at the middle size = tier health" % tier)
		_expect(wc.asteroid_health(tier, hi) > wc.asteroid_health(tier, lo), "%s: bigger asteroid, more health" % tier)
