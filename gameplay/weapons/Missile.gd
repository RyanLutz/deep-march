extends SpaceBody
class_name Missile

## A `thrust` projectile (system-projectile_data.md §3, §4; system-guided_missiles.md). A physics body that moves by
## force only: thrust along the nose and steering torque. GuidedProjectilePool runs it: it has no loop of its own.
## A client copy (`replica`) is frozen and follows the snapshots.

const _BALANCE = preload("res://core/resources/default_balance.tres")
const _BODY_SHADER := preload("res://assets/shaders/projectile_body.gdshader")

var def: ProjectileDefinition
var projectile_id := ""
var owner_id := 0            # net_id of the launching ship
var faction := ""            # of the launching ship at launch
var hit_points := 0.0        # 0: cannot be shot down
var depth := 0               # 0 = from a muzzle, +1 per `spawn` result
var scale_by := 1.0          # charge share of the shot
var replica := false
var age := 0.0
var travelled := 0.0
var burning := true
var muzzle_height := 0.0
## Position at the last sweep.
var swept_from := Vector3.ZERO
## Bodies its rays pass: the launcher, then what it pierced.
var exclude: Array[RID] = []
var proximity_fired := {}    # trigger index -> true
## Its own trigger runs now: its blast does not hit it.
var busy := false

var _registry: EntityRegistry
var _target_id := 0
var _had_target := false
var _scan_left := 0.0
var _kick := 0.0             # launch speed still to give (first tick)
var _locked := true          # the launcher had a sensor lock at launch
var _jam_rolled := false
var _jammed := false
var _model: Node3D
var _start := Vector3.ZERO
var _trail: Variant = null


## Spawn state. `from.y` is the muzzle height, for looks only.
func setup(d: ProjectileDefinition, from: Vector3, yaw: float, ship_velocity: Vector3) -> void:
	def = d
	projectile_id = d.id
	hit_points = d.hit_points
	_kick = d.launch_speed
	muzzle_height = from.y
	_start = Vector3(from.x, 0.0, from.z)
	swept_from = _start
	gravity_scale = 0.0
	can_sleep = false
	collision_layer = 0   # hits are rays of the pool
	collision_mask = 0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	mass = maxf(d.mass, 0.001)
	inertia = Vector3.ONE * mass * _BALANCE.missile_gyration_m * _BALANCE.missile_gyration_m
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = _BALANCE.missile_angular_drag
	transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(from.x, 0.0, from.z))
	linear_velocity = Vector3(ship_velocity.x, 0.0, ship_velocity.z)
	add_to_group("physics_bodies")


func _ready() -> void:
	_registry = EntityRegistry.of(self)
	var launcher := _registry.get_entity(owner_id) as Ship
	if launcher != null and not replica:
		_locked = launcher.has_lock()
	if DisplayServer.get_name() == "headless":
		return
	if def.model != "" and ResourceLoader.exists(def.model):
		_model = (load(def.model) as PackedScene).instantiate() as Node3D
	else:
		_model = _body()
	if _model != null:
		add_child(_model)
	if def.trail != null and def.trail.id != "":
		_trail = EffectsService.spawn_attached(def.trail.id, self, def.trail)


## The `body` slot as a box, for a projectile with no model (system-effects.md §6). A MultiMesh of one, because the shader of
## the shot bodies takes its two colours from there.
func _body() -> Node3D:
	var look := EffectsService.body_look(def.body)
	if look.is_empty():
		return null
	var box := BoxMesh.new()
	box.size = Vector3(look[&"width"], look[&"width"], look[&"length"])
	box.material = ShaderMaterial.new()
	box.material.shader = _BODY_SHADER
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_colors = true
	one.use_custom_data = true
	one.mesh = box
	one.instance_count = 1
	one.set_instance_transform(0, Transform3D.IDENTITY)
	one.set_instance_color(0, look[&"rim_color"])
	one.set_instance_custom_data(0, look[&"core_color"])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = one
	return mi


## Looks only: the model falls from the muzzle height to the play plane (weapons spec §5, Muzzle Height).
func _process(_delta: float) -> void:
	if _model != null:
		var drop := _start.distance_to(global_position) * tan(deg_to_rad(_BALANCE.muzzle_converge_pitch_degrees))
		_model.position.y = move_toward(muzzle_height, 0.0, drop)
	if not burning and _trail != null:
		_trail.stop()
		_trail = null


# ─── Flight (server; GuidedProjectilePool) ───────────────────────────────────

