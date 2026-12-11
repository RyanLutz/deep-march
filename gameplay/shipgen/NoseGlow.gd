class_name NoseGlow
extends RefCounted

## Nose glow pattern as shader data (system-shipgen.md §12 decision 10). The shapes are those of
## zenith.shapes(); ship_colorize.gdshader evaluates the distance field of zenith.glow() per fragment.
## Skeleton points are built in Blender axes; pattern() writes them flared, in Godot axes.

const MAX_SEGMENTS := 256 # array size in ship_colorize.gdshader
const MAX_SHAPES := 6     # dot, circle, vertical, horizontal, two paired lines
# not in zenith.py (port only)
const SEGMENT_LENGTH := 0.2 # m of skeleton per segment; grows when the pattern needs more than MAX_SEGMENTS
const SEGMENT_GROW := 1.25
const BREAK := 0.1          # m: a longer step between two skeleton points is a gap, not a segment

# literals in zenith.py; move to template
const AROUND := 720 # shapes(): circle points
const LINE_STEP := 0.015 # shapes(): points along a line, m
const TOTAL_REACH := 1e9 # shapes(): "distance to the far end"
const TAPER_POWER := 0.8 # shapes(): line taper exponent
const TAPER_LIP_GAIN := 3.0 # shapes(): lip size grows 3x faster than the taper
const LIP_SIZE_MIN := 0.04 # shapes(): smallest lip size, as a part of LINE_WIDTH


## Shader parameters of the glow pattern, or {} when the genome has no glow shape.
## Segment i: pattern_a[i] and pattern_b[i] = (end point, glow half width), pattern_size[i] = lip size at
## each end. pattern_end[s] = one past the last segment of shape s.
static func pattern(p: Dictionary) -> Dictionary:
	var list := shapes(p)
	if list.is_empty():
		return {}
	var step := SEGMENT_LENGTH
	var out := _segments(p, list, step)
	while (out.pattern_a as PackedVector4Array).size() > MAX_SEGMENTS:
		step *= SEGMENT_GROW
		out = _segments(p, list, step)
	out["pattern_shapes"] = list.size()
	out["pattern_line_width"] = float(p["LINE_WIDTH"])
	out["pattern_fillet"] = float(p["FILLET"])
	return out


static func _segments(p: Dictionary, list: Array, step: float) -> Dictionary:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	var size := PackedVector2Array()
	var ends := PackedInt32Array()
	for shape: Array in list:
		var pts: PackedVector3Array = shape[0]
		var halves: PackedFloat64Array = shape[1]
		var sizes: PackedFloat64Array = shape[2]
		var n := pts.size()
		var from := 0
		var run := 0.0
		for i in range(1, n):
			var d := pts[i].distance_to(pts[i - 1])
			run += d
			var last := i == n - 1 or pts[i + 1].distance_to(pts[i]) > BREAK
			if d > BREAK: # the gap itself: start again at the far side
				from = i
				run = 0.0
				if not last:
					continue
			if run >= step or last:
				a.append(_end(p, pts[from], halves[from]))
				b.append(_end(p, pts[i], halves[i]))
				size.append(Vector2(sizes[from], sizes[i]))
				from = i
				run = 0.0
		if n == 1: # the dot
			a.append(_end(p, pts[0], halves[0]))
			b.append(a[a.size() - 1])
			size.append(Vector2(sizes[0], sizes[0]))
		ends.append(a.size())
	ends.resize(MAX_SHAPES)
	return {"pattern_a": a, "pattern_b": b, "pattern_size": size, "pattern_end": ends}


static func _end(p: Dictionary, at: Vector3, half: float) -> Vector4:
	var g := MeshWriter.to_godot(NoseMath.flare_point(p, at))
	return Vector4(g.x, g.y, g.z, half)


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
		pts.append(pts[0]) # close the loop
		halves.append(halves[0])
		sizes.append(sizes[0])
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
