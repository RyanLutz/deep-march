class_name NoseGlow
extends RefCounted

## Port of zenith.glow() and its helpers (shapes, contours, resample) to GDScript.
## Output is in Blender axes (+Y nose, +Z up), flare NOT applied. See GODOT_PLAN.md section 3 (option A).

# literals in zenith.py; move to template
const AROUND := 720 # glow(): meridians of the unrolled nose; shapes(): circle points
const TABLE_STEP := 0.02 # glow(): unrolled-surface table step, m
const LINE_STEP := 0.015 # shapes(): points along a line, m
const TOTAL_REACH := 1e9 # shapes()/glow(): "distance to the far end"
const TABLE_EDGE := 1e-6 # surface(): keeps r inside the table
const FAR := 99.0 # glow(): value of cells with no shape near
const TAPER_POWER := 0.8 # shapes(): line taper exponent
const TAPER_LIP_GAIN := 3.0 # shapes(): lip size grows 3x faster than the taper
const LIP_SIZE_MIN := 0.04 # shapes(): smallest lip size, as a part of LINE_WIDTH
const CROSS_MIN := 0.001 # contours(): crossing stays this far from a grid point
const CROSS_MAX := 0.999
const SMALL_LOOP_FINE := 0.35 # glow(): small loops are traced finer
const SLOPE_STEP_GAIN := 1.4 # glow(): outer slope outlines may have longer edges
const INTERIOR_LIMIT := -0.12 # glow(): extra interior points need field below this
const INTERIOR_HALF := 5 # glow(): extra points on an 11 x 11 grid (-5 .. 5)
const NORMAL_STEP := 0.008 # stand(): outer lip leans this far along the normal
const FALL_POWER := 2.2 # stand(): lip fades with (1 - w) ** 2.2
const EDGE_EPS := 1e-6 # stand()
const AREA_EPS := 1e-12 # resample(): shortest usable chord
# not in zenith.py (port only)
const CULL_MARGIN := 0.1 # a shape is skipped in a cell when its n is above LIP[-1] + FILLET + this
const DEGENERATE_AREA := 1e-9 # m2 in the flat pattern: triangles below this are dropped (Delaunay slivers on straight runs)
const MAX_PASSES := 8 # fallback passes (midpoint split) when edge flips cannot recover an outline edge
const JITTER := 3e-6 # m: triangulation input is nudged this much, so that exactly collinear grid points are not degenerate
const CDT_EPSILON := 1e-5 # literal in zenith.py (delaunay_2d_cdt epsilon); move to template
const BOX_MARGIN := 1.0 # m: corner points this far outside the outlines
const CROSS_CELL := 0.5 # bucket size for finding crossing outline edges, m


## Nearest-point query over a list of points that follow each other along a line (bounding boxes over index ranges).
class PointBVH extends RefCounted:
	const LEAF := 8
	var pts := PackedVector3Array()
	var lo := PackedInt32Array()
	var hi := PackedInt32Array()
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	var box := PackedFloat64Array() # 6 per node: min xyz, max xyz
	var stack := PackedInt32Array()
	var best_d2 := 0.0

	func _init(points: PackedVector3Array) -> void:
		pts = points
		stack.resize(128)
		_build(0, pts.size())

	func _build(a: int, b: int) -> int:
		var n := lo.size()
		lo.append(a)
		hi.append(b)
		left.append(-1)
		right.append(-1)
		var mn := pts[a]
		var mx := pts[a]
		for i in range(a + 1, b):
			mn = mn.min(pts[i])
			mx = mx.max(pts[i])
		box.append_array(PackedFloat64Array([mn.x, mn.y, mn.z, mx.x, mx.y, mx.z]))
		if b - a > LEAF:
			var mid := (a + b) >> 1
			var l := _build(a, mid)
			var r := _build(mid, b)
			left[n] = l
			right[n] = r
		return n

	## Index of the point nearest to q, or -1 when none is closer than sqrt(bound2). Exact (same as brute force).
	## seed: an index to start from (the answer of the cell before), or -1.
	func nearest(q: Vector3, bound2: float, seed: int) -> int:
		var best := -1
		var bd := bound2
		if seed >= 0:
			var ds := q.distance_squared_to(pts[seed])
			if ds < bd:
				bd = ds
				best = seed
		var bx := box
		var qx := q.x
		var qy := q.y
		var qz := q.z
		var dx := maxf(maxf(bx[0] - qx, qx - bx[3]), 0.0)
		var dy := maxf(maxf(bx[1] - qy, qy - bx[4]), 0.0)
		var dz := maxf(maxf(bx[2] - qz, qz - bx[5]), 0.0)
		if dx * dx + dy * dy + dz * dz >= bd:
			if best >= 0:
				best_d2 = bd
			return best
		var sp := 1
		stack[0] = 0
		while sp > 0:
			sp -= 1
			var n := stack[sp]
			var l := left[n]
			if l < 0:
				for i in range(lo[n], hi[n]):
					var d := q.distance_squared_to(pts[i])
					if d < bd:
						bd = d
						best = i
			else:
				var o := l * 6
				dx = maxf(maxf(bx[o] - qx, qx - bx[o + 3]), 0.0)
				dy = maxf(maxf(bx[o + 1] - qy, qy - bx[o + 4]), 0.0)
				dz = maxf(maxf(bx[o + 2] - qz, qz - bx[o + 5]), 0.0)
				var dl := dx * dx + dy * dy + dz * dz
				var r := right[n]
				o = r * 6
				dx = maxf(maxf(bx[o] - qx, qx - bx[o + 3]), 0.0)
				dy = maxf(maxf(bx[o + 1] - qy, qy - bx[o + 4]), 0.0)
				dz = maxf(maxf(bx[o + 2] - qz, qz - bx[o + 5]), 0.0)
				var dr := dx * dx + dy * dy + dz * dz
				if dl < dr:
					if dr < bd:
						stack[sp] = r
						sp += 1
					if dl < bd:
						stack[sp] = l
						sp += 1
				else:
					if dl < bd:
						stack[sp] = l
						sp += 1
					if dr < bd:
						stack[sp] = r
						sp += 1
		if best >= 0:
			best_d2 = bd
		return best


