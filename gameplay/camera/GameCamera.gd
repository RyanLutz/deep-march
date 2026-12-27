extends Camera3D
class_name GameCamera

## Camera system supporting Pilot mode (spring-follow) and Tactical mode
## (free-pan). Sits above and behind the follow target at a fixed angle.
## Position is driven by a critically damped spring; zoom is height on Y.
## Never a child of any ship — always a sibling of the game world.

# ─── Zoom ─────────────────────────────────────────────────────────────────────
@export_group("Zoom")
## Floor of the full zoom arc (camera Y). Applies in all modes.
@export var zoom_height_min: float = 50.0
## Camera tilt at the closest zoom. Lower values angle toward the horizon; 90 is straight down.
@export var angle_at_min_height: float = 45.0
## Ceiling of the full zoom arc (camera Y). Sets the tactical maximum and the tilt-curve endpoint.
@export var zoom_height_max: float = 120000.0
## Camera tilt at the farthest zoom. 90 = perfectly top-down.
@export var angle_at_max_height: float = 90.0
## Each scroll tick changes height by this fraction of the current height. Higher = faster zoom at all distances.
@export var zoom_step_fraction: float = 0.15
## How quickly the camera interpolates toward the target zoom height. Higher = snappier.
@export var zoom_smoothing: float = 10.0
## Power curve applied to the tilt interpolation. < 1 = rapid angle change near the ground, gradual at altitude. 1 = linear. > 1 = slow near ground, rapid at altitude.
@export var angle_curve: float = 1.0

# ─── Pilot ────────────────────────────────────────────────────────────────────
@export_group("Pilot")
## Spring stiffness for position follow. Higher = camera snaps to ship faster.
@export var smoothing_speed: float = 7.0
## Maximum fraction the look-point drifts toward the cursor at full ship speed. 0 = always centred on ship.
@export var cursor_blend_max: float = 0.55
## Maximum world-unit distance the look-point can drift from the ship, regardless of speed.
@export var cursor_blend_cap: float = 900.0
## Zoom ceiling while in pilot mode. Scroll cannot exceed this height; tactical begins beyond it.
@export var zoom_height_max_pilot: float = 500.0
## Starting zoom height when entering or returning to pilot mode.
@export var default_zoom_height_pilot: float = 200.0

# ─── Tactical ────────────────────────────────────────────────────────────────
@export_group("Tactical")
## WASD and edge-scroll movement speed in world units per second. Scales with current zoom height.
@export var pan_speed: float = 800.0
## Pixels from the screen edge that trigger edge scrolling.
@export var edge_scroll_margin: float = 20.0
## Zoom height applied when entering tactical mode.
@export var default_zoom_height_tactical: float = 900.0

# ─── Galaxy Map ───────────────────────────────────────────────────────────────
@export_group("Galaxy Map")
## Camera height while the galaxy map is open (far above the play plane). Open and close are
## instant (feature_spec-pilot_galaxy_transition.md §10, §12).
@export var galaxy_entry_height: float = 500000.0

# ─── Station View ─────────────────────────────────────────────────────────────
@export_group("Station View")
## Seconds to turn to straight down on dock, and back on undock (system-camera.md §Station View).
@export var station_view_blend_sec: float = 1.0
## Closest zoom over a docked station (camera Y).
@export var station_view_height_min: float = 60.0
## Farthest zoom over a docked station. Raised to the overview height when that is higher.
@export var station_view_height_max: float = 3000.0
## The look point stays within the station radius plus this margin (m).
@export var station_view_pan_margin_m: float = 300.0
## Overview: the circle of station radius × this factor fits the free screen area.
@export var station_view_fit_margin: float = 1.15

# ─── Runtime State ────────────────────────────────────────────────────────────
var _follow_target: Node3D = null
var _spring_velocity: Vector3 = Vector3.ZERO
var _target_height: float = 0.0
var _current_height: float = 0.0

var _tactical_mode: bool = false
var _saved_pilot_target: Node3D = null    # remembered for re-follow on exit tactical
var _height_min: float = 0.0             # active zoom floor (set by set_zoom_limits)
var _height_max: float = 0.0             # active zoom ceiling (set by set_zoom_limits)

# ─── Galaxy Map Mode ───────────────────────────────────────────────────────────
var _galaxy_map_active: bool = false
var _rmb_held: bool = false
var _mouse_in_window: bool = true   # OS mouse enter/exit (edge scroll gate)
var _lmb_held: bool = false
var _active_selection: SFStarRecord = null   # selection deferred (§13) — inert

# Container navigation (MAP_FREE) — player moves the container, camera is fixed.
var _pending_drag: Vector3 = Vector3.ZERO      # accumulated mouse drag this frame
var _pending_yaw: float = 0.0                  # accumulated rotate drag this frame
var _map_drag_vel: Vector3 = Vector3.ZERO      # world-XZ translation momentum
var _map_yaw_vel: float = 0.0                  # yaw momentum
var _pending_pitch: float = 0.0
var _map_pitch_vel: float = 0.0
## Depth of the focus point (screen centre) below the fixed camera: pan, turn and zoom use it.
var _map_dist: float = 50.0

# Hover + click-select tracking
var _hovered_star: GalaxyStar = null
var _lmb_drag_accum: float = 0.0              # pixel distance dragged since LMB down
var _last_hover_pos: Vector2 = Vector2(-1.0, -1.0)  # tracks mouse for process-based hover

# Galaxy scene config (presentation — used in all modes for procedural field)
var _galaxy_scale: float = 100.0
var _proc_field_cell_size: float = 800.0
var _proc_field_sphere_radius: float = 8000.0

# Galaxy map interaction config (feature_spec-pilot_galaxy_transition.md §4)
var _container_drag_speed: float = 1.0
var _container_rotation_speed: float = 0.005
var _container_zoom_speed: float = 0.07
var _container_zoom_min: float = 12.5
var _container_zoom_max: float = 10000.0
var _container_drag_damping: float = 4.0

