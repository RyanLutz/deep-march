extends MeshInstance3D
class_name TetherView

## The cable or beam line of one tether (system-tethers_and_disruption.md §10). Child of the ship that
## holds it; pure visual, fed by the mirrored GameEventBus signals. Made by EffectsService.

const _SEGMENTS := 24
const _CFG: TetherConfig = preload("res://data/tether_config.tres")

var hardpoint_id := ""
var body: Node3D              # null: a body this client does not have; `point` is used
var anchor := Vector3.ZERO
var point := Vector3.ZERO
var _tractor := false
var _electric := false
var _line := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _tension := 0.0


func _init() -> void:
	top_level = true   # vertices are world points
	mesh = _line
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _mat


func setup(weapon_id: String) -> void:
	var def := ContentRegistry.get_weapon(weapon_id)
	_tractor = def.archetype == "tractor"
	_electric = float(def.stats.get("disruption_per_sec", 0.0)) > 0.0
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if _tractor or _electric else BaseMaterial3D.BLEND_MODE_MIX


func _ready() -> void:
	GameEventBus.tether_ended.connect(func(ship: Node, hp_id: String, _why: StringName) -> void:
		if ship == get_parent() and hp_id == hardpoint_id:
			queue_free())
	GameEventBus.tether_tension.connect(func(ship: Node, hp_id: String, ratio: float) -> void:
		if ship == get_parent() and hp_id == hardpoint_id:
			_tension = ratio)


func _process(_delta: float) -> void:
	_line.clear_surfaces()
	var ship := get_parent() as Ship
	var from := Vector3.INF
	for hp: HardpointComponent in ship.get_hardpoints():
		if hp.hardpoint_id == hardpoint_id:
			from = hp.get_weapon().get_muzzle_pos()
	var camera := get_tree().root.get_camera_3d()   # the ship lives in the instance SubViewport
	if from == Vector3.INF or camera == null:
		return
	var to := body.global_transform * anchor if is_instance_valid(body) and body.is_inside_tree() else point
	var side := (to - from).cross(Vector3.UP).normalized()
	var dist := camera.global_position.distance_to(from)
	if _tractor:
		var t := Time.get_ticks_msec() * 0.001
		var w := maxf(_CFG.beam_width_m, dist * _CFG.beam_width_per_dist) * (1.0 + 0.2 * sin(t * 9.0))
		_mat.albedo_color = _CFG.beam_color
		_ribbon(from, to, side, w * 0.3, w)          # cone: narrow at the mount, wide on the target
		_ribbon(from, to, side, w * 0.1, w * 0.1)    # bright core
	else:
		var w := maxf(_CFG.cable_width_m, dist * _CFG.cable_width_per_dist)
		_mat.albedo_color = _CFG.electric_color if _electric else _CFG.cable_color.lerp(_CFG.cable_tense_color, _tension)
		_ribbon(from, to, side, w, w)
		if _electric:
			_ribbon(from, to, side, w * 0.6, w * 0.6, _CFG.electric_jitter_m)


func _ribbon(from: Vector3, to: Vector3, side: Vector3, w_from: float, w_to: float, jitter := 0.0) -> void:
	_line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _SEGMENTS + 1:
		var f := float(i) / _SEGMENTS
		var p := from.lerp(to, f)
		if jitter > 0.0 and i > 0 and i < _SEGMENTS:
			p += side * randf_range(-jitter, jitter)
		var half := side * lerpf(w_from, w_to, f) * 0.5
		_line.surface_add_vertex(p - half)
		_line.surface_add_vertex(p + half)
	_line.surface_end()
