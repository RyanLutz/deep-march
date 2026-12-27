extends Node
class_name TurretComponent

## Built-in turret (system-weapons_and_projectiles.md §5, Built-in Turrets). Attached to a
## `turret_<name>` node by ShipFactory. Turns that node about world up toward the ship's aim
## point, clamped to the arc of its hardpoints' type. The hardpoints and weapons ride along.

var owner_ship: Ship = null
var hardpoints: Array[HardpointComponent] = []   # sorted by hardpoint_id
var hardpoint_type: String = "fixed"
var fire_arc_degrees: float = 0.0

## Turret yaw from its rest pose (radians, about world up). Set each physics tick from the aim on
## the server, from the weapon-state message on a replica (system-netcode.md §5.1.3).
var yaw: float = 0.0

var _rest: Basis = Basis.IDENTITY
var _fwd_local: Vector3 = Vector3.FORWARD   # rest forward of the first hardpoint, turret space


func _ready() -> void:
	var turret := get_parent() as Node3D
	_rest = turret.basis
	if not hardpoints.is_empty():
		var hp_empty := hardpoints[0].get_parent() as Node3D
		_fwd_local = (turret.global_basis.inverse() * hp_empty.global_basis) * Vector3.FORWARD


func _physics_process(_delta: float) -> void:
	if owner_ship == null or owner_ship.replica:
		return   # yaw comes from the server (system-netcode.md §5.1.3)
	if not owner_ship.system_on(&"weapons"):
		return
	var turret := get_parent() as Node3D
	var base := _base_forward()
	var to_target := owner_ship.input_aim_target - turret.global_position
	to_target.y = 0.0
	if base == Vector3.ZERO or to_target.length_squared() < 0.0001:
		set_yaw(0.0)
		return
	var y := base.signed_angle_to(to_target.normalized(), Vector3.UP)
	if hardpoint_type != "full_turret":
		var half := deg_to_rad(fire_arc_degrees * 0.5)
		y = clampf(y, -half, half)
	set_yaw(y)


## Rest forward of the turret in world space, flattened to the play plane.
func _base_forward() -> Vector3:
	var turret := get_parent() as Node3D
	var parent := turret.get_parent_node_3d()
	var parent_basis := parent.global_basis if parent != null else Basis.IDENTITY
	var f := parent_basis * _rest * _fwd_local
	f.y = 0.0
	return f.normalized()


## Turn the turret node `y` radians about world up from its rest pose.
func set_yaw(y: float) -> void:
	yaw = y
	var turret := get_parent() as Node3D
	if turret == null or not is_inside_tree():
		return
	var parent := turret.get_parent_node_3d()
	var up := Vector3.UP
	if parent != null:
		up = (parent.global_basis.orthonormalized().inverse() * Vector3.UP).normalized()
	turret.basis = Basis(up, y) * _rest
