extends Node3D
class_name AncientGateRings

## The ancient gate model: 3 rings that tumble while the gate is closed and settle into one flyable
## ring while it is open (system-sites_ancient_gate.md §6.2). Child of the gate's SiteBody.
## Picture (every peer): follows the local player's choice and ship. Server: also decides the
## collision shape (any player with a chosen code inside ancient_radius_m opens it) and clears the
## choice of a player who left that radius.

const CHECK_SEC := 0.25

var _rings: Array[Node3D] = []
var _axes: Array[Vector3] = []
var _dps: Array[float] = []
var _quat: Array[Quaternion] = []
var _t: float = 0.0   # 0 = tumbling pose, 1 = aligned
var _body: SiteBody
var _cfg: GatesConfig
var _server_open: bool = false
var _since: float = 0.0


## `model`: the ring scene (glb) path; `seed_key`: the site key (same tumble on every peer).
func setup(body: SiteBody, model: String, seed_key: String) -> void:
	_body = body
	_cfg = GateNetwork.config()
	var packed: PackedScene = load(model) if ResourceLoader.exists(model) else null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_key + "/rings")
	for i in 3:
		var ring: Node3D = packed.instantiate() if packed != null else MeshInstance3D.new()
		add_child(ring)
		_rings.append(ring)
		_axes.append(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized())
		_dps.append(rng.randf_range(_cfg.tumble_dps_min, _cfg.tumble_dps_max))
		_quat.append(Quaternion(Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 1), rng.randf_range(-1, 1)).normalized(),
				rng.randf_range(0.0, TAU)))
	_apply()


func _process(delta: float) -> void:
	var open := _local_open()
	if open:
		var k := 1.0 - exp(-3.0 * delta / maxf(_cfg.align_sec, 0.01))
		_t = lerpf(_t, 1.0, k)
		for i in 3:
			_quat[i] = _quat[i].slerp(Quaternion.IDENTITY, k)
	else:
		_t = lerpf(_t, 0.0, 1.0 - exp(-3.0 * delta / maxf(_cfg.align_sec, 0.01)))
		for i in 3:
			_quat[i] = (Quaternion(_axes[i], deg_to_rad(_dps[i]) * delta) * _quat[i]).normalized()
	_apply()
	if _body != null and not _body.is_replica():
		_since += delta
		if _since >= CHECK_SEC:
			_since = 0.0
			_server_check()


func _apply() -> void:
	for i in 3:
		_rings[i].quaternion = _quat[i]
		_rings[i].position = Vector3(0.0, 0.0, float(i - 1) * _cfg.ring_spacing_m * _t)


func _flat_dist(p: Vector3) -> float:
	var d := global_position - p
	return Vector2(d.x, d.z).length()


## Picture: the local player has a chosen code and is inside the radius.
func _local_open() -> bool:
	var ship := PlayerState.active_ship
	return PlayerState.gate_choice != "" and is_instance_valid(ship) \
			and _flat_dist(ship.global_position) <= _cfg.ancient_radius_m


## Server: collision follows every player's controlled ship (not escorts); a chosen code is cleared
## when its player leaves the radius.
func _server_check() -> void:
	var open := false
	for rec: PlayerRecord in Session.records.values():
		var ship := rec.controlled_ship()
		if rec.gate_choice == "" or ship == null or ship.get_parent() != _body.get_parent():
			continue
		if _flat_dist(ship.global_position) <= _cfg.ancient_radius_m:
			open = true
		else:
			rec.gate_choice = ""
			Session.to_peer(rec.peer_id, PlayerState.client_set_gate_choice, [""], true, 8)
	if open != _server_open:
		_server_open = open
		_body.set_gate_open(open)
