class_name ZenithBuilder

## Sol "Zenith" class builder (system-shipgen.md §12). Port of the class parts of
## assets/blender/shipgen/zenith.py: engine shell (styles A-D), weapon solid, block, thrusters, halos.
## Blender axes. `p` = template constants merged with the genome; `prepare` fills the style keys.

## literals in zenith.py; move to template
const MOUNT_CORE_CLEAR := 0.05       # mount_spots: first mount starts this far past the core
const ARM_SEARCH_START := 9.0        # arm_outline: start radius of the outline search
const ARM_SEARCH_STEP := 0.05
const ARM_BISECT := 20
const ARM_GRAD_EPS := 1e-4
const ARM_SAMPLES := 720
const PLAIN_SAMPLES := 2000
const WALL_HIDDEN_X := 1.5           # weapon_faces: inner end, hidden inside the core
const WALL_FORK_STEP := 8            # weapon_faces: every 8th outline point on forked engines
const WALL_ROUND_CUTS := 16
const WALL_CORE_INSET := 0.1
const SHARP_ANGLE := 35.0


## Copy of p with MOUNTS and ENGINE_ARMS set from ENGINE_STYLE (zenith.py build()).
static func prepare(p: Dictionary) -> Dictionary:
	var q := p.duplicate()
	var style: Array = p.ENGINE_STYLES[p.ENGINE_STYLE]
	q.MOUNTS = style[0]
	q.ENGINE_ARMS = style[1]
	return q


# ---- forked cross-section ----

## About the distance outside the forked cross-section (negative = inside). x sideways, z up.
static func arm_field(p: Dictionary, x: float, z: float) -> float:
	x = absf(x)
	var bw: float = p.ARM_BODY[0]
	var bh: float = p.ARM_BODY[1]
	var d := (pow(pow(x / bw, 3) + pow(absf(z / bh), 3), 1.0 / 3.0) - 1) * bh
	var fillet: float = p.ARM_FILLET
	for arm: Array in p.ENGINE_ARMS:
		var a := deg_to_rad(arm[0])
		var reach: float = arm[1]
		var size: float = arm[2]
		var u := x * cos(a) + z * sin(a)
		var v := z * cos(a) - x * sin(a)
		var r: float = p.ARM_ROOT + (0.63 * size + 0.22 - p.ARM_ROOT) * clampf(u / reach, 0, 1)
		var e := pow(pow(maxf(maxf(u - reach, -u), 0), 3) + pow(absf(v), 3), 1.0 / 3.0) - r
		var h := maxf(fillet - absf(d - e), 0) / fillet
		d = minf(d, e) - h * h * fillet / 4
	return d


## Right half of the cross-section, top to bottom, as Vector2(x, z), moved `inset` m inward.
static func arm_outline(p: Dictionary, inset := 0.0, samples := ARM_SAMPLES) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in samples + 1:
		var a := PI / 2 - PI * k / samples
		var c := cos(a)
		var s := sin(a)
		var r := ARM_SEARCH_START
		while arm_field(p, r * c, r * s) > 0:
			r -= ARM_SEARCH_STEP
		var lo := r
		var hi := r + ARM_SEARCH_STEP
		for _i in ARM_BISECT:
			var mid := (lo + hi) / 2
			if arm_field(p, mid * c, mid * s) <= 0:
				lo = mid
			else:
				hi = mid
		var x := lo * c
		var z := lo * s
		var e := ARM_GRAD_EPS
		var gx := 0.0
		if k != 0 and k != samples:   # middle line: straight up/down
			gx = arm_field(p, x + e, z) - arm_field(p, x - e, z)
		var gz := arm_field(p, x, z + e) - arm_field(p, x, z - e)
		var g := sqrt(gx * gx + gz * gz)
		pts.append(Vector2(maxf(x - inset * gx / g, 0.0), z - inset * gz / g))
	return pts


