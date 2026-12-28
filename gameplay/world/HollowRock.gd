extends RefCounted
class_name HollowRock

## The rock of a hollow asteroid hideout (system-hollow_asteroid.md): the game's asteroid generator in
## shell mode (AsteroidMeshBuilder.build_hollow), its shader and the system rock colour. Top cap, bottom
## cap and one piece per ring sector; collision on each rock or station sector; the station parts on the
## inner walls and the floor. Deterministic from the galaxy seed and the station key.

const CONFIG_PATH := "res://data/hollow_asteroid_config.tres"

static var _config: HollowAsteroidConfig
static var _material: ShaderMaterial
static var _cut_material: ShaderMaterial


## Loaded with this script (at startup), never in the middle of a location build: a first script load on
## the main thread while the asteroid workers run GDScript crashed the coverage check (decisions_log).


## Loaded with this script (at startup), never in the middle of a location build.
const _CONFIG := preload(CONFIG_PATH)


static func config() -> HollowAsteroidConfig:
	if _config == null:
		_config = _CONFIG
	return _config


## Sector indices that are entries (gap or gate).
static func entries_of(sdef: StationDefinition) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in sdef.hollow_sectors.size():
		if String(sdef.hollow_sectors[i].get("kind", "rock")) in ["gap", "gate"]:
			out.append(i)
	return out


## Generator parameters of a hollow station (radius units).
static func params(sdef: StationDefinition) -> Dictionary:
	var c := config()
	var s := c.size_info(sdef.hollow_size)
	if s.is_empty():
		return {}
	var r: float = s["outer_radius_m"]
	return {"segments": s["segments"], "grid": s["grid"], "height": c.height_scale,
		"cavity_r": c.cavity_ratio, "cavity_h": float(s["cavity_half_height_m"]) / r, "power": c.cavity_power,
		"band": float(s["band_m"]) / r, "entry_h": float(s["entry_half_height_m"]) / r,
		"outer_noise": c.outer_noise, "cavity_noise": c.cavity_noise, "openings": entries_of(sdef)}


## Starts the shell build on the worker threads (LocationSpawner calls it before the spawn work).
static func request(sdef: StationDefinition, key: String) -> String:
	var p := params(sdef)
	return "" if p.is_empty() else AsteroidMeshBuilder.hollow_request(key, StarField.get_galaxy_seed(), p)


## The shader of the asteroids with an instance `fade` (screen-door, 1 = solid) for the top cap. The pieces
## are closed solids, so back faces are never seen. One material for every hollow asteroid.
static func material() -> ShaderMaterial:
	if _material == null:
		var base := AsteroidMeshBuilder.material()
		var code := base.shader.code
		code = code.replace("shader_type spatial;", "shader_type spatial;\n" + _FADE_UNIFORM)
		code = code.replace("void fragment() {", "void fragment() {\n" + _FADE_DISCARD)
		var sh := Shader.new()
		sh.code = code
		_material = base.duplicate()
		_material.shader = sh
	return _material


## The flat black of the cut faces (the solid inside of the rock), with the same fade.
static func cut_material() -> ShaderMaterial:
	if _cut_material == null:
		var sh := Shader.new()
		# cut_push: the faces are drawn this far (m) back along the view ray, so where a cut edge pokes a
		# little out of the neighbour piece's rock (surface nets corners) the rock still wins.
		sh.code = "shader_type spatial;\nrender_mode unshaded;\n" + _FADE_UNIFORM + "uniform vec3 cut_color : source_color;\n" \
				+ "instance uniform float cut_push = 0.0;\n" \
				+ "void vertex() {\n\tvec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);\n\tvp.xyz += normalize(vp.xyz) * cut_push;\n" \
				+ "\tPOSITION = PROJECTION_MATRIX * vp;\n}\n" \
				+ "void fragment() {\n" + _FADE_DISCARD + "\tALBEDO = cut_color;\n}\n"
		_cut_material = ShaderMaterial.new()
		_cut_material.shader = sh
		var col := config().cut_color
		_cut_material.set_shader_parameter(&"cut_color", Vector3(col.r, col.g, col.b))
	return _cut_material


const _FADE_UNIFORM := "instance uniform float fade : hint_range(0.0, 1.0) = 1.0;\n"
const _FADE_DISCARD := "\tif (fade < 0.999 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= fade) {\n\t\tdiscard;\n\t}\n"


