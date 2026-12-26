extends RefCounted
class_name SiteKit

## Kit parts for site bodies (system-sites_kits.md). Loads a kit file once, keeps the meshes, one convex hull and
## the join mounts of each part, and builds a body from a part list. Pure picks (`roll`) from a seed.
## A kit is an id (content/site_kits/<id>/parts.glb) or a .glb path (station module parts).

const _SHADER := preload("res://gameplay/world/site_kit.gdshader")

static var _kits: Dictionary = {}   # path -> {part name -> {meshes: [[Mesh, Transform3D]], hull, fore, aft}}
static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SHADER
	return _material


static func path_of(kit: String) -> String:
	return kit if kit.begins_with("res://") else "res://content/site_kits/%s/parts.glb" % kit


## The parts of a kit file by name (empty with a warning when the file is missing).
static func parts_of(kit: String) -> Dictionary:
	var path := path_of(kit)
	if _kits.has(path):
		return _kits[path]
	PerformanceMonitor.begin("Sites.build_kit")
	var out := {}
	var packed: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if packed == null:
		push_warning("[SiteKit] kit '%s' not found" % path)
	else:
		var root := packed.instantiate()
		for top in root.get_children():
			var part := _read_part(top)
			if not (part["meshes"] as Array).is_empty():
				out[String(top.name)] = part
		root.free()
	_kits[path] = out
	PerformanceMonitor.end("Sites.build_kit")
	return out


static func _read_part(top: Node) -> Dictionary:
	var part := {"meshes": [], "hull": PackedVector3Array(), "fore": Vector3.ZERO, "aft": Vector3.ZERO}
	if not top is Node3D or String(top.name).contains("-hitbox"):
		return part
	var pts := PackedVector3Array()
	var stack: Array = [[top, Transform3D.IDENTITY]]   # the part's own place in the file is dropped
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var n: Node = e[0]
		var x: Transform3D = e[1]
		if n is MeshInstance3D and not String(n.name).contains("-hitbox"):
			var mesh := (n as MeshInstance3D).mesh
			part["meshes"].append([mesh, x])
			for p in (mesh.create_convex_shape(true, true) as ConvexPolygonShape3D).points:
				pts.append(x * p)
		elif String(n.name).begins_with("Mount_"):
			part[String(n.name).trim_prefix("Mount_").left(4).trim_suffix("@").trim_suffix("_")] = x.origin
		for c in n.get_children():
			if c is Node3D and not c is CollisionObject3D and not c is CollisionShape3D:
				stack.append([c, x * (c as Node3D).transform])
	part["hull"] = pts
	return part


## The first mesh of a part, or null (Mine uses the bare mesh).
static func mesh_of(kit: String, part_name: String) -> Mesh:
	var p: Dictionary = parts_of(kit).get(part_name, {})
	return p["meshes"][0][0] if not p.is_empty() else null