## The cross-section list ShellSweep wants for a forked engine. Mirrored left/right.
static func arm_ring(p: Dictionary, n: int) -> Array:
	var outer := arm_outline(p)
	var inner := arm_outline(p, p.SHELL_THICKNESS)
	var keep: float = p.CORE_RADIUS + p.SHELL_GAP
	var far := 0.0
	for q in inner:
		far = maxf(far, q.length())
	var ends := PackedFloat64Array()
	for q in inner:
		var d := q.length()
		ends.append(sqrt(keep * keep - d * d) if d < keep else -p.ENGINE_TAIL * sqrt((d - keep) / (far - keep)))
	var length := PackedFloat64Array([0.0])
	for k in range(1, inner.size()):
		length.append(length[k - 1] + Vector3(inner[k].x, inner[k].y, ends[k]).distance_to(Vector3(inner[k - 1].x, inner[k - 1].y, ends[k - 1])))
	var half := n / 2
	var right: Array = []
	for i in half + 1:
		var k := mini(bisect_left(length, length[length.size() - 1] * i / half - 1e-9), inner.size() - 1)
		right.append([outer[k].y, outer[k].x, inner[k].y, inner[k].x, cos(PI * i / half), ends[k]])   # nose coordinates: up first
	var out := right.duplicate()
	for i in range(right.size() - 2, 0, -1):
		var e: Array = right[i]
		out.append([e[0], -e[1], e[2], -e[3], e[4], e[5]])
	return out


## ring with the notch between each pair of neighbouring arms bridged by a straight run.
static func filled_ring(p: Dictionary, ring: Array) -> Array:
	var half := ring.size() / 2
	var pts := PackedVector2Array()   # right side, (side, up), top to bottom
	for i in half + 1:
		pts.append(Vector2(ring[i][1], ring[i][0]))
	var angle := PackedFloat64Array()
	for q in pts:
		angle.append(rad_to_deg(atan2(q.y, q.x)))
	var arms: Array = []
	for arm: Array in p.ENGINE_ARMS:
		arms.append(float(arm[0]))
	arms.sort()
	arms.reverse()
	var mids: Array = [90.0]
	for i in arms.size() - 1:
		mids.append((arms[i] + arms[i + 1]) / 2)
	mids.append(-90.0)
	var tips: Array[int] = []
	for m in mids.size() - 1:
		var hi: float = mids[m]
		var lo: float = mids[m + 1]
		var best := -1
		for k in half + 1:
			if lo <= angle[k] and angle[k] <= hi and (best < 0 or pts[k].length() > pts[best].length()):
				best = k
		tips.append(best)
	var out := pts.duplicate()
	for t in tips.size() - 1:
		var a := tips[t]
		var b := tips[t + 1]
		var hull := PackedVector2Array()
		for k in range(a, b + 1):
			var q := pts[k]
			while hull.size() > 1 and (hull[-1] - hull[-2]).cross(q - hull[-1]) >= 0:
				hull.remove_at(hull.size() - 1)
			hull.append(q)
		for k in range(a + 1, b):
			var d := pts[k].normalized()
			for h in hull.size() - 1:
				var p0 := hull[h]
				var p1 := hull[h + 1]
				if d.cross(p0) * d.cross(p1) <= 0:
					var e := p1 - p0
					out[k] = d * maxf(p0.cross(e) / d.cross(e), pts[k].length())
					break
	var right: Array = []
	for q in out:
		right.append([q.y, q.x])
	var res := right.duplicate()
	for i in range(right.size() - 2, 0, -1):
		res.append([right[i][0], -right[i][1]])
	return res


## n points around a plain oval (same oval as the unforked engine), in the order of arm_ring.
static func plain_ring(p: Dictionary, n: int, half_w: float, half_h: float) -> Array:
	var sq: float = p.ENGINE_SQUARE
	var pts: Array = []
	var length := PackedFloat64Array([0.0])
	for k in PLAIN_SAMPLES + 1:
		var a := PI * k / PLAIN_SAMPLES
		var c := cos(a)
		var s := sin(a)
		pts.append(Vector2(half_h * signf(c) * pow(absf(c), 2 / sq), half_w * pow(absf(s), 2 / sq)))
		if k:
			length.append(length[k - 1] + (pts[k] as Vector2).distance_to(pts[k - 1]))
	var right: Array = []
	for i in n / 2 + 1:
		var q: Vector2 = pts[mini(bisect_left(length, length[PLAIN_SAMPLES] * i / (n / 2) - 1e-9), PLAIN_SAMPLES)]
		right.append([q.x, q.y])
	var res := right.duplicate()
	for i in range(right.size() - 2, 0, -1):
		res.append([right[i][0], -right[i][1]])
	return res


# ---- mounts and width ----

## (x of centre, size) of each weapon mount on the right side, unforked styles.
static func mount_spots(p: Dictionary) -> Array:
	var x: float = p.CORE_RADIUS + MOUNT_CORE_CLEAR
	var spots: Array = []
	for size: float in p.MOUNTS:
		spots.append([x + size / 2, size])
		x += size + p.MOUNT_SPACING
	return spots


