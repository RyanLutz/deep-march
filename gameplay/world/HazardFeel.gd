extends Node
class_name HazardFeel

## Client system (system-sites_hazard.md): what the player sees and hears of a hazard zone. Reads the
## mirrored zones (`GameEventBus.hazard_zone_changed`), the camera and the shown ship. Radiation: the
## camera environment copy blends toward the zone look, the dust layer changes (signal
## `hazard_dust_changed`), a Geiger counter clicks. Nothing is drawn for the zone itself.
## Gas cloud: a FogVolume per zone (noise x envelope, same field as the server drag), volumetric fog on
## in the camera environment copy only inside the zone or its warning band, teal ambient, dust drift, wind.
## The dedicated server draws and plays nothing: this node removes itself on a headless run.

## The scene's base environment. The camera carries a copy only while a zone acts on the view.
@export var base_environment: Environment
const _GEIGER := "res://assets/audio/hazard/geiger_click.wav"
const _WIND := "res://assets/audio/hazard/gas_wind_loop.wav"
const _MINE_CLICK := "res://assets/audio/hazard/mine_click.wav"
const _CLICK_POOL := 6
const _FOG_SHADER := preload("res://gameplay/world/gas_fog.gdshader")
const _NOISE_TEXELS := 512

## key -> {field: ZoneField, kind: String, look: Dictionary}
var _zones: Dictionary = {}
var _blend: float = 0.0
var _look: Dictionary = {}
var _env: Environment
var _cam: Camera3D
var _grad: Gradient
var _grad_k: float = -1.0
var _dust_on: bool = false
var _fogs: Dictionary = {}   # key -> FogVolume
var _fog_on: bool = false
var _wind: AudioStreamPlayer
var _clicks: Array[AudioStreamPlayer3D] = []
var _click_rand: AudioStreamRandomizer
var _geiger: AudioStreamPlayer
var _randomizer: AudioStreamRandomizer
## Last values, for the windowed check.
var last_rate: float = 0.0
var last_intensity: float = 0.0
var last_wind_db: float = -80.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	GameEventBus.hazard_zone_changed.connect(_on_zone)
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _zones.clear())
	if ResourceLoader.exists(_GEIGER):
		_randomizer = AudioStreamRandomizer.new()
		_randomizer.add_stream(0, load(_GEIGER))
		_geiger = AudioStreamPlayer.new()
		_geiger.name = "Geiger"
		_geiger.stream = _randomizer
		_geiger.max_polyphony = 4
		add_child(_geiger)
	if ResourceLoader.exists(_MINE_CLICK):
		_click_rand = AudioStreamRandomizer.new()
		_click_rand.add_stream(0, load(_MINE_CLICK))
		for i in _CLICK_POOL:
			var pl := AudioStreamPlayer3D.new()
			pl.name = "MineClick%d" % i
			pl.stream = _click_rand
			pl.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # the camera is high above: the range is the mine's `click_range_m`
			add_child(pl)
			_clicks.append(pl)
		GameEventBus.mine_clicked.connect(_on_mine_clicked)
	if ResourceLoader.exists(_WIND):
		var w := (load(_WIND) as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)   # frames; the import compresses the data, so its size is no measure
		_wind = AudioStreamPlayer.new()
		_wind.name = "GasWind"   # no bus layout exists yet: the Master bus
		_wind.stream = w
		add_child(_wind)


func _on_zone(zone: Dictionary, active: bool) -> void:
	var key := String(zone.get("key", ""))
	if _fogs.has(key):
		(_fogs[key] as Node).queue_free()
		_fogs.erase(key)
	if active:
		_zones[key] = {"field": ZoneField.from_dict(zone), "kind": String(zone.get("kind", "")), "look": zone.get("look", {})}
		if zone.get("kind") == "drag":
			_make_fog(key, zone)
	else:
		_zones.erase(key)


