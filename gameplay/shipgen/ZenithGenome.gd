class_name ZenithGenome

## Seed to genome for the Sol Zenith (system-shipgen §12, GODOT_PLAN §4). Ports random_decoration
## and random_thrusters of zenith.py, on ShipGenRng sub-streams: "engine", "thrusters", "halo",
## "nose", "decoration". Every picked number is rounded to 0.01.
##
## The literal ranges inside the two pickers are in zenith.py code, not in its constants.
## literal in zenith.py; move to template

# random_decoration
const DEC_LINES := [0, 1, 2, 3, 4]
const DEC_CIRCLE_CHANCE := 0.5
const DEC_CIRCLE_NO_LINES := 0.7
const DEC_DOT_CHANCE := 0.4
const DEC_FULL_LENGTH := 0.5
const DEC_LINE_MAX := 0.85
const DEC_DOT_WITH_CIRCLE := 0.8
const DEC_WIDTH := Vector2(0.45, 0.75)
const DEC_PAIR_ANGLE := Vector2i(25, 70)

# random_thrusters
const THR_ATTEMPTS := 4000
const THR_REPICK := 400
const THR_KINDS_ARMS := ["circle", "two circles", "bar"]
const THR_KINDS := ["circles", "grill", "flat"]
const THR_CENTRE_CHANCE := 0.45
const THR_CENTRE_R_ARMS := Vector2(0.6, 0.85)
const THR_CENTRE_R := Vector2(0.65, 0.95)
const THR_ARM_BAR := Vector2(0.25, 0.48)
const THR_ARM_CIRCLE := Vector2(0.3, 0.65)
const THR_ARM_TWO := Vector2(0.25, 0.45)
const THR_NEAR_TWO := Vector2(2.0, 2.6)
const THR_NEAR := Vector2(1.6, 2.4)
const THR_FAR_TWO := Vector2(3.3, 3.9)
const THR_FAR := Vector2(3.2, 4.0)
const THR_SHRINK := Vector2(0.6, 1.0)
const THR_CIRCLES_R := Vector2(0.4, 0.75)
const THR_CIRCLES_COUNT := [1, 2, 3]
const THR_CIRCLES_SPACE := Vector2(0.0, 0.15)
const THR_CIRCLES_SHRINK := Vector2(0.65, 1.0)
const THR_GRILL_R := Vector2(0.18, 0.46)
const THR_GRILL_HALF := Vector2(0.45, 0.68)
const THR_GRILL_SAME := 0.5
const THR_GRILL_SHRINK := Vector2(0.75, 0.92)
const THR_GRILL_STEP_ONE := Vector2(0.05, 0.6)
const THR_GRILL_STEP := Vector2(0.05, 0.3)
const THR_GRILL_MID := 0.6
const THR_GRILL_SHIFT := Vector2(0.0, 1.2)
const THR_FLAT_ROWS := [1, 2]
const THR_FLAT_R_ONE := Vector2(0.3, 0.68)
const THR_FLAT_R_TWO := Vector2(0.2, 0.3)
const THR_FLAT_END := Vector2(2.2, 3.4)
const THR_FLAT_ACROSS := 0.7
const THR_FLAT_SHORTEST := 0.5
const THR_SPINE := 24          # thrusters_fit: points along a shape
const THR_SMALL_EPS := 0.005
const THR_ROOM_EPS := 0.02
const THR_GAP_EPS := 0.01


## Genome dictionary (GENOME_KEYS of zenith.py) for one seed and try number.
static func pick(tpl: ShipGenTemplate, seed: int, attempt: int) -> Dictionary:
	var p := tpl.constants
	var g := {}
	var tag := "/%d" % attempt
	var r := ShipGenRng.named(seed, "engine" + tag)
	g.ENGINE_STYLE = r.weighted(tpl.choices.ENGINE_STYLE)
	g.ENGINE_ROUND = _range(r, tpl.ranges.ENGINE_ROUND)

	r = ShipGenRng.named(seed, "halo" + tag)
	g.HALO_BLADES = r.weighted(tpl.choices.HALO_BLADES)
	g.HALO_LEGS = r.weighted(tpl.choices.HALO_LEGS)
	for k in ["HALO_ARCH", "HALO_TARGET", "HALO_LENGTH", "HALO_THICK", "HALO_SHIFT"]:
		g[k] = _range(r, tpl.ranges[k])

	r = ShipGenRng.named(seed, "nose" + tag)
	g.BODY_LENGTH = _range(r, tpl.ranges.BODY_LENGTH)
	g.NOSE_POINT = _range(r, tpl.ranges.NOSE_POINT)
	g.merge(decoration(p, ShipGenRng.named(seed, "decoration" + tag)), true)

	var q := p.duplicate(true)
	q.merge(g, true)
	q = ZenithBuilder.prepare(q)
	g.THRUSTERS = thrusters(q, ShipGenRng.named(seed, "thrusters" + tag), g.ENGINE_ROUND)
	return g