## [x, z, size, tilt deg] of each weapon mount on the right side. Empty array if one does not fit.
static func mounts(p: Dictionary) -> Array:
	if p.ENGINE_ARMS.is_empty():
		var out: Array = []
		for s: Array in mount_spots(p):
			out.append([s[0], 0.0, s[1], 0.0])
		return out
	var out: Array = []
	for arm: Array in p.ENGINE_ARMS:
		var a := deg_to_rad(arm[0])
		var reach: float = arm[1]
		var size: float = arm[2]
		var x := reach * cos(a)
		var z := reach * sin(a)
		for corner in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:   # every corner inside the shell, clear of the core
			var cx: float = x + size / 2 * (corner[0] * cos(a) - corner[1] * sin(a))
			var cz: float = z + size / 2 * (corner[0] * sin(a) + corner[1] * cos(a))
			if arm_field(p, cx, cz) >= -p.SHELL_THICKNESS or Vector2(cx, cz).length() <= p.CORE_RADIUS:
				return []
		out.append([x, z, size, float(arm[0])])
	return out


## ENGINE_WIDTH, or more if a mount's outer corner would poke through the shell. Forked: set by the arms.
static func engine_width(p: Dictionary) -> float:
	if not p.ENGINE_ARMS.is_empty():
		var m := 0.0
		for q in arm_outline(p):
			m = maxf(m, q.x)
		return 2 * m
	var inner: float = p.ENGINE_HEIGHT / 2 - p.SHELL_THICKNESS
	var n: float = p.ENGINE_SQUARE
	var need := 0.0
	for s: Array in mount_spots(p):
		var x: float = s[0]
		var size: float = s[1]
		need = maxf(need, (x + size / 2) / pow(1 - pow(size / 2 / inner, n), 1 / n))
	return maxf(p.ENGINE_WIDTH, ceilf((need + p.SHELL_THICKNESS) * 20 + 1) / 10)


# ---- parts ----

## Same sweep as the nose with other numbers, then turned: wide side to side, point aft.
## Returns null if a mount does not fit.
static func engine_shell(p: Dictionary) -> MeshWriter.Part:
	var width := engine_width(p)
	var half := width / 2
	var depth: float = half * (1 + minf(p.ENGINE_ROUND, 0) * (1 - p.ENGINE_FLAT_DEPTH))
	var height: float = p.ENGINE_HEIGHT
	var ring = null
	var plain = null
	var filled = null
	if not p.ENGINE_ARMS.is_empty():
		if mounts(p).is_empty():
			return null
		ring = arm_ring(p, p.ARM_AROUND)
		filled = filled_ring(p, ring)
		plain = plain_ring(p, p.ARM_AROUND, width / 2, height / 2)
		var m := 0.0
		for e: Array in ring:
			m = maxf(m, absf(e[0]))
		height = 2 * m
	var rnd := maxf(p.ENGINE_ROUND, 0)
	var s := p.duplicate()
	s.RING = ring
	s.PLAIN = plain
	s.FILLED = filled
	s.CORE_SHOWING = p.CORE_RADIUS - height / 2
	s.NOSE_RADIUS = width / 2
	s.BODY_LENGTH = p.ENGINE_BODY
	s.NOSE_DOME_ROWS = p.ENGINE_DOME_ROWS
	s.NOSE_TAIL = p.ENGINE_TAIL
	s.NOSE_POINT = 0.0
	s.POINT_DEPTH = [depth, depth, depth]
	s.PEAK = rnd * p.ENGINE_PEAK * half
	s.RIDGE = rnd * p.ENGINE_RIDGE
	s.RIDGE_ROUND = rnd * p.ENGINE_RIDGE_ROUND
	s.NOSE_AROUND = p.ENGINE_AROUND
	s.POINT_CURVE = [0.5, 0.5, 0.5]
	s.SECTION = p.ENGINE_SQUARE
	s.NOSE_LIP_DEPTH = p.ENGINE_TAIL + 1.7   # literal in zenith.py: inside wall reaches into the weapon solid
	var part := ShellSweep.build(s)
	ShellSweep.flare(part, s)
	for i in part.verts.size():   # a pure rotation: (x, y, z) -> (z, -y, x)
		var v := part.verts[i]
		part.verts[i] = Vector3(v.z, -v.y, v.x)
	return part


