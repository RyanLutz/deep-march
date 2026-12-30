extends Node
class_name WeaponComponent

## One weapon on a hardpoint: how and when a shot starts (system-weapon_data.md §2). The loaded projectile sets
## everything after that: it goes out as a request on the LocationEventBus (DamageResolver.launch).
## Child of the weapon model. On a client replica it only draws.

const _BALANCE = preload("res://core/resources/default_balance.tres")

# ─── Configuration (set at assembly time) ────────────────────────────────────
var weapon_id: String = ""
var def: WeaponDefinition = null
## Loaded projectile.
var projectile: ProjectileDefinition = null
## True while this hardpoint's hook flies, holds or reels back (the launcher is busy). Writer: TetherService.
var tethered: bool = false
var hardpoint: HardpointComponent = null

# ─── Firing state (server) ───────────────────────────────────────────────────
## Rounds left in the magazine.
var rounds: int = 0
var _fire_cooldown: float = 0.0
var _reload_left: float = 0.0
var _next: ProjectileDefinition = null   # replaces the projectile when the reload ends
var _recharge: float = 0.0               # part of the next round
var _charge: float = 0.0
var _share: float = 1.0                  # charge share of the shot that runs: scales damage, energy and heat
var _beam_left: float = 0.0              # seconds left of a beam with a `fire_duration`
var _spent: bool = false                 # `single`: this press has fired
var _burst_left: int = 0
var _burst_wait: float = 0.0
var _spread: float = 0.0                 # degrees now
var _beam_on: bool = false

# ─── Looks ───────────────────────────────────────────────────────────────────
var _event_bus: LocationEventBus = null
var _muzzle_node: Node3D = null
var _muzzle_flash: MuzzleFlashPlayer = null
var _beam_renderer: BeamRenderer = null
var _sound: AudioStreamPlayer3D = null
var _flash_beam_timer: float = 0.0       # a beam shot that is not `continuous` shows this long
var _beam_end: Vector3 = Vector3.INF     # from hitscan_resolved; INF: the full range
var _charging: bool = false              # also on a replica (weapon_charge_changed)
var _glow: MeshInstance3D = null
var _glow_t: float = 0.0                 # seconds the glow has grown


func initialize(id: String, weapon: WeaponDefinition, loaded: String) -> void:
	weapon_id = id
	def = weapon
	projectile = ContentRegistry.get_projectile(weapon.projectile_for(loaded))
	rounds = weapon.magazine_size
	_spread = weapon.spread


func _ready() -> void:
	_event_bus = LocationEventBus.of(self)
	_event_bus.hitscan_resolved.connect(_on_hitscan_resolved)
	if hardpoint != null and hardpoint.owner_ship != null and hardpoint.owner_ship.replica:
		GameEventBus.projectile_loaded.connect(func(ship: Node, hp_id: String, id: String) -> void:
			if ship == hardpoint.owner_ship and hp_id == hardpoint.hardpoint_id:
				_set_projectile(ContentRegistry.get_projectile(id)))
		GameEventBus.weapon_charge_changed.connect(func(ship: Node, hp_id: String, charging: bool) -> void:
			if ship == hardpoint.owner_ship and hp_id == hardpoint.hardpoint_id:
				_charging = charging)
	_muzzle_node = get_parent().find_child("Muzzle", true, false) as Node3D
	_build_looks.call_deferred()


func _exit_tree() -> void:
	if _muzzle_flash != null:
		_muzzle_flash.stop()
	if _beam_renderer != null:
		_beam_renderer.stop()


func _physics_process(delta: float) -> void:
	if hardpoint == null or hardpoint.owner_ship == null or projectile == null:
		return
	PerformanceMonitor.begin("Weapons.update")
	_update_beam_look(delta)
	if not hardpoint.owner_ship.replica:
		_update(delta)
		var charging := _charge > 0.0 and _charge < def.charge_time
		if charging != _charging:
			_charging = charging
			_event_bus.weapon_charge_changed.emit(hardpoint.owner_ship, hardpoint.hardpoint_id, charging)
	_update_glow(delta)
	PerformanceMonitor.end("Weapons.update")