static func _range(r: ShipGenRng, lo_base_hi: Array) -> float:
	return snappedf(r.uniform(lo_base_hi[0], lo_base_hi[2]), 0.01)


## random_decoration
static func decoration(p: Dictionary, r: ShipGenRng) -> Dictionary:
	var lines: int = r.choice(DEC_LINES)
	var circle := r.next_float() < DEC_CIRCLE_CHANCE or (lines == 0 and r.next_float() < DEC_CIRCLE_NO_LINES)
	var dot := r.next_float() < DEC_DOT_CHANCE or (lines == 0 and not circle)
	var length := func() -> float:
		return 1.0 if r.next_float() < DEC_FULL_LENGTH else snappedf(r.uniform(p.LINE_MIN, DEC_LINE_MAX), 0.01)
	var pair: float = length.call() if lines >= 3 else 0.0
	# same draw order as the Python dict literal: DOT, CIRCLE, LINE_WIDTH, LINE_V, LINE_H, PAIR_ANGLE
	var g := {}
	g.DOT = snappedf(r.uniform(p.DOT_MIN, DEC_DOT_WITH_CIRCLE if circle else p.DOT_MAX[0]), 0.01) if dot else 0.0
	g.CIRCLE = snappedf(r.next_float(), 0.01) if circle else null
	g.LINE_WIDTH = snappedf(r.uniform(DEC_WIDTH.x, DEC_WIDTH.y), 0.01)
	g.LINE_V = length.call() if lines else 0.0
	g.LINE_H = length.call() if lines in [2, 4] else 0.0
	g.LINE_PAIR = pair
	g.PAIR_ANGLE = r.int_range(DEC_PAIR_ANGLE.x, DEC_PAIR_ANGLE.y)
	return g


static func _arm(deg: float, near: float, far: float, radius: float) -> Array:
	var c := cos(deg_to_rad(deg))
	var s := sin(deg_to_rad(deg))
	if near == far:
		return ["c", near * c, near * s, radius]
	return ["b", near * c, near * s, far * c, far * s, radius]


## [a: Vector2, b: Vector2, r]
static func _ends(s: Array) -> Array:
	if s[0] == "c":
		return [Vector2(s[1], s[2]), Vector2(s[1], s[2]), s[3]]
	return [Vector2(s[1], s[2]), Vector2(s[3], s[4]), s[5]]


static func thrusters_fit(p: Dictionary, shapes: Array, half_width: float, forked: bool) -> bool:
	var placed: Array = []   # [PackedVector2Array spine, r]
	var n: float = p.ENGINE_SQUARE
	for shape: Array in shapes:
		var e := _ends(shape)
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var r: float = e[2]
		var spine := PackedVector2Array()
		for k in THR_SPINE + 1:
			spine.append(a.lerp(b, float(k) / THR_SPINE))
		placed.append([spine, r])
		if minf(a.x, b.x) > 0:
			var mirror := PackedVector2Array()
			for q in spine:
				mirror.append(Vector2(-q.x, q.y))
			placed.append([mirror, r])
		if r < p.THRUSTER_SMALLEST - THR_SMALL_EPS and shape[0] == "c":
			return false
		var out: float = r + p.THRUSTER_LIP[1]
		for q in spine:
			if absf(q.x) + out > half_width * p.THRUSTER_REACH:
				return false
			if not forked:
				var room: float = p.THRUSTER_TALL * pow(maxf(1 - pow(absf(q.x) / half_width, n), 0), 1 / n)
				if absf(q.y) + out > room + THR_ROOM_EPS:
					return false
	for i in placed.size():
		for j in range(i + 1, placed.size()):
			var need: float = placed[i][1] + placed[j][1] + p.THRUSTER_GAP - THR_GAP_EPS
			for q: Vector2 in placed[i][0]:
				for t: Vector2 in placed[j][0]:
					if q.distance_to(t) < need:
						return false
	return true