## One solid: fills both pockets out to the shell and joins them through the core.
static func weapon_faces(p: Dictionary) -> MeshWriter.Part:
	var right: Array = []
	if not p.ENGINE_ARMS.is_empty():
		var edge := arm_outline(p, p.SHELL_THICKNESS / 2)
		edge.reverse()   # bottom to top
		var keep: Array = []
		for q in edge:
			if q.x > WALL_HIDDEN_X:
				keep.append(q)
		right.append(Vector2(WALL_HIDDEN_X, keep[0].y))
		for i in range(0, keep.size(), WALL_FORK_STEP):
			right.append(keep[i])
		right.append(keep[-1])
		right.append(Vector2(WALL_HIDDEN_X, keep[-1].y))
		return flat_walls(p, right)
	var a: float = p.ENGINE_HEIGHT / 2 - p.SHELL_THICKNESS / 2   # half way into the shell wall, so no slit shows
	var h: float = engine_width(p) / 2 - p.SHELL_THICKNESS / 2
	var n: float = p.ENGINE_SQUARE
	var cr: float = p.CORE_RADIUS
	var start := sqrt(cr * cr - WALL_HIDDEN_X * WALL_HIDDEN_X - a * a) - WALL_CORE_INSET
	var z0 := a * pow(1 - pow(start / h, n), 1 / n)
	right.append(Vector2(start, -z0))
	for k in WALL_ROUND_CUTS + 1:   # round the outer side, bottom to top
		var z := a * sin(PI * (float(k) / WALL_ROUND_CUTS - 0.5)) * pow(1 - pow(start / h, n), 1 / n)
		right.append(Vector2(h * pow(1 - pow(absf(z / a), n), 1 / n), z))
	right.append(Vector2(start, z0))
	return flat_walls(p, right)


## The right side outline (x, z), bottom to top, mirrored and pushed back into a solid. Flat shaded.
static func flat_walls(p: Dictionary, right: Array) -> MeshWriter.Part:
	var loop: Array = right.duplicate()
	for i in range(right.size() - 1, -1, -1):
		loop.append(Vector2(-right[i].x, right[i].y))
	var n := loop.size()
	var part := MeshWriter.Part.new()
	for y: float in [p.WALL_FRONT, p.WALL_FRONT - p.WALL_DEPTH]:
		for q: Vector2 in loop:
			part.add_vert(Vector3(q.x, y, q.y))
	var cap0 := PackedInt32Array()
	var cap1 := PackedInt32Array()
	for i in range(n - 1, -1, -1):
		cap0.append(i)
	for i in range(n, 2 * n):
		cap1.append(i)
	part.add_face(cap0, MeshWriter.PRIMARY, false)
	part.add_face(cap1, MeshWriter.PRIMARY, false)
	for i in n:
		part.add_face(PackedInt32Array([i, (i + 1) % n, (i + 1) % n + n, i + n]), MeshWriter.PRIMARY, false)
	return part


## Flat outline seen from above (rounded front), pulled up into a slab.
static func engine_block(p: Dictionary) -> MeshWriter.Part:
	var w: float = p.BLOCK_WIDTH / 2
	var h: float = p.BLOCK_HEIGHT / 2
	var arc: int = p.BLOCK_ARC
	var outline: Array = [Vector2(w, -p.BLOCK_BACK)]
	for k in arc + 1:
		var a := PI * k / arc
		outline.append(Vector2(w * cos(a), p.BLOCK_FRONT - w + w * sin(a)))
	outline.append(Vector2(-w, -p.BLOCK_BACK))
	var n := outline.size()
	var part := MeshWriter.Part.new()
	for z: float in [-h, h]:
		for q: Vector2 in outline:
			part.add_vert(Vector3(q.x, q.y, z))
	var cap0 := PackedInt32Array()
	var cap1 := PackedInt32Array()
	for i in range(n - 1, -1, -1):
		cap0.append(i)
	for i in range(n, 2 * n):
		cap1.append(i)
	part.add_face(cap0, MeshWriter.PRIMARY)
	part.add_face(cap1, MeshWriter.PRIMARY)
	for i in n:
		part.add_face(PackedInt32Array([i, (i + 1) % n, (i + 1) % n + n, i + n]), MeshWriter.PRIMARY)
	part.sharp_angle_deg = SHARP_ANGLE
	return part


## Python bisect.bisect_left: first index whose value is >= x.
static func bisect_left(a: PackedFloat64Array, x: float) -> int:
	var lo := 0
	var hi := a.size()
	while lo < hi:
		var mid := (lo + hi) / 2
		if a[mid] < x:
			lo = mid + 1
		else:
			hi = mid
	return lo


# ---- thrusters ----

