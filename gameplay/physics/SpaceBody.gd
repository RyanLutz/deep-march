extends RigidBody3D
class_name SpaceBody

## Shared physics interface for all world entities (ships, asteroids).
## Provides common properties, helpers, and the SpaceBody contract
## defined in Core Spec Section 9.
##
## Subclasses (Ship.gd, Asteroid.gd) extend this and add their own logic.
## SpaceBody owns: heading helpers, damage interface, Y=0 enforcement pattern.

# ─── Identity ─────────────────────────────────────────────────────────────────
## Session-wide entity id from EntityRegistry.register(). 0 = not registered.
var net_id: int = 0

# ─── Physics properties (set by subclass at init) ─────────────────────────────
var max_speed: float = 0.0
var alignment_drag_base: float = 0.0
var alignment_drag_current: float = 0.0

# ─── Convenience getters ──────────────────────────────────────────────────────

## Current velocity with Y zeroed (read-only convenience).
var velocity_xz: Vector3:
	get:
		var v := linear_velocity
		v.y = 0.0
		return v

## Current yaw rate in radians/sec. Only Y component is ever non-zero.
var yaw_rate: float:
	get:
		return angular_velocity.y

# ─── Heading helpers ──────────────────────────────────────────────────────────

## Godot 3D forward is -Z.
func get_heading() -> Vector3:
	return -transform.basis.z


## Signed angle (radians) from current heading to a world-space target.
## Positive = turn left (counter-clockwise from above), negative = turn right.
func get_heading_error(target_world: Vector3) -> float:
	var to_target := target_world - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001:
		return 0.0
	var target_yaw := atan2(-to_target.x, -to_target.z)
	return wrapf(target_yaw - rotation.y, -PI, PI)


## Torque about Y that turns the nose to `target_world` (physics spec §Assisted Steering). It follows the braking
## curve: full torque far out, full reverse torque past the curve, linear near the target (no torque flips).
func steering_torque(target_world: Vector3, torque_limit: float, brake: float, settle_gain: float) -> float:
	var heading_error := get_heading_error(target_world)
	var I_yy := 1.0 / maxf(get_inverse_inertia_tensor().y.y, 1e-12)   # inverse of a heavy ship is far below 0.001
	var max_alpha := torque_limit / I_yy
	var e := absf(heading_error)
	var omega_target := signf(heading_error) * minf(sqrt(2.0 * max_alpha * brake * e), settle_gain * e)
	var torque := I_yy * (omega_target - angular_velocity.y) / get_physics_process_delta_time()
	return clampf(torque, -torque_limit, torque_limit)


# ─── SpaceBody contract — damage interface ────────────────────────────────────

## Override in subclass. Base implementation just applies impulse.
func apply_damage(amount: float, attacker_id: int = -1) -> void:
	push_warning("SpaceBody.apply_damage() called on base class — override in subclass")