## random_thrusters. p must be prepared (MOUNTS / ENGINE_ARMS set). [] if nothing fits.
static func thrusters(p: Dictionary, r: ShipGenRng, pointiness: float) -> Array:
	var half := ZenithBuilder.engine_width(p) / 2
	var arms: Array = p.ENGINE_ARMS
	var ridge := pointiness > 0
	var gap: float = p.THRUSTER_GAP
	var kind := ""
	var centre := false
	for attempt in THR_ATTEMPTS:
		if attempt % THR_REPICK == 0:
			kind = r.choice(THR_KINDS_ARMS if not arms.is_empty() else THR_KINDS)
			centre = r.next_float() < THR_CENTRE_CHANCE
		var shapes: Array = []
		var inner: float = p.THRUSTER_RIDGE_CLEAR if ridge else gap / 2
		if centre:
			var cr := r.uniform(THR_CENTRE_R_ARMS.x, THR_CENTRE_R_ARMS.y) if not arms.is_empty() \
					else r.uniform(THR_CENTRE_R.x, THR_CENTRE_R.y)
			shapes.append(["c", 0.0, 0.0, cr])
			inner = cr + gap

		if not arms.is_empty():
			var big := 0.0
			for arm: Array in arms:
				big = maxf(big, arm[2])
			var base := r.uniform(THR_ARM_BAR.x, THR_ARM_BAR.y) if kind == "bar" \
					else r.uniform(THR_ARM_CIRCLE.x, THR_ARM_CIRCLE.y) if kind == "circle" \
					else r.uniform(THR_ARM_TWO.x, THR_ARM_TWO.y)
			var two := kind == "two circles"
			var near := r.uniform(THR_NEAR_TWO.x, THR_NEAR_TWO.y) if two else r.uniform(THR_NEAR.x, THR_NEAR.y)
			var far := r.uniform(THR_FAR_TWO.x, THR_FAR_TWO.y) if two else r.uniform(THR_FAR.x, THR_FAR.y)
			var shrink := r.uniform(THR_SHRINK.x, THR_SHRINK.y)
			for arm: Array in arms:
				var ar: float = base * arm[2] / big
				if kind == "bar":
					shapes.append(_arm(arm[0], near, far, ar))
				elif kind == "circle":
					shapes.append(_arm(arm[0], (near + far) / 2, (near + far) / 2, ar))
				else:
					shapes.append(_arm(arm[0], near, near, ar))
					shapes.append(_arm(arm[0], far, far, ar * shrink))
		elif kind == "circles":
			var x := inner
			var cr := r.uniform(THR_CIRCLES_R.x, THR_CIRCLES_R.y)
			for i in r.choice(THR_CIRCLES_COUNT):
				x += cr
				shapes.append(["c", x, 0.0, cr])
				x += cr + gap + r.uniform(THR_CIRCLES_SPACE.x, THR_CIRCLES_SPACE.y)
				cr *= r.uniform(THR_CIRCLES_SHRINK.x, THR_CIRCLES_SHRINK.y)
		elif kind == "grill":
			var gr := r.uniform(THR_GRILL_R.x, THR_GRILL_R.y)
			var count := 1 if gr > p.GRILL_ONE else 2 if gr > p.GRILL_TWO else 3
			var h := r.uniform(THR_GRILL_HALF.x, THR_GRILL_HALF.y)
			var shrink := 1.0 if r.next_float() < THR_GRILL_SAME else r.uniform(THR_GRILL_SHRINK.x, THR_GRILL_SHRINK.y)
			var step := 2 * gr + gap + (r.uniform(THR_GRILL_STEP_ONE.x, THR_GRILL_STEP_ONE.y) if count == 1
					else r.uniform(THR_GRILL_STEP.x, THR_GRILL_STEP.y))
			var x: float
			if not ridge and not centre and r.next_float() < THR_GRILL_MID:
				shapes.append(["b", 0.0, -h, 0.0, h, gr])
				x = step
			else:
				x = inner + gr + (r.uniform(THR_GRILL_SHIFT.x, THR_GRILL_SHIFT.y) if count == 1 else 0.0)
			for i in count:
				var tall := h * pow(shrink, i)
				shapes.append(["b", x, -tall, x, tall, gr])
				x += step
		else:
			var rows: int = r.choice(THR_FLAT_ROWS)
			var fr := r.uniform(THR_FLAT_R_ONE.x, THR_FLAT_R_ONE.y) if rows == 1 else r.uniform(THR_FLAT_R_TWO.x, THR_FLAT_R_TWO.y)
			var end := r.uniform(THR_FLAT_END.x, THR_FLAT_END.y)
			var across := not ridge and not centre and r.next_float() < THR_FLAT_ACROSS
			var zs := [0.0] if rows == 1 else [-(fr + gap / 2), fr + gap / 2]
			for z: float in zs:
				shapes.append(["b", -end, z, end, z, fr] if across else ["b", inner + fr, z, end, z, fr])
				if not across and end - inner - fr < THR_FLAT_SHORTEST:
					shapes.pop_back()

		var off_axis := false
		for s: Array in shapes:
			off_axis = off_axis or s[0] == "b" or (_ends(s)[0] as Vector2).x != 0
		if off_axis and thrusters_fit(p, shapes, half, not arms.is_empty()):
			for s: Array in shapes:
				for i in range(1, s.size()):
					s[i] = snappedf(s[i], 0.01)
			return shapes
	return []