## literals in zenith.py thrusters(); move to template
const THR_CAP_BAR := 12          # cuts around a bar end
const THR_CAP_CIRCLE := 16       # cuts around a circle
const THR_INNER_GLOW := 0.55     # inner glow ring, part of the radius
const THR_SINK := 0.05           # m the slope ends inside the shell
const THR_RAY_START := -40.0     # y the "how far back" ray starts at
const THR_NEAREST_Y := -5.0      # y of the nearest-point fallback
const THR_FACE_RINGS := 4        # circle face: sample rings and spokes under it
const THR_FACE_SPOKES := 16
const THR_WELD := 1e-4
const RING_GLOW := -1.0          # ring kinds in the profile below; >= 0 = slope fraction
const RING_RIM := -2.0


## The engines on the back of the engine shell. Separate mesh laid over the shell, no cutting.
static func thrusters(p: Dictionary, shell: MeshWriter.Part) -> MeshWriter.Part:
	var look := ShellLookup.new(shell, 1)
	var shell_y := func(x: float, z: float) -> float:
		var hit = look.ray(Vector3(x, THR_RAY_START, z), 1.0)
		return hit.y if hit != null else look.nearest(Vector3(x, THR_NEAREST_Y, z)).y

	var shapes: Array = []   # [kind, a: Vector2, b: Vector2, r]
	for s: Array in p.THRUSTERS:
		var a: Vector2
		var b: Vector2
		var r: float
		if s[0] == "c":
			a = Vector2(s[1], s[2]); b = a; r = s[3]
		else:
			a = Vector2(s[1], s[2]); b = Vector2(s[3], s[4]); r = s[5]
		shapes.append([s[0], a, b, r])
		if minf(a.x, b.x) > 0:
			shapes.append([s[0], Vector2(-a.x, a.y), Vector2(-b.x, b.y), r])

	var wall: float = p.THRUSTER_LIP[0]
	var rim: float = p.THRUSTER_LIP[1]
	var edge: float = p.THRUSTER_LIP[2]
	var rise: float = p.THRUSTER_RISE
	var part := MeshWriter.Part.new()
	for s: Array in shapes:
		var a: Vector2 = s[1]
		var b: Vector2 = s[2]
		var r: float = s[3]
		var length := (b - a).length()
		var d := (b - a) / length if length else Vector2(1, 0)
		var n := Vector2(-d.y, d.x)
		var steps := ceili(length / p.THRUSTER_STEP)
		var cap := THR_CAP_BAR if length else THR_CAP_CIRCLE
		var loop: Array = []   # [point on the middle line, outward direction]
		for k in steps:
			loop.append([a + d * (length * k / steps), n])
		for k in cap:
			loop.append([b, _turn(n, -PI * k / cap)])
		for k in steps:
			loop.append([b - d * (length * k / steps), -n])
		for k in cap:
			loop.append([a, _turn(-n, -PI * k / cap)])
		var face = null
		if s[0] == "c":   # flat face, just behind the rearmost bit of shell under it
			var reach := r + rim
			var lo := INF
			for i in THR_FACE_RINGS + 1:
				for t in THR_FACE_SPOKES:
					var ang := float(t) / (THR_FACE_SPOKES / 2) * PI
					lo = minf(lo, shell_y.call(a.x + reach * i / THR_FACE_RINGS * cos(ang), a.y + reach * i / THR_FACE_RINGS * sin(ang)))
			face = lo - rise
		var rings := [[0.0, RING_GLOW], [r * THR_INNER_GLOW, RING_GLOW], [r, RING_GLOW], [r + wall, RING_RIM],
				[r + rim, RING_RIM], [r + (rim + edge) / 2, 0.5], [r + edge, 1.0]]
		var first := part.verts.size()
		for entry: Array in loop:
			for ring: Array in rings:
				var q: Vector2 = entry[0] + entry[1] * ring[0]
				var under: float = shell_y.call(q.x, q.y)
				var glow_y: float = face if face != null else under - rise
				var rim_y: float = glow_y - p.THRUSTER_DEPTH
				var y: float
				if ring[1] == RING_GLOW:
					y = glow_y
				elif ring[1] == RING_RIM:
					y = rim_y
				else:   # slope down, ending just inside the shell
					y = rim_y + (under + THR_SINK - rim_y) * ring[1]
				part.add_vert(Vector3(q.x, y, q.y))
		var m := rings.size()
		var mine: Array = []
		for i in loop.size():
			var j := (i + 1) % loop.size()
			for k in m - 1:
				mine.append([PackedInt32Array([first + i * m + k, first + i * m + k + 1, first + j * m + k + 1, first + j * m + k]), k < 2])
		# all glow faces must look backward (-y); flip this shape if they do not
		var facing := 0.0
		for e: Array in mine:
			if e[1]:
				var f: PackedInt32Array = e[0]
				facing += (part.verts[f[2]] - part.verts[f[0]]).cross(part.verts[f[3]] - part.verts[f[1]]).y
		for e: Array in mine:
			var f: PackedInt32Array = e[0]
			if facing > 0:
				f.reverse()
			part.add_face(f, MeshWriter.ENGINE if e[1] else MeshWriter.PRIMARY)
	part.weld(THR_WELD)
	return part


