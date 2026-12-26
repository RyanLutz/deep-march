extends Node3D
class_name AncientGateOrb

## The ancient gate model (system-sites_ancient_gate.md §6.2): a mirror sphere that heats up, bursts and
## becomes a toroid with a portal in its hole. The picture turns toward the local ship and tilts toward the camera. Child of the gate's SiteBody.
## One clock `_t` drives the picture and the collision: it runs forward while the gate is open and back
## while it is closed. Picture: every peer, from the local player's woken set and ship. Server: also the
## collision shape (sphere before the swap, toroid after), the gate_opening check, and the clearing of
## the choice of a player who left `ancient_radius_m`. Open = woken (system-sites_ancient_gate.md §6.3).

const CHECK_SEC := 0.25
const GROUP := &"ancient_gate_orb"
const _ORB_SHADER := preload("res://gameplay/world/ancient_gate_orb.gdshader")
const _PORTAL_SHADER := preload("res://gameplay/world/ancient_gate_portal.gdshader")
const _PULSE_SHADER := preload("res://gameplay/world/ancient_gate_pulse.gdshader")

var _body: SiteBody
var _cfg: GatesConfig
var _outer: float = 1.0   # m, after the site scale
var _inner: float = 0.5
var _t: float = 0.0       # clock (s)
var _dir: float = 0.0     # +1 opening, -1 closing
var _yaw: float = 0.0     # picture: hole axis yaw, local to the body
var _col_yaw: float = 0.0 # server collision: hole axis yaw
var _facing: Node3D
var _sphere: MeshInstance3D
var _torus: MeshInstance3D
var _disc: MeshInstance3D
var _pulses: Array[MeshInstance3D] = []
var _mat: ShaderMaterial
var _portal_mat: ShaderMaterial
var _sky: SystemSky
var _swapped: bool = false
var _srv_open: bool = false
var _srv_ship: Node3D
var _since: float = 0.0
var _have_textures: bool = false


## `outer` and `inner` (m, after the site scale): the sphere radius and the toroid's hole radius.
func setup(body: SiteBody, outer: float, inner: float) -> void:
	_body = body
	_cfg = GateNetwork.config()
	_outer = outer
	_inner = inner
	add_to_group(GROUP)
	add_to_group(GameCamera.MIRROR_GROUP)
	AncientHum.add_to(body, false)
	_facing = Node3D.new()
	_facing.name = "Facing"
	add_child(_facing)
	_mat = ShaderMaterial.new()
	_mat.shader = _ORB_SHADER
	var sm := SphereMesh.new()
	sm.radius = outer
	sm.height = outer * 2.0
	sm.radial_segments = 96
	sm.rings = 48
	_sphere = _mesh(sm, _mat)
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 96
	tm.ring_segments = 48
	_torus = _mesh(tm, _mat)
	_torus.rotation.x = PI * 0.5   # hole axis +Z
	_portal_mat = ShaderMaterial.new()
	_portal_mat.shader = _PORTAL_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * inner * 2.0
	_disc = _mesh(quad, _portal_mat)
	for i in _cfg.pulse_count:
		var pm := ShaderMaterial.new()
		pm.shader = _PULSE_SHADER
		var ring := TorusMesh.new()
		ring.inner_radius = 0.985   # unit ring, scaled to its radius
		ring.outer_radius = 1.0
		ring.rings = 96
		ring.ring_segments = 8
		var mi := _mesh(ring, pm)
		mi.rotation.x = PI * 0.5
		_pulses.append(mi)
	_apply()


func _mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_facing.add_child(mi)
	return mi


# ── Clock ──────────────────────────────────────────────────────────────────────

func _t_swap() -> float:
	return _cfg.heat_sec + _cfg.burst_sec * 0.5


func _t_end() -> float:
	return _cfg.heat_sec + _cfg.burst_sec + _cfg.cool_sec


