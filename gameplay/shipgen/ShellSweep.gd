class_name ShellSweep

## Superellipse shell with a domed end (system-shipgen.md §12). Port of `nose_shell` and `flare` in
## assets/blender/shipgen/zenith.py. The nose uses it as is; the engine passes a params copy with
## other numbers (and a ready-made forked cross-section in RING / PLAIN / FILLED).
## Blender axes. `p` = template constants merged with the genome (UPPER_CASE keys as in zenith.py).

## literal in zenith.py; move to template
const SPACING_SAMPLES := 4000   # dense angles for even strip spacing along the cut edge
const WELD := 1e-5              # remove_doubles distance
const SHARP_ANGLE := 35.0       # set_sharp_from_angle


static func build(p: Dictionary) -> MeshWriter.Part:
	var half_w: float = p.CORE_RADIUS - p.CORE_SHOWING
	var r: float = p.NOSE_RADIUS
	var shape := NoseMath.point_shape(p)
	var depth: float = shape[0]
	var curve: float = shape[1]
	var n: int = p.NOSE_AROUND
	var dome: int = p.NOSE_DOME_ROWS
	var t: float = p.SHELL_THICKNESS
	var ia := half_w - t
	var ih := r - t
	var ridge: float = p.RIDGE
	var peak: float = p.PEAK
	var ridge_round: float = p.RIDGE_ROUND
	var plain = p.PLAIN
	var filled = p.FILLED

	var ring: Array = []
	if p.RING:
		ring = p.RING
	else:
		# space the strips evenly along the cut edge; one quarter, mirrored, so the sides match exactly
		var dense := PackedFloat64Array()
		var length := PackedFloat64Array([0.0])
		var prev := Vector3.ZERO
		for k in SPACING_SAMPLES + 1:
			var a := PI / 2 * k / SPACING_SAMPLES
			dense.append(a)
			var e := _inner_edge(p, a, ia, ih)
			if k:
				length.append(length[k - 1] + (e - prev).length())
			prev = e
		var quarter := PackedFloat64Array()
		var ki := 0
		var m := n / 4
		for i in m + 1:
			while ki < SPACING_SAMPLES and length[ki] < length[SPACING_SAMPLES] * i / m - 1e-9:
				ki += 1
			quarter.append(dense[ki])
		quarter[m] = PI / 2
		var half := quarter.duplicate()
		for i in range(quarter.size() - 2, -1, -1):
			half.append(PI - quarter[i])
		var angles := half.duplicate()
		for i in range(half.size() - 2, 0, -1):
			angles.append(2 * PI - half[i])
		for q in angles:
			var cs := NoseMath.section(p, q)
			ring.append([half_w * cs[0], r * cs[1], ia * cs[0], ih * cs[1], cs[0], _inner_edge(p, q, ia, ih).y])
	n = ring.size()

	var part := MeshWriter.Part.new()
	var tip := -1
	if ridge == 0.0:
		tip = part.add_vert(Vector3(0, p.BODY_LENGTH + depth + peak, 0))
	var out: Array[PackedInt32Array] = []
	var inn: Array[PackedInt32Array] = []
	var flare_start: float = p.NOSE_FLARE_START
	var flare_rows: int = p.NOSE_FLARE_ROWS
	for i in n:
		var x: float = ring[i][0]
		var z: float = ring[i][1]
		var ix: float = ring[i][2]
		var iz: float = ring[i][3]
		var c: float = ring[i][4]
		var end: float = ring[i][5]
		var strip := PackedInt32Array()
		for kk in range(0 if ridge != 0.0 else 1, dome + 1):   # row 0 is the ridge
			var f := PI / 2 * kk / dome
			var across := pow(sin(f), 2 * curve)
			var y: float = p.BODY_LENGTH + depth * cos(f) + peak * pow(1 - across, 4)
			y -= ridge_round * (1 - sqrt(maxf(1 - c * c, 0))) * pow(1 - across, 2)
			var rx := x
			var rz := z
			var high := half_w
			if plain:
				var u := minf(cos(f) / p.ARM_FADE, 1)
				u = u * u * (3 - 2 * u)
				var px: float = plain[i][0]
				var pz: float = plain[i][1]
				high = plain[0][0]
				var fx: float = filled[i][0]
				var fz: float = filled[i][1]
				var g := maxf(1 - cos(f) / p.ARM_NOTCH, 0)
				rx = fx + (px - fx) * u + (x - fx) * g
				rz = fz + (pz - fz) * u + (z - fz) * g
			strip.append(part.add_vert(Vector3(rx * across + ridge * high * c * (1 - across), y, rz * across)))
		var bend := maxf(end, flare_start)
		for kk in flare_rows + 1:
			strip.append(part.add_vert(Vector3(x, bend + (end - bend) * kk / flare_rows, z)))
		out.append(strip)
		var front := minf(end + p.NOSE_LIP_DEPTH, p.BODY_LENGTH)
		bend = maxf(end, minf(front, flare_start))
		var wall := PackedInt32Array([part.add_vert(Vector3(ix, front, iz))])
		for kk in flare_rows + 1:
			wall.append(part.add_vert(Vector3(ix, bend + (end - bend) * kk / flare_rows, iz)))
		inn.append(wall)
	for i in n:
		var j := (i + 1) % n
		var s0 := out[i]
		var s1 := out[j]
		if ridge == 0.0:
			part.add_face(PackedInt32Array([tip, s0[0], s1[0]]), MeshWriter.PRIMARY)
		for kk in s0.size() - 1:
			part.add_face(PackedInt32Array([s0[kk], s0[kk + 1], s1[kk + 1], s1[kk]]), MeshWriter.PRIMARY)
		part.add_face(PackedInt32Array([s0[-1], inn[i][-1], inn[j][-1], s1[-1]]), MeshWriter.PRIMARY)   # back lip
		for kk in inn[i].size() - 1:   # short inside wall
			part.add_face(PackedInt32Array([inn[i][kk + 1], inn[i][kk], inn[j][kk], inn[j][kk + 1]]), MeshWriter.PRIMARY)
	part.weld(WELD)   # strips that end before the flare
	_orient_outward(part, p)
	part.sharp_angle_deg = SHARP_ANGLE
	return part


## Bend the back ends outward (zenith.py `flare`). Call after the glow is merged, as build() does.
static func flare(part: MeshWriter.Part, p: Dictionary) -> void:
	for i in part.verts.size():
		part.verts[i] = NoseMath.flare_point(p, part.verts[i])


static func _inner_edge(p: Dictionary, q: float, ia: float, ih: float) -> Vector3:
	var cs := NoseMath.section(p, q)
	return Vector3(ia * cs[0], NoseMath.shell_end(p, q), ih * cs[1])


## Blender `recalc_face_normals`. The faces above are wound consistently (each shared edge runs
## both ways), so one test decides: the face at the front tip must look forward (+Y).
static func _orient_outward(part: MeshWriter.Part, _p: Dictionary) -> void:
	var best := 0
	for i in part.faces.size():
		if _centre(part, i).y > _centre(part, best).y:
			best = i
	if MeshWriter.face_normal(part.verts, part.faces[best]).y < 0.0:
		for i in part.faces.size():
			part.faces[i].reverse()


static func _centre(part: MeshWriter.Part, i: int) -> Vector3:
	var c := Vector3.ZERO
	for v in part.faces[i]:
		c += part.verts[v]
	return c / part.faces[i].size()
