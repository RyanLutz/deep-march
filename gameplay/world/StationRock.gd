extends RefCounted
class_name StationRock

## The generated asteroid a station is built on (StationModuleDefinition "Generated rock",
## system-pirates.md). The same generator, shader and rock colour as every other asteroid
## (AsteroidMeshBuilder). Deterministic from the station key, so a client builds the same rock.

## Adds the mesh and the struts under `node` and the collision shape to `body` (both at `xform`).
## Returns {"centre": rock centre in module space, "reach": largest horizontal radius (m)}.
static func build(def: StationModuleDefinition, key: String, body: Node3D, node: Node3D,
		xform: Transform3D, faction: StringName) -> Dictionary:
	var galaxy_seed: int = StarField.get_galaxy_seed()
	var system := String(LocationDirectory.system_of(StringName(key.get_slice("#", 0))))
	var richness := AsteroidMeshBuilder.config().plain_richness
	var mesh := AsteroidMeshBuilder.large_mesh(key, galaxy_seed)
	var faces := AsteroidMeshBuilder.surface_faces(mesh, richness)
	var size := Vector3(1.0, def.rock_height_scale, 1.0) * def.rock_radius_m
	for i in faces.size():
		faces[i] *= size

	var seat := _seat(def, faces)
	var turn := Basis(Vector3.UP, float(seat["yaw"]))
	var centre := Vector3(def.rock_face.x, 0.0, def.rock_face.z - float(seat["front"]) - 0.5)
	var reach := 0.0
	for i in faces.size():
		faces[i] = turn * faces[i] + centre
		reach = maxf(reach, Vector2(faces[i].x - centre.x, faces[i].z - centre.z).length())

	var mi := MeshInstance3D.new()
	mi.name = "AsteroidRock"
	mi.mesh = mesh
	mi.transform = Transform3D(turn.scaled(size), centre)
	AsteroidMeshBuilder.apply_look(mi, "rock", richness, AsteroidMeshBuilder.rock_color(system, galaxy_seed))
	node.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.name = "RockShape"
	cs.shape = shape
	cs.transform = xform
	body.add_child(cs)
	_braces(def, faces, body, node, xform, faction)
	return {"centre": centre, "reach": reach}


## The turn of the rock whose +Z face is flattest behind the structures, and how far that face
## comes toward them (from the rock centre).
static func _seat(def: StationModuleDefinition, faces: PackedVector3Array) -> Dictionary:
	const BINS := 6
	var half := def.rock_face_width_m * 0.5
	var best := {"yaw": 0.0, "front": def.rock_radius_m, "score": INF}
	for t in maxi(def.rock_turns, 1):
		var yaw := TAU * t / maxi(def.rock_turns, 1)
		var c := cos(yaw)
		var s := sin(yaw)
		var front := 0.0
		var wide := 0.0
		var bins := PackedFloat32Array()
		bins.resize(BINS)
		for p in faces:
			var x := p.x * c + p.z * s
			var z := p.z * c - p.x * s
			wide = maxf(wide, absf(x))
			if z <= 0.0 or absf(x) > half + 15.0 or p.y < def.rock_face_heights.x or p.y > def.rock_face_heights.y:
				continue
			front = maxf(front, z)
			if absf(p.y) <= 25.0:   # flatness is judged at the level of the deck
				var b := clampi(int((x + half) / def.rock_face_width_m * BINS), 0, BINS - 1)
				bins[b] = maxf(bins[b], z)
		var worst := 0.0
		for b in BINS:
			worst = maxf(worst, front - bins[b])
		# A rock narrower than 1.5 x the structures does not read as much larger than them.
		var score := worst + maxf(def.rock_face_width_m * 1.5 - wide * 2.0, 0.0) * 4.0
		if score < float(best["score"]):
			best = {"yaw": yaw, "front": front, "score": score}
	return best


## One strut or gangway (`part`) per entry, from the structure to the first surface along its direction,
## with a plate on it.
static func _braces(def: StationModuleDefinition, faces: PackedVector3Array, body: Node3D, node: Node3D,
		xform: Transform3D, faction: StringName) -> void:
	var parts: Dictionary = Station.load_parts(def.rock_brace_model)
	for n in def.rock_braces.size():
		var from: Vector3 = def.rock_braces[n]["from"]
		var dir: Vector3 = (def.rock_braces[n]["dir"] as Vector3).normalized()
		var best := INF
		var normal := Vector3.BACK
		for attempt in 2:   # a sloped strut that passes over or under the rock goes level instead
			if attempt == 1:
				dir = Vector3(dir.x, 0.0, dir.z).normalized()
			for i in range(0, faces.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, faces[i], faces[i + 1], faces[i + 2])
				if hit != null and from.distance_to(hit) < best:
					best = from.distance_to(hit)
					normal = (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()   # clockwise = front
			if best < INF:
				break
		if best == INF:
			continue
		var length := best + def.rock_embed_m
		var holder := Node3D.new()
		holder.name = "Brace_%d" % n
		holder.transform = Transform3D(Basis.looking_at(dir), from)
		holder.set_meta(&"surface_m", best)
		var part := String(def.rock_braces[n].get("part", "brace_segment"))
		var count := maxi(1, roundi(length / 10.0))
		for k in count:
			var seg: Node3D = parts[part].duplicate()
			seg.transform = Transform3D(Basis.from_scale(Vector3(1, 1, length / (count * 10.0))), Vector3(0, 0, -length * k / count))
			holder.add_child(seg)
		var plate: Node3D = parts["brace_anchor"].duplicate()
		plate.transform = holder.transform.affine_inverse() * Transform3D(Basis.looking_at(-normal), from + dir * best)
		holder.add_child(plate)
		Station.apply_material(holder, faction)
		if part == "brace_walk":   # a gangway is at the plane: ships must not pass through it
			var box := BoxShape3D.new()
			box.size = Vector3((parts[part] as MeshInstance3D).get_aabb().size.x, 8.0, length)
			var cs := CollisionShape3D.new()
			cs.shape = box
			cs.transform = xform * holder.transform * Transform3D(Basis.IDENTITY, Vector3(0, -1, -length * 0.5))
			body.add_child(cs)
		node.add_child(holder)
