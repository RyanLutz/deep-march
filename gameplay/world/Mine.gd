extends SiteBody
class_name Mine

## A mine (system-sites_hazard.md): a still SiteBody with `look.mine` {trigger_radius_m, blast_radius_m,
## damage, visible_range_m, effect, blink, click_range_m, click, ring_color, ...}. It explodes when a
## ship comes within the trigger radius, or when anything damages it (a shot). The blast goes through
## the DamageResolver (bus `hazard_damage`). Server only: a replica (net_id != 0) is a picture.
## Built by LocationSpawner.spawn_asteroid.
## Look: a dark body with spikes and one red spot that flashes (shared meshes and materials, per-mine
## shader instance values). After a scan the spot shows at any range and a trigger ring is drawn.
## A flash within `click_range_m` of the shown ship makes a click (`GameEventBus.mine_clicked`).

const _SPOT_SHADER := preload("res://gameplay/world/mine_spot.gdshader")
const _RING_SHADER := preload("res://gameplay/world/mine_ring.gdshader")
const _TICK_SEC := 0.2   # blink level, visibility and ring are refreshed this often, not per frame

static var _body_mesh: ArrayMesh
static var _body_mat: StandardMaterial3D
static var _spot_mesh: SphereMesh
static var _spot_mat: ShaderMaterial
static var _rings: Dictionary = {}   # "radius|colour" -> [mesh, material]

var _detonated: bool = false
## Own blink: phase (0..1) and the period with its jitter, set at build.
var blink_phase: float = 0.0
var blink_period: float = 4.0
var _spot: MeshInstance3D
var _ring: MeshInstance3D
var _flash: Timer


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _replica or _detonated:
		return
	var r2 := pow(float(_cfg().get("trigger_radius_m", 0.0)), 2.0)
	for s: Node3D in EntityRegistry.of(self).query(&"ship"):   # ponytail: every tick, all ships; add a check interval if mines x ships grows
		if is_instance_valid(s) and not s.is_queued_for_deletion() \
				and _flat(s.global_position - global_position) <= r2:
			detonate()
			return


## Any damage sets the mine off (a shot, a blast next to it).
func apply_damage(_amount: float, _attacker_id: int = -1) -> void:
	if not _replica:
		detonate()


func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	blast(_cfg(), &"mine")
	queue_free()


func setup_mesh(scale_factor: float) -> void:
	super.setup_mesh(scale_factor)
	if _mesh == null:
		return
	var radius := (_mesh.mesh as SphereMesh).radius
	_mesh.mesh = _body()
	_mesh.material_override = _body_mat
	_mesh.scale = Vector3.ONE * radius
	var c := _cfg()
	var range_m := float(c.get("visible_range_m", 0.0))
	if range_m > 0.0:   # hidden from the eye at long range; after a scan only the spot shows (_tick)
		_mesh.visibility_range_end = range_m
	var b: Dictionary = c.get("blink", {})
	blink_phase = randf()
	blink_period = float(b.get("period_sec", 4.0)) * (1.0 + float(b.get("jitter", 0.0)) * randf_range(-1.0, 1.0))
	_spot = MeshInstance3D.new()
	_spot.name = "Spot"
	_spot.mesh = _spot_shared()
	_spot.material_override = _spot_mat
	_spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sr := radius * float(c.get("spot_scale", 0.25))
	_spot.scale = Vector3.ONE * sr
	_spot.position = Vector3(0.0, radius, 0.0)
	_spot.set_instance_shader_parameter(&"spot_color", look.get("tint", Color(0.6, 0.2, 0.15)))
	_spot.set_instance_shader_parameter(&"blink_phase", blink_phase)
	_spot.set_instance_shader_parameter(&"blink_flash", float(b.get("flash_sec", 0.1)))
	add_child(_spot)
	var tr := float(c.get("trigger_radius_m", 0.0))
	if tr > 0.0:
		var ring := _ring_shared(tr, c.get("ring_color", Color(0.8, 0.25, 0.2, 0.25)), float(c.get("ring_width_m", 1.0)))
		_ring = MeshInstance3D.new()
		_ring.name = "TriggerRing"
		_ring.mesh = ring[0]
		_ring.material_override = ring[1]
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.scale = Vector3(1.0, 0.05, 1.0)   # flat on the play plane
		_ring.visible = false   # until the scan
		add_child(_ring)
	_tick()
	if DisplayServer.get_name() != "headless":   # the dedicated server draws and plays nothing
		var t := Timer.new()
		t.name = "BlinkTick"
		t.wait_time = _TICK_SEC
		t.autostart = true
		t.timeout.connect(_tick)
		add_child(t)
		_flash = Timer.new()
		_flash.name = "FlashTimer"
		_flash.one_shot = true
		_flash.timeout.connect(_on_flash_timer)
		add_child(_flash)
		_schedule_flash()


