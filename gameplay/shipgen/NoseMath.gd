class_name NoseMath
extends RefCounted

## Ports of the nose shape functions of assets/blender/shipgen/zenith.py (Blender axes: +Y nose, +Z up).
## Every function takes `p`: the template constants merged with the genome (same UPPER_CASE keys as zenith.py).
## Names and structure follow the Python so the two can be diffed.

# literals in zenith.py; move to template
const MERIDIAN_SAMPLES := 300 # meridian(q, samples=300)
const U_MAX := 0.9999 # nose_normal: clamp of u
const NORMAL_EPS := 1e-6 # nose_normal: shortest usable normal
const SEGMENT_EPS := 1e-9 # meridian.along: shortest key gap
const SHELL_END_STEPS := 50 # shell_end: bisection steps


## Python meridian() returns two closures. This object holds the line and gives the same two calls.
class Meridian extends RefCounted:
	var line := PackedVector3Array()
	var ys := PackedFloat64Array()
	var dist := PackedFloat64Array()

	## bisect.bisect_left on a sorted packed array, clamped to 1 .. size - 1 like `along`.
	static func _index(keys: PackedFloat64Array, k: float) -> int:
		var lo := 0
		var hi := keys.size()
		while lo < hi:
			var mid := (lo + hi) >> 1
			if keys[mid] < k:
				lo = mid + 1
			else:
				hi = mid
		return mini(maxi(lo, 1), keys.size() - 1)

	## mathutils Vector.lerp: float32 arithmetic, s * a + t * b with s = 1 - t.
	static func _lerp(a: Vector3, b: Vector3, w: float) -> Vector3:
		var t := Vector2(w, 0.0).x # rounds to float32
		var s := Vector2(1.0 - t, 0.0).x
		return a * s + b * t

	func distance_to(y: float) -> float:
		var i := _index(ys, y)
		var w := clampf((y - ys[i - 1]) / maxf(ys[i] - ys[i - 1], SEGMENT_EPS), 0.0, 1.0)
		return dist[i - 1] + (dist[i] - dist[i - 1]) * w

	func point(d: float) -> Vector3:
		var i := _index(dist, d)
		var w := clampf((d - dist[i - 1]) / maxf(dist[i] - dist[i - 1], SEGMENT_EPS), 0.0, 1.0)
		return _lerp(line[i - 1], line[i], w)

	## Same as point(max(total - k * step, 0)) for k = 0 .. count - 1, written into out (3 floats each) from `base`.
	## d only goes down, so the bisect index only goes down: walk it instead of searching.
	func fill_walk(out: PackedFloat32Array, base: int, count: int, step: float, total: float) -> void:
		var i := line.size() - 1
		var o := base
		for k in count:
			var d := maxf(total - k * step, 0.0)
			while i > 1 and dist[i - 1] >= d:
				i -= 1
			var w := clampf((d - dist[i - 1]) / maxf(dist[i] - dist[i - 1], SEGMENT_EPS), 0.0, 1.0)
			var v := _lerp(line[i - 1], line[i], w)
			out[o] = v.x
			out[o + 1] = v.y
			out[o + 2] = v.z
			o += 3


## (depth, curve) of the nose front for NOSE_POINT.
static func point_shape(p: Dictionary) -> Vector2:
	var NOSE_POINT := float(p["NOSE_POINT"])
	var POINT_DEPTH: Array = p["POINT_DEPTH"]
	var POINT_CURVE: Array = p["POINT_CURVE"]
	var i0 := 1
	var mix := NOSE_POINT
	if NOSE_POINT < 0.0:
		i0 = 0
		mix = NOSE_POINT + 1.0
	return Vector2(
		float(POINT_DEPTH[i0]) + (float(POINT_DEPTH[i0 + 1]) - float(POINT_DEPTH[i0])) * mix,
		float(POINT_CURVE[i0]) + (float(POINT_CURVE[i0 + 1]) - float(POINT_CURVE[i0])) * mix)


## Outward direction of the nose surface at `at`.
static func nose_normal(p: Dictionary, at: Vector3) -> Vector3:
	var a := float(p["CORE_RADIUS"]) - float(p["CORE_SHOWING"])
	var h := float(p["NOSE_RADIUS"])
	var ps := point_shape(p)
	var depth := ps.x
	var curve := ps.y
	var u := minf(maxf((at.y - float(p["BODY_LENGTH"])) / depth, 0.0), U_MAX)
	var ny := 4.0 * curve * u * pow(maxf(1.0 - u * u, 0.0), 2.0 * curve - 1.0) / depth
	var n := Vector3(2.0 * at.x / (a * a), ny, 2.0 * at.z / (h * h))
	return n.normalized() if n.length() > NORMAL_EPS else Vector3(0, 1, 0)