## The unrolled nose: direction = angle around the nose, distance = along the surface from the point.
class Unrolled extends RefCounted:
	var table := PackedFloat32Array()
	var around := 0
	var rows := 0
	var step := 0.0
	var stride := 0 # floats per meridian

	## 3D point of the unrolled coordinates (u, v).
	func surface(u: float, v: float) -> Vector3:
		var a := fposmod(atan2(v, u), TAU) / TAU * around
		var r := minf(sqrt(u * u + v * v) / step, rows - TABLE_EDGE)
		var ia := int(a)
		var k := int(r)
		var fa := a - ia
		var fr := r - k
		var i := ia % around
		var j := (i + 1) % around
		var oi := i * stride + k * 3
		var oj := j * stride + k * 3
		var t := table
		# same order of operations as the Python (float64), so the float32 result rounds the same way
		return Vector3(
			(t[oi] * (1.0 - fr) + t[oi + 3] * fr) * (1.0 - fa) + (t[oj] * (1.0 - fr) + t[oj + 3] * fr) * fa,
			(t[oi + 1] * (1.0 - fr) + t[oi + 4] * fr) * (1.0 - fa) + (t[oj + 1] * (1.0 - fr) + t[oj + 4] * fr) * fa,
			(t[oi + 2] * (1.0 - fr) + t[oi + 5] * fr) * (1.0 - fa) + (t[oj + 2] * (1.0 - fr) + t[oj + 5] * fr) * fa)


## The distance field of all shapes: (n, nearest shape's skeleton point, its lip size).
## n = 0 at the glow edge, LIP units outward.
class Field extends RefCounted:
	var trees: Array = [] # PointBVH per shape
	var halves := PackedFloat64Array() # all shapes, one after the other
	var sizes := PackedFloat64Array()
	var offs := PackedInt32Array() # first entry of each shape
	var bounds2 := PackedFloat64Array() # squared reach of each shape, for the band cull
	var last := PackedInt32Array()
	var line_width := 0.0
	var fillet := 0.0
	var f_n := PackedFloat64Array()
	var f_co := PackedVector3Array()
	var f_size := PackedFloat64Array()
	var co := Vector3.ZERO
	var size := 0.0
	var found := 0 # shapes that answered in the last eval

	func _init(parts: Array, p: Dictionary) -> void:
		line_width = float(p["LINE_WIDTH"])
		fillet = float(p["FILLET"])
		var LIP: Array = p["LIP"]
		var far_n := float(LIP[-1]) + fillet + CULL_MARGIN
		for part in parts:
			trees.append(PointBVH.new(part[0]))
			offs.append(halves.size())
			halves.append_array(part[1])
			sizes.append_array(part[2])
			var half_max := 0.0
			var size_max := 0.0
			for x in part[1]:
				half_max = maxf(half_max, x)
			for x in part[2]:
				size_max = maxf(size_max, x)
			var reach := half_max + size_max * far_n
			bounds2.append(reach * reach)
			last.append(-1)
		f_n.resize(parts.size())
		f_co.resize(parts.size())
		f_size.resize(parts.size())

	## n at point p. cull: shapes too far to matter to the lip band are skipped (FAR when none is left).
	func eval(pt: Vector3, cull: bool) -> float:
		var m := 0
		for s in trees.size():
			var tree: PointBVH = trees[s]
			var i := tree.nearest(pt, bounds2[s] if cull else INF, last[s])
			if i < 0:
				continue
			last[s] = i
			var gap := pt.distance_to(tree.pts[i]) - halves[offs[s] + i] # float32 distance, like KDTree.find
			var sz := sizes[offs[s] + i]
			var n := gap / sz if gap > 0.0 else gap / line_width
			var k := m
			while k > 0 and f_n[k - 1] > n: # stable sort by n
				f_n[k] = f_n[k - 1]
				f_co[k] = f_co[k - 1]
				f_size[k] = f_size[k - 1]
				k -= 1
			f_n[k] = n
			f_co[k] = tree.pts[i]
			f_size[k] = sz
			m += 1
		found = m
		if m == 0:
			return FAR
		var n0 := f_n[0]
		for k in range(1, m):
			var other := f_n[k]
			var h := maxf(fillet - absf(n0 - other), 0.0) / fillet
			n0 = minf(n0, other) - h * h * fillet / 4.0
		co = f_co[0]
		size = f_size[0]
		return n0