# ─── Queries ─────────────────────────────────────────────────────────────────

## Useful range of the loaded projectile (m). 0: nothing to fire.
func reach() -> float:
	return projectile.range if projectile != null else 0.0


## Speed of a shot that needs lead: 0 for a beam or a guided projectile.
func shot_speed() -> float:
	if projectile == null or projectile.movement == "instant" or projectile.guidance != "none":
		return 0.0
	return projectile.launch_speed if projectile.movement == "coast" else maxf(projectile.launch_speed, projectile.max_speed)


## The trigger is held and the charge is not full yet.
func is_charging() -> bool:
	return _charging


func is_reloading() -> bool:
	return _reload_left > 0.0


## Rounds for the screen: the magazine, else the hold; -1: the shot uses no rounds.
func rounds_shown() -> int:
	if projectile == null or (def.magazine_size <= 0 and not _from_hold()):
		return -1
	return rounds if def.magazine_size > 0 else _in_hold()


## The replica takes the server's state (system-netcode.md §5.1.3).
func show_rounds(n: int, reloading: bool) -> void:
	rounds = n
	_reload_left = 1.0 if reloading else 0.0


# ─── Firing ──────────────────────────────────────────────────────────────────

func _update(delta: float) -> void:
	var ship := hardpoint.owner_ship
	var crew := delta * ship.crew_factor()   # a short crew reloads slower (system-crew_and_boarding.md §3)
	if _fire_cooldown > 0.0:
		_fire_cooldown -= crew
	_refill(crew)
	_spread = maxf(def.spread, _spread - def.spread_recovery * delta)

	var held := hardpoint.is_triggered(ship.input_fire)
	var able := ship.system_on(&"weapons") and ship.has_power() and hardpoint.can_fire()
	if not held:
		_spent = false
	var partial := _partial_share() if able and not held else 0.0
	if not held or not able:
		_charge = 0.0
	if def.fire_mode == "continuous":
		if def.fire_duration > 0.0:
			_update_timed_beam(held, able, partial, delta)
		else:
			_share = 1.0
			_update_beam(held and able and _charged(delta), delta)
		return
	if _burst_left > 0:   # a started burst ends by itself
		_burst_wait -= delta
		if not able:
			_burst_left = 0
		elif _burst_wait <= 0.0:
			_burst_left = _burst_left - 1 if _shoot() else 0
			_burst_wait += def.burst_interval
		return
	if not (held or partial > 0.0) or not able or _spent or _fire_cooldown > 0.0 or not _loaded():
		return
	if held and not _charged(delta):
		return
	_share = 1.0 if held else partial
	if hardpoint.roll_misfire() or not _shoot():
		return
	_fire_cooldown = 1.0 / (def.fire_rate * hardpoint.get_fire_rate_multiplier())
	if def.fire_mode != "automatic":
		_charge = 0.0
	_spent = def.fire_mode == "single"
	if def.fire_mode == "burst":
		_burst_left = def.burst_count - 1
		_burst_wait = def.burst_interval


## Counts the charge time; true when it is over. A release resets it (_update).
func _charged(delta: float) -> bool:
	if _charge < def.charge_time:
		_charge += delta
	return _charge >= def.charge_time


## The charge share that a release fires now (`partial_charge`). 0: the release cancels.
func _partial_share() -> float:
	if not def.partial_charge or _charge <= 0.0 or _charge >= def.charge_time:
		return 0.0
	var share := _charge / def.charge_time
	return share if share >= def.min_charge else 0.0


## One shot: energy, heat, one round, then all its pellets. False: no shot.
func _shoot() -> bool:
	var ship := hardpoint.owner_ship
	if not _loaded():
		return false
	var power := def.shot_power * projectile.power_multiplier * _share
	if power > 0.0 and not ship.draw_power(power):
		return false
	hardpoint.apply_heat(def.shot_heat * projectile.heat_multiplier * _share)
	if hardpoint.is_overheated:
		return false
	_take_round()
	_launch(_share)
	_flash_beam_timer = _BALANCE.pulse_beam_duration
	play_muzzle_flash()
	_spread = minf(maxf(def.spread_max, def.spread), _spread + def.spread_per_shot)
	_event_bus.weapon_fired.emit(ship, weapon_id, get_muzzle_pos())
	return true


