class_name MeshWriter

## Shared mesh writer of the ship generator (system-shipgen.md §12, GODOT_PLAN.md §2).
## Parts are built in Blender axes (+Y nose, +Z up, faces counter-clockwise seen from outside),
## exactly as zenith.py builds them. `commit` converts once: Godot (x, y, z) = Blender (x, z, -y),
## and reverses the winding (Godot front faces are clockwise).
##
## Normals follow Blender's smooth shading: corners of smooth faces share a normal across an edge
## unless the edge is sharp. An edge is sharp when it is marked sharp, when the two face normals
## differ by more than `sharp_angle_deg`, when the face colour codes differ (hard edge where glow
## meets primary), or when a face is flat.

## Colour code ids (index into the `colors` array given to commit).
const PRIMARY := 0
const SECONDARY := 1
const GLOW := 2
const ENGINE := 3


## One part being built. Blender axes.
class Part:
	var verts := PackedVector3Array()
	var faces: Array[PackedInt32Array] = []
	var codes := PackedByteArray()
	var smooth: Array[bool] = []
	## Edges marked sharp by hand: key = Vector2i(min, max) vertex index.
	var sharp := {}
	## Sharp by angle (degrees); negative = off. Blender `set_sharp_from_angle`.
	var sharp_angle_deg := -1.0
	## Shader parameters of a glow drawn on this part (NoseGlow.pattern), or empty.
	var glow_pattern := {}

	func add_vert(p: Vector3) -> int:
		verts.append(p)
		return verts.size() - 1

	func add_face(idx: PackedInt32Array, code: int, is_smooth := true) -> void:
		faces.append(idx)
		codes.append(code)
		smooth.append(is_smooth)

	func mark_sharp(a: int, b: int) -> void:
		sharp[Vector2i(mini(a, b), maxi(a, b))] = true

	## Append another part (for example the glow onto the nose). Indices shift.
	func merge(other: Part) -> void:
		var base := verts.size()
		verts.append_array(other.verts)
		for i in other.faces.size():
			var f := other.faces[i].duplicate()
			for k in f.size():
				f[k] += base
			add_face(f, other.codes[i], other.smooth[i])
		for e: Vector2i in other.sharp:
			sharp[Vector2i(e.x + base, e.y + base)] = true

	## Merge vertices closer than `dist` (Blender remove_doubles). Faces that collapse below 3
	## distinct vertices are dropped; repeated vertices inside a face are removed.
	func weld(dist: float) -> void:
		var remap := PackedInt32Array()
		remap.resize(verts.size())
		var cells := {}
		var kept := PackedVector3Array()
		for i in verts.size():
			var p := verts[i]
			var c := Vector3i((p / dist).round())
			var found := -1
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						for j: int in cells.get(c + Vector3i(dx, dy, dz), []):
							if kept[j].distance_to(p) <= dist:
								found = j
								break
						if found >= 0: break
					if found >= 0: break
				if found >= 0: break
			if found < 0:
				found = kept.size()
				kept.append(p)
				if not cells.has(c):
					cells[c] = []
				cells[c].append(found)
			remap[i] = found
		verts = kept
		var new_faces: Array[PackedInt32Array] = []
		var new_codes := PackedByteArray()
		var new_smooth: Array[bool] = []
		for i in faces.size():
			var f := PackedInt32Array()
			for v in faces[i]:
				var r := remap[v]
				if f.is_empty() or (f[f.size() - 1] != r and f[0] != r):
					f.append(r)
			if f.size() >= 3:
				new_faces.append(f)
				new_codes.append(codes[i])
				new_smooth.append(smooth[i])
		faces = new_faces
		codes = new_codes
		smooth = new_smooth
		var new_sharp := {}
		for e: Vector2i in sharp:
			var a := remap[e.x]
			var b := remap[e.y]
			if a != b:
				new_sharp[Vector2i(mini(a, b), maxi(a, b))] = true
		sharp = new_sharp

	func triangle_count() -> int:
		var n := 0
		for f in faces:
			n += f.size() - 2
		return n