## Triangulation with edge-flip insertion of constraint edges (Sloan 1993). Built from a Delaunay triangulation.
class Cdt extends RefCounted:
	var pts := PackedVector2Array()
	var tri := PackedInt32Array() # 3 vertices per triangle, counter-clockwise
	var emap := {} # directed edge (u << 32 | v) -> triangle
	var vt := PackedInt32Array() # one triangle per vertex
	var locked := {} # undirected keys of constraint edges

	func _init(points: PackedVector2Array, triangles: PackedInt32Array) -> void:
		pts = points
		tri = triangles
		vt.resize(points.size())
		vt.fill(-1)
		for t in tri.size() / 3:
			var o := t * 3
			if _orient(tri[o], tri[o + 1], tri[o + 2]) < 0.0:
				var tmp := tri[o + 1]
				tri[o + 1] = tri[o + 2]
				tri[o + 2] = tmp
			for e in 3:
				var u := tri[o + e]
				var v := tri[o + (e + 1) % 3]
				emap[(u << 32) | v] = t
				vt[u] = t

	func _orient(a: int, b: int, c: int) -> float:
		var pa := pts[a]
		var pb := pts[b]
		var pc := pts[c]
		return (pb.x - pa.x) * (pc.y - pa.y) - (pb.y - pa.y) * (pc.x - pa.x)

	func has_edge(u: int, v: int) -> bool:
		return emap.has((u << 32) | v) or emap.has((v << 32) | u)

	func lock(u: int, v: int) -> void:
		locked[NoseGlow._ekey(u, v)] = true

	func _third(t: int, u: int, v: int) -> int:
		for e in 3:
			var w := tri[t * 3 + e]
			if w != u and w != v:
				return w
		return -1

	func _flip(u: int, v: int, c: int, d: int) -> void:
		var t1: int = emap[(u << 32) | v]
		var t2: int = emap[(v << 32) | u]
		for e in [(u << 32) | v, (v << 32) | c, (c << 32) | u, (v << 32) | u, (u << 32) | d, (d << 32) | v]:
			emap.erase(e)
		tri[t1 * 3] = u
		tri[t1 * 3 + 1] = d
		tri[t1 * 3 + 2] = c
		tri[t2 * 3] = d
		tri[t2 * 3 + 1] = v
		tri[t2 * 3 + 2] = c
		emap[(u << 32) | d] = t1
		emap[(d << 32) | c] = t1
		emap[(c << 32) | u] = t1
		emap[(d << 32) | v] = t2
		emap[(v << 32) | c] = t2
		emap[(c << 32) | d] = t2
		vt[u] = t1
		vt[d] = t1
		vt[c] = t1
		vt[v] = t2

	## Makes a-b an edge. Returns -1 when done, a vertex index when that vertex lies on the way (split there), -2 on failure,
	## -3 when it would cross an outline edge that is already in (outlines that overlap within the nudge).
	func insert(a: int, b: int) -> int:
		if has_edge(a, b): # an earlier insertion flipped it into place
			lock(a, b)
			return -1
		var x := -1
		var y := -1
		var t0 := vt[a]
		for dir in 2:
			var cur := t0
			var guard := 0
			while cur >= 0 and guard < 100000:
				guard += 1
				var o := cur * 3
				var k := 0
				while tri[o + k] != a:
					k += 1
				var tx := tri[o + (k + 1) % 3]
				var ty := tri[o + (k + 2) % 3]
				var ox := _orient(a, tx, b)
				var oy := _orient(a, b, ty)
				if ox == 0.0 and (pts[tx] - pts[a]).dot(pts[b] - pts[a]) > 0.0 and tx != b:
					if pts[tx].distance_squared_to(pts[a]) < pts[b].distance_squared_to(pts[a]):
						return tx
				elif ox > 0.0 and oy > 0.0:
					x = tx
					y = ty
					break
				cur = emap.get((a << 32) | ty, -1) if dir == 0 else emap.get((tx << 32) | a, -1)
				if cur == t0:
					break
			if x >= 0:
				break
		if x < 0:
			return -2
		var crossed := PackedInt32Array([x, y]) # x right of a->b, y left
		var cx := x
		var cy := y
		while true:
			if locked.has(NoseGlow._ekey(cx, cy)):
				return -3
			var t2: int = emap.get((cy << 32) | cx, -1)
			if t2 < 0:
				return -2
			var z := _third(t2, cx, cy)
			if z == b:
				break
			var sz := _orient(a, b, z)
			if sz == 0.0:
				return z
			if sz > 0.0:
				cy = z
			else:
				cx = z
			crossed.append(cx)
			crossed.append(cy)
		var head := 0
		var budget := 20 * crossed.size() + 200
		while head < crossed.size() and budget > 0:
			budget -= 1
			var u := crossed[head]
			var v := crossed[head + 1]
			head += 2
			if not emap.has((u << 32) | v):
				var tmp := u
				u = v
				v = tmp
			var c := _third(emap[(u << 32) | v], u, v)
			var d := _third(emap[(v << 32) | u], u, v)
			if _orient(c, d, u) * _orient(c, d, v) < 0.0:
				_flip(u, v, c, d)
				if _orient(c, d, a) * _orient(c, d, b) < 0.0 and _orient(a, b, c) * _orient(a, b, d) < 0.0:
					crossed.append(c)
					crossed.append(d)
			else:
				crossed.append(u)
				crossed.append(v)
		if has_edge(a, b):
			lock(a, b)
			return -1
		return -2