var _event_bus: Node = null
var _player_state: Node = null

# Station view (system-camera.md §Station View).
var _sv_active: bool = false
var _sv_input: bool = true            # false while a module window is open
var _sv_weight: float = 0.0           # 0 = height tilt curve, 1 = straight down (eased)
var _sv_look: Vector3 = Vector3.ZERO  # play-plane point at screen centre
var _sv_look_target: Vector3 = Vector3.ZERO
var _sv_centre: Vector3 = Vector3.ZERO
var _sv_radius: float = 0.0
var _sv_saved_height: float = 0.0     # station view height while the galaxy map is open
var _galaxy_container: GalaxyContainer = null

# Procedural field (camera-aligned backdrop)
var _proc_field: MeshInstance3D = null

# ─── Celestial backdrop pass (scene camera) ─────────────────────────────────────
# Visual layer convention (system-camera.md, Visual layer convention): Layer 1 = gameplay,
# Layer 2 = backdrop (planets, moons, star corona haze).
const GAMEPLAY_LAYER := 1
const BACKDROP_LAYER := 2
# Layer 3 = galaxy stars (also on layer 1): drawn alone for the ancient mirrors.
const GALAXY_LAYER := 3
const MIRROR_GROUP := &"ancient_mirror"
const MIRROR_FOV := 115.0   # deg: a mirror ball shows far more sky than the screen
## A target that moves farther and faster than this in one frame was folded (AncientFold): the camera snaps.
const JUMP_M := 120.0
const JUMP_M_S := 6000.0
@export_group("Scene Backdrop")
## Far plane for the backdrop camera (planets, moons, star corona). Must be large enough to cover orbital distances.
@export var backdrop_far: float = 2.0e6
## Near plane for the backdrop camera. Keep backdrop_far / backdrop_near below ~1e6:
## a larger ratio makes the far frustum plane degenerate in float32 and the light
## culler errors every frame (system-camera.md, Scene / Backdrop Camera).
@export var backdrop_near: float = 10.0

var _celestial_viewport: SubViewport = null
var _scene_camera: Camera3D = null
var _galaxy_viewport: SubViewport = null   # built on the first mirror
var _galaxy_camera: Camera3D = null
var _last_target_pos := Vector3.INF
var _backdrop_quad: MeshInstance3D = null
var _system_sky: SystemSky = null
var _celestial_render_ms: int = 0
var _celestial_last_xform := Transform3D()   # camera transform and fov at the last celestial render
var _celestial_last_fov := 0.0


func _ready() -> void:
	add_to_group("game_camera")
	_height_min = zoom_height_min
	_height_max = zoom_height_max_pilot
	_current_height = default_zoom_height_pilot
	_target_height = default_zoom_height_pilot

	_load_galaxy_scene_config()
	_load_galaxy_camera_config()

	_event_bus = GameEventBus
	_player_state = PlayerState
	if _event_bus:
			_event_bus.player_ship_changed.connect(_on_player_ship_changed)
			_event_bus.game_mode_changed.connect(_on_game_mode_changed)
			_event_bus.shown_location_changed.connect(_on_shown_location_changed)
			_event_bus.galaxy_select_requested.connect(_on_galaxy_select_requested)
			_event_bus.dock_state_changed.connect(_on_dock_state_changed)
			_event_bus.station_overview_requested.connect(_on_station_overview_requested)
			_event_bus.station_window_toggled.connect(func(open: bool) -> void: _sv_input = not open)

	_galaxy_container = get_node_or_null("../GalaxyContainer")
	_create_procedural_field()
	_create_celestial_pass()

	var player: Node = _player_state.get_active_ship() if _player_state else null
	if player is Node3D and player.is_inside_tree():
		follow(player)


# ─── Celestial backdrop pass ────────────────────────────────────────────────────
# Backdrop bodies (Layer 2) live at orbital distances below the play plane. They
# render into a dedicated SubViewport that shares the main World3D, through a
# scene camera that mirrors this camera every frame. The SubViewport texture is
# composited behind gameplay by a screen-aligned quad on this camera that draws
# first with depth disabled, so Layer-1 gameplay always draws on top.
# See system-camera.md "Scene / Backdrop Camera".
func _create_celestial_pass() -> void:
	# This (gameplay) camera sees only gameplay; backdrop is excluded.
	cull_mask = 1 << (GAMEPLAY_LAYER - 1)

	_celestial_viewport = SubViewport.new()
	_celestial_viewport.name = "CelestialViewport"
	_celestial_viewport.transparent_bg = true
	_celestial_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE   # paced in _update_celestial_pass
	_celestial_viewport.handle_input_locally = false
	_celestial_viewport.size = get_viewport().size   # pixels, not the scaled UI rect
	# No world_3d of its own: it inherits the root viewport's world, so it follows the
	# shown instance when the root world changes (system-instance_isolation.md §2.1).
	add_child(_celestial_viewport)

	_scene_camera = Camera3D.new()
	_scene_camera.name = "SceneCamera"
	_scene_camera.cull_mask = 1 << (BACKDROP_LAYER - 1)
	_scene_camera.near = backdrop_near
	_scene_camera.far = backdrop_far
	_scene_camera.current = true
	_celestial_viewport.add_child(_scene_camera)

	# Screen-aligned quad that displays the celestial texture behind gameplay.
	_backdrop_quad = MeshInstance3D.new()
	_backdrop_quad.name = "BackdropComposite"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_backdrop_quad.mesh = quad
	_backdrop_quad.layers = 1 << (GAMEPLAY_LAYER - 1)
	_backdrop_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop_quad.extra_cull_margin = 1.0e6
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://gameplay/camera/scene_backdrop.gdshader")
	mat.set_shader_parameter("backdrop", _celestial_viewport.get_texture())
	# System sky (system-locations.md §4.7): its own world and camera, under the celestial pass.
	_system_sky = SystemSky.new()
	_system_sky.name = "SystemSky"
	add_child(_system_sky)
	mat.set_shader_parameter("system_sky", _system_sky.get_texture())
	# After the galaxy stars and proc field (-2) so planets cover them, before
	# transparent gameplay effects (0). Depth is pinned to the far plane and
	# tested (scene_backdrop.gdshader), so opaque ships stay on top.
	mat.render_priority = -1
	_backdrop_quad.material_override = mat
	add_child(_backdrop_quad)

	_update_backdrop_quad()


