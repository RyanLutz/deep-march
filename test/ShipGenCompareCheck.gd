extends Node

## Headless check: Godot generator parts against the Blender reference dumps in test/shipgen/
## (written by zenith.py dump()). Compares every point both ways, face count and face direction.
## Run: Godot --headless --path . res://test/ShipGenCompareCheck.tscn

const TEMPLATE := "res://content/ships/sol/zenith/template.tres"
const REF_DIR := "res://test/shipgen/"
const POINT_TOL := 1e-4      # m. Straight ports must match this closely.
const WATCHDOG_SEC := 300.0  # a script error stops _ready before quit(); this ends the run anyway

var _fail := false


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SEC).timeout.connect(func(): print("SUMMARY FAIL (watchdog)"); get_tree().quit(2))
	var tpl: ShipGenTemplate = load(TEMPLATE)
	for file in DirAccess.get_files_at(REF_DIR):   # test-only: reads the source folder in the editor
		if not file.begins_with("ref_") or not file.ends_with(".json"):
			continue
		var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REF_DIR + file))
		var ref_parts := {}
		for key: String in ref.parts:   # Blender adds .001 suffixes to repeated object names
			ref_parts[key.get_slice(".", 0)] = ref.parts[key]
		var p := ZenithBuilder.prepare(_params(tpl, ref.genome))
		var t0 := Time.get_ticks_usec()
		var parts := {}
		if ref_parts.has("core_1-orb"):
			parts["core_1-orb"] = ZenithBuilder.core(p)
		if ref_parts.has("appendage_1-nose"):
			# The glow is checked by ShipGenGlowCheck (its triangles differ on purpose). Here: the shell
			# alone, flared, against the reference nose's first points and faces (the glow comes after).
			var nose_shell := ShellSweep.build(p)
			ShellSweep.flare(nose_shell, p)
			parts["appendage_1-nose"] = nose_shell
			ref_parts["appendage_1-nose"] = _head(ref_parts["appendage_1-nose"], nose_shell)
			var whole := ZenithBuilder.nose(p)
			print("%s  nose with glow: %d faces (reference %d)" % [file.get_basename(), whole.faces.size(),
					ref.parts["appendage_1-nose"].faces.size()])
		if ref_parts.has("appendage_2-engine"):
			var shell := ZenithBuilder.engine_shell(p)
			parts["appendage_2-engine"] = shell
			parts["appendage_3-thrusters"] = ZenithBuilder.thrusters(p, shell) if shell else null
			parts["appendage_4-halos"] = ZenithBuilder.halos(p, shell) if shell else null
			parts["structure_1-block"] = ZenithBuilder.engine_block(p)
			parts["structure_2-weapon-faces"] = ZenithBuilder.weapon_faces(p)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		var line := "%s  %.0f ms" % [file.get_basename(), ms]
		for name: String in parts:
			line += "  " + _compare(name, parts[name], ref_parts[name])
		print(line)
	print("SUMMARY FAIL" if _fail else "SUMMARY PASS")
	get_tree().quit(1 if _fail else 0)


## The reference part cut to the first points and faces, as many as `part` has.
static func _head(ref: Dictionary, part: MeshWriter.Part) -> Dictionary:
	var faces: Array = ref.faces.slice(0, part.faces.size())
	var tris := 0
	for f: Array in faces:
		tris += f.size() - 2
	return {"verts": ref.verts.slice(0, part.verts.size()), "faces": faces, "tris": tris}


static func _params(tpl: ShipGenTemplate, genome: Dictionary) -> Dictionary:
	var p := tpl.constants.duplicate(true)
	for k: String in genome:
		p[k] = genome[k]
	return p


func _compare(name: String, part: MeshWriter.Part, ref: Dictionary) -> String:
	if part == null:
		_fail = true
		return "%s: NULL" % name
	var rv := PackedVector3Array()
	for v: Array in ref.verts:
		rv.append(Vector3(v[0], v[1], v[2]))
	var ab := _max_nearest(part.verts, rv)
	var ba := _max_nearest(rv, part.verts)
	# face direction: each reference face's normal against the Godot face with the same centre
	# A key can hold more than one face (back-to-back faces share a centre).
	var by_centre := {}
	for i in part.faces.size():
		var k := _key(_centre(part.verts, part.faces[i]))
		if not by_centre.has(k):
			by_centre[k] = []
		by_centre[k].append(MeshWriter.face_normal(part.verts, part.faces[i]))
	var flipped := 0
	var missing := 0
	for f: Array in ref.faces:
		var idx := PackedInt32Array(f)
		var k := _key(_centre(rv, idx))
		var n := MeshWriter.face_normal(rv, idx)
		if n == Vector3.ZERO:
			continue   # zero-area face (repeated outline point in zenith.py): no direction to compare
		var found := false
		var same := false
		for dx in range(-1, 2):   # a centre near a cell edge can round into the next cell
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					for m: Vector3 in by_centre.get(k + Vector3i(dx, dy, dz), []):
						found = true
						same = same or m.dot(n) > 0.99
		if not found:
			missing += 1
		elif not same:
			flipped += 1
	var ok: bool = ab < POINT_TOL and ba < POINT_TOL and part.faces.size() == ref.faces.size() \
			and flipped == 0 and missing == 0 and part.triangle_count() == int(ref.tris)
	var mesh := MeshWriter.commit(part, [Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1)])
	if not ok:
		_fail = true
	return "%s %s v%d/%d f%d/%d err %s/%s flip %d miss %d tris %d" % [
		name, "ok" if ok else "FAIL", part.verts.size(), rv.size(), part.faces.size(), ref.faces.size(),
		String.num_scientific(snappedf(ab, 1e-7)), String.num_scientific(snappedf(ba, 1e-7)), flipped, missing, mesh.get_faces().size() / 3]


static func _centre(verts: PackedVector3Array, f: PackedInt32Array) -> Vector3:
	var c := Vector3.ZERO
	for v in f:
		c += verts[v]
	return c / f.size()


static func _key(v: Vector3) -> Vector3i:
	return Vector3i((v * 1000.0).round())   # 1 mm cells


## Largest distance from a point of `a` to its nearest point of `b`.
static func _max_nearest(a: PackedVector3Array, b: PackedVector3Array) -> float:
	const CELL := 0.05
	var grid := {}
	for i in b.size():
		var c := Vector3i((b[i] / CELL).floor())
		if not grid.has(c):
			grid[c] = PackedInt32Array()
		grid[c].append(i)
	var worst := 0.0
	for q in a:
		var c := Vector3i((q / CELL).floor())
		var best := INF
		for r in range(1, 40):   # grow the search until something is found, then one more ring
			for dx in range(-r, r + 1):
				for dy in range(-r, r + 1):
					for dz in range(-r, r + 1):
						if maxi(maxi(absi(dx), absi(dy)), absi(dz)) != r and r > 1:
							continue
						for j in grid.get(c + Vector3i(dx, dy, dz), PackedInt32Array()):
							best = minf(best, q.distance_to(b[j]))
			if best <= (r - 1) * CELL:
				break
		worst = maxf(worst, best)
	return worst