## One FogVolume in the shown instance's world, with the zone's noise as a texture of the same settings.
func _make_fog(key: String, zone: Dictionary) -> void:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_meta(LocationEventBus.META):
		return
	var inst := (scene.get_meta(LocationEventBus.META) as Node).get_parent()
	var f := ZoneField.from_dict(zone)
	var look: Dictionary = zone.get("look", {})
	var nz: Dictionary = zone.get("noise", {})
	var texel := 2.0 * f.radius_m / float(_NOISE_TEXELS)   # metres per texel
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = int(nz.get("seed", 0))
	n.frequency = float(nz.get("frequency", 0.001)) * texel
	n.fractal_octaves = int(nz.get("octaves", 3))
	n.offset = Vector3(f.center.x - f.radius_m, f.center.z - f.radius_m, 0.0) / texel
	var tex := NoiseTexture2D.new()
	tex.width = _NOISE_TEXELS
	tex.height = _NOISE_TEXELS
	tex.normalize = false   # raw noise x 0.5 + 0.5, as the server maps it
	tex.noise = n
	var fo := PackedByteArray()
	fo.resize(f.falloff.size() * 4)
	for i in f.falloff.size():
		fo.encode_float(i * 4, f.falloff[i])
	var mat := ShaderMaterial.new()
	mat.shader = _FOG_SHADER
	mat.set_shader_parameter("noise_tex", tex)
	mat.set_shader_parameter("falloff_tex", ImageTexture.create_from_image(Image.create_from_data(f.falloff.size(), 1, false, Image.FORMAT_RF, fo)))
	mat.set_shader_parameter("center", f.center)
	mat.set_shader_parameter("radius", f.radius_m)
	mat.set_shader_parameter("contrast", f.contrast)
	mat.set_shader_parameter("density_scale", float(look.get("fog_density", 0.002)))
	mat.set_shader_parameter("fog_color", look.get("fog_color", Color.WHITE))
	var fog := FogVolume.new()
	fog.name = "GasFog"
	fog.size = Vector3(2.0 * f.radius_m, float(look.get("fog_height_m", 400.0)), 2.0 * f.radius_m)
	fog.material = mat
	inst.add_child(fog)
	fog.global_position = Vector3(f.center.x, 0.0, f.center.z)
	_fogs[key] = fog


func _process(delta: float) -> void:
	PerformanceMonitor.begin("HazardFeel.update")
	var cam := get_viewport().get_camera_3d()
	var ship := PlayerState.get_active_ship()
	if cam != null:
		_view(cam, delta)
	var at := ship.global_position if ship != null else (_ground_point(cam) if cam != null else Vector3.ZERO)
	if _geiger != null:
		_geiger_tick(at, delta)
	if _wind != null:
		_wind_tick(at, ship.linear_velocity.length() if ship != null else 0.0)
	PerformanceMonitor.end("HazardFeel.update")


## Where the camera looks on the play plane (Y = 0).
static func _ground_point(cam: Camera3D) -> Vector3:
	var p := cam.global_position
	var dir := -cam.global_basis.z
	if dir.y < -0.01 and p.y > 0.0:
		return p + dir * (-p.y / dir.y)
	return Vector3(p.x, 0.0, p.z)


## Intensity (radiation) or density (gas) at the camera, max over the zones, smoothed; env copy, fog and
## dust follow it.
func _view(cam: Camera3D, delta: float) -> void:
	var p := _ground_point(cam)
	var target := 0.0
	var near_gas := false
	var gas_look: Dictionary = {}
	for z: Dictionary in _zones.values():
		var f: ZoneField = z.field
		var i := f.intensity(p) if z.kind == "radiation" else f.density(p)
		if i > target:
			target = i
			_look = z.look
		if z.kind == "drag" and f.distance(p) < f.radius_m * f.warn_factor:
			near_gas = true
			gas_look = z.look
			if _look.is_empty():
				_look = z.look
	if target <= 0.0 and _blend <= 0.002 and not near_gas:
		if _blend > 0.0 or _dust_on or _fog_on:
			_blend = 0.0
			_release(cam)
		return
	_blend += (target - _blend) * (1.0 - exp(-delta / maxf(float(_look.get("smooth_sec", 0.5)), 0.01)))
	last_intensity = _blend
	_apply_env(cam, _look, _blend)
	# The fog is coarse and then gone from high up (measured, spec fallback criteria): off above `fog_max_height`.
	near_gas = near_gas and cam.global_position.y <= float(gas_look.get("fog_max_height", INF))
	_fog_on = near_gas
	_env.volumetric_fog_enabled = near_gas
	if near_gas:
		_env.volumetric_fog_density = 0.0   # only the FogVolumes add fog
		_env.volumetric_fog_albedo = gas_look.get("fog_color", Color.WHITE)
		_env.volumetric_fog_length = maxf(float(gas_look.get("fog_length", 1000.0)),
				cam.global_position.y * float(gas_look.get("fog_length_per_height", 1.0)))
	_apply_dust(_look, _blend)


func _release(cam: Camera3D) -> void:
	if cam.environment == _env:
		cam.environment = null
	_dust_on = false
	_fog_on = false
	if _env != null:
		_env.volumetric_fog_enabled = false
	GameEventBus.hazard_dust_changed.emit(0.0, {})