## `continuous` with a `fire_duration`: once started, the beam runs its full time, also after a release.
func _update_timed_beam(held: bool, able: bool, partial: float, delta: float) -> void:
	if _beam_left <= 0.0 and able and _loaded() and (partial > 0.0 or (held and _charged(delta))):
		_share = partial if partial > 0.0 else 1.0
		_beam_left = def.fire_duration
		_charge = 0.0
	if _beam_left <= 0.0:
		return
	var step := minf(delta, _beam_left)   # the damage does not depend on the tick
	_update_beam(able, step)   # sets _beam_left to 0 when it cannot fire
	_beam_left -= step
	if _beam_left <= 0.0001:
		_stop_beam()


## `continuous`: costs and damage are per second, one round per activation.
func _update_beam(firing: bool, delta: float) -> void:
	var ship := hardpoint.owner_ship
	firing = firing and (_beam_on or _loaded())
	if firing:
		firing = ship.draw_power(def.shot_power * projectile.power_multiplier * _share * delta)
	if not firing:
		_stop_beam()
		return
	hardpoint.apply_heat(def.shot_heat * projectile.heat_multiplier * _share * delta)
	_launch(_share * delta)
	if not _beam_on:
		_beam_on = true
		_take_round()
		_event_bus.weapon_fired.emit(ship, weapon_id, get_muzzle_pos())
		play_muzzle_flash()


func _stop_beam() -> void:
	_beam_left = 0.0
	if not _beam_on:
		return
	_beam_on = false
	_beam_end = Vector3.INF
	if _beam_renderer != null:
		_beam_renderer.stop()
	if _muzzle_flash != null:
		_muzzle_flash.stop()


func _launch(scale: float) -> void:
	var ship := hardpoint.owner_ship
	var owner_id := EntityRegistry.id_of(ship)
	var from := get_muzzle_pos()   # Y = muzzle height, for looks only (weapons spec §5)
	var aim := _off_by(_flat(hardpoint.get_aim_direction()).normalized(), _spread)
	for i in projectile.pellet_count:
		var velocity := DamageResolver.launch(_event_bus, projectile, from, _off_by(aim, projectile.pellet_spread),
				ship.linear_velocity, owner_id, 0, hardpoint.hardpoint_id, scale)
		if projectile.cable() != null:
			_event_bus.request_tether.emit(owner_id, hardpoint.hardpoint_id, projectile.id, from, velocity)


## `direction` turned by a random angle inside a cone of `degrees` (full angle).
static func _off_by(direction: Vector3, degrees: float) -> Vector3:
	return direction if degrees <= 0.0 else direction.rotated(Vector3.UP, deg_to_rad(randf_range(-0.5, 0.5) * degrees))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# ─── Supply (system-weapon_data.md §2.5) ─────────────────────────────────────

## A round is ready and the launcher is free.
func _loaded() -> bool:
	if tethered or is_reloading():
		return false
	return rounds > 0 if def.magazine_size > 0 else (not _from_hold() or _in_hold() > 0)


## Ammunition comes from the hold. An AI ship with a drawn loadout and no owner has no stock limit.
func _from_hold() -> bool:
	var ship := hardpoint.owner_ship
	return projectile.uses_ammo and (ship.owner_peer != 0 or ship.npc_loadout.is_empty())


func _in_hold() -> int:
	return int(hardpoint.owner_ship.cargo.get(projectile.id, 0))


func _take_round() -> void:
	if def.magazine_size > 0:
		rounds -= 1
	elif _from_hold():
		hardpoint.owner_ship.add_cargo(projectile.id, -1)


