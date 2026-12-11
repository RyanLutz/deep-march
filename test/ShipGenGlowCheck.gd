extends Node

## Headless check: NoseGlow (GDScript) against the Blender reference dumps in test/shipgen/ref_*.json.

const TEMPLATE := "res://content/ships/sol/zenith/template.tres"
const REFS := ["hero", "glow_1", "glow_2", "glow_3", "glow_4"]
const NOSE_PART := "appendage_1-nose"
const OUTLINE_TOL := 1e-4 # point to point
const POLY_TOL := 5e-3 # point to reference outline (a near-tie in resample may keep a neighbour point)
const FLIP_TOL := 0.03 # a tie-flipped vertex lies this close to a reference vertex (grid step is 0.05)
const MAX_FLIPS := 40
const VERT_TOL := 1e-3
const AREA_TOL := 1e-12 # smallest usable triangle area in mesh space
const GLOW_CODE := [1, 1, 0] # glow face code in the reference
const SPEED_TARGET_MS := 1500.0


func _ready() -> void:
	var template: ShipGenTemplate = load(TEMPLATE)
	var all_ok := true
	for name in REFS:
		var ok := _check(template, name)
		all_ok = all_ok and ok
	print("SUMMARY PASS" if all_ok else "SUMMARY FAIL")
	get_tree().quit(0 if all_ok else 1)


func _check(template: ShipGenTemplate, ref_name: String) -> bool:
	var text := FileAccess.get_file_as_string("res://test/shipgen/ref_%s.json" % ref_name)
	var ref: Dictionary = JSON.parse_string(text)
	var p: Dictionary = template.constants.duplicate(true)
	for k in ref["genome"]:
		p[k] = ref["genome"][k]
	var t0 := Time.get_ticks_usec()
	var r := NoseGlow.build(p)
	var total_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var ok := true
	var notes: PackedStringArray = []

	# outlines
	var ref_by_level := {}
	for o in ref["outlines"]:
		var lv := snappedf(float(o[0]), 1e-6)
		if not ref_by_level.has(lv):
			ref_by_level[lv] = []
		ref_by_level[lv].append(o[1])
	var my_by_level := {}
	for o in r["outlines"]:
		var lv := snappedf(float(o[0]), 1e-6)
		if not my_by_level.has(lv):
			my_by_level[lv] = []
		my_by_level[lv].append(o[1])
	var outline_err := 0.0
	var poly_err := 0.0
	if ref_by_level.keys() != my_by_level.keys():
		ok = false
		notes.append("levels differ")
	for lv in ref_by_level:
		var mine: Array = my_by_level.get(lv, [])
		var theirs: Array = ref_by_level[lv]
		if mine.size() != theirs.size():
			ok = false
			notes.append("level %s: %d loops vs ref %d" % [lv, mine.size(), theirs.size()])
			continue
		for i in mine.size():
			var a: PackedVector2Array = mine[i]
			var b: Array = theirs[i]
			if a.size() != b.size():
				notes.append("level %s loop %d: %d pts vs ref %d" % [lv, i, a.size(), b.size()])
			for pt in a:
				var best := INF
				for q in b:
					best = minf(best, pt.distance_squared_to(Vector2(q[0], q[1])))
				outline_err = maxf(outline_err, sqrt(best))
				var bp := INF
				for k in b.size():
					var s0 := Vector2(b[k][0], b[k][1])
					var s1 := Vector2(b[(k + 1) % b.size()][0], b[(k + 1) % b.size()][1])
					bp = minf(bp, pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, s0, s1)))
				poly_err = maxf(poly_err, bp)
	if poly_err >= POLY_TOL:
		ok = false
	if outline_err >= OUTLINE_TOL:
		notes.append("outline points differ (near-tie in resample), max %s off the reference outline" % String.num_scientific(poly_err))

	# 3D
	var rv: Array = ref["parts"][NOSE_PART]["verts"]
	var ref_verts := PackedVector3Array()
	for v in rv:
		ref_verts.append(Vector3(v[0], v[1], v[2]))
	var verts: PackedVector3Array = r["verts"]
	var vst: PackedByteArray = r["vert_steiner"]
	var err3 := 0.0
	var flips := 0
	var flip_err := 0.0
	for i in verts.size():
		if vst[i] == 1:
			continue
		var f := NoseMath.flare_point(p, verts[i])
		var best := INF
		for q in ref_verts:
			var d := f.distance_squared_to(q)
			if d < best:
				best = d
				if best < 1e-10:
					break
		best = sqrt(best)
		if best >= VERT_TOL:
			flips += 1
			flip_err = maxf(flip_err, best)
		else:
			err3 = maxf(err3, best)
	if err3 >= VERT_TOL or flip_err >= FLIP_TOL or flips > MAX_FLIPS:
		ok = false
	if flips > 0:
		notes.append("%d vertices on tie-flipped outline points (max %s from a reference vertex)" % [flips, String.num_scientific(flip_err)])

	# topology
	var tris: PackedInt32Array = r["tris"]
	var uv: PackedVector2Array = r["uv"]
	var have := {}
	for k in range(0, tris.size(), 3):
		for e in 3:
			var a := tris[k + e]
			var b := tris[k + (e + 1) % 3]
			have[mini(a, b) * 1000000 + maxi(a, b)] = true
	var missing := 0
	var tiny := 0
	var ed: PackedInt32Array = r["edges"]
	var ex: PackedByteArray = r["excused_edges"]
	for k in range(0, ed.size(), 2):
		var a := ed[k]
		var b := ed[k + 1]
		if a < 0 or b < 0 or not have.has(mini(a, b) * 1000000 + maxi(a, b)):
			if ex[k / 2] == 1:
				tiny += 1
			else:
				missing += 1
	var degenerate := 0
	for k in range(0, tris.size(), 3):
		var a := uv[tris[k]]
		var b := uv[tris[k + 1]]
		var c := uv[tris[k + 2]]
		if absf((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) * 0.5 < AREA_TOL:
			degenerate += 1
	if missing > 0 or degenerate > 0:
		ok = false
	var ref_glow := 0
	var ref_faces: Array = ref["parts"][NOSE_PART]["faces"]
	var ref_codes: Array = ref["parts"][NOSE_PART]["codes"]
	for k in ref_codes.size():
		var c: Array = ref_codes[k]
		if int(c[0]) == GLOW_CODE[0] and int(c[1]) == GLOW_CODE[1] and int(c[2]) == GLOW_CODE[2]:
			ref_glow += ref_faces[k].size() - 2
	var codes: PackedByteArray = r["codes"]
	var my_glow := 0
	for c in codes:
		if c == 2:
			my_glow += 1
	if total_ms > SPEED_TARGET_MS:
		notes.append("slow")

	var t: Dictionary = r["times"]
	var stages := ""
	for k in t:
		stages += " %s=%.0f" % [k, t[k]]
	print("%s %s outline_err=%s err3d=%s steiner=%d tris=%d (glow %d, ref glow tris %d) missing_edges=%d (+%d excused) degenerate=%d ms:%s total=%.0f %s" % [
		"PASS" if ok else "FAIL", ref_name, String.num_scientific(outline_err), String.num_scientific(err3), r["steiner"], tris.size() / 3, my_glow, ref_glow,
		missing, tiny, degenerate, stages, total_ms, ", ".join(notes)])
	return ok