## The background textures [system sky (sun, nebula, planets), galaxy stars], screen-sized: the ancient mirrors sample
## them (system-sites_ancient_gate.md §6.2). The caller is in MIRROR_GROUP: the galaxy pass runs only then.
func backdrop_textures() -> Array[Texture2D]:
	if _galaxy_viewport == null:
		_galaxy_viewport = SubViewport.new()
		_galaxy_viewport.name = "GalaxyMirrorViewport"
		_galaxy_viewport.transparent_bg = true
		_galaxy_viewport.handle_input_locally = false
		_galaxy_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_galaxy_viewport.size = get_viewport().size
		add_child(_galaxy_viewport)
		_galaxy_camera = Camera3D.new()
		_galaxy_camera.cull_mask = 1 << (GALAXY_LAYER - 1)
		_galaxy_camera.current = true
		_galaxy_viewport.add_child(_galaxy_camera)
		_galaxy_viewport.world_3d = get_viewport().world_3d
	return [_system_sky.get_texture(), _galaxy_viewport.get_texture()]


func _update_galaxy_mirror() -> void:
	if _galaxy_viewport == null or not get_tree().has_group(MIRROR_GROUP):
		return
	_galaxy_viewport.size = get_viewport().size
	_galaxy_camera.global_transform = global_transform
	_galaxy_camera.fov = MIRROR_FOV
	_galaxy_camera.keep_aspect = keep_aspect
	_galaxy_camera.near = near
	_galaxy_camera.far = far
	_galaxy_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Mirror the gameplay camera into the scene camera and keep the composite quad
## sized to the frustum. Called each frame after this camera's transform settles.
func _update_celestial_pass() -> void:
	if _scene_camera == null or not is_instance_valid(_scene_camera):
		return

	# Keep the SubViewport matched to the window so SCREEN_UV aligns 1:1.
	var vp_size: Vector2i = get_viewport().size   # pixels, not the scaled UI rect (UITokens.UI_SCALE)
	if _celestial_viewport.size != Vector2i(vp_size):
		_celestial_viewport.size = Vector2i(vp_size)
		_celestial_render_ms = 0
		_update_backdrop_quad()

	# Scene camera mirrors transform/projection but keeps its own near/far.
	_scene_camera.global_transform = global_transform
	_scene_camera.fov = fov
	_scene_camera.keep_aspect = keep_aspect
	_scene_camera.near = backdrop_near
	_scene_camera.far = backdrop_far
	_scene_camera.projection = projection
	# Paced redraw (SystemSkyConfig.background_update_hz); 0 = every frame. A resize renders at once.
	var sky_cfg := LocationDirectory.config().system_sky
	var hz := sky_cfg.background_update_hz if sky_cfg != null else 0.0
	var now := Time.get_ticks_msec()
	var moved := global_transform != _celestial_last_xform or fov != _celestial_last_fov   # no 30 Hz judder while the view moves
	if hz <= 0.0 or moved or now - _celestial_render_ms >= int(1000.0 / hz):
		_celestial_render_ms = now
		_celestial_last_xform = global_transform
		_celestial_last_fov = fov
		_celestial_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Size and place the composite quad to exactly fill this camera's near frustum.
func _update_backdrop_quad() -> void:
	if _backdrop_quad == null:
		return
	var z := near + 0.05
	var vp_size := get_viewport().get_visible_rect().size
	var aspect: float = (vp_size.x / vp_size.y) if vp_size.y > 0.0 else 1.0
	var half_h := z * tan(deg_to_rad(fov * 0.5))
	var half_w := half_h * aspect
	_backdrop_quad.position = Vector3(0.0, 0.0, -z)
	_backdrop_quad.scale = Vector3(half_w * 2.0, half_h * 2.0, 1.0)


func _load_galaxy_scene_config() -> void:
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	if world_cfg == null or world_cfg.galaxy_scene == null:
		return
	var cfg: GalaxySceneConfig = world_cfg.galaxy_scene
	_galaxy_scale = cfg.galaxy_scale
	_proc_field_cell_size = cfg.proc_field_cell_size
	_proc_field_sphere_radius = cfg.proc_field_sphere_radius


func _load_galaxy_camera_config() -> void:
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	if world_cfg == null or world_cfg.galaxy_camera == null:
		return
	var cfg: GalaxyMapCameraConfig = world_cfg.galaxy_camera
	_container_drag_speed = cfg.container_drag_speed
	_container_rotation_speed = cfg.container_rotation_speed
	_container_zoom_speed = cfg.container_zoom_speed
	_container_zoom_min = cfg.container_zoom_min
	_container_zoom_max = cfg.container_zoom_max
	_container_drag_damping = cfg.container_drag_damping


func _create_procedural_field() -> void:
	_proc_field = MeshInstance3D.new()
	_proc_field.name = "ProceduralField"
	var sphere := SphereMesh.new()
	sphere.radius = _proc_field_sphere_radius
	sphere.height = _proc_field_sphere_radius * 2.0
	sphere.radial_segments = 64
	sphere.rings = 32
	_proc_field.mesh = sphere

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://core/starfield/galaxy_map_field.gdshader")
	mat.set_shader_parameter("galaxy_scale", _galaxy_scale)
	mat.set_shader_parameter("proc_field_cell_size", _proc_field_cell_size)
	mat.render_priority = -2   # before the backdrop composite (-1)
	_proc_field.material_override = mat
	_proc_field.layers = 1 | 1 << (GALAXY_LAYER - 1)
	_proc_field.visible = false
	add_child(_proc_field)