## Builds the rock under `st` round `centre` (station frame, y = 0). Sets `st.hollow` and returns
## {"centre", "reach", "modules": [{"def", "xform", "collide"}]} for Station._build_modules.
static func build(st: Station, centre: Vector3) -> Dictionary:
	var sdef := st.definition
	var c := config()
	var s := c.size_info(sdef.hollow_size)
	if s.is_empty() or sdef.hollow_sectors.size() != int(s["segments"]):
		push_error("HollowRock: '%s' needs size '%s' and %s sectors" % [sdef.id, sdef.hollow_size, s.get("segments", "?")])
		return {}
	var galaxy_seed: int = StarField.get_galaxy_seed()
	var built := AsteroidMeshBuilder.hollow_collect(request(sdef, st.station_key))
	var r: float = s["outer_radius_m"]
	var seg: int = s["segments"]
	var w := TAU / seg

	# Mesh pieces under one holder: unit mesh x radius, at the centre.
	var holder := Node3D.new()
	holder.name = "HollowRock"
	holder.transform = Transform3D(Basis.from_scale(Vector3.ONE * r), centre)
	st.add_child(holder)
	var system := String(LocationDirectory.system_of(StringName(st.station_key.get_slice("#", 0))))
	var rock := AsteroidMeshBuilder.rock_color(system, galaxy_seed)
	var richness := AsteroidMeshBuilder.config().plain_richness
	var faces := {}   # piece -> faces in the station frame
	var reach := 0.0
	for name: String in built["meshes"]:
		var mi := MeshInstance3D.new()
		mi.name = "Cap" if name == "top" else ("Floor" if name == "bottom" else "Sector_" + name.substr(1))
		var mesh: ArrayMesh = built["meshes"][name]
		for k in mesh.get_surface_count():
			mesh.surface_set_material(k, cut_material() if mesh.surface_get_name(k) == "cut" else material())
		mi.mesh = mesh
		AsteroidMeshBuilder.apply_look(mi, "rock", richness, rock)
		if DisplayServer.get_name() != "headless":
			mi.set_instance_shader_parameter(&"cut_push", 0.6 * 3.0 * r / float(s["grid"]))   # 0.6 grid cell
		holder.add_child(mi)
		var f: PackedVector3Array = (built["faces"][name] as PackedVector3Array).duplicate()
		for i in f.size():
			f[i] = f[i] * r + centre
			reach = maxf(reach, Vector2(f[i].x - centre.x, f[i].z - centre.z).length())
		faces[name] = f

	# Collision: one shape per rock or station sector (gaps and gates have none; caps have none).
	var kinds: Array[String] = []
	for i in seg:
		kinds.append(String(sdef.hollow_sectors[i].get("kind", "rock")))
		if kinds[i] in ["rock", "station"] and faces.has("s%d" % i):
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces["s%d" % i])
			var cs := CollisionShape3D.new()
			cs.name = "SectorShape_%d" % i
			cs.shape = shape
			st.add_child(cs)

	# Inner wall per sector at the play plane (nominal cavity radius where the ray finds nothing).
	var walls: Array[float] = []
	for i in seg:
		walls.append(_wall(faces, i, seg, centre, Vector3(cos(i * w), 0.0, sin(i * w)), float(s["cavity_radius_m"])))

	var modules: Array = []
	var unit: float = ContentRegistry.get_station_config().grid_unit
	var ring := {}
	if sdef.hollow_ring:
		ring = _ring_layout(st, faces, kinds, centre, unit, c, s)
		modules.append_array(ring["modules"])
	for i in seg:
		if sdef.hollow_ring:
			break
		for m: Dictionary in sdef.hollow_sectors[i].get("modules", []):
			var def := ContentRegistry.get_station_module(StringName(m.get("module_id", "")))
			if def == null:
				push_warning("HollowRock: unknown module '%s'" % m.get("module_id", ""))
				continue
			modules.append({"def": def, "collide": true,
				"xform": _wall_xform(def, faces, i, seg, centre, m, unit, c, float(s["cavity_radius_m"]))})
	for m: Dictionary in sdef.hollow_floor:
		var def := ContentRegistry.get_station_module(StringName(m.get("module_id", "")))
		if def == null:
			push_warning("HollowRock: unknown module '%s'" % m.get("module_id", ""))
			continue
		var at: Vector3 = m.get("at", Vector3.ZERO)
		var p := centre + Vector3(at.x, 0.0, at.z)
		var floor_y := _floor(faces.get("bottom", PackedVector3Array()), p, -float(s["cavity_half_height_m"]))
		var basis := Basis(Vector3.UP, deg_to_rad(float(m.get("yaw_deg", 0.0))))
		var half := Vector3(def.size_cells.x, 0, def.size_cells.z) * unit * 0.5
		modules.append({"def": def, "collide": false,
			"xform": Transform3D(basis, Vector3(p.x, floor_y - c.floor_embed_m, p.z) - basis * half)})

	# Gates: a frame across the entry at the middle of the rock, scaled to the opening; the door body
	# (HollowGate) is unscaled at its centre.
	var gate_def := ContentRegistry.get_station_module(c.gate_module)
	for i in seg:
		if kinds[i] != "gate" or gate_def == null:
			continue
		var dir := Vector3(cos(i * w), 0.0, sin(i * w))
		var side := Vector3.UP.cross(-dir)
		var rg := (float(s["cavity_radius_m"]) + r) * 0.5
		var width := 2.0 * rg * tan(w * 0.5) + 16.0
		var eh: float = s["entry_half_height_m"]
		var mid := centre + dir * rg
		var depth := gate_def.size_cells.z * unit * 0.4   # 20 m of the 50 m cell
		modules.append({"def": gate_def, "collide": false,
			"xform": Transform3D(Basis(side * width / (gate_def.size_cells.x * unit), Vector3.UP * eh / 50.0, -dir),
					mid - side * width * 0.5 + dir * depth * 0.5),
			"gate": {"index": i, "width": width, "height": 2.0 * eh, "body": Transform3D(Basis(side, Vector3.UP, -dir), mid)}})

	st.hollow = {"centre": centre, "outer_r": reach, "radius_m": r, "cavity_r": float(s["cavity_radius_m"]),
		"segments": seg, "kinds": kinds, "walls": walls, "band_m": float(s["band_m"]),
		"entry_h": float(s["entry_half_height_m"]), "class_max": s["class_max"], "rock_color": rock,
		"ring": ring}
	return {"centre": centre, "reach": reach, "modules": modules}


