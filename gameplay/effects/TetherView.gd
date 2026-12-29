extends MeshInstance3D
class_name TetherView

## The cable or beam line of one tether (system-tethers_and_disruption.md §6, §10). Child of the ship that
## holds it; pure visual, fed by the mirrored GameEventBus signals. Made by EffectsService.
## A cable flies with the hook, holds, or reels back. It is its own chain of points on the XZ plane
## (Verlet), pinned to the muzzle and the hook: slack bunches up. No physics bodies, no forces.

const _SEGMENTS := 24   # tractor beam ribbon
const _CFG: TetherConfig = preload("res://data/tether_config.tres")

var hardpoint_id := ""
var body: Node3D              # null: a body this client does not have; `point` is used
var anchor := Vector3.ZERO
var point := Vector3.ZERO
var _mode := &"hold"          # fly, bounce, hold, retract
var _hook_vel := Vector3.ZERO # hook velocity in flight
var _hook := Vector3.ZERO     # hook position in flight and retract
var _length := -1.0           # cable length from the server; < 0: the distance
var _bounce_left := 0.0       # bounce: coast time left (s)
var _range := 0.0
var _retract_speed := 0.0
var _tractor := false
var _electric := false
var _line := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _tension := 0.0
var _pts := PackedVector3Array()    # cable points, flat (Y = 0)
var _prev := PackedVector3Array()
var _ends := [Vector3.INF, Vector3.INF]
var _drift := Vector3.ZERO


func _init() -> void:
	top_level = true   # vertices are world points
	mesh = _line
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _mat


func setup(source_id: String) -> void:
	_tractor = TetherService.is_tractor(source_id)
	if not _tractor:
		var cable := ContentRegistry.get_projectile(source_id).cable()
		_electric = cable.disruption_per_sec > 0.0
		_range = cable.max_length
		_retract_speed = cable.retract_speed
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if _tractor or _electric else BaseMaterial3D.BLEND_MODE_MIX


## The hook took hold (tether_attached).
func attach(on: Node3D, at_anchor: Vector3, at_point: Vector3) -> void:
	_mode = &"hold"
	body = on
	anchor = at_anchor
	point = at_point
	_length = -1.0


## tether_hook: `fired` from the muzzle `at` with `velocity`, `bounced` off at `at` with the glance velocity,
## or `retract` from where it stopped.
func hook(state: StringName, at: Vector3, velocity: Vector3) -> void:
	_mode = {&"fired": &"fly", &"bounced": &"bounce"}.get(state, &"retract")
	_bounce_left = _CFG.bounce_sec
	_hook = at
	_hook_vel = velocity
	_length = -1.0
	_tension = 0.0


func _ready() -> void:
	GameEventBus.tether_ended.connect(func(ship: Node, hp_id: String, _why: StringName) -> void:
		if ship == get_parent() and hp_id == hardpoint_id and not _mode in [&"bounce", &"retract"]:
			queue_free())
	GameEventBus.tether_tension.connect(func(ship: Node, hp_id: String, ratio: float, length: float) -> void:
		if ship == get_parent() and hp_id == hardpoint_id and _mode == &"hold":
			_tension = ratio
			_length = length)


func _process(delta: float) -> void:
	_line.clear_surfaces()
	var ship := get_parent() as Ship
	var from := ship.global_position if _tractor else Vector3.INF   # the beam is a module: no mount
	for hp: HardpointComponent in ship.get_hardpoints():
		if hp.hardpoint_id == hardpoint_id:
			from = hp.get_weapon().get_muzzle_pos()
	var camera := get_tree().root.get_camera_3d()   # the ship lives in the instance SubViewport
	if from == Vector3.INF or camera == null:
		return
	var to: Vector3
	match _mode:
		&"fly":
			var next := _hook + _hook_vel * delta
			if _flat(next - from).length() < _range:   # the server says where it stopped
				_hook = next
			to = _hook
		&"bounce":   # §6: glances off, speed falling to 0; the reel pays out with it (slack), never past range
			if _length < 0.0:
				_length = _flat(_hook - from).length()
			var step := _hook_vel * (maxf(_bounce_left, 0.0) / maxf(_CFG.bounce_sec, 0.001)) * delta
			_bounce_left -= delta
			_length = minf(_range, _length + step.length())
			_hook = Vector3(from.x, _hook.y, from.z) + _flat(_hook + step - from).limit_length(_range)
			to = _hook
		&"retract":
			_hook = _hook.move_toward(from, _retract_speed * delta)
			if _retract_speed <= 0.0 or _hook.distance_to(from) <= _retract_speed * delta:
				queue_free()
				return
			to = _hook
		_:
			to = body.global_transform * anchor if is_instance_valid(body) and body.is_inside_tree() else point
	var dist := camera.global_position.distance_to(from)
	if _tractor:
		var side := (to - from).cross(Vector3.UP).normalized()
		var t := Time.get_ticks_msec() * 0.001
		var w := maxf(_CFG.beam_width_m, dist * _CFG.beam_width_per_dist) * (1.0 + 0.2 * sin(t * 9.0))
		_mat.albedo_color = _CFG.beam_color
		_ribbon(from, to, side, w * 0.3, w)          # cone: narrow at the mount, wide on the target
		_ribbon(from, to, side, w * 0.1, w * 0.1)    # bright core
		return
	var length := _length if _length >= 0.0 else _flat(to - from).length()
	_simulate(_flat(from), _flat(to), length, delta)
	var w := maxf(_CFG.cable_width_m, dist * _CFG.cable_width_per_dist)
	_mat.albedo_color = _CFG.electric_color if _electric else _CFG.cable_color.lerp(_CFG.cable_tense_color, _tension)
	_chain(from.y, to.y, w, 0.0)
	if _electric:
		_chain(from.y, to.y, w * 0.6, _CFG.electric_jitter_m)