func _update_procedural_field() -> void:
	if _proc_field and _proc_field.material_override:
		var mat: ShaderMaterial = _proc_field.material_override
		mat.set_shader_parameter("galaxy_scale", _galaxy_scale)
		mat.set_shader_parameter("proc_field_cell_size", _proc_field_cell_size)


# ─── Target Management ────────────────────────────────────────────────────────

func follow(target: Node3D) -> void:
	_follow_target = target
	_spring_velocity = Vector3.ZERO


func release() -> void:
	_follow_target = null
	_spring_velocity = Vector3.ZERO


## Carrier the controlled ship is docked in (client view), or null.
var _carrier: Node3D = null


func get_follow_target() -> Node3D:
	return _follow_target


func set_zoom_limits(min_h: float, max_h: float) -> void:
	_height_min = min_h
	_height_max = max_h
	_target_height = clampf(_target_height, _height_min, _height_max)


func _on_player_ship_changed(ship: Node) -> void:
	if ship == null and _carrier != null and is_instance_valid(_carrier):
		ship = _carrier   # docked in a carrier: the camera stays on the carrier
	if _sv_active or _tactical_mode:
		# Don't re-follow during tactical — just remember for when we exit
		_saved_pilot_target = ship as Node3D
		return
	if ship is Node3D:
		follow(ship)
	else:
		release()


## Location Boundary Hold (system-camera.md): radius of the shown location.
## INF until a location is shown (test scenes without locations never hold).
var _hold_radius: float = INF

func _on_shown_location_changed(location_id: StringName) -> void:
	var def := LocationDirectory.get_definition(location_id)
	_hold_radius = LocationDirectory.radius_of(def) if def != null else INF
	# New instance: snap to the next followed ship instead of springing across.
	_spring_velocity = Vector3.ZERO
	_snap_next = true
	# The backdrop pass renders the shown world. An inheriting SubViewport keeps the scenario
	# it entered with, so it is pointed at the new world explicitly (Q2).
	if _celestial_viewport != null:
		_celestial_viewport.world_3d = get_viewport().world_3d
		_celestial_render_ms = 0   # render the new world at once
	if _galaxy_viewport != null:
		_galaxy_viewport.world_3d = get_viewport().world_3d
	# Arrival while the galaxy map is open: the new location's backdrop stays hidden.
	if _galaxy_map_active:
		_set_backdrop_shown.call_deferred(false)

var _snap_next: bool = false


# ─── Mode Switching ──────────────────────────────────────────────────────────

## Last target height of Pilot and Tactical (system-camera.md Zoom per mode): a warp, a jump or
## the galaxy map does not change the zoom the player chose.
var _mode_height: Dictionary = {}


## Stored height of a mode, clamped to its limits (the default the first time).
func _height_for(mode: String) -> float:
	if mode == "tactical":
		return clampf(_mode_height.get(mode, default_zoom_height_tactical), zoom_height_min, zoom_height_max)
	return clampf(_mode_height.get("pilot", default_zoom_height_pilot), zoom_height_min, zoom_height_max_pilot)


func _on_game_mode_changed(old_mode: String, new_mode: String) -> void:
	# Galaxy map open / close is instant (Q3); Pilot ↔ Tactical keeps its zoom ease.
	if old_mode == "pilot" or old_mode == "tactical":
		_mode_height[old_mode] = _target_height
	if old_mode == "galaxy_map":
		_exit_galaxy_map()
	if new_mode == "galaxy_map":
		_enter_galaxy_map()
	elif new_mode == "tactical" and not _tactical_mode:
		_enter_tactical()
	elif new_mode == "pilot" and _tactical_mode:
		_exit_tactical()


func _enter_tactical() -> void:
	_saved_pilot_target = _follow_target
	release()
	set_zoom_limits(zoom_height_min, zoom_height_max)
	_target_height = _height_for("tactical")
	_tactical_mode = true
	print("[GameCamera] Entering tactical mode — free pan enabled")


func _exit_tactical() -> void:
	_tactical_mode = false
	if _sv_active:
		return   # a dock that completes in Tactical: the station view keeps the camera
	set_zoom_limits(zoom_height_min, zoom_height_max_pilot)
	_target_height = _height_for("pilot")

	var target := _saved_pilot_target
	if target == null or not is_instance_valid(target):
		if _player_state and _player_state.active_ship:
			target = _player_state.active_ship
	if target:
		follow(target)
	_saved_pilot_target = null
	print("[GameCamera] Exiting tactical mode — following player")


# ─── Galaxy Map Mode ───────────────────────────────────────────────────────────

func _enter_galaxy_map() -> void:
	if _sv_active:
		_sv_saved_height = _target_height
	# The map always returns to Pilot (PlayerState: M from the map requests "pilot").
	_tactical_mode = false
	_saved_pilot_target = null
	release()
	_galaxy_map_active = true

	# Straight down, far above the play plane; the field is placed at the pilot pose for this
	# camera pose, so the current system sits at screen centre.
	global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0.0, 0.0)),
		Vector3(global_position.x, galaxy_entry_height, global_position.z))
	_current_height = galaxy_entry_height
	_target_height = _current_height
	set_zoom_limits(_container_zoom_min, _container_zoom_max)

	_set_backdrop_shown(false)
	if _galaxy_container != null:
		_map_dist = _galaxy_container.activate_map_rendering()
		if PlayerState.gate_menu:
			_fit_known_gates()
	_update_procedural_field()
	_update_celestial_pass()
	if _event_bus:
		_event_bus.galactic_map_toggled.emit(true)