## Ring layout (system-hollow_asteroid.md §4): the first module of each station sector centred on its
## sector line, facing the centre, every back edge on one ring (the nearest wall minus ring_standoff_m);
## an arm from each back edge into the wall; sky bridges between neighbours, broken at entries. Arms and
## bridges are drawn by one MultiMeshInstance3D each (visual only). Returns {"modules", "r_back", "arms":
## [[module end, rock end, wall distance]], "bridges": [[from, to]]} (station frame).
static func _ring_layout(st: Station, faces: Dictionary, kinds: Array[String], centre: Vector3, unit: float,
		c: HollowAsteroidConfig, s: Dictionary) -> Dictionary:
	var sdef := st.definition
	var seg := kinds.size()
	var w := TAU / seg
	var cav := float(s["cavity_radius_m"])
	var items: Array = []   # [sector, def, facing]
	for i in seg:
		var mods: Array = sdef.hollow_sectors[i].get("modules", [])
		if kinds[i] != "station" or mods.is_empty():
			continue
		var def := ContentRegistry.get_station_module(StringName(mods[0].get("module_id", "")))
		if def == null:
			push_warning("HollowRock: unknown module '%s'" % mods[0].get("module_id", ""))
			continue
		items.append([i, def, String(mods[0].get("facing", "pz"))])
	# One ring for all back edges: inside the wall at both back corners and the middle of every module.
	var r_back := INF
	for it: Array in items:
		var half := (it[1] as StationModuleDefinition).size_cells.x * unit * 0.5
		for u in [-1.0, 0.0, 1.0]:
			var phi := atan2(u * half, cav)
			var th := int(it[0]) * w + phi
			var d := _wall(faces, int(it[0]), seg, centre, Vector3(cos(th), 0.0, sin(th)), cav)
			r_back = minf(r_back, (d - c.ring_standoff_m) * cos(phi))
	var modules: Array = []
	var arms: Array = []
	var arm_x: Array[Transform3D] = []
	var ports: Array = []   # per item: [toward previous sector, toward next sector]
	for it: Array in items:
		var def: StationModuleDefinition = it[1]
		var th := int(it[0]) * w
		var dir := Vector3(cos(th), 0.0, sin(th))
		var side := Vector3.UP.cross(-dir)   # + toward the next sector
		var wd := def.size_cells.x * unit
		var back := centre + dir * r_back
		var xf := Transform3D(Basis(side, Vector3.UP, -dir), back - side * wd * 0.5)
		if it[2] == "nz":
			xf = Transform3D(Basis(-side, Vector3.UP, dir), back + side * wd * 0.5 - dir * def.size_cells.z * unit)
		modules.append({"def": def, "collide": true, "xform": xf})
		var wall := _wall(faces, int(it[0]), seg, centre, dir, cav)
		var need := wall - r_back + c.arm_embed_m + 3.0
		arm_x.append(Transform3D(Basis(side, Vector3.UP, -dir * maxf(1.0, need / c.arm_length_m)), back - dir * 3.0))
		arms.append([back, back + dir * (need - 3.0), wall])
		var port := back - dir * c.bridge_port_m
		ports.append([port - side * wd * 0.5, port + side * wd * 0.5])
	var bridges: Array = []
	var bridge_x: Array[Transform3D] = []
	for k in items.size():
		if items.size() < 2 or (k == items.size() - 1 and items.size() == 2):
			break
		var a: int = items[k][0]
		var b: int = items[(k + 1) % items.size()][0]
		var blocked := false
		var j := (a + 1) % seg
		while j != b:
			blocked = blocked or kinds[j] in ["gap", "gate"]
			j = (j + 1) % seg
		if blocked:
			continue
		var from: Vector3 = ports[k][1]
		var to: Vector3 = ports[(k + 1) % items.size()][0]
		var along := (to - from).normalized()
		from -= along * 6.0   # into the side faces of both modules
		to += along * 6.0
		var dist := from.distance_to(to)
		var n := maxi(1, ceili(dist / (c.bridge_length_m * 1.25)))
		var scale := dist / (n * c.bridge_length_m)
		var basis := Basis(Vector3.UP.cross(along), Vector3.UP, along * scale)
		for q in n:
			bridge_x.append(Transform3D(basis, from + along * (dist * q / n)))
		bridges.append([from, to])
	_multimesh(st, "HollowArms", c.arm_part, arm_x)
	_multimesh(st, "HollowBridges", c.bridge_part, bridge_x)
	return {"modules": modules, "r_back": r_back, "arms": arms, "bridges": bridges}


