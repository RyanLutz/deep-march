extends Node3D

## One setup of the weapon lab (system-weapon_lab.md): an own instance (bus, registry, projectile pools,
## DamageResolver), the fixed weapon, the targets and the numbers. The weapon, projectile, damage and weapon
## module code is the game's. A rig is used one time: free it and make a new one.

const HARDPOINT := "donut_hp_wing_port"
const SHIP_CLASS := "axum-fighter-1"
const SHIP_VARIANT := "axum_fighter_patrol"
const EMPTY_HARDPOINTS: Array[String] = ["sharps_hp_wing_port", "sharps_hp_wing_stbd", "donut_hp_wing_stbd"]
const ENDLESS_HP := 1.0e9      # a target never dies: its lost HP is read and restored each tick
const AMMO := 100000           # rounds in the hold
const TARGET_MASS := 1000.0
const SERVO_GAIN := 4.0        # 1/s: how hard a target holds its path
const LEAD_STEPS := 4

var cfg: WeaponLabConfig
var target_cfg: WeaponLabTarget
var supply: WeaponLabSupply
## The target surface at build (the config object can change under a live rig).
var surface := ""
var shooter: Ship
var hardpoint: HardpointComponent
var gun: WeaponComponent
var targets: Array[RigidBody3D] = []
## The trigger and the aim point of this tick, set by the lab.
var trigger := false
var auto_aim := true
var mouse_aim := Vector3.ZERO

# Numbers since the start of the meter.
var time := 0.0           # seconds with the trigger held
var damage := 0.0
var shots := 0
var hits := 0
var energy := 0.0
var heat := 0.0
var destroy_time := -1.0
var stop_time := -1.0
var stop_reason := ""

var _clock := 0.0         # seconds since the first trigger; for the time to destroy
var _taken: Array[float] = []   # damage per target
var _paths: Array[Dictionary] = []   # per target: {home, dir}
var _prev_power := 0.0
var _prev_heat := 0.0
var _release := false           # `single`: the trigger is let go for one tick after a shot
var _ready_to_run := false
var _module_fit: Dictionary = {}


func _init(c: WeaponLabConfig, t: WeaponLabTarget, preset: String) -> void:
	cfg = c
	target_cfg = t
	supply = c.supply(preset)
	surface = t.surface
	process_physics_priority = -10   # aim and read before the ship and its weapon act


## Call once, after add_child.
func build(weapon_id: String, projectile_id: String, modules: Dictionary) -> void:
	_module_fit = modules
	var registry := EntityRegistry.new()
	add_child(registry)
	set_meta(EntityRegistry.INSTANCE_META, registry)
	var bus := LocationInstance.install_services(self, registry, 0.0)
	_connect(bus)
	for i in target_cfg.count:
		_add_target(i)
	var factory := ShipFactory.new()
	add_child(factory)
	var weapons := {HARDPOINT: weapon_id}
	for hp in EMPTY_HARDPOINTS:
		weapons[hp] = ""
	shooter = factory.spawn_ship(SHIP_CLASS, SHIP_VARIANT, Vector3.ZERO, "independent", false,
			{"weapons": weapons, "weapon_modules": modules, "projectiles": {HARDPOINT: projectile_id},
			"fire_groups": {HARDPOINT: [1]}}, "default", self)
	shooter.freeze = true   # the weapon is fixed at one point
	for i in 3:
		await get_tree().physics_frame
	for c in shooter.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	for hp: HardpointComponent in shooter.find_children("*", "HardpointComponent", true, false):
		if hp.hardpoint_id == HARDPOINT:
			hardpoint = hp
	hardpoint.hardpoint_type = "full_turret"
	if hardpoint.get_weapon() == null:   # test-only: the lab plays each size on the one mount
		hardpoint.size = ContentRegistry.get_weapon(weapon_id).size
		factory._attach_weapon(hardpoint.get_parent(), hardpoint, weapon_id,
				{"weapon_modules": modules, "projectiles": {HARDPOINT: projectile_id}})
	gun = hardpoint.get_weapon()
	shooter.shield_max = 0.0
	shooter.shield_hp = 0.0
	if shooter.shield_mesh != null:
		shooter.shield_mesh.visible = false
	shooter.cargo_volume = AMMO * 10.0
	if gun.projectile.uses_ammo:
		shooter.add_cargo(gun.projectile.id, AMMO)
	apply_supply()
	shooter.power_current = shooter.power_capacity
	_prev_power = shooter.power_current
	_prev_heat = hardpoint.heat_current
	_ready_to_run = true


## New supply or module values on the live weapon.
func apply_supply() -> void:
	shooter.power_capacity = supply.power_capacity
	shooter.power_regen = supply.power_regen
	hardpoint.heat_capacity = supply.heat_capacity
	hardpoint.passive_cooling = supply.cooling
	hardpoint.overheat_cooldown = supply.overheat_cooldown_s
	var draw := 0.0
	for place: String in _module_fit:
		var m := ContentRegistry.get_module(_module_fit[place])
		draw += m.power_draw if m != null else 0.0
	shooter.power_draw = draw