func _exit_galaxy_map() -> void:
	_galaxy_map_active = false
	_rmb_held = false
	_lmb_held = false
	_map_drag_vel = Vector3.ZERO
	_map_yaw_vel = 0.0
	_map_pitch_vel = 0.0
	_pending_drag = Vector3.ZERO
	_pending_yaw = 0.0
	_pending_pitch = 0.0
	_active_selection = null
	_hovered_star = null
	_last_hover_pos = Vector2(-1.0, -1.0)
	if _event_bus:
		_event_bus.galactic_map_toggled.emit(false)

	_set_backdrop_shown(true)

	if _sv_active:
		# Back to the station view pose it left (system-camera.md §Station View).
		_current_height = _sv_saved_height
		_target_height = _sv_saved_height
		set_zoom_limits(station_view_height_min, maxf(_height_max, _sv_saved_height))
		_update_celestial_pass()
		return
	# Back over the ship at the stored pilot zoom in this frame (snap, no spring across the jump).
	set_zoom_limits(zoom_height_min, zoom_height_max_pilot)
	_current_height = _height_for("pilot")
	_target_height = _current_height
	var ship = _player_state.get_active_ship() if _player_state else null
	if ship is Node3D:
		follow(ship)
		_snap_next = true
		global_position = _compute_desired_position()
	else:
		global_position.y = _current_height
	_update_orientation()
	if _galaxy_container != null:
		_galaxy_container.set_state_pilot_lock()
	_update_celestial_pass()


func _galaxy_map_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_close_galaxy_map()
			return

	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_lmb_held = e.pressed
				if e.pressed:
					_lmb_drag_accum = 0.0
				elif _lmb_drag_accum < 20.0 and _galaxy_map_active \
						and _galaxy_container != null and _galaxy_container.is_map_free():
					# Use release position: container didn't move (below drag threshold)
					# so the star is still under the cursor.
					_try_select_or_focus(e.position)
			MOUSE_BUTTON_RIGHT:
				_rmb_held = e.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed:
					_zoom_container(1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					_zoom_container(-1.0)

	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _lmb_held:
			_pending_drag += Vector3(m.relative.x, 0.0, m.relative.y)
			_lmb_drag_accum += m.relative.length()
		if _rmb_held:
			_pending_yaw += m.relative.x
			_pending_pitch += m.relative.y
		# Hover: only raycast in MAP_FREE (stars exist)
		if _galaxy_map_active and _galaxy_container != null and _galaxy_container.is_map_free():
			_update_galaxy_hover(m.position)


# ─── Container navigation (MAP_FREE) — §11 ─────────────────────────────────────
# The camera is fixed straight down; all input drives GalaxyContainer.global_transform.
# Translation and rotation carry momentum that decays as v *= exp(-damping * delta).

func _galaxy_map_process(delta: float) -> void:
	if _galaxy_container == null:
		return

	# Translation: drag while LMB held AND past the click dead-zone (20 px).
	# Below the threshold the input is treated as a click, not a drag, so the
	# container must stay still for the release-position raycast to work.
	if _lmb_held:
		if _lmb_drag_accum >= 20.0:
			var move := _drag_to_world(_pending_drag)
			_galaxy_container.global_transform.origin += move
			_map_drag_vel = move / maxf(delta, 0.0001)
		_pending_drag = Vector3.ZERO  # always clear so motion doesn't buffer up
	else:
		_galaxy_container.global_transform.origin += _map_drag_vel * delta
		_map_drag_vel *= exp(-_container_drag_damping * delta)

	# Rotation: turn while RMB held, else coast on momentum.
	if _rmb_held:
		var dyaw := -_pending_yaw * _container_rotation_speed
		var dpitch := _pending_pitch * _container_rotation_speed
		_rotate_container(dyaw, dpitch)
		_map_yaw_vel = dyaw / maxf(delta, 0.0001)
		_map_pitch_vel = dpitch / maxf(delta, 0.0001)
		_pending_yaw = 0.0
		_pending_pitch = 0.0
	else:
		_rotate_container(_map_yaw_vel * delta, _map_pitch_vel * delta)
		var decay := exp(-_container_drag_damping * delta)
		_map_yaw_vel *= decay
		_map_pitch_vel *= decay


## Mouse travel (viewport px) to container translation. At drag speed 1 the point of the galaxy
## plane at screen centre follows the cursor. The move stays in that plane.
func _drag_to_world(drag: Vector3) -> Vector3:
	var per_px := 2.0 * tan(deg_to_rad(fov * 0.5)) / get_viewport().get_visible_rect().size.y
	var s := drag * per_px * _container_drag_speed
	var ray := Vector3(s.x, -1.0, s.z)   # from the camera through the dragged-to screen point
	var n := _galaxy_container.global_transform.basis.y.normalized()
	var along := n.dot(ray)
	if along > -0.05:
		return Vector3.ZERO   # the cursor is past the plane's horizon
	return ray * (n.dot(Vector3.DOWN) * _map_dist / along) - Vector3.DOWN * _map_dist


func _map_focus() -> Vector3:
	return global_position + Vector3.DOWN * _map_dist


## Turn the container (system-galaxy_map.md §9): yaw about the galaxy's own up axis (no limit),
## pitch about screen right from zenith (looking straight down) to nadir (straight up).
## Pivot: the selected star, else the focus point. The map opens flat, so the galaxy normal
## stays in the screen's vertical plane (world YZ) and its angle is atan2(n.z, n.y) in [-PI, 0].
func _rotate_container(yaw: float, pitch: float) -> void:
	if (absf(yaw) < 1e-7 and absf(pitch) < 1e-7) or _galaxy_container == null:
		return
	var t := _galaxy_container.global_transform
	var n := t.basis.y.normalized()
	var ang := atan2(n.z, n.y)
	var new_ang := clampf(ang + pitch, -PI, 0.0)
	if new_ang != ang + pitch:
		_map_pitch_vel = 0.0
	var rot := Basis(Vector3.RIGHT, new_ang - ang) * Basis(n, yaw)
	var pivot := _map_focus()
	if _active_selection != null:
		pivot = _galaxy_container.get_star_world_position(_active_selection)
	t.origin = pivot + rot * (t.origin - pivot)
	t.basis = (rot * t.basis).orthonormalized()
	_galaxy_container.global_transform = t


## Gate menu (system-sites_ancient_gate.md §6.3): zoom and pan the map until the current system and every
## known ancient gate sit inside UITokens.GATE_MENU_AREA (clear of the right panel and the tabs). The
## plane is tilted, so a few passes settle it. Zoom is the scroll zoom's depth change.
func _fit_known_gates() -> void:
	var vp := get_viewport().get_visible_rect().size
	var area := UITokens.GATE_MENU_AREA
	var gs := StarField.get_galaxy_seed()
	for _pass in 4:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var stars: Array = [StarField.current_system]
		for code: String in PlayerState.known_gate_codes:
			stars.append(StarField.record_for(GateNetwork.system_of_code(code, gs)))
		for star: SFStarRecord in stars:
			if star == null:
				continue
			var w := _galaxy_container.get_star_world_position(star)
			if not is_position_behind(w):
				var p := unproject_position(w) / vp
				lo = lo.min(p)
				hi = hi.max(p)
		if lo.x == INF:
			return
		var need := maxf((hi.x - lo.x) / area.size.x, (hi.y - lo.y) / area.size.y)
		if need > 0.0:   # one system only: no zoom
			var dist := clampf(_map_dist * need, _container_zoom_min, _container_zoom_max)
			_galaxy_container.global_transform.origin.y += _map_dist - dist
			_map_dist = dist
			_galaxy_container.map_focus_dist = dist
		# Pan: the middle of the stars to the middle of the area (screen share → world at the focus depth).
		var wpp := 2.0 * tan(deg_to_rad(fov) * 0.5) * _map_dist / vp.y
		var d := (area.get_center() - (lo + hi) * 0.5 / (1.0 if need <= 0.0 else need)) * vp
		_galaxy_container.global_transform.origin += (global_basis.x * d.x - global_basis.y * d.y) * wpp


## Scroll zoom: change the focus depth, clamped to a band below the fixed camera.
## direction +1 = nearer (zoom in), -1 = farther (zoom out).
func _zoom_container(direction: float) -> void:
	if _galaxy_container == null:
		return
	var dist := clampf(_map_dist * (1.0 - direction * _container_zoom_speed),
		_container_zoom_min, _container_zoom_max)
	_galaxy_container.global_transform.origin.y += _map_dist - dist
	_map_dist = dist
	_galaxy_container.map_focus_dist = dist


## Location backdrop (sky layers + star lights) on / off; off while the galaxy map is open.
func _set_backdrop_shown(on: bool) -> void:
	if _system_sky != null:
		_system_sky.set_shown(on)
	for backdrop in EntityRegistry.of(self).query(&"backdrop"):
		backdrop.visible = on
	_set_sun_alpha(1.0 if on else 0.0)


## Crossfade helper — fades the star lights of the shown location (LocationBackdrop) via the instance
## registry (the star owns its fade).
func _set_sun_alpha(a: float) -> void:
	for s in EntityRegistry.of(self).query(&"backdrop"):
		if s.has_method("set_fade_alpha"):
			s.set_fade_alpha(a)


# ─── Selection ─────────────────────────────────────────────────────────────────
# Click selects a star; the jump is the GalaxyMapUI JUMP button (system-galaxy_map.md §11.1).

func _try_select_or_focus(screen_pos: Vector2) -> void:
	var space := get_world_3d().direct_space_state
	var origin := project_ray_origin(screen_pos)
	var end := origin + project_ray_normal(screen_pos) * 10000.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)
	if hit and hit.collider is GalaxyStar:
		var star := (hit.collider as GalaxyStar).star_record
		_active_selection = star
		if _galaxy_container:
			_galaxy_container.select_star(star)
		return
	_active_selection = null
	if _galaxy_container:
		_galaxy_container.clear_selection()