static func _turn(v: Vector2, t: float) -> Vector2:
	return v * cos(t) + Vector2(-v.y, v.x) * sin(t)


# ---- ray halos ----

## literals in zenith.py halos(); move to template
const HALO_LEGS_FLAT_DROP := 0.4   # two-leg arch limit drops this much on the flattest engine
const HALO_TIP_SAMPLES := 720
const HALO_RAY_START := 40.0
const HALO_FOOT_SINK := 0.25       # m a leg reaches past the shell, deep enough for both edges
const HALO_STUB_BACK := 0.24       # m a stub end leans back
const HALO_STUB_SCALE := 0.7       # size of the middle stub ring
const HALO_BLADE_SINK := 0.18      # blade base sits this part of the arch width inside the arch
const HALO_ARCH_GLOW_EDGE := 4     # profile edge that carries the glow
const HALO_ARCH_HARD := [0, 3, 4, 5, 6]
const HALO_BLADE_HARD := [0, 4]
const HALO_WELD := 1e-4


static func halo_arch(p: Dictionary) -> float:
	return minf(minf(p.HALO_ARCH, p.HALO_ARCH_MAX), p.HALO_TARGET - p.HALO_BLADE_MIN)


## Two legs only fit a small arch. A flat engine is shorter, so its limit is lower.
static func halo_legs(p: Dictionary) -> String:
	if p.HALO_LEGS == "both" and halo_arch(p) > p.HALO_TWO_LEGS_MAX + HALO_LEGS_FLAT_DROP * minf(p.ENGINE_ROUND, 0) + 1e-6:
		return "rear"
	return p.HALO_LEGS


## Fore-aft place of the centre dot: a rear leg pushes the halo forward, a fore leg pulls it aft.
static func halo_y(p: Dictionary) -> float:
	match halo_legs(p):
		"rear": return p.HALO_ONE_LEG_Y + halo_arch(p)
		"fore": return p.HALO_ONE_LEG_Y - halo_arch(p)
	return p.HALO_Y


## Blade tips as Vector2(forward, outward) from the centre dot.
static func halo_tips(p: Dictionary) -> PackedVector2Array:
	var out: float = p.HALO_TARGET
	var along: float = p.HALO_LENGTH / 2
	var room := maxf(along - halo_arch(p) - p.HALO_BLADE_MIN, 0)
	var shift: float = p.HALO_SHIFT * minf(p.HALO_SHIFT_MAX * along, room)
	var arc := PackedVector2Array()
	var run := PackedFloat64Array([0.0])
	for i in HALO_TIP_SAMPLES + 1:
		var a := PI * i / HALO_TIP_SAMPLES
		arc.append(Vector2(shift + along * cos(a), out * sin(a)))
		if i:
			run.append(run[i - 1] + arc[i].distance_to(arc[i - 1]))
	var tips := PackedVector2Array()
	var blades: int = p.HALO_BLADES
	for k in blades:
		tips.append(arc[mini(bisect_left(run, run[HALO_TIP_SAMPLES] * k / (blades - 1) - 1e-9), HALO_TIP_SAMPLES)])
	return tips