func _refill(delta: float) -> void:
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_end_reload()
	elif def.magazine_size > 0 and rounds < def.magazine_size:
		if def.refill_type == "recharge":
			_recharge += def.recharge_rate * delta
			if _recharge >= 1.0:
				_recharge -= 1.0
				_fill(1)
		elif rounds <= 0 and (not _from_hold() or _in_hold() > 0):
			_reload_left = def.reload_time


func _end_reload() -> void:
	_reload_left = 0.0
	if _next != null:
		_set_projectile(_next)
		_next = null
		_event_bus.projectile_loaded.emit(hardpoint.owner_ship, hardpoint.hardpoint_id, projectile.id)
	if def.magazine_size > 0:
		_fill(def.magazine_size - rounds)


func _fill(count: int) -> void:
	if _from_hold():
		count = mini(count, _in_hold())
		if count > 0:
			hardpoint.owner_ship.add_cargo(projectile.id, -count)
	rounds += maxi(count, 0)


## Starts the change to `id`, or a manual reload for the loaded one. The caller checked def.accepts(id).
func load_projectile(id: String) -> void:
	var wanted := _next if _next != null else projectile
	if id == wanted.id:
		if _next == null and def.refill_type == "reload" and rounds < def.magazine_size and not is_reloading():
			_reload_left = def.reload_time
		return
	_stop_beam()
	_burst_left = 0
	var ship := hardpoint.owner_ship
	if _from_hold() and rounds > 0:   # back to the hold, as many as fit
		var free := maxf(ship.cargo_volume - Cargo.volume(ship.cargo, ContentRegistry.goods), 0.0)
		ship.add_cargo(projectile.id, mini(rounds, int(free / projectile.volume)) if projectile.volume > 0.0 else rounds)
	rounds = 0
	_next = ContentRegistry.get_projectile(id)
	_reload_left = def.reload_time


## The launcher waits its reload time before it can fire again (TetherService: a release or a break).
func reload() -> void:
	_fire_cooldown = maxf(_fire_cooldown, def.reload_time)


## The weapon values changed: a module was switched in flight. The loaded projectile stays when it still fits.
func apply_def(weapon: WeaponDefinition) -> void:
	_stop_beam()
	_burst_left = 0
	def = weapon
	_spread = maxf(_spread, def.spread)
	if projectile != null and not def.accepts(projectile.id):
		_set_projectile(ContentRegistry.get_projectile(def.default_projectile))
	var extra := rounds - def.magazine_size
	if extra > 0:
		rounds = def.magazine_size
		if projectile != null and _from_hold() and not hardpoint.owner_ship.replica:
			hardpoint.owner_ship.add_cargo(projectile.id, extra)


## Saved with the ship (ShipTransfer).
func supply() -> Dictionary:
	return {} if projectile == null else {"projectile": projectile.id, "rounds": rounds}


func restore_supply(s: Dictionary) -> void:
	if projectile != null and s.get("projectile", "") == projectile.id:
		rounds = mini(int(s["rounds"]), def.magazine_size)


# ─── Looks ───────────────────────────────────────────────────────────────────

func _set_projectile(p: ProjectileDefinition) -> void:
	if p == null:
		return
	projectile = p
	_build_looks()