static func to_godot(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


## Newell normal of a polygon (Blender axes, counter-clockwise = outward). Length 0 if degenerate.
static func face_normal(verts: PackedVector3Array, f: PackedInt32Array) -> Vector3:
	var n := Vector3.ZERO
	for i in f.size():
		var a := verts[f[i]]
		var b := verts[f[(i + 1) % f.size()]]
		n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	return n.normalized()


## Triangles of one face (local corner indices 0..n-1), counter-clockwise like the face.
static func _split(verts: PackedVector3Array, f: PackedInt32Array, n: Vector3) -> PackedInt32Array:
	if f.size() == 3:
		return PackedInt32Array([0, 1, 2])
	if f.size() == 4:
		return PackedInt32Array([0, 1, 2, 0, 2, 3])
	# n-gon: project on the face plane and ear-clip (handles non-convex caps).
	var helper := Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD
	var u := helper.cross(n).normalized()
	var w := n.cross(u)
	var poly := PackedVector2Array()
	for v in f:
		poly.append(Vector2(verts[v].dot(u), verts[v].dot(w)))
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		push_error("MeshWriter: n-gon of %d corners did not triangulate" % f.size())
	# make every triangle counter-clockwise seen from outside (along -n), like the face
	for t in range(0, tris.size(), 3):
		var a := verts[f[tris[t]]]
		var tn := (verts[f[tris[t + 1]]] - a).cross(verts[f[tris[t + 2]]] - a)
		if tn.dot(n) < 0.0:
			var s := tris[t + 1]
			tris[t + 1] = tris[t + 2]
			tris[t + 2] = s
	return tris


## Build the ArrayMesh of a part. `colors` maps code id -> vertex colour (from the template).
static func commit(part: Part, colors: Array[Color]) -> ArrayMesh:
	return to_mesh(arrays(part, colors))


## ArrayMesh from arrays(). Main thread (it talks to the RenderingServer).
static func to_mesh(surface: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return mesh


## Surface arrays of a part: plain data, safe on a worker thread (system-ship §5 Thread build).
static func arrays(part: Part, colors: Array[Color]) -> Array:
	var nf := part.faces.size()
	var fn := PackedVector3Array()
	fn.resize(nf)
	for i in nf:
		fn[i] = face_normal(part.verts, part.faces[i])
	var cos_limit := cos(deg_to_rad(part.sharp_angle_deg)) if part.sharp_angle_deg >= 0.0 else -2.0

	# corners: one per (face, corner). Union corners of neighbouring smooth faces across smooth edges.
	var corner_base := PackedInt32Array()
	corner_base.resize(nf)
	var total := 0
	for i in nf:
		corner_base[i] = total
		total += part.faces[i].size()
	var parent := PackedInt32Array()
	parent.resize(total)
	for i in total:
		parent[i] = i
	var edge_owner := {}   # Vector2i edge -> [face, corner a, corner b]
	for i in nf:
		var f := part.faces[i]
		for k in f.size():
			var a := f[k]
			var b := f[(k + 1) % f.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			var ca := corner_base[i] + k
			var cb := corner_base[i] + (k + 1) % f.size()
			if not edge_owner.has(key):
				edge_owner[key] = [i, ca, cb, a]
				continue
			var o: Array = edge_owner[key]
			var j: int = o[0]
			if not (part.smooth[i] and part.smooth[j]) or part.codes[i] != part.codes[j] \
					or part.sharp.has(key) or fn[i].dot(fn[j]) < cos_limit:
				continue
			# match corners by vertex index (the other face runs the edge the other way)
			var oa: int = o[1] if o[3] == a else o[2]
			var ob: int = o[2] if o[3] == a else o[1]
			_union(parent, ca, oa)
			_union(parent, cb, ob)

	# one output vertex per corner group; normal = corner-angle weighted face normals
	var group_of := {}
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var corner_out := PackedInt32Array()
	corner_out.resize(total)
	for i in nf:
		var f := part.faces[i]
		for k in f.size():
			var c := corner_base[i] + k
			var r := _root(parent, c)
			if not group_of.has(r):
				group_of[r] = out_v.size()
				out_v.append(to_godot(part.verts[f[k]]))
				out_n.append(Vector3.ZERO)
				out_c.append(colors[part.codes[i]])
			corner_out[c] = group_of[r]
			var p := part.verts[f[k]]
			var e1 := (part.verts[f[(k + 1) % f.size()]] - p).normalized()
			var e2 := (part.verts[f[(k + f.size() - 1) % f.size()]] - p).normalized()
			var weight := acos(clampf(e1.dot(e2), -1.0, 1.0)) if part.smooth[i] else 1.0
			out_n[group_of[r]] += to_godot(fn[i]) * weight
	for i in out_n.size():
		out_n[i] = out_n[i].normalized()

	var idx := PackedInt32Array()
	for i in nf:
		var tris := _split(part.verts, part.faces[i], fn[i])
		for t in range(0, tris.size(), 3):
			# reverse: Godot front faces are clockwise
			idx.append(corner_out[corner_base[i] + tris[t]])
			idx.append(corner_out[corner_base[i] + tris[t + 2]])
			idx.append(corner_out[corner_base[i] + tris[t + 1]])

	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = out_v
	surface[Mesh.ARRAY_NORMAL] = out_n
	surface[Mesh.ARRAY_COLOR] = out_c
	surface[Mesh.ARRAY_INDEX] = idx
	return surface


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	parent[_root(parent, a)] = _root(parent, b)