## The weapon values or a module value changed: the next shot uses them.
func apply_weapon(weapon_id: String, modules: Dictionary) -> void:
	_module_fit = modules
	gun.apply_def(Fit.modded(ContentRegistry.get_weapon(weapon_id), HARDPOINT, {"weapon_modules": modules}))
	apply_supply()


func reset_meter() -> void:
	time = 0.0
	_clock = 0.0
	damage = 0.0
	shots = 0
	hits = 0
	energy = 0.0
	heat = 0.0
	destroy_time = -1.0
	stop_time = -1.0
	stop_reason = ""
	_taken.fill(0.0)


func aim_method() -> String:
	return "lead_linear" if gun.shot_speed() > 0.0 else "direct"


## The weapon can be used now.
func is_ready() -> bool:
	return _ready_to_run


# ─── Targets ─────────────────────────────────────────────────────────────────

func _add_target(i: int) -> void:
	var t := target_cfg
	var x := (i - (t.count - 1) * 0.5) * t.size_m * cfg.group_spacing
	var home := Vector3(x, 0.0, -t.distance_m)   # still: the place; line and circle: the middle
	var at := home
	var velocity := Vector3.ZERO
	if t.movement == "circle":
		at = home + Vector3(cfg.circle_radius_m, 0.0, 0.0)
		velocity = Vector3(0.0, 0.0, -t.speed_mps)
	elif t.movement == "line":
		velocity = Vector3(t.speed_mps, 0.0, 0.0)
	var body: RigidBody3D = _rock() if t.surface == "rock" else _hull(t.surface == "shield")
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	(shape.shape as SphereShape3D).radius = t.size_m
	body.add_child(shape)
	body.add_child(_ball(t))
	# Spawn state (physics spec §2.1): the only time a position and a velocity are set.
	body.position = at
	body.linear_velocity = velocity
	add_child(body)
	if body is Ship:
		EntityRegistry.of(self).register(body, &"ship")
		body.add_to_group("ships")
	body.mass = TARGET_MASS
	targets.append(body)
	_taken.append(0.0)
	_paths.append({"home": home, "dir": 1.0})


func _rock() -> Asteroid:
	var rock := Asteroid.new()
	rock.spin_enabled = false
	rock.hull_hp = ENDLESS_HP
	rock.hull_max = ENDLESS_HP
	rock.gravity_scale = 0.0
	rock.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	rock.can_sleep = false
	return rock


## A real ship with a ball for a hull, so that guidance, proximity and surfaces work as in the game.
func _hull(shielded: bool) -> Ship:
	var ship := (load("res://gameplay/entities/Ship.tscn") as PackedScene).instantiate() as Ship
	for c in ship.get_node("ShipVisual").get_children():
		c.free()
	ship.get_node("CollisionShape3D").free()
	ship.initialize_stats({"mass": TARGET_MASS, "hp": ENDLESS_HP, "linear_drag": 0.0, "alignment_drag_base": 0.0,
			"shield_max": ENDLESS_HP if shielded else 0.0, "shield_regen_rate": 0.0})
	ship.faction = "rust_warlords"
	return ship


func _ball(t: WeaponLabTarget) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = t.size_m
	mesh.height = t.size_m * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = {"shield": UITokens.TAC_ACCENT, "hull": UITokens.STATUS_DANGER, "rock": UITokens.TEXT_MUTED}[t.surface]
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


## Forces only: a target holds its place, line or circle.
func _drive(i: int) -> void:
	var t := target_cfg
	var body := targets[i]
	var path := _paths[i]
	var off: Vector3 = body.global_position - path["home"]
	var wanted := -off * SERVO_GAIN
	var turn := Vector3.ZERO
	if t.movement == "line":
		var half := cfg.line_length_m * 0.5
		if off.x * path["dir"] >= half:
			path["dir"] = -path["dir"]
		wanted = Vector3(t.speed_mps * path["dir"], 0.0, -off.z * SERVO_GAIN)
	elif t.movement == "circle":
		var out := off.normalized()
		wanted = out.cross(Vector3.UP) * -t.speed_mps + out * (cfg.circle_radius_m - off.length()) * SERVO_GAIN
		turn = -out * t.speed_mps * t.speed_mps / cfg.circle_radius_m
	var force := ((wanted - body.linear_velocity) * SERVO_GAIN + turn) * body.mass
	force.y = 0.0
	body.apply_central_force(force)


# ─── Aim and fire ────────────────────────────────────────────────────────────

## The first target that is not destroyed.
func _aim_target() -> RigidBody3D:
	for i in targets.size():
		if _taken[i] < target_cfg.target_hp:
			return targets[i]
	return targets[0]


## Where to aim so that a shot meets the target if it keeps its velocity.
func _lead_point() -> Vector3:
	var t := _aim_target()
	var speed := gun.shot_speed()
	var at := t.global_position
	if speed <= 0.0:
		return at
	var from := gun.get_muzzle_pos() * Vector3(1, 0, 1)
	var sec := 0.0
	for i in LEAD_STEPS:
		sec = from.distance_to(at + t.linear_velocity * sec) / speed
	return at + t.linear_velocity * sec