func _update_galaxy_hover(screen_pos: Vector2) -> void:
	var space := get_world_3d().direct_space_state
	var origin := project_ray_origin(screen_pos)
	var end := origin + project_ray_normal(screen_pos) * 10000.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)

	var new_hover: GalaxyStar = null
	if hit and hit.collider is GalaxyStar:
		new_hover = hit.collider as GalaxyStar

	if new_hover == _hovered_star:
		return
	_hovered_star = new_hover
	if _galaxy_container:
		_galaxy_container.hovered_star = new_hover.star_record if new_hover else null


## Panel row click (system-galaxy_map.md §11.1): select the star and move the map so it is
## at screen centre.
func _on_galaxy_select_requested(system_id: StringName) -> void:
	var star := StarField.record_for(system_id)
	if star == null or _galaxy_container == null or not _galaxy_map_active:
		return
	_active_selection = star
	_galaxy_container.select_star(star)
	_map_drag_vel = Vector3.ZERO
	_galaxy_container.global_transform.origin += _map_focus() - _galaxy_container.get_star_world_position(star)


func _close_galaxy_map() -> void:
	# The mode owner emits game_mode_changed; _on_game_mode_changed runs the exit sequence.
	if _player_state:
		_player_state.request_mode("pilot")


# ─── Cursor ───────────────────────────────────────────────────────────────────

## Returns the world-space XZ position under the mouse cursor.
## Uses ray-plane intersection against Y = 0 — get_global_mouse_position() does
## not exist in 3D. Returns Vector3.ZERO as a fallback (cursor above horizon).
func get_cursor_world_position() -> Vector3:
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var ray_origin: Vector3 = project_ray_origin(mouse_pos)
	var ray_dir: Vector3 = project_ray_normal(mouse_pos)
	var play_plane := Plane(Vector3.UP, 0.0)
	var intersect = play_plane.intersects_ray(ray_origin, ray_dir)
	if intersect != null:
		return intersect
	return Vector3.ZERO


# ─── Position Computation ─────────────────────────────────────────────────────

