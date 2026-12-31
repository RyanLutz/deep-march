extends Node3D

## Preview of the effects lab (system-effects_lab.md §4): plays one composite with the compositor of the game, or fires a real
## shot that carries it, seen from above. The view is a texture; show_in() puts it on a control.

const SPACE_ENVIRONMENT := "res://data/space_environment.tres"   # of Main.tscn: the same glow as the game
const SHOT := "effects_lab_shot"   # its projectile: only in the registry, without a file
const SHOT_SLOTS: Array[String] = ["body", "trail", "beam"]
const FAR_M := 20000.0
const RING_DASHES := 32

## A play started.
signal played

var cfg: EffectsLabConfig
var composite := ""
var loop := false
## Fire a shot that carries the composite, instead of a still play.
var moving := false
## Plays since this composite opened; a repeat of a held roll does not count.
var roll_nr := 0

var _view: SubViewport
var _camera: Camera3D
var _grid: MeshInstance3D
var _ring: MeshInstance3D   # where the selected layer can land
var _ring_drawn: Array = []
var _rect: TextureRect
var _bus: LocationEventBus
var _handle: Variant = null
var _beam: BeamRenderer
var _beam_left := 0.0
var _wait := 0.0
var _height := 50.0


func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = load(SPACE_ENVIRONMENT)
	add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	add_child(light)
	_view = SubViewport.new()   # the world of the root: the effect nodes are there
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_camera = Camera3D.new()
	_camera.far = FAR_M
	_camera.current = true
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_view.add_child(_camera)
	_bus = LocationInstance.install_services(self, EntityRegistry.of(self), 0.0)
	_grid = MeshInstance3D.new()
	_grid.visible = false
	add_child(_grid)
	_draw_grid()
	_ring = MeshInstance3D.new()
	add_child(_ring)


## Show the view on `rect`, at the pixels of the screen.
func show_in(rect: TextureRect) -> void:
	_rect = rect
	rect.texture = _view.get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.resized.connect(_fit_pixels)
	rect.gui_input.connect(func(event: InputEvent) -> void:
		var b := event as InputEventMouseButton
		if b != null and b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_look_from(_height * (cfg.zoom_step if b.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1.0 / cfg.zoom_step))
			rect.accept_event())
	_fit_pixels.call_deferred()


func _fit_pixels() -> void:
	if is_instance_valid(_rect):
		_view.size = Vector2i((_rect.size * UITokens.UI_SCALE).max(Vector2.ONE))


## Show another composite. It moves when a still play shows nothing of it, or not enough.
func open(id: String) -> void:
	stop()
	hold(false)
	roll_nr = 0
	show_range(null)
	composite = id
	moving = wants_shot(ContentRegistry.get_composite(id))
	fit()


static func wants_shot(effect: EffectResource) -> bool:
	return effect != null and (_carrier(effect.effect_id)[0] != null
			or effect.layers.any(func(l: CompositeLayerResource) -> bool: return not l.atom.has_node() or l.atom.atom_id in ["beam", "trail"]))


## [first projectile with this composite in a slot that a shot carries, the slot], or [null, ""].
static func _carrier(id: String) -> Array:
	var ids: Array = ContentRegistry.projectiles.keys()
	ids.sort()
	for p: String in ids:
		if p == SHOT:
			continue
		for field in SHOT_SLOTS:
			var slot: EffectSlot = ContentRegistry.get_projectile(p).get(field)
			if slot != null and slot.id == id and id != "":
				return [ContentRegistry.get_projectile(p), field]
	return [null, ""]


## Width and height (m) of the view.
func _view_m() -> Vector2:
	return Vector2(_height * _view.size.x / maxf(_view.size.y, 1.0), _height)


func fit() -> void:
	var effect := ContentRegistry.get_composite(composite)
	if effect == null:
		return
	if moving:
		var p := shot()
		_look_from(p.range * cfg.view_margin if p.movement == "arc" else cfg.shot_view_m)
	else:
		_look_from(_size_m(effect) * cfg.view_margin)


func _look_from(height: float) -> void:
	_height = clampf(height, cfg.view_min_m, cfg.view_max_m)
	_camera.position = Vector3.UP * _height * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))


## About how wide the composite gets (m).
static func _size_m(effect: EffectResource) -> float:
	var out := 0.0
	for layer in effect.layers:
		if not layer.atom.has_node() or layer.atom is LightAtomResource:
			continue
		var v := EffectsService.layer_values(layer)
		var wide := maxf(v[&"start_size"], v[&"end_size"]) * float(v[&"scale"])
		if layer.atom is ParticleAtomResource:
			wide += float(v[&"speed_min"]) * float(v[&"lifetime"]) * float(v[&"scale"])   # the fast ones fade far out
		out = maxf(out, wide + 2.0 * (layer.offset.length() + absf(layer.offset_random)))
	return out


func set_grid(on: bool) -> void:
	_grid.visible = on


func has_grid() -> bool:
	return _grid.visible


func _draw_grid() -> void:
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, _line_material(UITokens.BORDER))
	var end := cfg.view_max_m * 0.5
	var steps := int(end / cfg.grid_step_m)
	for i in range(-steps, steps + 1):
		var at := i * cfg.grid_step_m
		for point: Vector3 in [Vector3(at, 0, -end), Vector3(at, 0, end), Vector3(-end, 0, at), Vector3(end, 0, at)]:
			lines.surface_add_vertex(point)
	lines.surface_end()
	_grid.mesh = lines


static func _line_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material