## Forces of this physics tick. `jammers`: ships whose jammer runs. False: the lost target ends it.
func fly(delta: float, jammers: Array) -> bool:
	if _kick != 0.0:
		apply_central_force(get_heading() * mass * _kick / delta)
		_kick = 0.0
	burning = age < def.burn_time
	linear_damp = def.thrust / (mass * def.max_speed) if burning and def.max_speed > 0.0 else 0.0
	if not burning:
		return true
	apply_central_force(get_heading() * def.thrust)
	if def.guidance == "none" or age < def.guidance_delay or _is_jammed(jammers):
		return true
	var at := Vector3.ZERO
	var target := _find_target(delta)
	if target == null:
		return not (_had_target and def.lost_target == "self-destruct")
	var drift := velocity_xz
	if def.guidance == "cursor":
		at = target.input_aim_target
	else:
		at = target.global_position
		drift -= target.velocity_xz
	# Turn the thrust against the sideways speed too (system-guided_missiles.md §5.1).
	var to := (at - global_position) * Vector3(1, 0, 1)
	var line := to.normalized()
	var side := drift - line * drift.dot(line)
	apply_torque(Vector3(0.0, steering_torque(global_position + to - side * _BALANCE.missile_correction_sec, def.turn_torque,
			_BALANCE.missile_steering_brake, _BALANCE.steering_settle_gain), 0.0))
	return true


## `cursor`: the launching ship (its aim point leads). `target`: the ship it follows. null: lost.
func _find_target(delta: float) -> Ship:
	if def.guidance == "cursor":
		return _alive(owner_id)
	var target := _alive(_target_id)
	if target != null:
		return target
	if _had_target and def.lost_target != "reacquire":
		return null
	_scan_left -= delta
	if _scan_left > 0.0:
		return null
	_scan_left = _BALANCE.missile_reacquire_sec if def.lost_target == "reacquire" else INF
	target = _acquire()
	_target_id = target.net_id if target != null else 0
	_had_target = _had_target or target != null
	return target


func _alive(id: int) -> Ship:
	var s := _registry.get_entity(id) as Ship
	return s if s != null and s.is_inside_tree() and not s.is_queued_for_deletion() else null


## The ship of another faction nearest the nose direction inside `lock_cone`, or null.
func _acquire() -> Ship:
	var best: Ship = null
	var best_dot := cos(deg_to_rad(def.lock_cone * 0.5))
	for e: Node in _registry.query(&"ship"):
		var s := e as Ship
		if s == null or s.net_id == owner_id or s.faction == faction or _alive(s.net_id) == null:
			continue
		var dot := get_heading().dot(((s.global_position - global_position) * Vector3(1, 0, 1)).normalized())
		if dot >= best_dot:
			best_dot = dot
			best = s
	return best


## One roll of `jam_resistance` per missile: when the launcher had no lock, or at the first hostile jammer in range.
func _is_jammed(jammers: Array) -> bool:
	if _jam_rolled:
		return _jammed
	if _locked and not jammers.any(func(s: Ship) -> bool: return FactionData.hostile(s.faction, faction) \
			and s.global_position.distance_to(global_position) <= s.jammer_radius_m):
		return false
	_jam_rolled = true
	_jammed = def.jam_resistance < 1.0 and randf() >= def.jam_resistance
	return _jammed


## `reflect`: the force that mirrors the speed at a surface, for one tick.
func bounce(normal: Vector3, delta: float) -> void:
	var n := (normal * Vector3(1, 0, 1)).normalized()
	var into := velocity_xz.dot(n)
	if into < 0.0:
		apply_central_force(n * -2.0 * into * mass / delta)


# ─── Defense (system-projectile_data.md §6) ──────────────────────────────────

## Another projectile hit it. Called by ProjectileManager.
func hit(attacker: ProjectileDefinition, scale_by: float) -> void:
	_hurt(DamageResolver.projectile_damage(attacker, def) * scale_by)


## An explosion reached it. Called by ProjectileManager.
func blast(amount: float, damage_type: String) -> void:
	_hurt(amount * DamageResolver.projectile_multiplier(def, damage_type))


## At 0 the pool runs its `destroyed` triggers and removes it.
func _hurt(amount: float) -> void:
	if replica or busy or hit_points <= 0.0:
		return
	hit_points -= amount
	if hit_points <= 0.0:
		(get_parent().get_node("GuidedProjectilePool") as GuidedProjectilePool).destroy(self)