## Merges points closer than CDT_EPSILON (the Blender CDT does the same) and rewrites the edges: no zero-length or doubled edges.
static func _weld(coords: PackedVector2Array, edges: Array) -> Array:
	## returns [edges, remap]
	var remap := PackedInt32Array()
	remap.resize(coords.size())
	var cells := {}
	for i in coords.size():
		remap[i] = i
		var ix := int(floorf(coords[i].x / CDT_EPSILON))
		var iy := int(floorf(coords[i].y / CDT_EPSILON))
		var found := -1
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var key := (ix + dx + 4194304) * 8388608 + iy + dy + 4194304
				if cells.has(key):
					for j in cells[key]:
						if found < 0 and coords[j].distance_to(coords[i]) < CDT_EPSILON:
							found = j
		if found >= 0:
			remap[i] = found
		else:
			var own := (ix + 4194304) * 8388608 + iy + 4194304
			if not cells.has(own):
				cells[own] = []
			cells[own].append(i)
	var out: Array = []
	var seen := {}
	for k in range(0, edges.size(), 2):
		var a := remap[edges[k]]
		var b := remap[edges[k + 1]]
		if a == b or seen.has(_ekey(a, b)):
			continue
		seen[_ekey(a, b)] = true
		out.append(a)
		out.append(b)
	return [out, remap]


## Deterministic nudge of point i (see JITTER).
static func _nudge(i: int) -> Vector2:
	return Vector2(fposmod(sin(i * 12.9898) * 43758.5453, 1.0) - 0.5, fposmod(sin(i * 78.233) * 12345.6789, 1.0) - 0.5) * (2.0 * JITTER)