## The dashed circle of a layer; null: none.
func show_range(layer: CompositeLayerResource) -> void:
	_ring.visible = layer != null and layer.offset_random != 0.0 and not moving
	if not _ring.visible or _ring_drawn == [layer.offset, layer.offset_random]:
		return
	_ring_drawn = [layer.offset, layer.offset_random]
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, _line_material(UITokens.ACCENT))
	for i in RING_DASHES * 2:   # a dash is every second one
		if i % 2 == 0:
			for end in [i, i + 1]:
				lines.surface_add_vertex(Vector3(layer.offset.x, 0.0, layer.offset.z)
						+ Vector3.RIGHT.rotated(Vector3.UP, TAU * end / (RING_DASHES * 2)) * layer.offset_random)
	lines.surface_end()
	_ring.mesh = lines


# ─── Roll ────────────────────────────────────────────────────────────────────

## Repeat the last random result.
func hold(on: bool) -> void:
	EffectsService.held_roll = maxi(EffectsService.last_roll, 1) if on else 0


func is_holding() -> bool:
	return EffectsService.held_roll != 0


# ─── Play ────────────────────────────────────────────────────────────────────

func play() -> void:
	stop()
	var effect := ContentRegistry.get_composite(composite)
	if effect == null:
		return
	if not is_holding():
		roll_nr += 1
	if moving:
		_wait = _fire()
	else:
		_handle = EffectsService.spawn(effect, Vector3.ZERO, Vector3.FORWARD)
		_wait = _seconds(effect)
	_wait += cfg.gap_s
	played.emit()


func stop() -> void:
	if _handle != null:
		_handle.release()
	_handle = null
	if _beam != null:
		_beam.queue_free()
	_beam = null


## It runs until stop().
func is_held() -> bool:
	return _handle != null


## The data changed: what plays now shows it.
func refresh() -> void:
	if _handle != null or _beam_left > 0.0 or (moving and _wait > 0.0):
		play()


func _process(delta: float) -> void:
	_wait -= delta
	_beam_left -= delta
	if _beam != null:
		if _beam_left > 0.0:
			_beam.update(Vector3.LEFT * _view_m().x * 0.4, Vector3.RIGHT * _view_m().x * 0.4)
		else:
			_beam.stop()
	if loop and composite != "" and _handle == null and _wait <= 0.0:
		play()


## Longest time until a layer is gone.
static func _seconds(effect: EffectResource) -> float:
	var out := 0.0
	for layer in effect.layers:
		if not layer.atom.has_node():
			continue
		var v := EffectsService.layer_values(layer)
		var tail := 1.0 - clampf(v.get(&"burst", 1.0), 0.0, 1.0)
		out = maxf(out, layer.delay + absf(layer.delay_random) + layer.stop_at
				+ (float(v[&"lifetime"]) + absf(layer.lifetime_random)) * (1.0 + tail))
	return out


# ─── Moving shot ─────────────────────────────────────────────────────────────

## The projectile that carries the composite: a copy of a real one, without its triggers and without values on this slot.
func shot() -> ProjectileDefinition:
	var effect := ContentRegistry.get_composite(composite)
	var from := _carrier(composite)
	var field: String = from[1]
	var out: ProjectileDefinition
	var seconds := _view_m().x / cfg.shot_speed_mps
	if from[0] != null:
		out = from[0].duplicate()
	else:
		out = ProjectileDefinition.new()
		var atoms := effect.layers.map(func(l: CompositeLayerResource) -> AtomResource: return l.atom)
		if atoms.any(func(a: AtomResource) -> bool: return a.atom_id == "beam"):
			field = "beam"
			out.movement = "instant"
		else:
			var body := atoms.any(func(a: AtomResource) -> bool: return a is BodyAtomResource)
			field = "body" if body else "trail"
			out.movement = "coast" if body or atoms.any(func(a: AtomResource) -> bool: return a is StreakAtomResource) else "thrust"
	out.id = SHOT
	var slot: EffectSlot = BeamSlot.new() if field == "beam" else EffectSlot.new()
	slot.id = composite
	out.set(field, slot)
	if out.movement == "arc":
		seconds = from[0].life()
	else:
		out.launch_speed = cfg.shot_speed_mps
		out.range = INF
		out.guidance = "none"
		out.mass = maxf(out.mass, 1.0)
		out.max_speed = cfg.shot_speed_mps
		out.thrust = out.mass * out.max_speed   # as much as its drag at this speed
		out.burn_time = seconds
	var last := ProjectileTrigger.new()
	last.condition = "time"
	last.value = seconds
	last.results.append(ProjectileResult.new())   # `end`
	var triggers: Array[ProjectileTrigger] = [last]
	out.triggers = triggers
	return out


## Fires one shot from left to right. Returns its time.
func _fire() -> float:
	var old := ContentRegistry.get_projectile(SHOT)
	var p := shot()
	ContentRegistry.projectiles[SHOT] = p
	if old != null:
		old.emit_changed()   # ProjectileManager reads the values again
	var from := Vector3.LEFT * _view_m().x * 0.5
	match p.movement:
		"instant":
			_beam = BeamRenderer.new()
			_beam.slot = p.beam
			add_child(_beam)
			_beam_left = cfg.beam_s
			return cfg.beam_s
		"coast":
			_bus.request_spawn_dumb.emit(from, Vector3.RIGHT * p.launch_speed, 0, SHOT, 0, 1.0)
		"thrust":
			_bus.request_spawn_guided.emit(from, Vector3.ZERO, 0, SHOT, 0, Vector3.RIGHT, 1.0)
		"arc":
			_bus.request_spawn_arc.emit(Vector3.LEFT * p.range * 0.5, Vector3.ZERO, 0, SHOT, 0, Vector3.RIGHT, 1.0)
	return p.life()


func _exit_tree() -> void:
	hold(false)
	ContentRegistry.projectiles.erase(SHOT)