## Ray halos. Swept cross-sections only: blade bases and legs sink into their neighbours.
## Returns null if a leg misses the engine shell.
static func halos(p: Dictionary, shell: MeshWriter.Part) -> MeshWriter.Part:
	if int(p.HALO_BLADES) % 2 != 1:
		return null
	var look := ShellLookup.new(shell, 0)
	var dot_x: float = engine_width(p) / 2 + p.HALO_STANDOFF
	var attach := halo_legs(p)
	var mid := halo_y(p)
	var arch := halo_arch(p)
	var thick: float = p.HALO_THICK
	var part := MeshWriter.Part.new()

	var foot := func(u: float) -> float:
		var half: float = p.HALO_ARCH_SIZE[0] * thick / 2
		var lowest := INF
		for k in [-1, 0, 1]:
			var hit = look.ray(Vector3(HALO_RAY_START, mid + u + k * half, 0), -1.0)
			if hit == null:
				return NAN
			lowest = minf(lowest, hit.x)
		return dot_x - lowest + HALO_FOOT_SINK

	var w: float = p.HALO_ARCH_SIZE[0] * thick
	var h: float = p.HALO_ARCH_SIZE[1] * thick
	var path: Array = []   # [point (forward, outward), direction, size]
	var legs := {1: attach in ["fore", "both"], -1: attach in ["rear", "both"]}
	for s in [1, -1]:
		var u: float = s * arch
		var bit: Array
		if legs[s]:
			var f: float = foot.call(u)
			if is_nan(f):
				return null
			bit = [[Vector2(u, -f), Vector2(s, 0), 1.0]]
		else:
			bit = [[Vector2(u - s * HALO_STUB_BACK, -p.HALO_STUB), Vector2(s, 0), 0.0],
					[Vector2(u, -p.HALO_STUB / 2), Vector2(s, 0), HALO_STUB_SCALE]]
		if s == 1:
			path += bit
			for i in p.HALO_ARC_CUTS + 1:
				var t: float = PI * i / p.HALO_ARC_CUTS
				var d := Vector2(cos(t), sin(t))
				path.append([d * arch, d, 1.0])
		else:
			bit.reverse()
			path += bit
	var arc_first := 1 if legs[1] else 2
	var rings: Array = []
	for e: Array in path:
		var q: Vector2 = e[0]
		var d: Vector2 = e[1]
		var k: float = e[2]
		var ring := PackedVector3Array()
		for pr: Array in p.HALO_ARCH_PROFILE:
			ring.append(Vector3(q.x + d.x * pr[0] * w * k, q.y + d.y * pr[0] * w * k, pr[1] * h * k))
		rings.append(ring)
	_loft(part, rings, dot_x, mid, HALO_ARCH_GLOW_EDGE, range(arc_first, arc_first + p.HALO_ARC_CUTS), HALO_ARCH_HARD)

	w = p.HALO_BLADE_SIZE[0] * thick
	h = p.HALO_BLADE_SIZE[1] * thick
	for tip: Vector2 in halo_tips(p):
		var d := tip.normalized()
		var n := Vector2(-d.y, d.x)
		var base: Vector2 = d * (arch - HALO_BLADE_SINK * p.HALO_ARCH_SIZE[0] * thick)
		var r0 := PackedVector3Array()
		var r1 := PackedVector3Array()
		for pr: Array in p.HALO_BLADE_PROFILE:
			r0.append(Vector3(base.x + n.x * pr[0] * w, base.y + n.y * pr[0] * w, pr[1] * h))
			r1.append(Vector3(tip.x, tip.y, 0))
		_loft(part, [r0, r1], dot_x, mid, -1, [], HALO_BLADE_HARD)
	part.weld(HALO_WELD)
	return part


## rings: PackedVector3Array of (forward, outward, up), all the same length. Both halos come from
## this (mirror 1 = right, -1 = left). glow_edge: profile edge index that is glow on rings in glow_rings.
static func _loft(part: MeshWriter.Part, rings: Array, dot_x: float, mid: float, glow_edge: int,
		glow_rings: Array, hard: Array) -> void:
	var n: int = (rings[0] as PackedVector3Array).size()
	for mirror in [1.0, -1.0]:
		var first := part.verts.size()
		for ring: PackedVector3Array in rings:
			for v in ring:
				part.add_vert(Vector3(mirror * (dot_x + v.y), mid + v.x, v.z))
		var mine: Array = []
		for i in rings.size() - 1:
			var a := first + i * n
			var b := first + (i + 1) * n
			for k in n:
				var j := (k + 1) % n
				mine.append([PackedInt32Array([a + k, a + j, b + j, b + k]), k == glow_edge and i in glow_rings])
			for k: int in hard:
				part.mark_sharp(a + k, b + k)
		var centre := Vector3.ZERO
		for i in range(first, part.verts.size()):
			centre += part.verts[i]
		centre /= part.verts.size() - first
		var volume := 0.0
		for e: Array in mine:
			var f: PackedInt32Array = e[0]
			var q0 := part.verts[f[0]] - centre
			var q1 := part.verts[f[1]] - centre
			var q2 := part.verts[f[2]] - centre
			var q3 := part.verts[f[3]] - centre
			volume += q0.dot(q1.cross(q2)) + q0.dot(q2.cross(q3))
		for e: Array in mine:
			var f: PackedInt32Array = e[0]
			if volume < 0:
				f.reverse()
			part.add_face(f, MeshWriter.GLOW if e[1] else MeshWriter.PRIMARY)


# ---- core and nose ----