## Heat 0..1 at clock `t`: up, held through the burst, then down.
func _heat(t: float) -> float:
	var burst_end := _cfg.heat_sec + _cfg.burst_sec
	if t < _cfg.heat_sec:
		return t / maxf(_cfg.heat_sec, 0.01)
	if t < burst_end:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (t - burst_end) / maxf(_cfg.cool_sec, 0.01))


func _ramp(h: float) -> Color:
	var cols := _cfg.heat_colors
	if cols.size() < 2:
		return Color.WHITE
	var x := clampf(h, 0.0, 1.0) * float(cols.size() - 1)
	var i := mini(int(x), cols.size() - 2)
	return cols[i].lerp(cols[i + 1], x - float(i))


## Server: the hole is open (the toroid is formed); the fly-through may start.
func is_swapped() -> bool:
	return _t >= _t_swap()


## Server: is the gate of instance `inst` open? True when it has no orb.
static func hole_open(inst: Node) -> bool:
	for n in inst.get_tree().get_nodes_in_group(GROUP):
		if inst.is_ancestor_of(n):
			return (n as AncientGateOrb).is_swapped()
	return true


func _process(delta: float) -> void:
	var open := _local_open() or (not _body.is_replica() and _srv_open)
	if open:
		_dir = 1.0
		_t = minf(_t + delta, _t_end())
	elif _t > 0.0:
		_dir = -1.0
		_t = maxf(_t - delta * _cfg.collapse_rate, 0.0)
	else:
		_dir = 0.0
	_face(delta)
	_apply()
	if not _body.is_replica():
		var swapped := is_swapped()
		if swapped != _swapped:
			_swapped = swapped
			_body.set_gate_open(swapped)
		_since += delta
		if _since >= CHECK_SEC:
			_since = 0.0
			_server_check()


func _flat_dist(p: Vector3) -> float:
	var d := global_position - p
	return Vector2(d.x, d.z).length()


func _same_place(ship: Node3D) -> bool:
	return is_instance_valid(ship) and ship.get_parent() == _body.get_parent()


## System id of the gate's location (the key of the woken set).
func _system() -> StringName:
	var inst := _body.get_parent() as LocationInstance
	return inst.definition.system_id if inst != null and inst.definition != null else &""


## Picture: the gate is woken for the local player and the local ship is in this location.
func _local_open() -> bool:
	return PlayerState.woken_gates.has(_system()) and _same_place(PlayerState.active_ship)


## Server: a player who woke the gate and has a controlled ship (not escorts) here opens it; the nearest
## such ship sets the collision facing. A chosen code is cleared when its player leaves the radius.
func _server_check() -> void:
	var open := false
	var best := INF
	_srv_ship = null
	for rec: PlayerRecord in Session.records.values():
		var ship := rec.controlled_ship()
		if ship == null or ship.get_parent() != _body.get_parent():
			continue
		var d := _flat_dist(ship.global_position)
		if rec.woken_gates.has(_system()):
			open = true
			if d < best:
				best = d
				_srv_ship = ship
		if rec.gate_choice != "" and d > _cfg.ancient_radius_m:
			rec.gate_choice = ""
			Session.to_peer(rec.peer_id, PlayerState.client_set_gate_choice, [""], true, 8)
	_srv_open = open


# ── Facing ─────────────────────────────────────────────────────────────────────

## The picture faces the local ship (an effect: every player sees the toroid turned to their own ship and
## tilted up toward their camera). The server collision faces the nearest ship that opens the gate.
func _face(delta: float) -> void:
	var local := PlayerState.active_ship
	var view_ship: Node3D = local if _same_place(local) else _srv_ship
	if view_ship != null:
		_yaw = _turned(_yaw, view_ship, delta)
	_facing.rotation = Vector3(-deg_to_rad(_cfg.view_tilt_deg), _yaw, 0.0)
	if not _body.is_replica():
		var col_ship: Node3D = _srv_ship if is_instance_valid(_srv_ship) else view_ship
		if col_ship != null:
			_col_yaw = _turned(_col_yaw, col_ship, delta)
			_body.set_gate_facing(_col_yaw)