func _apply_env(cam: Camera3D, look: Dictionary, b: float) -> void:
	if base_environment == null:
		return
	if _env == null:
		_env = base_environment.duplicate()
		_grad = Gradient.new()
		var tex := GradientTexture1D.new()
		tex.gradient = _grad
		tex.width = 32
		_env.adjustment_color_correction = tex
	if cam.environment != _env:
		cam.environment = _env
	_env.ambient_light_color = base_environment.ambient_light_color.lerp(look.get("ambient_color", Color.WHITE), b)
	_env.glow_enabled = true
	_env.glow_intensity = base_environment.glow_intensity + float(look.get("glow_boost", 0.0)) * b
	_env.glow_bloom = base_environment.glow_bloom + float(look.get("bloom_boost", 0.0)) * b
	_env.adjustment_enabled = true
	if absf(b - _grad_k) > 0.01:   # the tint texture is rebuilt only on a visible change
		_grad_k = b
		_grad.colors = PackedColorArray([Color.BLACK, Color.WHITE.lerp(look.get("tint", Color.WHITE), b)])


func _apply_dust(look: Dictionary, b: float) -> void:
	var s: Dictionary = look.get("dust_start", {})
	var e: Dictionary = look.get("dust_end", {})
	var v := {}
	for k: String in e:
		if k != "drift_speed":
			v[k] = lerp(s.get(k, e[k]), e[k], b)
	var ang := deg_to_rad(float(look.get("drift_deg", 0.0)))
	v["drift"] = Vector3(cos(ang), 0.0, sin(ang)) * lerpf(float(s.get("drift_speed", 0.0)), float(e.get("drift_speed", 0.0)), b)
	v["twinkle_speed"] = float(look.get("twinkle_speed", 1.0))
	_dust_on = true
	GameEventBus.hazard_dust_changed.emit(clampf(b / maxf(float(look.get("dust_fade_in", 0.1)), 0.001), 0.0, 1.0), v)


## Geiger counter: Poisson clicks, rate by intensity at the ship; the warning band clicks slowly.
func _geiger_tick(p: Vector3, delta: float) -> void:
	var rate := 0.0
	var look: Dictionary = {}
	for z: Dictionary in _zones.values():
		if z.kind != "radiation":
			continue
		var f: ZoneField = z.field
		var i := f.intensity(p)
		var l: Dictionary = z.look
		var r := 0.0
		if i > 0.0:
			r = lerpf(float(l.get("rate_min", 0.0)), float(l.get("rate_max", 0.0)), i)
		elif f.in_warning(p):
			r = float(l.get("rate_min", 0.0))
		if r > rate:
			rate = r
			look = l
	last_rate = rate
	if rate > 0.0 and randf() < 1.0 - exp(-rate * delta):
		_randomizer.random_pitch = 1.0 + float(look.get("click_pitch_var", 0.0))
		_randomizer.random_volume_offset_db = float(look.get("click_volume_var_db", 0.0))
		_geiger.play()


## Wind: loud in thick gas, quiet in thin; pitch follows the ship speed.
func _wind_tick(p: Vector3, speed: float) -> void:
	var dens := -1.0
	var look: Dictionary = {}
	for z: Dictionary in _zones.values():
		if z.kind != "drag":
			continue
		var f: ZoneField = z.field
		if f.distance(p) < f.radius_m and f.density(p) > dens:
			dens = f.density(p)
			look = z.look
	if dens < 0.0:
		last_wind_db = -80.0
		if _wind.playing:
			_wind.stop()
		return
	last_wind_db = lerpf(float(look.get("wind_volume_min", -40.0)), float(look.get("wind_volume_max", -6.0)), dens)
	_wind.volume_db = last_wind_db
	_wind.pitch_scale = lerpf(float(look.get("wind_pitch_min", 1.0)), float(look.get("wind_pitch_max", 1.0)),
			clampf(speed / maxf(float(look.get("wind_speed_ref", 100.0)), 1.0), 0.0, 1.0))
	if not _wind.playing:
		_wind.play()


## One click from the pool (a free player; none free = the click is dropped).
func _on_mine_clicked(pos: Vector3, params: Dictionary) -> void:
	for pl in _clicks:
		if not pl.playing:
			_click_rand.random_pitch = 1.0 + float(params.get("pitch_var", 0.0))
			_click_rand.random_volume_offset_db = float(params.get("volume_var_db", 0.0))
			pl.volume_db = float(params.get("volume_db", 0.0))
			pl.global_position = pos
			pl.play()
			return