## One MultiMeshInstance3D under the station with the part's mesh at `xforms` (station frame), faction
## coloured. Instance transforms are set once here; the parts never move.
static func _multimesh(st: Station, node_name: String, part: String, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	var proto: Node = Station._load_model(config().ring_parts_model)["parts"].get(part)
	var mi: MeshInstance3D = proto if proto is MeshInstance3D else (proto.find_children("*", "MeshInstance3D", true, false).front() if proto != null else null)
	if mi == null:
		push_warning("HollowRock: part '%s' not found in %s" % [part, config().ring_parts_model])
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mi.mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = Station.faction_material(st.definition.faction)
	st.add_child(node)


## Distance from the centre to the inner wall of sector `i` along `dir` at the play plane.
static func _wall(faces: Dictionary, i: int, seg: int, centre: Vector3, dir: Vector3, fallback: float) -> float:
	var best := INF
	for k in [i, (i + 1) % seg, (i + seg - 1) % seg]:
		var f: PackedVector3Array = faces.get("s%d" % k, PackedVector3Array())
		for t in range(0, f.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(centre, dir, f[t], f[t + 1], f[t + 2])
			if hit != null:
				best = minf(best, centre.distance_to(hit))
	return best if best < INF else fallback


## A wall module of sector `i` (entry `m`): its back edge on the inner wall, its middle `along` metres
## from the sector centre line, at height `y`. `facing` "pz" (default): local +Z to the centre, back edge
## z = 0; "nz": local -Z to the centre (a lane on its -Z side), back edge z = depth.
static func _wall_xform(def: StationModuleDefinition, faces: Dictionary, i: int, seg: int, centre: Vector3,
		m: Dictionary, unit: float, c: HollowAsteroidConfig, fallback: float) -> Transform3D:
	var along := float(m.get("along", 0.0))
	var y := float(m.get("y", 0.0))
	var th := i * TAU / seg
	var dir := Vector3(cos(th), 0.0, sin(th))
	var inward := -dir
	var side := Vector3.UP.cross(inward)   # + toward the next sector
	var width := def.size_cells.x * unit
	# The wall under the back edge: the mean of three rays (both ends and the middle).
	var back := 0.0
	for u in [-0.5, 0.0, 0.5]:
		var p: Vector3 = dir * fallback + side * (along + width * float(u))
		back += _wall(faces, i, seg, centre, p.normalized(), fallback) * dir.dot(p.normalized())
	back /= 3.0
	var wall := centre + dir * (back + c.wall_embed_m) + Vector3(0.0, y, 0.0)
	if String(m.get("facing", "pz")) == "nz":
		return Transform3D(Basis(-side, Vector3.UP, dir), wall + side * (along + width * 0.5) - dir * def.size_cells.z * unit)
	return Transform3D(Basis(side, Vector3.UP, inward), wall + side * (along - width * 0.5))


## Height of the cavity floor under `p` (the highest bottom-cap face under it).
static func _floor(faces: PackedVector3Array, p: Vector3, fallback: float) -> float:
	var best := -INF
	for t in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(p.x, 0.0, p.z), Vector3.DOWN, faces[t], faces[t + 1], faces[t + 2])
		if hit != null:
			best = maxf(best, (hit as Vector3).y)
	return best if best > -INF else fallback