## `yaw` turned toward `ship`: snapped while the sphere shows no direction, then at most face_turn_dps,
## and held while the ship is inside face_lock_m.
func _turned(yaw: float, ship: Node3D, delta: float) -> float:
	var d := ship.global_position - global_position
	d.y = 0.0
	var dist := d.length()
	if dist < 1.0:
		return yaw
	var target := atan2(d.x, d.z) - _body.global_rotation.y
	if _t < _t_swap() - 1.0:
		return target
	if dist > _cfg.face_lock_m:
		var step := deg_to_rad(_cfg.face_turn_dps) * delta
		return yaw + clampf(wrapf(target - yaw, -PI * 0.5, PI * 0.5), -step, step)   # the toroid repeats every 180°
	return yaw


# ── Picture ────────────────────────────────────────────────────────────────────

func _apply() -> void:
	var swapped := _t >= _t_swap()
	_sphere.visible = not swapped
	_torus.visible = swapped
	var h := _heat(_t)
	_mat.set_shader_parameter("heat_color", _ramp(h))
	_mat.set_shader_parameter("heat_energy", h * h * _cfg.heat_emission_max)
	_mat.set_shader_parameter("mirror", 1.0 - clampf(h * 1.6, 0.0, 1.0))
	_bind_textures()
	_pulse_rings()
	_portal(swapped, h)


## The mirror samples the camera's background textures (system sky, galaxy).
func _bind_textures() -> void:
	if _have_textures:
		return
	var cam := get_tree().get_first_node_in_group(&"game_camera") as GameCamera if is_inside_tree() else null   # not in this instance's viewport
	if cam == null:
		return
	var tex := cam.backdrop_textures()
	_mat.set_shader_parameter("system_sky", tex[0])
	_mat.set_shader_parameter("galaxy", tex[1])
	_have_textures = true


func _pulse_rings() -> void:
	var spacing := _cfg.burst_sec / maxf(float(_cfg.pulse_count), 1.0)
	for i in _pulses.size():
		var age := _t - (_cfg.heat_sec + float(i) * spacing)
		var on := _dir >= 0.0 and age > 0.0 and age < _cfg.pulse_life_sec
		_pulses[i].visible = on
		if on:
			var k := age / _cfg.pulse_life_sec
			_pulses[i].scale = Vector3.ONE * lerpf(_outer, _cfg.pulse_radius_m, 1.0 - pow(1.0 - k, 2.0))
			(_pulses[i].material_override as ShaderMaterial).set_shader_parameter("strength", 6.0 * (1.0 - k))


## The portal: a second sky for the destination, built when the burst starts, freed when closed.
func _portal(swapped: bool, h: float) -> void:
	if _t >= _cfg.heat_sec and _sky == null and DisplayServer.get_name() != "headless":
		var code := PlayerState.gate_choice
		var sys := GateNetwork.system_of_code(code, StarField.get_galaxy_seed()) if code != "" else &""
		var def := LocationDirectory.get_definition(GateNetwork.gate_location(sys)) if sys != &"" else null
		if def != null:
			_sky = SystemSky.new()
			_sky.name = "PortalSky"
			_sky.portal = true
			add_child(_sky)
			_sky.show_location(def)
			_portal_mat.set_shader_parameter("portal_sky", _sky.get_texture())
	elif _t <= 0.0 and _sky != null:
		_sky.queue_free()
		_sky = null
	var fade := clampf((_t - _t_swap()) / maxf(_cfg.portal_fade_sec, 0.01), 0.0, 1.0) if _sky != null else 0.0
	_disc.visible = swapped and fade > 0.0
	_portal_mat.set_shader_parameter("fade", fade)
	_portal_mat.set_shader_parameter("edge_color", _ramp(h))