## One Verlet step of the cable points between the pinned ends `a` and `b` (flat), rest length `length`.
func _simulate(a: Vector3, b: Vector3, length: float, delta: float) -> void:
	var n := maxi(_CFG.cable_points, 3)
	if _pts.size() != n:
		_pts.resize(n)
		for i in n:
			_pts[i] = a.lerp(b, float(i) / (n - 1))
		_prev = _pts.duplicate()
		_ends = [a, b]
	# The cable moves with its ends; only its own motion relative to them is damped.
	var drift: Vector3 = ((a - _ends[0]) + (b - _ends[1])) * 0.5
	var keep := exp(-_CFG.cable_damping_per_sec * delta)
	_ends = [a, b]
	var rest := length / (n - 1)
	for i in range(1, n - 1):
		var v := _pts[i] - _prev[i] - _drift
		_prev[i] = _pts[i]
		_pts[i] += drift + v * keep
		var chord := _pts[i + 1].distance_to(_pts[i - 1])
		if _mode in [&"hold", &"bounce"] and chord < 2.0 * rest - _CFG.cable_kick_m:   # slack: a sideways kick lets it bunch, not fold on its line
			var dir := (_pts[i + 1] - _pts[i - 1]).normalized()
			_pts[i] += Vector3(-dir.z, 0.0, dir.x) * randf_range(-_CFG.cable_kick_m, _CFG.cable_kick_m)
	_drift = drift
	for i in range(1, n - 1):   # bend smoothing: keeps the long bunches, removes the zigzag between points
		_pts[i] = _pts[i].lerp((_pts[i - 1] + _pts[i + 1]) * 0.5, _CFG.cable_smoothing)
	_pts[0] = a
	_pts[n - 1] = b
	for k in _CFG.cable_iterations:
		for i in n - 1:
			var d := _pts[i + 1] - _pts[i]
			var l := d.length()
			if l < 1e-6:
				continue
			var corr := d * ((l - rest) / l)
			if i == 0:
				_pts[1] -= corr
			elif i + 1 == n - 1:
				_pts[i] += corr
			else:
				_pts[i] += corr * 0.5
				_pts[i + 1] -= corr * 0.5


## The cable ribbon along the points, Y from the muzzle to the hook height.
func _chain(y_from: float, y_to: float, w: float, jitter: float) -> void:
	var n := _pts.size()
	_line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var f := float(i) / (n - 1)
		var tangent := _pts[mini(i + 1, n - 1)] - _pts[maxi(i - 1, 0)]
		var side := tangent.cross(Vector3.UP).normalized()
		var p := _pts[i] + Vector3(0.0, lerpf(y_from, y_to, f), 0.0)
		if jitter > 0.0 and i > 0 and i < n - 1:
			p += side * randf_range(-jitter, jitter)
		_line.surface_add_vertex(p - side * w * 0.5)
		_line.surface_add_vertex(p + side * w * 0.5)
	_line.surface_end()


func _ribbon(from: Vector3, to: Vector3, side: Vector3, w_from: float, w_to: float) -> void:
	_line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _SEGMENTS + 1:
		var f := float(i) / _SEGMENTS
		var p := from.lerp(to, f)
		var half := side * lerpf(w_from, w_to, f) * 0.5
		_line.surface_add_vertex(p - half)
		_line.surface_add_vertex(p + half)
	_line.surface_end()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