static func _orient2(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


## Splits every pair of properly crossing outline edges at the crossing (Blender's CDT does the same). The new point
## takes the level of the lower outline. coords / level_of grow in place. Returns the new flat edge list.
static func _split_crossings(coords: PackedVector2Array, jit: PackedVector2Array, level_of: PackedFloat64Array, edges: Array) -> Array:
	var ne := edges.size() / 2
	var grid := {}
	for k in ne:
		var a: Vector2 = jit[edges[2 * k]]
		var b: Vector2 = jit[edges[2 * k + 1]]
		for cx in range(int(floorf(minf(a.x, b.x) / CROSS_CELL)), int(floorf(maxf(a.x, b.x) / CROSS_CELL)) + 1):
			for cy in range(int(floorf(minf(a.y, b.y) / CROSS_CELL)), int(floorf(maxf(a.y, b.y) / CROSS_CELL)) + 1):
				var key := (cx + 4096) * 8192 + cy + 4096
				if not grid.has(key):
					grid[key] = []
				grid[key].append(k)
	var cuts := {} # edge -> Array of [t, vertex]
	var seen := {}
	for key in grid:
		var list: Array = grid[key]
		for i in list.size():
			for j in range(i + 1, list.size()):
				var e1: int = list[i]
				var e2: int = list[j]
				var pk := e1 * ne + e2
				if seen.has(pk):
					continue
				seen[pk] = true
				var ia: int = edges[2 * e1]
				var ib: int = edges[2 * e1 + 1]
				var ic: int = edges[2 * e2]
				var id: int = edges[2 * e2 + 1]
				if ia == ic or ia == id or ib == ic or ib == id:
					continue
				var pa := jit[ia]
				var pb := jit[ib]
				var pc := jit[ic]
				var pd := jit[id]
				var o1 := _orient2(pa, pb, pc)
				var o2 := _orient2(pa, pb, pd)
				var o3 := _orient2(pc, pd, pa)
				var o4 := _orient2(pc, pd, pb)
				if o1 * o2 < 0.0 and o3 * o4 < 0.0:
					var v := coords.size()
					var cp := pa + (pb - pa) * (o3 / (o3 - o4))
					coords.append(cp)
					jit.append(cp)
					level_of.append(minf(level_of[ia], level_of[ic]))
					if not cuts.has(e1):
						cuts[e1] = []
					cuts[e1].append([o3 / (o3 - o4), v])
					if not cuts.has(e2):
						cuts[e2] = []
					cuts[e2].append([o1 / (o1 - o2), v])
	if cuts.is_empty():
		return edges
	var out: Array = []
	for k in ne:
		var a: int = edges[2 * k]
		var b: int = edges[2 * k + 1]
		if not cuts.has(k):
			out.append(a)
			out.append(b)
			continue
		var list: Array = cuts[k]
		list.sort_custom(func(m: Array, n: Array) -> bool: return m[0] < n[0])
		var prev := a
		for c in list:
			out.append(prev)
			out.append(c[1])
			prev = c[1]
		out.append(prev)
		out.append(b)
	return out


## Each glow shape as a skeleton: [points on the body, glow half widths, lip sizes].
static func shapes(p: Dictionary) -> Array:
	var out: Array = []
	var BODY_LENGTH := float(p["BODY_LENGTH"])
	var LINE_WIDTH := float(p["LINE_WIDTH"])
	var tip := Vector3(0, BODY_LENGTH + NoseMath.point_shape(p).x, 0)
	var DOT := float(p["DOT"])
	if DOT != 0.0:
		var d := minf(maxf(DOT, float(p["DOT_MIN"])), NoseMath.dot_max(p))
		out.append([PackedVector3Array([tip]), PackedFloat64Array([d / 2.0]), PackedFloat64Array([d])])
	var has_circle: bool = p["CIRCLE"] != null
	var cy := 0.0
	if has_circle:
		cy = NoseMath.circle_y(p)
		var pts := PackedVector3Array()
		var halves := PackedFloat64Array()
		var sizes := PackedFloat64Array()
		for i in AROUND:
			var m := NoseMath.meridian(p, 2.0 * PI * i / AROUND)
			pts.append(m.point(m.distance_to(cy)))
			halves.append(LINE_WIDTH / 2.0)
			sizes.append(LINE_WIDTH)
		out.append([pts, halves, sizes])
	var pair := deg_to_rad(float(p["PAIR_ANGLE"]))
	var LINE_MIN := float(p["LINE_MIN"])
	var specs := [
		[float(p["LINE_V"]), 0.0],
		[float(p["LINE_H"]), PI / 2.0],
		[float(p["LINE_PAIR"]), pair],
		[float(p["LINE_PAIR"]), -pair],
	]
	for spec in specs:
		var length: float = spec[0]
		var angle: float = spec[1]
		if length == 0.0:
			continue
		length = minf(maxf(length, LINE_MIN), 1.0)
		var pts := PackedVector3Array()
		var halves := PackedFloat64Array()
		var sizes := PackedFloat64Array()
		for q in [PI / 2.0 - angle, 3.0 * PI / 2.0 - angle]: # the two halves, out from the point
			var m := NoseMath.meridian(p, q)
			var total := m.distance_to(TOTAL_REACH)
			var end := (total - m.distance_to(NoseMath.shell_end(p, q) + float(p["END_GAP"]))) * length
			var inside := total - m.distance_to(cy) if has_circle else 0.0 # no lines inside a circle
			for i in int(end / LINE_STEP) + 1:
				var r := minf(i * LINE_STEP, end)
				if r < inside:
					continue
				var taper := pow(maxf(cos(PI / 2.0 * r / end), 0.0), TAPER_POWER)
				pts.append(m.point(total - r))
				halves.append(LINE_WIDTH / 2.0 * taper)
				sizes.append(LINE_WIDTH * maxf(minf(taper * TAPER_LIP_GAIN, 1.0), LIP_SIZE_MIN))
		if not pts.is_empty():   # a short line can sit wholly inside the circle (zenith.py would fail here)
			out.append([pts, halves, sizes])
	return out


## Closed outlines where values - level crosses zero (marching triangles), in grid coordinates (a, b): PackedFloat64Array of x, y pairs (double, so the later rounding to float32 happens once, like Python).
## rlo/rhi: per row a, first and last b whose value is below FAR (cells outside cannot be mixed).
static func contours(values: PackedFloat64Array, side: int, level: float, rlo: PackedInt32Array, rhi: PackedInt32Array) -> Array:
	var nn := side * side
	var link := {} # key -> Array of keys
	var place := {} # key -> [x, y]
	for a in side - 1:
		var b0 := maxi(mini(rlo[a], rlo[a + 1]) - 1, 0)
		var b1 := mini(maxi(rhi[a], rhi[a + 1]), side - 2)
		for b in range(b0, b1 + 1):
			var i00 := a * side + b
			var i10 := i00 + side
			var i11 := i10 + 1
			var i01 := i00 + 1
			var n00 := values[i00] - level < 0.0
			var n10 := values[i10] - level < 0.0
			var n11 := values[i11] - level < 0.0
			var n01 := values[i01] - level < 0.0
			var mixed := int(n00) + int(n10) + int(n11) + int(n01)
			if mixed == 0 or mixed == 4:
				continue
			# triangles (p00, p10, p11) and (p00, p11, p01)
			for t in 2:
				var ids: Array
				var negs: Array
				if t == 0:
					ids = [i00, i10, i11]
					negs = [n00, n10, n11]
				else:
					ids = [i00, i11, i01]
					negs = [n00, n11, n01]
				var cut: Array = []
				for e in 3:
					var e2 := (e + 1) % 3
					if negs[e] != negs[e2]:
						var ip: int = ids[e]
						var iq: int = ids[e2]
						var lo_i := ip if ip < iq else iq
						var hi_i := iq if ip < iq else ip
						var key := lo_i * nn + hi_i
						if not place.has(key):
							var ga := values[lo_i] - level
							var gb := values[hi_i] - level
							var w := clampf(ga / (ga - gb), CROSS_MIN, CROSS_MAX)
							var ax := lo_i / side
							var ay := lo_i % side
							var bx := hi_i / side
							var by := hi_i % side
							place[key] = [ax + (bx - ax) * w, ay + (by - ay) * w]
						cut.append(key)
				if not cut.is_empty():
					if not link.has(cut[0]):
						link[cut[0]] = []
					link[cut[0]].append(cut[1])
					if not link.has(cut[1]):
						link[cut[1]] = []
					link[cut[1]].append(cut[0])
	var loops: Array = []
	var seen := {}
	for start in link:
		if seen.has(start):
			continue
		var loop := PackedFloat64Array()
		var here: int = start
		while here != -1:
			seen[here] = true
			loop.append_array(PackedFloat64Array(place[here]))
			var nxt := -1
			for k in link[here]:
				if not seen.has(k):
					nxt = k
					break
			here = nxt
		loops.append(loop)
	return loops


## mathutils Vector.length / .dot: float32 products, summed in double.
static func _len(v: Vector2) -> float:
	var m := v * v
	return sqrt(m.x + m.y)


static func _dot(a: Vector2, b: Vector2) -> float:
	var m := a * b
	return m.x + m.y


## Fewest points that stay within tol of the closed outline, with no edge longer than step.
static func resample(pts: PackedVector2Array, tol: float, step: float) -> PackedVector2Array:
	var count := pts.size()
	var far := 0
	var far_d := -1.0
	for i in count:
		var d := _len(pts[i] - pts[0])
		if d > far_d:
			far_d = d
			far = i
	var keep := {0: true, far: true}
	var todo: Array = [[0, far], [far, count]]
	while not todo.is_empty():
		var ij: Array = todo.pop_back()
		var i: int = ij[0]
		var j: int = ij[1]
		var a := pts[i]
		var b := pts[j % count]
		var d := b - a
		var worst := 0.0
		var at := -1
		var dd := maxf(_dot(d, d), AREA_EPS)
		for k in range(i + 1, j):
			var w := clampf(_dot(pts[k] - a, d) / dd, 0.0, 1.0)
			var e := _len(pts[k] - a - d * w)
			if e > worst:
				worst = e
				at = k
		if at != -1:
			var go := worst > tol
			if not go:
				var run := 0.0
				for k in range(i, j - 1):
					run += _len(pts[k + 1] - pts[k])
				go = run > step
			if go:
				if worst <= tol:
					at = (i + j) >> 1
				keep[at] = true
				todo.append([i, at])
				todo.append([at, j])
	var idx := keep.keys()
	idx.sort()
	var out := PackedVector2Array()
	for i in idx:
		out.append(pts[i])
	return out


## 3D place of an outline point. The glow is flat from side to side; the lip eases into the body.
static func stand(p: Dictionary, field: Field, un: Unrolled, tip: Vector3, p2: Vector2, level: float) -> Vector3:
	var LIP: Array = p["LIP"]
	var pt := un.surface(p2.x, p2.y)
	field.eval(pt, false)
	var mid := field.co
	var size := field.size
	# at a sharp tip the surface direction flips from one side to the other, so shapes cross it level
	var t := minf((mid - tip).length() / float(p["LINE_WIDTH"]), 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var up := Vector3(0, 1, 0).lerp(NoseMath.nose_normal(p, mid), t).normalized()
	var anchor := tip.lerp(mid, t)
	var bulge := maxf((anchor - pt).dot(up), 0.0) # how far the body falls away from the shape's middle
	var rim_rise := float(p["RIM_RISE"])
	if level <= float(LIP[1]):
		return pt + up * (bulge + (float(p["GLOW_RISE"]) if level == 0.0 else rim_rise))
	var w := (level - float(LIP[1])) / (float(LIP[-1]) - float(LIP[1]))
	var near := (pt - mid).length()
	var edge := maxf(near - (level - float(LIP[1])) * size, 0.0)
	bulge *= pow(edge / maxf(near, EDGE_EPS), 2.0)
	return pt + (up * (bulge + rim_rise)) * pow(1.0 - w, FALL_POWER) + NoseMath.nose_normal(p, pt) * NORMAL_STEP * w


static func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


static func _ekey(a: int, b: int) -> int:
	return (a << 32) | b if a < b else (b << 32) | a


## Returns { verts, tris, codes, outlines, steiner, times } plus
## uv (PackedVector2Array per vert), vert_steiner (PackedByteArray per vert), edges (outline edges as vert index pairs,
## -1 = unused), edge_pts (the 2D end points of each edge), excused_edges (1 per edge: missing in the triangulation but tiny or crossing another outline edge).
static func build(p: Dictionary) -> Dictionary:
	var result := {
		"verts": PackedVector3Array(), "tris": PackedInt32Array(), "codes": PackedByteArray(),
		"outlines": [], "steiner": 0, "times": {},
		"uv": PackedVector2Array(), "vert_steiner": PackedByteArray(), "edges": PackedInt32Array(), "edge_pts": PackedVector2Array(), "excused_edges": PackedByteArray(),
	}
	var times: Dictionary = result["times"]
	var parts := shapes(p)
	if parts.is_empty():
		return result
	var LIP: Array = p["LIP"]
	var LIP_LAST := float(LIP[-1])
	var GRID := float(p["GRID"])
	var LINE_WIDTH := float(p["LINE_WIDTH"])
	var BODY_LENGTH := float(p["BODY_LENGTH"])

	# the unrolled nose
	var t0 := Time.get_ticks_usec()
	var lines: Array = []
	var totals := PackedFloat64Array()
	var reach := 0.0
	for i in AROUND:
		var m := NoseMath.meridian(p, 2.0 * PI * i / AROUND)
		lines.append(m)
		totals.append(m.distance_to(TOTAL_REACH))
		reach = maxf(reach, totals[i])
	var rows := int(reach / TABLE_STEP) + 1
	var un := Unrolled.new()
	un.around = AROUND
	un.rows = rows
	un.step = TABLE_STEP
	un.stride = (rows + 1) * 3
	un.table.resize(AROUND * un.stride)
	for i in AROUND:
		lines[i].fill_walk(un.table, i * un.stride, rows + 1, TABLE_STEP, totals[i])
	times["table"] = _ms(t0)

	# the field on a grid
	t0 = Time.get_ticks_usec()
	var field := Field.new(parts, p)
	var half := int(reach / GRID) + 2
	var side := 2 * half + 1
	var values := PackedFloat64Array()
	values.resize(side * side)
	values.fill(FAR)
	var state := PackedByteArray() # 1 = a shape is near, 2 = neighbour of such a cell (exact value needed for the outline)
	state.resize(side * side)
	var rlo := PackedInt32Array()
	var rhi := PackedInt32Array()
	rlo.resize(side)
	rlo.fill(side)
	rhi.resize(side)
	rhi.fill(-1)
	var near_cells := PackedInt32Array()
	var lim := reach + GRID
	for a in side:
		var u := (a - half) * GRID
		for b in side:
			var v := (b - half) * GRID
			if sqrt(u * u + v * v) <= lim:
				var n := field.eval(un.surface(u, v), true)
				if field.found > 0:
					var idx := a * side + b
					state[idx] = 1
					near_cells.append(idx)
					values[idx] = minf(n, FAR)
					if b < rlo[a]:
						rlo[a] = b
					if b > rhi[a]:
						rhi[a] = b
	for idx in near_cells:
		var a0 := idx / side
		var b0 := idx % side
		for da in range(-1, 2):
			for db in range(-1, 2):
				var a := a0 + da
				var b := b0 + db
				if a < 0 or b < 0 or a >= side or b >= side:
					continue
				var j := a * side + b
				if state[j] != 0:
					continue
				var u := (a - half) * GRID
				var v := (b - half) * GRID
				if sqrt(u * u + v * v) <= lim:
					state[j] = 2
					values[j] = minf(field.eval(un.surface(u, v), false), FAR)
					if values[j] < FAR:
						if b < rlo[a]:
							rlo[a] = b
						if b > rhi[a]:
							rhi[a] = b
	times["field grid"] = _ms(t0)

	# outlines: glow edge and lip steps
	t0 = Time.get_ticks_usec()
	var levels: Array = [0.0]
	for l in LIP:
		levels.append(float(l))
	var coords := PackedVector2Array()
	var edges: Array = [] # flat pairs
	var level_of := PackedFloat64Array()
	var outlines: Array = []
	for level: float in levels:
		for loop: PackedFloat64Array in contours(values, side, level, rlo, rhi):
			var pts := PackedVector2Array()
			for k in range(0, loop.size(), 2):
				pts.append(Vector2((loop[k] - half) * GRID, (loop[k + 1] - half) * GRID))
			var coarse := float(p["SLOPE_COARSE"]) if level > float(LIP[1]) else 1.0
			var open_len := 0.0
			for k in pts.size() - 1:
				open_len += _len(pts[k + 1] - pts[k])
			if open_len < float(p["SMALL_LOOP"]):
				coarse *= SMALL_LOOP_FINE # small round shapes (the dot) look angular otherwise
			pts = resample(pts, float(p["OUTLINE_TOL"]) * coarse, float(p["OUTLINE_STEP"]) * (SLOPE_STEP_GAIN if level > float(LIP[1]) else 1.0))
			if pts.size() < 3:
				continue
			var first := coords.size()
			outlines.append([level, pts])
			coords.append_array(pts)
			for k in pts.size():
				level_of.append(level)
				edges.append(first + k)
				edges.append(first + (k + 1) % pts.size())
	# extra points inside the glow around the nose point, where the body curves too sharply for edge-to-edge faces
	var step := LINE_WIDTH / 4.0
	for a in range(-INTERIOR_HALF, INTERIOR_HALF + 1):
		for b in range(-INTERIOR_HALF, INTERIOR_HALF + 1):
			var p2 := Vector2(a * step, b * step)
			if field.eval(un.surface(p2.x, p2.y), true) < INTERIOR_LIMIT:
				coords.append(p2)
				level_of.append(0.0)
	var base_count := coords.size() # points before any Steiner point
	times["contours"] = _ms(t0)

	# constrained Delaunay: Delaunay of all points, then each missing outline edge is inserted by edge flips
	t0 = Time.get_ticks_usec()
	var jit := PackedVector2Array() # the points as the triangulation sees them (nudged, see JITTER)
	for i in coords.size():
		jit.append(coords[i] + _nudge(i))
	var welded := _weld(coords, _split_crossings(coords, jit, level_of, edges))
	edges = welded[0]
	var remap: PackedInt32Array = welded[1]
	var tri := PackedInt32Array()
	var ok := false
	var failed_count := 0
	var skipped_count := 0
	# four far corner points keep outline points off the convex hull (collinear hull points drop out of the triangulation)
	var corner := 0.0
	for c in coords:
		corner = maxf(corner, maxf(absf(c.x), absf(c.y)))
	corner += BOX_MARGIN
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			coords.append(Vector2(sx * corner, sy * corner))
			jit.append(coords[-1])
			level_of.append(0.0)
	for pass_no in MAX_PASSES:
		while remap.size() < coords.size():
			remap.append(remap.size())
		while jit.size() < coords.size():
			jit.append(coords[jit.size()] + _nudge(jit.size()))
		var uniq := PackedVector2Array() # welded-away points stay out of the triangulation
		var uidx := PackedInt32Array()
		for i in coords.size():
			if remap[i] == i:
				uniq.append(jit[i])
				uidx.append(i)
		var tri0 := Geometry2D.triangulate_delaunay(uniq)
		for i in tri0.size():
			tri0[i] = uidx[tri0[i]]
		var cdt := Cdt.new(jit, tri0)
		var done: Array = []
		var pending: Array = []
		for k in range(0, edges.size(), 2):
			if cdt.has_edge(edges[k], edges[k + 1]):
				cdt.lock(edges[k], edges[k + 1])
				done.append(edges[k])
				done.append(edges[k + 1])
			else:
				pending.append(edges[k])
				pending.append(edges[k + 1])
		var failed: Array = []
		var skipped: Array = []
		while not pending.is_empty():
			var ev: int = pending.pop_back()
			var eu: int = pending.pop_back()
			var r := cdt.insert(eu, ev)
			if r == -1:
				done.append(eu)
				done.append(ev)
			elif r >= 0: # a vertex lies on the edge: the edge runs through it
				pending.append(eu)
				pending.append(r)
				pending.append(r)
				pending.append(ev)
			elif r == -3: # crosses another outline edge: left out, like a crossing the CDT would have split
				skipped.append(eu)
				skipped.append(ev)
			else:
				failed.append(eu)
				failed.append(ev)
		tri = cdt.tri
		skipped_count = skipped.size() / 2
		if failed.is_empty():
			edges = done + skipped
			ok = true
			break
		if pass_no == MAX_PASSES - 1:
			edges = done + failed + skipped
			failed_count = failed.size() / 2
			break
		# ponytail: midpoint split when flips cannot finish (a numeric tie); Steiner points, only used on failure
		for k in range(0, failed.size(), 2):
			var mid := coords.size()
			coords.append((coords[failed[k]] + coords[failed[k + 1]]) * 0.5)
			level_of.append(level_of[failed[k]])
			done.append(failed[k])
			done.append(mid)
			done.append(mid)
			done.append(failed[k + 1])
		edges = done + skipped
	var excused := PackedByteArray() # the skipped edges come last in `edges`
	excused.resize(edges.size() / 2)
	for k in range(edges.size() / 2 - skipped_count, edges.size() / 2):
		excused[k] = 1
	if failed_count > 0:
		push_error("NoseGlow: %d outline edges could not be inserted after %d passes" % [failed_count, MAX_PASSES])
	var steiner := coords.size() - base_count - 4 # minus the corner points
	times["triangulate"] = _ms(t0)

	# keep the triangles inside the lip band, stand each point off the body
	t0 = Time.get_ticks_usec()
	var tip := Vector3(0, BODY_LENGTH + NoseMath.point_shape(p).x, 0)
	var made := PackedInt32Array()
	made.resize(coords.size())
	made.fill(-1)
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var vsteiner := PackedByteArray()
	var out_tris := PackedInt32Array()
	var codes := PackedByteArray()
	for k in range(0, tri.size(), 3):
		var q0 := coords[tri[k]]
		var q1 := coords[tri[k + 1]]
		var q2 := coords[tri[k + 2]]
		if absf((q1.x - q0.x) * (q2.y - q0.y) - (q1.y - q0.y) * (q2.x - q0.x)) * 0.5 < DEGENERATE_AREA:
			continue
		var c := (q0 + q1 + q2) / 3.0
		var n := field.eval(un.surface(c.x, c.y), true)
		if n > LIP_LAST:
			continue
		var vi := [0, 0, 0]
		for q in 3:
			var i := tri[k + q]
			if made[i] == -1:
				made[i] = verts.size()
				verts.append(stand(p, field, un, tip, coords[i], level_of[i]))
				uv.append(coords[i])
				vsteiner.append(1 if i >= base_count else 0)
			vi[q] = made[i]
		# face outward: judged on the flat pattern, because surface directions are unreliable at a sharp tip
		var p0 := coords[tri[k]]
		var p1 := coords[tri[k + 1]]
		var p2 := coords[tri[k + 2]]
		if (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x) > 0.0:
			vi.reverse()
		out_tris.append_array(PackedInt32Array(vi))
		codes.append(2 if n < 0.0 else 0) # kernel ids: 0 primary, 2 glow
	var out_edges := PackedInt32Array()
	var edge_pts := PackedVector2Array()
	for k in edges.size():
		out_edges.append(made[edges[k]])
		edge_pts.append(coords[edges[k]])
	var out_lines: Array = []
	for o in outlines:
		out_lines.append(o)
	result["verts"] = verts
	result["tris"] = out_tris
	result["codes"] = codes
	result["outlines"] = out_lines
	result["steiner"] = steiner
	result["uv"] = uv
	result["vert_steiner"] = vsteiner
	result["edges"] = out_edges
	result["edge_pts"] = edge_pts
	result["excused_edges"] = excused
	times["stand"] = _ms(t0)
	return result