func _physics_process(delta: float) -> void:
	for i in targets.size():
		_drive(i)
	if not _ready_to_run:
		return
	_read(delta)
	var held := trigger and not _release
	_release = false
	shooter.input_aim_target = _lead_point() if auto_aim else mouse_aim
	shooter.input_fire[0] = held
	_watch_stop(delta)
	if trigger:
		time += delta
	if time > 0.0:
		_clock += delta


## The last tick's damage, energy and heat.
func _read(delta: float) -> void:
	for i in targets.size():
		var t := targets[i]
		var lost: float = t.get("hull_max") - t.get("hull_hp")
		t.set("hull_hp", t.get("hull_max"))
		if t is Ship:
			var s := t as Ship
			lost += s.shield_max - s.shield_hp
			s.shield_hp = s.shield_max
		damage += lost
		_taken[i] += lost
	if destroy_time < 0.0 and _taken.all(func(v: float) -> bool: return v >= target_cfg.target_hp):
		destroy_time = _clock
	# Ship._update_power and HardpointComponent cooling ran first, then the weapon drew and heated.
	var before := clampf(_prev_power + (shooter.power_regen - shooter.power_draw) * delta, 0.0, shooter.power_capacity)
	energy += maxf(before - shooter.power_current, 0.0) + shooter.power_draw * delta
	heat += maxf(hardpoint.heat_current - maxf(_prev_heat - hardpoint.passive_cooling * delta, 0.0), 0.0)
	_prev_power = shooter.power_current
	_prev_heat = hardpoint.heat_current


func _watch_stop(delta: float) -> void:
	if stop_time >= 0.0 or not trigger:
		return
	var p := gun.projectile
	var cost := gun.def.shot_power * p.power_multiplier * (delta if gun.def.fire_mode == "continuous" else 1.0)
	var why := ""
	if hardpoint.is_overheated:
		why = "overheat"
	elif not shooter.has_power() or (cost > 0.0 and shooter.power_current < cost):
		why = "energy"
	elif gun.is_reloading() or (gun.def.magazine_size > 0 and gun.rounds <= 0):
		why = "magazine"
	if why != "":
		stop_time = time
		stop_reason = why


# ─── Shots and hits (the muzzle projectiles only) ────────────────────────────

func _connect(bus: LocationEventBus) -> void:
	# No server stream here, so the lab does InstanceRelay's work for the effects of a hit.
	bus.projectile_hit.connect(GameEventBus.projectile_hit.emit)
	bus.shield_hit.connect(GameEventBus.shield_hit.emit)
	bus.effect_requested.connect(GameEventBus.effect_requested.emit)
	bus.request_spawn_dumb.connect(func(_p: Vector3, _v: Vector3, depth: int, _id: String, owner_id: int, _s: float) -> void:
		_count_shot(depth, owner_id))
	bus.request_spawn_guided.connect(func(_p: Vector3, _v: Vector3, depth: int, _id: String, owner_id: int, _h: Vector3, _s: float) -> void:
		_count_shot(depth, owner_id))
	bus.request_spawn_arc.connect(func(_p: Vector3, _v: Vector3, depth: int, _id: String, owner_id: int, _h: Vector3, _s: float) -> void:
		_count_shot(depth, owner_id))
	bus.request_fire_hitscan.connect(func(_o: Vector3, _d: Vector3, _r: float, _id: String, owner_id: int, _hp: String,
			_s: float, depth: int) -> void: _count_shot(depth, owner_id))
	bus.projectile_impact.connect(func(_p: Vector3, _id: String, owner_id: int, target: Node, _n: Vector3, _v: Vector3,
			_s: float, depth: int) -> void:
		if depth == 0 and owner_id == shooter.net_id and target in targets:
			hits += 1)
	# A shot that bursts near a target without an impact (proximity, distance, time) also counts.
	bus.projectile_triggered.connect(func(at: Vector3, id: String, i: int, owner_id: int, _t: Node, _v: Vector3, depth: int, _s: float) -> void:
		var triggers := ContentRegistry.get_projectile(id).triggers
		if depth != 0 or owner_id != shooter.net_id or i >= triggers.size() or triggers[i].condition == "impact":
			return   # an impact already counted, or the lab removed the trigger in flight
		for r in triggers[i].results:
			if r.kind == "explode" and targets.any(func(t: RigidBody3D) -> bool:
					return t.global_position.distance_to(at) <= r.radius + target_cfg.size_m):
				hits += 1
				return)
	bus.weapon_fired.connect(func(ship: Node, _w: String, _p: Vector3) -> void:
		if ship == shooter and gun.def.fire_mode == "single":
			_release = true)


func _count_shot(depth: int, owner_id: int) -> void:
	if depth == 0 and owner_id == shooter.net_id:
		shots += 1


## Pierce can hit two targets with one shot: the value stops at 100.
func hit_percent() -> float:
	return minf(100.0 * hits / shots, 100.0) if shots > 0 else 0.0