## Line along the outer surface at angle q around the nose, back to tip.
static func meridian(p: Dictionary, q: float, samples: int = MERIDIAN_SAMPLES) -> Meridian:
	var a := float(p["CORE_RADIUS"]) - float(p["CORE_SHOWING"])
	var h := float(p["NOSE_RADIUS"])
	var BODY_LENGTH := float(p["BODY_LENGTH"])
	var NOSE_TAIL := float(p["NOSE_TAIL"])
	var ps := point_shape(p)
	var depth := ps.x
	var curve := ps.y
	var x := a * cos(q)
	var z := h * sin(q)
	var m := Meridian.new()
	m.line.append(Vector3(x, -NOSE_TAIL, z))
	for k in samples + 1:
		var f := PI / 2.0 * (1.0 - float(k) / samples)
		var across := pow(sin(f), 2.0 * curve)
		m.line.append(Vector3(x * across, BODY_LENGTH + depth * cos(f), z * across))
	m.dist.append(0.0)
	m.ys.resize(m.line.size())
	for i in m.line.size():
		m.ys[i] = m.line[i].y
	for i in range(1, m.line.size()):
		var dv := m.line[i] - m.line[i - 1]
		var sq := dv * dv # mathutils Vector.length: float32 products summed in double
		m.dist.append(m.dist[i - 1] + sqrt(sq.z + sq.y + sq.x))
	return m


## Point at angle q on the unit cross-section (|x|^n + |z|^n = 1).
static func section(p: Dictionary, q: float) -> Vector2:
	var SECTION := float(p["SECTION"])
	var c := cos(q)
	var s := sin(q)
	return Vector2(
		pow(absf(c), 2.0 / SECTION) * (1.0 if c >= 0.0 else -1.0),
		pow(absf(s), 2.0 / SECTION) * (1.0 if s >= 0.0 else -1.0))


## y where the shell strip at angle q ends.
static func shell_end(p: Dictionary, q: float) -> float:
	var CORE_RADIUS := float(p["CORE_RADIUS"])
	var NOSE_TAIL := float(p["NOSE_TAIL"])
	var keep := CORE_RADIUS + float(p["SHELL_GAP"])
	var ia := CORE_RADIUS - float(p["CORE_SHOWING"]) - float(p["SHELL_THICKNESS"])
	var ih := float(p["NOSE_RADIUS"]) - float(p["SHELL_THICKNESS"])
	var lo := 0.0
	var hi := PI / 2.0
	for _i in SHELL_END_STEPS:
		var mid := (lo + hi) / 2.0
		var cs := section(p, mid)
		if sqrt(pow(ia * cs.x, 2.0) + pow(ih * cs.y, 2.0)) < keep:
			lo = mid
		else:
			hi = mid
	var tail_half_width := ia * section(p, lo).x
	var cs2 := section(p, q)
	var ix := ia * cs2.x
	var iz := ih * cs2.y
	var need := keep * keep - ix * ix - iz * iz
	if need > 0.0:
		return sqrt(need)
	return -NOSE_TAIL * sqrt(maxf(1.0 - pow(ix / tail_half_width, 2.0), 0.0))


## CIRCLE 0 = small, near the point. 1 = as far back as a full circle fits.
static func circle_y(p: Dictionary) -> float:
	var LIP: Array = p["LIP"]
	var half_w := float(p["CORE_RADIUS"]) - float(p["CORE_SHOWING"]) - float(p["SHELL_THICKNESS"])
	var cut := sqrt(pow(float(p["CORE_RADIUS"]) + float(p["SHELL_GAP"]), 2.0) - half_w * half_w)
	var back := cut + float(p["LINE_WIDTH"]) * (0.5 + float(LIP[-1])) + 0.05 # 0.05: literal in zenith.py
	var ps := point_shape(p)
	var depth := ps.x
	var curve := ps.y
	var front := float(p["BODY_LENGTH"]) + depth * cos(asin(pow(float(p["CIRCLE_MIN"]), 1.0 / (2.0 * curve))))
	var m := meridian(p, PI / 2.0)
	var d0 := m.distance_to(front)
	var d1 := m.distance_to(minf(back, front))
	return m.point(d0 + (d1 - d0) * float(p["CIRCLE"])).y


## A pointed nose takes a smaller dot, or the tip turns into a nozzle.
static func dot_max(p: Dictionary) -> float:
	var DOT_MAX: Array = p["DOT_MAX"]
	return float(DOT_MAX[0]) + (float(DOT_MAX[1]) - float(DOT_MAX[0])) * maxf(float(p["NOSE_POINT"]), 0.0)


## Per-vertex body of zenith.flare(): bend the back ends of the nose outward.
static func flare_point(p: Dictionary, v: Vector3) -> Vector3:
	var a := float(p["CORE_RADIUS"]) - float(p["CORE_SHOWING"])
	var h := float(p["NOSE_RADIUS"])
	var NOSE_FLARE_START := float(p["NOSE_FLARE_START"])
	if v.y < NOSE_FLARE_START:
		var w := (NOSE_FLARE_START - v.y) / (NOSE_FLARE_START + float(p["NOSE_TAIL"]))
		return v + Vector3(v.x / (a * a), 0.0, v.z / (h * h)).normalized() * float(p["NOSE_FLARE"]) * w * w
	return v