## Part names of one wreck, bow to stern, from `kit_roll` data and a seed. Pure.
static func roll(data: Dictionary, roll_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	var out: Array = []
	var lost := rng.randf()   # below drop_end: the bow is gone, below twice that: the stern
	var drop := float(data.get("drop_end", 0.0))
	var fore: Array = data.get("fore", [])
	var mid: Array = (data.get("mid", []) as Array).duplicate()
	var aft: Array = data.get("aft", [])
	var bow := rng.randi()
	var stern := rng.randi()
	if not fore.is_empty() and lost >= drop:
		out.append(fore[bow % fore.size()])
	for i in rng.randi_range(int(data.get("mid_min", 0)), int(data.get("mid_max", 0))):
		if mid.is_empty():
			break
		out.append(mid.pop_at(rng.randi() % mid.size()))   # no middle part twice
	if not aft.is_empty() and (lost < drop or lost >= drop * 2.0):
		out.append(aft[stern % aft.size()])
	return out


## Builds the visuals and one convex shape per part under `body`. Returns the obstacle radius on the play plane.
static func build(body: Node3D, look: Dictionary) -> float:
	var visual := Node3D.new()
	visual.name = "Kit"
	body.add_child(visual)
	var kit := String(look.get("kit", ""))
	var reach := 0.0
	var grow := Transform3D(Basis.from_scale(Vector3.ONE * float(look.get("kit_scale", 1.0))))
	for e: Array in _places(look, kit):
		var src: Dictionary = parts_of(e[0]).get(e[1], {})
		if src.is_empty():
			push_warning("[SiteKit] part '%s' is not in kit '%s'" % [e[1], e[0]])
			continue
		var x: Transform3D = grow * (e[2] as Transform3D)
		for m: Array in src["meshes"]:
			var mi := MeshInstance3D.new()
			mi.mesh = m[0]
			mi.transform = x * (m[1] as Transform3D)
			mi.set_meta(&"part", e[1])
			if String(e[0]).begins_with("res://"):   # a station module part: its colour codes are the station's
				var fid := String(look.get("kit_faction", ""))
				mi.material_override = Station.faction_material(StringName(fid if fid != "" else "independent"))
			else:
				mi.material_override = material()
				apply_look(mi, look)
			visual.add_child(mi)
		var pts := (src["hull"] as PackedVector3Array).duplicate()
		for i in pts.size():   # the points carry the place, so the shape node keeps an identity transform
			pts[i] = x * pts[i]
			reach = maxf(reach, Vector2(pts[i].x, pts[i].z).length())
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	return 0.0 if look.has("kit_ring") else reach


## [[kit, part, Transform3D]] of a look: a ring, or a chain when parts have mounts, or fixed places.
static func _places(look: Dictionary, kit: String) -> Array:
	var out: Array = []
	if look.has("kit_ring"):
		var ring: Dictionary = look["kit_ring"]
		var seg: Array = ring.get("segments", [])
		var n := int(ring.get("count", seg.size()))
		var r := float(ring.get("radius_m", 1.0))
		for i in n:   # segment 0 at the top; the segment's up points away from the ring centre
			var a := TAU * i / n
			var b := Basis(Vector3.BACK, -a)
			out.append([kit, String(seg[i % seg.size()]), Transform3D(b, b * Vector3(0.0, r, 0.0))])
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.get("kit_seed", 0))
	var chain := Transform3D.IDENTITY   # where the next part's fore mount goes
	var z_end := 0.0
	var gap := float(look.get("gap_max", 0.0))
	var tilt := deg_to_rad(float(look.get("tilt_deg", 0.0)))
	var parts: Array = look.get("parts", [])
	for i in parts.size():
		if parts[i] is Dictionary:
			var d: Dictionary = parts[i]
			var at: Array = d.get("at", [0.0, 0.0, 0.0])
			out.append([String(d.get("kit", kit)), String(d.get("part", "")),
					Transform3D(Basis(Vector3.UP, deg_to_rad(float(d.get("yaw", 0.0)))).scaled(Vector3.ONE * float(d.get("scale", 1.0))),
					Vector3(at[0], at[1], at[2]))])
			continue
		var p: Dictionary = parts_of(kit).get(String(parts[i]), {})
		if p.is_empty() or not look.has("kit_seed"):
			out.append([kit, String(parts[i]), Transform3D.IDENTITY])
			continue
		if i > 0:
			chain = chain * Transform3D(Basis.from_euler(Vector3(rng.randf_range(-tilt, tilt), rng.randf_range(-tilt, tilt),
					rng.randf_range(-tilt, tilt) * 2.0)), Vector3(0.0, 0.0, rng.randf_range(0.0, gap)))
		var fore: Vector3 = p["fore"]
		var x := chain * Transform3D(Basis.IDENTITY, -fore)
		out.append([kit, String(parts[i]), x])
		chain = x * Transform3D(Basis.IDENTITY, p["aft"])
		z_end = chain.origin.z
	if look.has("kit_seed"):   # the body origin is the middle of the chain
		var mid := Vector3(chain.origin.x * 0.5, 0.0, z_end * 0.5)
		for e: Array in out:
			e[2] = Transform3D((e[2] as Transform3D).basis, (e[2] as Transform3D).origin - mid)
	return out


## Per-instance colours and wear from `look.kit_look`; `kit_faction` takes the paint of a faction.
static func apply_look(mi: MeshInstance3D, look: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var c: Dictionary = look.get("kit_look", {})
	var fid := String(look.get("kit_faction", ""))
	var paint: Color = c.get("paint", Color(0.30, 0.27, 0.24))
	var paint2: Color = c.get("paint2", Color(0.50, 0.49, 0.45))
	var lamp: Color = c.get("light", Color(1.0, 0.75, 0.4))
	if fid != "":
		var f: FactionData = ContentRegistry.get_faction(fid)
		if f != null:
			var dull := float(c.get("faction_dull", 0.0))   # a dead ship keeps only part of its colour
			paint = Color.html(f.color_scheme.get("primary", "#808080")).lerp(paint, dull)
			paint2 = Color.html(f.color_scheme.get("secondary", "#AAAAAA")).lerp(paint2, dull)
			lamp = f.glow_color
	mi.set_instance_shader_parameter(&"paint", paint)
	mi.set_instance_shader_parameter(&"paint2", paint2)
	mi.set_instance_shader_parameter(&"metal", c.get("metal", Color(0.24, 0.25, 0.27)))
	mi.set_instance_shader_parameter(&"light", lamp)
	mi.set_instance_shader_parameter(&"look_a", Vector4(float(c.get("wear", 0.4)), float(c.get("frost", 0.0)),
			float(c.get("light_strength", 0.0)), float(c.get("flicker", 0.0))))
	mi.set_instance_shader_parameter(&"look_b", Vector4(float(c.get("detail_m", 1.5)), float(c.get("paint2_glow", 0.0)),
			float(posmod(int(look.get("kit_seed", 0)), 97)), 0.0))
