class_name ShellLookup

## "Where is the shell here" for the ship generator (replaces Blender's BVHTree in zenith.py).
## Triangles of a part (Blender axes) are binned on a 2D grid seen along one axis; a ray along
## that axis tests only the triangles of its cell (two-sided, like BVHTree.ray_cast). Blender's
## ray test is watertight: a ray down a shared edge always hits. Godot's ray_intersects_triangle can
## miss both triangles there (the halo and thruster rays at z = 0 run along the mirror seam), so the
## test here takes a small edge margin instead. Quads split 0-1-2 / 0-2-3.

## literal choice, not in zenith.py: grid cell size (m)
const CELL := 0.25
## literal choice, not in zenith.py: barycentric margin so rays on a shared edge hit
const EDGE_EPS := 1e-6

var _tris := PackedVector3Array()   # 3 per triangle
var _axis := 1                      # look axis: 0 = x, 1 = y, 2 = z
var _grid := {}                     # Vector2i -> PackedInt32Array of triangle ids


func _init(part: MeshWriter.Part, axis: int) -> void:
	_axis = axis
	for f in part.faces:
		for k in range(1, f.size() - 1):
			var t := _tris.size() / 3
			_tris.append(part.verts[f[0]])
			_tris.append(part.verts[f[k]])
			_tris.append(part.verts[f[k + 1]])
			var lo := Vector2(INF, INF)
			var hi := -lo
			for i in 3:
				var q := _flat(_tris[t * 3 + i])
				lo = lo.min(q)
				hi = hi.max(q)
			for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
				for cy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
					var key := Vector2i(cx, cy)
					if not _grid.has(key):
						_grid[key] = PackedInt32Array()
					_grid[key].append(t)


func _flat(v: Vector3) -> Vector2:
	match _axis:
		0: return Vector2(v.y, v.z)
		1: return Vector2(v.x, v.z)
	return Vector2(v.x, v.y)


## First hit of a ray along the look axis (dir = +1 or -1 on that axis), from `from`. null if none.
func ray(from: Vector3, dir_sign: float):
	var dir := Vector3.ZERO
	dir[_axis] = dir_sign
	var q := _flat(from)
	var best = null
	var best_t := INF
	for t in _grid.get(Vector2i(floori(q.x / CELL), floori(q.y / CELL)), PackedInt32Array()):
		var d := _ray_tri(from, dir, _tris[t * 3], _tris[t * 3 + 1], _tris[t * 3 + 2])
		if d < best_t:
			best_t = d
			best = from + dir * d
	return best


## Möller-Trumbore, two-sided, with EDGE_EPS. Distance along dir, or INF.
static func _ray_tri(from: Vector3, dir: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var pv := dir.cross(e2)
	var det := e1.dot(pv)
	if absf(det) < 1e-12:
		return INF
	var s := from - a
	var u := s.dot(pv) / det
	if u < -EDGE_EPS or u > 1 + EDGE_EPS:
		return INF
	var qv := s.cross(e1)
	var v := dir.dot(qv) / det
	if v < -EDGE_EPS or u + v > 1 + EDGE_EPS:
		return INF
	var d := e2.dot(qv) / det
	return d if d >= 0 else INF


## Nearest point on the shell surface to p, like BVHTree.find_nearest. Tests every triangle:
## only used where a ray misses the shell, which is rare.
## ponytail: brute force over all triangles; bin by 3D cell if it shows in the build time.
func nearest(p: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for t in _tris.size() / 3:
		var q := _closest_on_tri(p, _tris[t * 3], _tris[t * 3 + 1], _tris[t * 3 + 2])
		var d := q.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = q
	return best


## Closest point on triangle abc to p (Ericson, Real-Time Collision Detection 5.1.5).
static func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0 and d2 <= 0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0 and d1 >= 0 and d3 <= 0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0 and d2 >= 0 and d6 <= 0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0 and (d4 - d3) >= 0 and (d5 - d6) >= 0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var den := 1.0 / (va + vb + vc)
	return a + ab * (vb * den) + ac * (vc * den)