func _compute_desired_position() -> Vector3:
	if _follow_target == null:
		return global_position

	var ship_pos: Vector3 = _follow_target.global_position
	# Past the location radius the camera holds on the nearest point of the circle.
	var flat := Vector3(ship_pos.x, 0.0, ship_pos.z)
	if flat.length() > _hold_radius:
		ship_pos = flat.normalized() * _hold_radius

	# Speed-based cursor blend: at rest the camera centres on the ship; at full
	# speed the look-point drifts up to cursor_blend_max toward the cursor so the
	# visible area leads in the direction of travel.
	var look_point := ship_pos
	var cursor_world := get_cursor_world_position()
	if cursor_world != Vector3.ZERO:
		var speed_ratio := 0.0
		if _follow_target is RigidBody3D:
			var rb := _follow_target as RigidBody3D
			var max_spd: float = rb.get("max_speed") if rb.get("max_speed") != null else 300.0
			var vel: Vector3 = rb.get_display_velocity() if rb is Ship else rb.linear_velocity
			speed_ratio = clampf(vel.length() / maxf(max_spd, 1.0), 0.0, 1.0)
		var raw_offset := (cursor_world - ship_pos) * speed_ratio * cursor_blend_max
		# Cap drift so the camera never wanders more than cursor_blend_cap from ship
		if raw_offset.length() > cursor_blend_cap:
			raw_offset = raw_offset.normalized() * cursor_blend_cap
		look_point = ship_pos + raw_offset

	var depth_back: float = _depth_back(_current_height, _tilt())

	return Vector3(
		look_point.x,
		_current_height,
		look_point.z + depth_back
	)


## Critically damped spring follow — no overshoot, no oscillation, frame-rate
## independent. Integrates internal spring velocity across frames.
func _smooth_follow(desired: Vector3, delta: float) -> Vector3:
	var omega: float = smoothing_speed
	var exp_term: float = exp(-omega * delta)

	var delta_pos: Vector3 = global_position - desired
	var new_pos: Vector3 = desired + (delta_pos + (_spring_velocity + omega * delta_pos) * delta) * exp_term
	_spring_velocity = (_spring_velocity - omega * omega * delta_pos * delta) * exp_term

	return new_pos


func _get_tilt_for_height() -> float:
	var t: float = (_current_height - zoom_height_min) / (zoom_height_max - zoom_height_min)
	return lerpf(angle_at_min_height, angle_at_max_height, pow(clampf(t, 0.0, 1.0), angle_curve))


## Tilt with the station view blend: the height curve at weight 0, straight down at weight 1.
func _tilt() -> float:
	return lerpf(_get_tilt_for_height(), 90.0, smoothstep(0.0, 1.0, _sv_weight))


func _update_orientation() -> void:
	# Fixed orientation - no rotation based on target or mouse
	# Camera tilt: 45° (angled) at zoom_in to 90° (top-down) at zoom_out
	# In Godot, negative X rotation looks downward
	rotation_degrees = Vector3(-_tilt(), 0, 0)


# ─── Tactical Pan ────────────────────────────────────────────────────────────

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_ENTER:
		_mouse_in_window = true
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_in_window = false


func _compute_pan_velocity(delta: float) -> Vector3:
	var pan := Vector3.ZERO

	# WASD pan (uses same input actions, but InputManager doesn't route them
	# to the ship in tactical mode — they come through as raw axis here)
	var fwd := Input.get_axis("move_backward", "move_forward")
	var strafe := Input.get_axis("move_left", "move_right")
	pan.z -= fwd   # forward = -Z in world
	pan.x += strafe

	# Edge scroll: only while the mouse is inside a focused window
	# (the last mouse position stays at the edge after the mouse leaves).
	var viewport := get_viewport()
	if viewport and _mouse_in_window and get_window().has_focus():
		var mouse_pos := viewport.get_mouse_position()
		var screen_size := viewport.get_visible_rect().size
		if mouse_pos.x < edge_scroll_margin:
			pan.x -= 1.0
		elif mouse_pos.x > screen_size.x - edge_scroll_margin:
			pan.x += 1.0
		if mouse_pos.y < edge_scroll_margin:
			pan.z -= 1.0
		elif mouse_pos.y > screen_size.y - edge_scroll_margin:
			pan.z += 1.0

	if pan.length_squared() > 1.0:
		pan = pan.normalized()

	# Scale pan speed with height — panning should feel consistent at any zoom
	var height_scale: float = _current_height / default_zoom_height_pilot
	return pan * pan_speed * height_scale * delta


# ─── Zoom ─────────────────────────────────────────────────────────────────────

func _unhandled_input(event: InputEvent) -> void:
	if _galaxy_map_active:
		_galaxy_map_input(event)
		return

	if _sv_active and not _sv_input:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_target_height = clampf(_target_height - _target_height * zoom_step_fraction, _height_min, _height_max)
			MOUSE_BUTTON_WHEEL_DOWN:
				_target_height = clampf(_target_height + _target_height * zoom_step_fraction, _height_min, _height_max)


func _update_zoom(delta: float) -> void:
	_current_height = lerpf(
		_current_height,
		_target_height,
		1.0 - exp(-zoom_smoothing * delta)
	)


# ─── Main Loop ────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	PerformanceMonitor.begin("Camera.update")
	_camera_update(delta)
	PerformanceMonitor.end("Camera.update")


func _camera_update(delta: float) -> void:
	if not is_inside_tree():
		return

	if _follow_target != null and not is_instance_valid(_follow_target):
		release()

	_update_zoom(delta)
	if not _sv_active and _sv_weight > 0.0:   # undock: turn back to the height curve
		_sv_weight = maxf(_sv_weight - delta / maxf(station_view_blend_sec, 0.001), 0.0)

	_update_procedural_field()

	if _galaxy_map_active:
		_galaxy_map_process(delta)
		# Poll mouse position for hover — more reliable than relying on _unhandled_input
		# alone, which can be blocked by UI nodes consuming the InputEventMouseMotion.
		if _galaxy_container != null and _galaxy_container.is_map_free():
			var mouse_pos := get_viewport().get_mouse_position()
			if mouse_pos != _last_hover_pos:
				_last_hover_pos = mouse_pos
				_update_galaxy_hover(mouse_pos)
	elif _sv_active:
		_station_view_process(delta)
	elif _tactical_mode:
		# Free-pan: move position directly, no spring follow
		var pan_delta := _compute_pan_velocity(delta)
		global_position.x += pan_delta.x
		global_position.z += pan_delta.z
		global_position.y = _current_height
		_update_orientation()
	else:
		var desired: Vector3 = _compute_desired_position()
		if is_instance_valid(_follow_target):
			var moved := _follow_target.global_position.distance_to(_last_target_pos)
			_last_target_pos = _follow_target.global_position
			if is_finite(moved) and moved > maxf(JUMP_M, JUMP_M_S * delta):
				_spring_velocity = Vector3.ZERO
				_snap_next = true
		if _snap_next and _follow_target != null:
			global_position = desired
			_snap_next = false
		else:
			global_position = _smooth_follow(desired, delta)
		_update_orientation()

	_update_celestial_pass()
	_update_galaxy_mirror()