## Muzzle flash, beam and fire sound of the loaded projectile. Slots: EffectsUtils.resolve_slot.
func _build_looks() -> void:
	for old: Node in [_muzzle_flash, _beam_renderer, _sound, _glow]:
		if old != null:
			if old.has_method(&"stop"):
				old.call(&"stop")
			old.get_parent().remove_child(old)
			old.queue_free()
	_muzzle_flash = null
	_beam_renderer = null
	_sound = null
	_glow = null
	if projectile == null:
		return
	var model := get_parent()
	var slot := EffectsUtils.resolve_slot(projectile.muzzle_flash)
	_muzzle_flash = MuzzleFlashPlayer.new()
	_muzzle_flash.name = "MuzzleFlashPlayer"
	_muzzle_flash.effect_id = slot[0]
	_muzzle_flash.effect_params = slot[1]
	_muzzle_flash.sustained = slot[1].get("sustained", false)
	model.add_child(_muzzle_flash)
	if projectile.movement == "instant":
		slot = EffectsUtils.resolve_slot(projectile.beam)
		var look: Dictionary = slot[1]
		_beam_renderer = BeamRenderer.new()
		_beam_renderer.name = "BeamRenderer"
		_beam_renderer.effect_id = slot[0]
		# Color, width and flicker must be set before add_child() (BeamRenderer builds in _ready).
		if look.has("color"):
			_beam_renderer.set_color_override(look["color"])
		if look.has("width"):
			_beam_renderer.set_width_scale(float(look["width"]))
		if projectile.beam_width > 0.0:
			_beam_renderer.set_width_m(projectile.beam_width)
		if look.has("flicker_hz"):
			_beam_renderer.flicker_hz = float(look["flicker_hz"])
		if look.has("flicker_intensity"):
			_beam_renderer.flicker_intensity = float(look["flicker_intensity"])
		model.add_child(_beam_renderer)
		if look.has("linger"):
			_beam_renderer.set_visual_params(float(look["linger"]))
	if projectile.fire_sound != null:
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = projectile.fire_sound
		model.add_child(_sound)
	if projectile.charge_glow > 0.0 and def.charge_time > 0.0:
		_glow = _build_glow()
		(_muzzle_node if _muzzle_node != null else model).add_child(_glow)


func _build_glow() -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = projectile.charge_glow * 0.5
	ball.height = projectile.charge_glow
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = projectile.look_color
	ball.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = ball
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi


## The glow grows with the charge.
func _update_glow(delta: float) -> void:
	if _glow == null or (not _charging and not _glow.visible):
		return
	_glow_t = _glow_t + delta if _charging else 0.0
	_glow.visible = _charging
	_glow.scale = Vector3.ONE * clampf(_glow_t / def.charge_time, 0.01, 1.0)


func _update_beam_look(delta: float) -> void:
	if _beam_renderer == null or not (_beam_on or _flash_beam_timer > 0.0):
		return
	var from := get_muzzle_pos()
	var to := _beam_end if _beam_end != Vector3.INF else \
			from + _flat(hardpoint.get_aim_direction()).normalized() * projectile.range
	_beam_renderer.update(from, to)
	if _beam_on:
		return
	_flash_beam_timer -= delta
	if _flash_beam_timer <= 0.0:
		_beam_renderer.stop()
		_beam_end = Vector3.INF
		if hardpoint.owner_ship.replica and _muzzle_flash != null:
			_muzzle_flash.stop()   # a replica's sustained flash ends with its beam


func _on_hitscan_resolved(_origin: Vector3, end: Vector3, hit: bool, projectile_id: String, owner_id: int, hp_id: String,
		_scale: float) -> void:
	if projectile == null or hardpoint == null or hp_id != hardpoint.hardpoint_id or projectile_id != projectile.id \
			or owner_id != EntityRegistry.id_of(hardpoint.owner_ship):
		return
	_beam_end = end
	if hardpoint.owner_ship.replica:
		# Draw the server's shot (system-netcode.md §5.3): a pulse flashes per shot, a beam once when it
		# starts; its per-tick events keep the timer up.
		if def.fire_mode != "continuous" or _flash_beam_timer <= 0.0:
			play_muzzle_flash()
		_flash_beam_timer = _BALANCE.pulse_beam_duration
	if hit and _beam_renderer != null:
		_beam_renderer.trigger_hit_flash()


## Flash and sound of one shot; also for replica fire events (system-netcode.md §5.3).
func play_muzzle_flash() -> void:
	if _muzzle_flash != null:
		_muzzle_flash.play()
	if _sound != null:
		_sound.play()


func get_muzzle_pos() -> Vector3:
	if _muzzle_node != null:
		return _muzzle_node.global_position
	var model := get_parent() as Node3D
	if model == null:
		return Vector3.ZERO
	return model.global_position + (-model.global_transform.basis.z * 0.5)
