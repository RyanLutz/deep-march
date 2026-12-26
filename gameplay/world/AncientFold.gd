extends Node3D
class_name AncientFold

## The mirrors and folded shards of a collapsed ancient gate (system-sites_ancient_gate.md §6.4). Child of its SiteBody.
## Kit parts named `mirror_*` take the gate mirror. `look.folds`: [{a: [x, z], b: [x, z], yaw_a, yaw_b (deg), part, tint}],
## places local to the body. Server: a ship that touches a shard leaves its partner. Each peer draws the shards.

const _ORB_SHADER := preload("res://gameplay/world/ancient_gate_orb.gdshader")
const _TILT_DEG := 28.0   # a shard leans toward the camera, so its face shows
const _HOLD_MS := 400     # a ship that just came out is not taken again

var _body: SiteBody
var _ends: Array = []     # [local place, yaw (rad)]; ends 2k and 2k + 1 are partners
var _reach: float = 26.0  # m, touch radius
var _exit: float = 14.0   # m past the touch radius where the ship comes out
var _mats: Array[ShaderMaterial] = []


func setup(body: SiteBody, look: Dictionary) -> void:
	_body = body
	_reach = float(look.get("fold_radius_m", _reach))
	_exit = float(look.get("fold_exit_m", _exit))
	add_to_group(GameCamera.MIRROR_GROUP)
	if look.get("hum", true):
		AncientHum.add_to(body, true)
	var draw := DisplayServer.get_name() != "headless"
	if draw:
		var plain := _mirror()
		for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if String(mi.get_meta(&"part", "")).begins_with("mirror_"):
				mi.material_override = plain
	for f: Dictionary in look.get("folds", []):
		var mat := _mirror() if draw else null
		if draw:
			mat.set_shader_parameter("fold", 1.0)
			mat.set_shader_parameter("fold_tint", f.get("tint", Color.BLACK))
		for e: String in ["a", "b"]:
			var at: Array = f[e]
			var yaw := deg_to_rad(float(f.get("yaw_" + e, 0.0)))
			_ends.append([Vector3(at[0], 0.0, at[1]), yaw])
			if draw:
				var mi := MeshInstance3D.new()
				mi.mesh = SiteKit.mesh_of(String(look.get("kit", "")), String(f.get("part", "")))
				mi.material_override = mat
				mi.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(_TILT_DEG)) * Basis(Vector3.UP, yaw), _ends.back()[0])
				add_child(mi)
	set_process(draw)


func _mirror() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _ORB_SHADER
	_mats.append(m)
	return m


## The mirrors need the camera's background textures: bound once a game camera shows this world.
func _process(_delta: float) -> void:
	var cam := get_tree().get_first_node_in_group(&"game_camera") as GameCamera   # not in this instance's viewport
	if cam == null:
		return
	var tex := cam.backdrop_textures()
	for m in _mats:
		m.set_shader_parameter("system_sky", tex[0])
		m.set_shader_parameter("galaxy", tex[1])
	set_process(false)


func _physics_process(_delta: float) -> void:
	if _body.is_replica():
		set_physics_process(false)
		return
	for s: Node3D in EntityRegistry.of(self).query(&"ship"):
		var ship := s as Ship
		if ship == null or ship.is_queued_for_deletion() or ship.collision_layer == 0 \
				or Time.get_ticks_msec() < int(ship.get_meta(&"fold_ms", 0)):
			continue   # cruise does not collide
		for i in _ends.size():
			var d := ship.global_position - _body.to_global(_ends[i][0])
			if d.x * d.x + d.z * d.z < _reach * _reach:
				_fold(ship, _ends[i], _ends[i ^ 1])
				break


## The one write (system-physics_and_movement.md §2.1): same speed, direction turned with the shard.
func _fold(ship: Ship, from: Array, to: Array) -> void:
	var turn := Basis(Vector3.UP, float(to[1]) - float(from[1]))
	var v := turn * ship.velocity_xz
	var out := v.normalized() if v.length() > 1.0 else turn * ship.get_heading()
	ship.set_meta(&"fold_ms", Time.get_ticks_msec() + _HOLD_MS)
	ship.global_transform = Transform3D(turn * ship.global_basis, _body.to_global(to[0]) + out * (_reach + _exit))
	ship.linear_velocity = v