# ─── Station View (system-camera.md §Station View) ───────────────────────────

## Horizontal distance from the look point back to the camera at this height and tilt.
static func _depth_back(height: float, tilt_deg: float) -> float:
	return height * tan(deg_to_rad(90.0 - tilt_deg))


## Height and look point that fit a circle (`centre`, `radius`) into `rect` of a `screen` (px), looking
## straight down with vertical field of view `fov_deg`. Returns {"height", "look"}.
static func overview_fit(centre: Vector3, radius: float, rect: Rect2, screen: Vector2, fov_deg: float) -> Dictionary:
	var t := tan(deg_to_rad(fov_deg * 0.5))
	var aspect := screen.x / maxf(screen.y, 1.0)
	var fh := maxf(rect.size.y / maxf(screen.y, 1.0), 0.01)
	var fw := maxf(rect.size.x / maxf(screen.x, 1.0), 0.01)
	var h := maxf(radius / (fh * t), radius / (fw * aspect * t))
	var world_h := 2.0 * h * t
	var world_w := world_h * aspect
	var c := rect.get_center()
	var off := Vector3((c.x / screen.x - 0.5) * world_w, 0.0, (c.y / screen.y - 0.5) * world_h)
	return {"height": h, "look": Vector3(centre.x, 0.0, centre.z) - off}


## A look point clamped to the circle (`centre`, `limit`) on the play plane.
static func clamp_look(look: Vector3, centre: Vector3, limit: float) -> Vector3:
	var d := Vector3(look.x - centre.x, 0.0, look.z - centre.z)
	if d.length() > limit:
		d = d.normalized() * limit
	return Vector3(centre.x + d.x, 0.0, centre.z + d.z)


func _on_dock_state_changed(_ship_id: int, state: StringName, info: Dictionary) -> void:
	if not info.get("controlled", false):
		return
	if info.get("carrier", false):   # docked in a carrier: follow the carrier (system-carrier_docking.md §3 rule 9)
		_carrier = EntityRegistry.of(self).get_entity(int(info.get("carrier_id", 0))) as Node3D if state == &"docked" else null
		if _carrier != null and not _tactical_mode:
			follow(_carrier)
		return
	if state == &"docked":
		if not _sv_active:
			_enter_station_view(String(info.get("station_key", "")))
	elif _sv_active:
		_exit_station_view()


func _enter_station_view(key: String) -> void:
	var st: Station = null
	for s in EntityRegistry.of(self).query(&"station"):
		if s is Station and (s as Station).station_key == key:
			st = s
	if st == null:
		push_warning("[GameCamera] station view: station '%s' not in the shown instance" % key)
		return
	_sv_centre = st.nav_center()
	_sv_radius = st.nav_radius
	# The point the camera looks at now (screen centre) stays at screen centre.
	var look := Vector3(global_position.x, 0.0, global_position.z - _depth_back(_current_height, _tilt()))
	_sv_look = look
	_sv_look_target = clamp_look(look, _sv_centre, _sv_radius + station_view_pan_margin_m)
	_saved_pilot_target = null
	release()
	_sv_active = true
	_sv_input = true
	var full := overview_fit(_sv_centre, _sv_radius * station_view_fit_margin,
			Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), get_viewport().get_visible_rect().size, fov)
	set_zoom_limits(station_view_height_min, maxf(station_view_height_max, float(full["height"])))
	_target_height = clampf(_target_height, _height_min, _height_max)


func _exit_station_view() -> void:
	_sv_active = false
	var mode := "tactical" if _tactical_mode else "pilot"
	set_zoom_limits(zoom_height_min, zoom_height_max if _tactical_mode else zoom_height_max_pilot)
	_target_height = _height_for(mode)
	var target := _saved_pilot_target
	if target == null or not is_instance_valid(target):
		target = _player_state.active_ship if _player_state else null
	_saved_pilot_target = null
	if target != null and not _tactical_mode:
		follow(target)   # the spring carries the camera back to the ship; the tilt turns back in _camera_update


func _on_station_overview_requested(view_rect: Rect2) -> void:
	if not _sv_active:
		return
	var fit := overview_fit(_sv_centre, _sv_radius * station_view_fit_margin, view_rect,
			get_viewport().get_visible_rect().size, fov)
	set_zoom_limits(station_view_height_min, maxf(_height_max, float(fit["height"])))
	_target_height = clampf(float(fit["height"]), _height_min, _height_max)
	_sv_look_target = fit["look"]


func _station_view_process(delta: float) -> void:
	_sv_weight = minf(_sv_weight + delta / maxf(station_view_blend_sec, 0.001), 1.0)
	if _sv_input:
		_sv_look_target += _compute_pan_velocity(delta)
	_sv_look_target = clamp_look(_sv_look_target, _sv_centre, _sv_radius + station_view_pan_margin_m)
	_sv_look = _sv_look.lerp(_sv_look_target, 1.0 - exp(-zoom_smoothing * delta))
	global_position = Vector3(_sv_look.x, _current_height, _sv_look.z + _depth_back(_current_height, _tilt()))
	_update_orientation()