## Brightness of the spot at flat distance `d` from the shown ship: `brightness_far` at `visible_range_m`
## (and beyond), `brightness_near` at `near_m` (and closer). Pure.
static func blink_level(c: Dictionary, d: float) -> float:
	var b: Dictionary = c.get("blink", {})
	return lerpf(float(b.get("brightness_far", 0.5)), float(b.get("brightness_near", 3.0)), _near_k(c, d))


## Blink period at distance `d` before the per-mine jitter: `period_sec` far, `near_period_sec` near. Pure.
static func period_at(c: Dictionary, d: float) -> float:
	var b: Dictionary = c.get("blink", {})
	return lerpf(float(b.get("period_sec", 4.0)), float(b.get("near_period_sec", 1.0)), _near_k(c, d))


static func _near_k(c: Dictionary, d: float) -> float:
	var b: Dictionary = c.get("blink", {})
	var far := float(c.get("visible_range_m", 600.0))
	var near := float(b.get("near_m", 100.0))
	return clampf((far - d) / maxf(far - near, 0.001), 0.0, 1.0)


## Refreshes the instance values, the spot range and the ring (every _TICK_SEC).
func _tick() -> void:
	var c := _cfg()
	var ship := PlayerState.get_active_ship()
	var d := sqrt(_flat(ship.global_position - global_position)) if ship != null else INF
	var b: Dictionary = c.get("blink", {})
	var jitter := blink_period / maxf(float(b.get("period_sec", 4.0)), 0.001)
	_spot.set_instance_shader_parameter(&"blink_level", blink_level(c, d))
	_spot.set_instance_shader_parameter(&"blink_period", period_at(c, d) * jitter)
	var known := PlayerState.knows_site(String(look.get("site_key", "")))
	_spot.visibility_range_end = 0.0 if known else float(c.get("visible_range_m", 0.0))
	if _ring != null:
		_ring.visible = known


## The next flash starts when the shader's cycle wraps; the click is timed to it.
func _schedule_flash() -> void:
	var cycle := Time.get_ticks_msec() / 1000.0 / blink_period + blink_phase
	_flash.start(maxf((1.0 - fposmod(cycle, 1.0)) * blink_period, 0.05))


func _on_flash_timer() -> void:
	var ship := PlayerState.get_active_ship()
	if ship != null:
		flash_event(ship.global_position)
	_schedule_flash()


## A flash seen from `ship_pos`: a click within `click_range_m`, none farther. True if it clicked.
func flash_event(ship_pos: Vector3) -> bool:
	var c := _cfg()
	if _flat(ship_pos - global_position) > pow(float(c.get("click_range_m", 0.0)), 2.0):
		return false
	GameEventBus.mine_clicked.emit(global_position, c.get("click", {}))
	return true


func _cfg() -> Dictionary:
	return look.get("mine", {})


## Dark sphere with six short spikes, from primitives; one mesh for every mine.
static func _body() -> ArrayMesh:
	if _body_mesh != null:
		return _body_mesh
	var st := SurfaceTool.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	st.append_from(sphere, 0, Transform3D())
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = 0.16
	spike.height = 0.5
	spike.radial_segments = 6
	spike.rings = 1
	for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		var up := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var basis := Basis.looking_at(axis, up) * Basis(Vector3.RIGHT, -PI * 0.5)   # cylinder axis Y -> outward
		st.append_from(spike, 0, Transform3D(basis, axis * 1.2))
	_body_mesh = st.commit()
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.1, 0.1, 0.11)
	_body_mat.metallic = 0.6
	_body_mat.roughness = 0.5
	return _body_mesh


static func _spot_shared() -> SphereMesh:
	if _spot_mesh == null:
		_spot_mesh = SphereMesh.new()
		_spot_mesh.radius = 1.0
		_spot_mesh.height = 2.0
		_spot_mesh.radial_segments = 8
		_spot_mesh.rings = 4
		_spot_mat = ShaderMaterial.new()
		_spot_mat.shader = _SPOT_SHADER
	return _spot_mesh


## Flat thin ring at `radius` on the play plane (a torus squashed in Y), shared per radius and colour.
static func _ring_shared(radius: float, color: Color, width: float) -> Array:
	var key := "%s|%s|%s" % [radius, color, width]
	if not _rings.has(key):
		var m := TorusMesh.new()
		m.inner_radius = radius - width
		m.outer_radius = radius + width
		m.rings = 64
		m.ring_segments = 4
		var mat := ShaderMaterial.new()
		mat.shader = _RING_SHADER
		mat.set_shader_parameter("ring_color", color)
		_rings[key] = [m, mat]
	return _rings[key]