## The core orb (bpy.ops.mesh.primitive_uv_sphere_add): poles on z, smooth, secondary colour.
static func core(p: Dictionary) -> MeshWriter.Part:
	var part := MeshWriter.Part.new()
	var r: float = p.CORE_RADIUS
	var seg: int = p.CORE_SEGMENTS
	var rings: int = p.CORE_RINGS
	var top := part.add_vert(Vector3(0, 0, r))
	for k in range(1, rings):
		var ph := PI * k / rings
		for s in seg:
			var a := TAU * s / seg
			part.add_vert(Vector3(r * sin(ph) * cos(a), r * sin(ph) * sin(a), r * cos(ph)))
	var bottom := part.add_vert(Vector3(0, 0, -r))
	var at := func(k: int, s: int) -> int: return 1 + (k - 1) * seg + posmod(s, seg)
	for s in seg:
		part.add_face(PackedInt32Array([top, at.call(1, s), at.call(1, s + 1)]), MeshWriter.SECONDARY)
		for k in range(1, rings - 1):
			part.add_face(PackedInt32Array([at.call(k, s), at.call(k + 1, s), at.call(k + 1, s + 1), at.call(k, s + 1)]), MeshWriter.SECONDARY)
		part.add_face(PackedInt32Array([at.call(rings - 1, s), bottom, at.call(rings - 1, s + 1)]), MeshWriter.SECONDARY)
	return part


## Nose shell + glow, then the flare. null if the glow pattern made no outline, as zenith.py build() does. The glow keeps its own points.
static func nose(p: Dictionary) -> MeshWriter.Part:
	var part := ShellSweep.build(p)
	var g := NoseGlow.build(p)
	if (g.outlines as Array).is_empty():
		return null   # the pattern made no outline
	var verts: PackedVector3Array = g.verts
	var tris: PackedInt32Array = g.tris
	var codes: PackedByteArray = g.codes
	var first := part.verts.size()
	for v in verts:
		part.add_vert(v)
	for t in tris.size() / 3:
		var a := first + tris[t * 3]
		var b := first + tris[t * 3 + 1]
		var c := first + tris[t * 3 + 2]
		part.add_face(PackedInt32Array([a, b, c]), codes[t])
	ShellSweep.flare(part, p)
	return part



# ---- entry points used by ShipGen (every class builder has these three) ----

## Genome for one seed and try (ZenithGenome).
static func pick(tpl: ShipGenTemplate, seed: int, attempt: int) -> Dictionary:
	return ZenithGenome.pick(tpl, seed, attempt)


## The base ship: the genome values written in zenith.py.
static func hero_genome(tpl: ShipGenTemplate) -> Dictionary:
	var g := {}
	for k: String in tpl.constants.GENOME_KEYS:
		g[k] = tpl.constants[k]
	return g


## All parts by Blender object name, or {} if a check fails (mount does not fit, no thrusters,
## halo leg misses the shell, no glow outline). p: template constants + genome.
static func build_parts(p: Dictionary) -> Dictionary:
	p = prepare(p)
	if (p.THRUSTERS as Array).is_empty():
		return {}
	var shell := engine_shell(p)
	if shell == null:
		return {}
	var halo := halos(p, shell)
	var nose_part := nose(p)
	if halo == null or nose_part == null:
		return {}
	return {
		"core_1-orb": core(p),
		"appendage_1-nose": nose_part,
		"appendage_2-engine": shell,
		"appendage_3-thrusters": thrusters(p, shell),
		"appendage_4-halos": halo,
		"structure_1-block": engine_block(p),
		"structure_2-weapon-faces": weapon_faces(p),
	}


## Hitbox per part (system-ship §5 Generated parts): "sphere", "hull", or "sides" (one hull per side).
const HITBOX := {
	"core_1-orb": "sphere",
	"appendage_1-nose": "hull",
	"appendage_2-engine": "hull",
	"appendage_4-halos": "sides",
	"structure_1-block": "hull",
}
const HARDPOINT_PART := "structure_2-weapon-faces"   # the mount empties go under this part


## [name, Transform3D (Godot axes)] for every mount, both sides. Fires along -Z.
static func hardpoints(p: Dictionary) -> Array:
	p = prepare(p)
	var out: Array = []
	var n := 0
	for m: Array in mounts(p):
		n += 1
		var size: String = p.MOUNT_SIZE_NAMES[m[2]]
		for side: int in [1, -1]:
			var pos := MeshWriter.to_godot(Vector3(side * m[0], p.WALL_FRONT, m[1]))
			var basis := Basis(Vector3(0, 0, -1), deg_to_rad(side * m[3]))
			out.append(["HardpointEmpty_zenith_mount_%s%d_%s" % ["r" if side > 0 else "l", n, size], Transform3D(basis, pos)])
	return out
