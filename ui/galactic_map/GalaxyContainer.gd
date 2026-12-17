class_name GalaxyContainer
extends Node3D

## Galaxy rendering root. Reads catalog from StarField autoload, manages LOD
## population updates, and drives the billboard + close-detail tiers.
##
## Billboards are visible in ALL modes. The container runs a two-state machine
## (feature_spec-pilot_galaxy_transition.md §7; open / close are instant since Q3):
##   PILOT_LOCK — world-pinned so the current system's galaxy star sits over the
##                sun at the offset point, oriented by a per-system visual tilt.
##   MAP_FREE   — player navigation (GameCamera input) moves the container.
## Close-detail stars (mesh/SDF) are galaxy-map only.

# ─── Catalog refs ─────────────────────────────────────────────────────────────
var _catalog: Array[SFStarRecord] = []
var _destinations: Array[SFStarRecord] = []

# ─── Preloads ─────────────────────────────────────────────────────────────────
const _GalaxyBillboardFieldScript := preload("res://ui/galactic_map/GalaxyBillboardField.gd")

# ─── Tier managers ────────────────────────────────────────────────────────────
var _billboard_field: GalaxyBillboardField
var _star_container: Node3D
var _mesh_star_nodes: Dictionary = {}   # star.id -> GalaxyStar node

# ─── State machine (feature_spec-pilot_galaxy_transition.md §7) ────────────────
enum State { PILOT_LOCK, MAP_FREE }
var _state: int = State.PILOT_LOCK

# ─── State ────────────────────────────────────────────────────────────────────
var _spawn_check_timer: float = 0.0
var _current_system_pos: Vector3 = Vector3.ZERO
## Map mode: depth of the screen-centre focus point below the camera (set by GameCamera on zoom).
var map_focus_dist: float = 0.0
var _active_selection: SFStarRecord = null
var _last_cam_pos: Vector3 = Vector3.INF
var _last_pick_radius: float = 0.0
var _nearby: Array[SFStarRecord] = []   # nearest_stars cache
var _nearby_key: String = ""
var _alphas_reset_for_pilot: bool = true

# Per-system tilt (§5).
var _system_tilt_basis: Basis = Basis.IDENTITY
## Map mode: star under the cursor (set by GameCamera), for GalaxyMapUI.
var hovered_star: SFStarRecord = null
var _ui: GalaxyMapUI = null

# ─── Spatial grid ─────────────────────────────────────────────────────────────
var _spatial_grid: Dictionary = {}   # Vector2i (XZ column) -> Array[SFStarRecord]
var _grid_cell_size: float = 25.0   # local units; about the pick radius, so a query near the core scans few stars (§8)

# ─── Config (loaded from world_config.tres) ─────────────────────────────────
var galaxy_scale: float = 100.0
var lod_distance: float = 80.0
var lod_fade_range: float = 40.0
var pick_radius_per_depth: float = 1.2
var pick_radius_max: float = 25.0
var billboard_pixel_size: float = 0.01
var billboard_dist_ref: float = 500.0
var billboard_scale_min: float = 0.5
var billboard_scale_max: float = 5.0
var billboard_scale_factor: float = 1.0
var billboard_core_size: float = 0.08
var billboard_core_intensity: float = 1.0
var billboard_halo_strength: float = 0.3
var spawn_check_interval: float = 0.25

# Pilot offset + tilt (from world_config.galaxy_camera — §4)
var pilot_offset_distance: float = 50.0
var map_open_dist: float = 12.5   # focus depth on open = container_zoom_min (feature_spec-pilot_galaxy_transition.md §11)
var system_tilt_max_degrees: float = 20.0
var route_width: float = 0.004
var _route: MeshInstance3D = null   # line current star → selected reachable star (Q5)

# ─── Services ─────────────────────────────────────────────────────────────────
var _perf: Node = null
var _event_bus: Node = null
## The current camera of this viewport (A-6: no scene path or group lookup).
var _camera: Camera3D:
	get:
		return get_viewport().get_camera_3d() if is_inside_tree() else null


func _ready() -> void:
	_load_config()
	_gather_catalog()
	_build_tiers()
	_connect_services()
	_register_monitors()
	_sync_current_system()

	# Billboards always visible; populate immediately so pilot mode shows stars
	if _billboard_field:
		_billboard_field.visible = true
		_billboard_field.populate(_catalog, Vector3.ZERO)

	_build_route()
	_ui = GalaxyMapUI.new()
	add_child(_ui)
	set_state_pilot_lock()


func _process(delta: float) -> void:
	if _state == State.PILOT_LOCK:
		# Follow the camera's XZ with the current system's star anchored just over
		# the sun, oriented by the system tilt (§6). Recomputed each frame so it
		# tracks the ship and picks up config / system changes live.
		global_transform = _pilot_lock_transform()
		# Safety: if we ever land in pilot mode without a clean reset, force it —
		# all stars back to full, then re-hide the current one (the sun stands in).
		if not _alphas_reset_for_pilot and _billboard_field:
			_billboard_field.reset_alphas()
			set_current_star_crossfade(0.0)
			_alphas_reset_for_pilot = true
	# MAP_FREE: GameCamera navigation input drives the transform.
	else:
		GalaxyStar.set_focus_depth(map_focus_dist)   # hover sphere keeps its screen size (§6)
	_update_route()
	_update_reach()

	_spawn_check_timer += delta
	if _spawn_check_timer >= spawn_check_interval:
		_spawn_check_timer = 0.0
		_update_star_populations()


# ─── Config loading ───────────────────────────────────────────────────────────

func _load_config() -> void:
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	if world_cfg == null or world_cfg.galaxy_scene == null:
		push_error("GalaxyContainer: cannot load world_config.tres")
		return
	var cfg: GalaxySceneConfig = world_cfg.galaxy_scene
	galaxy_scale = cfg.galaxy_scale
	lod_distance = cfg.lod_distance
	lod_fade_range = cfg.lod_fade_range
	pick_radius_per_depth = cfg.pick_radius_per_depth
	pick_radius_max = cfg.pick_radius_max
	billboard_pixel_size = cfg.billboard_pixel_size
	billboard_dist_ref = cfg.billboard_dist_ref
	billboard_scale_min = cfg.billboard_scale_min
	billboard_scale_max = cfg.billboard_scale_max
	billboard_scale_factor = cfg.billboard_scale_factor
	billboard_core_size = cfg.billboard_core_size
	billboard_core_intensity = cfg.billboard_core_intensity
	billboard_halo_strength = cfg.billboard_halo_strength
	spawn_check_interval = cfg.spawn_check_interval

	var cam_cfg: GalaxyMapCameraConfig = world_cfg.galaxy_camera
	if cam_cfg != null:
		pilot_offset_distance = cam_cfg.pilot_offset_distance
		map_open_dist = cam_cfg.container_zoom_min
		system_tilt_max_degrees = cam_cfg.system_tilt_max_degrees
		route_width = cam_cfg.route_width


# ─── Catalog ──────────────────────────────────────────────────────────────────

func _gather_catalog() -> void:
	var starfield := StarField
	if starfield == null:
		push_error("GalaxyContainer: StarField autoload not found")
		return
	_catalog = starfield.get_catalog()
	_destinations = starfield.get_destinations()
	_build_spatial_grid()


## XZ columns: a query returns every star above or below the area, so picking covers the full
## disc thickness (§8). Callers filter by their own distance.
func _build_spatial_grid() -> void:
	_spatial_grid.clear()
	for star: SFStarRecord in _catalog:
		var pos := _scaled_pos(star)
		var cell := Vector2i(floori(pos.x / _grid_cell_size), floori(pos.z / _grid_cell_size))
		if not _spatial_grid.has(cell):
			_spatial_grid[cell] = []
		_spatial_grid[cell].append(star)


func _get_nearby_stars(center: Vector3, radius: float) -> Array:
	var result: Array = []
	var cs := _grid_cell_size
	for x in range(floori((center.x - radius) / cs), floori((center.x + radius) / cs) + 1):
		for z in range(floori((center.z - radius) / cs), floori((center.z + radius) / cs) + 1):
			var cell := Vector2i(x, z)
			if _spatial_grid.has(cell):
				result.append_array(_spatial_grid[cell])
	return result


func _sync_current_system() -> void:
	var starfield := StarField
	if starfield and starfield.current_system != null:
		_current_system_pos = _scaled_pos(starfield.current_system)


func _scaled_pos(star: SFStarRecord) -> Vector3:
	return star.galaxy_position / galaxy_scale


func get_navigable_stars() -> Array[SFStarRecord]:
	return _destinations.duplicate()


## True world-space position of a star, accounting for wherever the container
## currently sits. The container is NOT pinned to the origin during galaxy map
## mode (the galaxy stays put when the map opens), so callers that place the
## camera relative to a star must use this rather than the raw scaled-local pos.
func get_star_world_position(star: SFStarRecord) -> Vector3:
	return to_global(_scaled_pos(star))


func get_mesh_star_node(star_id: int) -> GalaxyStar:
	if _mesh_star_nodes.has(star_id):
		return _mesh_star_nodes[star_id]
	return null


# ─── Tier construction ────────────────────────────────────────────────────────

func _build_tiers() -> void:
	# Billboard field — use preloaded script to ensure class is loaded at parse time
	if _GalaxyBillboardFieldScript == null:
		push_error("GalaxyContainer: GalaxyBillboardField script preload failed")
		return
	_billboard_field = _GalaxyBillboardFieldScript.new()
	if _billboard_field == null:
		push_error("GalaxyContainer: GalaxyBillboardField.new() returned null")
		return
	_billboard_field.name = "BillboardField"
	_billboard_field.set_galaxy_scale(galaxy_scale)
	_billboard_field.set_billboard_pixel_size(billboard_pixel_size)
	_billboard_field.visible = true
	add_child(_billboard_field)
	# Must set shader params AFTER add_child() so GalaxyBillboardField._ready()
	# has created the ShaderMaterial on material_override.
	_billboard_field.set_scale_params(billboard_dist_ref, billboard_scale_min, billboard_scale_max, billboard_scale_factor)
	_billboard_field.set_glow_params(billboard_core_size, billboard_core_intensity, billboard_halo_strength)

	# Star container for close-detail nodes (galaxy map only)
	_star_container = Node3D.new()
	_star_container.name = "StarContainer"
	_star_container.visible = false
	add_child(_star_container)


# ─── Services & monitors ──────────────────────────────────────────────────────

func _connect_services() -> void:
	_perf = PerformanceMonitor
	_event_bus = GameEventBus
	if _event_bus:
			_event_bus.game_mode_changed.connect(_on_game_mode_changed)
			# Fires on the first location and after every warp / jump; the current
			# system may have changed, so recompute the tilt.
			_event_bus.shown_location_changed.connect(_on_shown_location_changed)


func _register_monitors() -> void:
	if _perf == null:
		return
	if not Performance.has_custom_monitor("DeepMarch/galaxy_mesh_stars"):
		Performance.add_custom_monitor("DeepMarch/galaxy_mesh_stars",
			func(): return _perf.get_count("GalaxyMap.mesh_star_nodes"))
	if not Performance.has_custom_monitor("DeepMarch/galaxy_billboard_stars"):
		Performance.add_custom_monitor("DeepMarch/galaxy_billboard_stars",
			func(): return _perf.get_count("GalaxyMap.billboard_instances"))
	if not Performance.has_custom_monitor("DeepMarch/galaxy_population_ms"):
		Performance.add_custom_monitor("DeepMarch/galaxy_population_ms",
			func(): return _perf.get_avg_ms("GalaxyMap.population_update"))


# ─── LOD population update ─────────────────────────────────────────────────────

func _update_star_populations() -> void:
	# Close-detail mesh tier exists only in galaxy map mode (MAP_FREE). In
	# PILOT_LOCK there is nothing to
	# populate, so skip entirely.
	if _state != State.MAP_FREE:
		return

	if _perf:
		_perf.begin("GalaxyMap.population_update")

	_sync_current_system()

	# Overlays surround the focus point (screen centre), in container-local scaled space.
	var cam_pos := Vector3.ZERO
	if _camera:
		cam_pos = to_local(_camera.global_position + Vector3.DOWN * map_focus_dist)
	# Project to XZ plane so the camera's Y offset (50 local units above the star
	# plane) does not inflate 3D distances and exclude nearby stars from the LOD zone.
	var cam_xz := Vector3(cam_pos.x, 0.0, cam_pos.z)

	# Skip if camera hasn't moved enough since last update (XZ-only threshold)
	# Pick radius follows the zoom so every star on screen is pickable (§8).
	# ponytail: one Area3D per star in the radius; near the dense core this can reach thousands — lower pick_radius_max or pick in screen space if it costs.
	var radius := clampf(pick_radius_per_depth * map_focus_dist, lod_distance + lod_fade_range, pick_radius_max)
	if _last_cam_pos.distance_to(cam_xz) < 0.1 * radius and absf(radius - _last_pick_radius) < 0.1 * radius:
		if _perf:
			_perf.end("GalaxyMap.population_update")
			_perf.set_count("GalaxyMap.mesh_star_nodes", _mesh_star_nodes.size())
			if _billboard_field != null:
				_perf.set_count("GalaxyMap.billboard_instances", _billboard_field.instance_count())
			else:
				_perf.set_count("GalaxyMap.billboard_instances", 0)
		return
	_last_cam_pos = cam_xz
	_last_pick_radius = radius

	var mesh_stars: Array = []

	# Use spatial grid to only check stars near camera (XZ-only centre + radius)
	var nearby_stars := _get_nearby_stars(cam_xz, radius)

	for star: SFStarRecord in nearby_stars:
		var pos := _scaled_pos(star)
		# XZ-only distance — stars live on Y=0 in local space; camera floats above.
		var dist_xz := cam_xz.distance_to(Vector3(pos.x, 0.0, pos.z))
		var in_mesh_zone := dist_xz < radius

		if in_mesh_zone and lod_distance > 0.0:
			mesh_stars.append(star)

	_sync_mesh_nodes(mesh_stars)

	if _perf:
		_perf.end("GalaxyMap.population_update")
		_perf.set_count("GalaxyMap.mesh_star_nodes", _mesh_star_nodes.size())
		if _billboard_field != null:
			_perf.set_count("GalaxyMap.billboard_instances", _billboard_field.instance_count())
		else:
			_perf.set_count("GalaxyMap.billboard_instances", 0)


# ─── Mesh star node sync ───────────────────────────────────────────────────────

func _sync_mesh_nodes(mesh_stars: Array) -> void:
	var needed: Dictionary = {}
	for star: SFStarRecord in mesh_stars:
		needed[star.id] = star
		if not _mesh_star_nodes.has(star.id):
			var node: GalaxyStar = preload("res://ui/galactic_map/GalaxyStar.tscn").instantiate()
			node.setup(star)
			_star_container.add_child(node)
			# Position is LOCAL to StarContainer which is LOCAL to GalaxyContainer
			node.position = _scaled_pos(star)
			_mesh_star_nodes[star.id] = node

	# Remove stars no longer needed
	for id in _mesh_star_nodes.keys():
		if not needed.has(id):
			_mesh_star_nodes[id].queue_free()
			_mesh_star_nodes.erase(id)


# ─── Mesh node cleanup ─────────────────────────────────────────────────────────

func _clear_mesh_nodes() -> void:
	for node in _mesh_star_nodes.values():
		node.queue_free()
	_mesh_star_nodes.clear()


# ─── Selection & reachability ─────────────────────────────────────────────────

func _is_reachable(star: SFStarRecord) -> bool:
	var current: SFStarRecord = StarField.current_system
	return current != null and (current.can_reach(star) or GalaxyMapUI.via_gate(current, star))   # found gate partner (system-sites_gate.md §3)


func select_star(star: SFStarRecord) -> void:
	_active_selection = star


## The `count` stars nearest the current system (not itself), nearest first. Searches out to
## the current system's jump range, so the list may be shorter. Cached per system and count:
## the NEARBY list is built on arrival (_on_shown_location_changed), not when the map opens (§11.1).
func nearest_stars(count: int) -> Array[SFStarRecord]:
	var cur: SFStarRecord = StarField.current_system
	if cur == null:
		return []
	var key := "%d/%d" % [cur.id, count]
	if key != _nearby_key:
		_nearby_key = key
		_nearby = _find_nearest(cur, count)
	return _nearby


## Searches outward: radius one grid cell, doubled up to the jump range, until `count` stars are
## found. Every star within the radius is in the query, so stars found are the true nearest.
## Keeps the best while it scans (insertion into a short sorted list), no full sort.
func _find_nearest(cur: SFStarRecord, count: int) -> Array[SFStarRecord]:
	var out: Array[SFStarRecord] = []
	var reach := StarField.jump_range_for(cur)
	var r := minf(_grid_cell_size * galaxy_scale, reach)   # galaxy units
	while true:
		out.clear()
		var dist: Array[float] = []
		var r2 := r * r
		for star: SFStarRecord in _get_nearby_stars(_scaled_pos(cur), r / galaxy_scale):
			var d2 := cur.galaxy_position.distance_squared_to(star.galaxy_position)
			if star.id == cur.id or d2 > r2 or (out.size() == count and d2 >= dist[-1]):
				continue
			var i := dist.bsearch(d2)
			dist.insert(i, d2)
			out.insert(i, star)
			if out.size() > count:
				out.pop_back()
				dist.pop_back()
		if out.size() == count or r >= reach:
			return out
		r = minf(r * 2.0, reach)
	return out


## Billboard dimming of stars out of jump range: on in the map, off in pilot (§11.1).
func _update_reach() -> void:
	if _billboard_field == null:
		return
	var cur: SFStarRecord = StarField.current_system
	if _state != State.MAP_FREE or cur == null:
		_billboard_field.set_reach(Vector3.ZERO, -1.0, 1.0)
		return
	_billboard_field.set_reach(get_star_world_position(cur), StarField.jump_range_for(cur) / galaxy_scale,
		UITokens.GALAXY_OUT_OF_RANGE_ALPHA)


func get_active_selection() -> SFStarRecord:
	return _active_selection


func clear_selection() -> void:
	select_star(null)


# ─── Event bus handlers ───────────────────────────────────────────────────────

func _on_game_mode_changed(old_mode: String, _new_mode: String) -> void:
	# Opening is driven by GameCamera (activate_map_rendering). On close GameCamera
	# restores PILOT_LOCK; here only the close-detail tier is torn down.
	if old_mode == "galaxy_map":
		_star_container.visible = false
		_clear_mesh_nodes()
		spawn_check_interval *= 2.0
		lod_distance = 0.0
		clear_selection()
		hovered_star = null
		_ui.visible = false
		if _billboard_field:
			_billboard_field.reset_alphas()
		_alphas_reset_for_pilot = true


func _on_shown_location_changed(_location_id: StringName) -> void:
	_sync_current_system()
	nearest_stars(UITokens.GALAXY_NEARBY_ROWS)   # build NEARBY on arrival, not when the map opens
	_recompute_system_tilt()
	if _state == State.PILOT_LOCK:
		set_current_star_crossfade(0.0)


## Called by GameCamera when the galaxy map opens (instant, Q3), after the camera is
## placed. Restores the map tunables, places the field flat under the camera (current system at screen centre, returns the focus depth), switches to MAP_FREE and shows the
## close-detail tier, the current star and the map interface.
func activate_map_rendering() -> float:
	_load_config()
	map_focus_dist = map_open_dist
	var cam := _camera.global_position if _camera else Vector3.ZERO
	# Flat: the camera looks straight down on the galaxy plane (GameCamera pitch range needs it).
	global_transform = Transform3D(Basis.IDENTITY,
		cam + Vector3.DOWN * map_focus_dist - _current_star_local())
	_state = State.MAP_FREE
	_alphas_reset_for_pilot = false
	_star_container.visible = true
	set_current_star_crossfade(1.0)
	_last_cam_pos = Vector3.INF   # close-detail nodes were cleared on close: always repopulate
	_update_star_populations()
	_ui.open()
	return map_focus_dist


# ─── State machine (feature_spec-pilot_galaxy_transition.md §6, §7) ────────────

## Enter PILOT_LOCK: world-pin the field so the current star sits over the sun and
## hide the coincident galaxy star (the sun stands in for it).
func set_state_pilot_lock() -> void:
	_state = State.PILOT_LOCK
	_recompute_system_tilt()
	if _billboard_field:
		_billboard_field.reset_alphas()
	set_current_star_crossfade(0.0)
	_alphas_reset_for_pilot = true
	global_transform = _pilot_lock_transform()


func _pilot_lock_transform() -> Transform3D:
	# Skybox bound to the camera on ALL axes (XZ and Y) so the backdrop never shifts
	# as the ship moves or zooms — binding only XZ leaves the field at a fixed Y and
	# the stars parallax/drift on zoom. The CURRENT system's star is anchored a tiny
	# distance (pilot_offset_distance) BELOW the camera along the tilted up-axis, so
	# it reads at screen centre (map opens on the current system) and sits a constant
	# close distance below the camera (marker stays prominent). (§6)
	var b := _system_tilt_basis
	var cam := _camera.global_position if _camera else Vector3.ZERO
	var anchor := b * (_current_star_local() + Vector3(0.0, pilot_offset_distance, 0.0))
	return Transform3D(b, cam - anchor)


func _current_star_local() -> Vector3:
	var sf := StarField
	if sf and sf.current_system:
		return _scaled_pos(sf.current_system)
	return Vector3.ZERO


# ─── Per-system tilt (§5) ──────────────────────────────────────────────────────

## True if the container is in MAP_FREE state (player-driven navigation).
func is_map_free() -> bool:
	return _state == State.MAP_FREE


## Deterministic tilt basis for any star id. Seeded from the id so the same
## system always produces the same visual tilt — visual only, never gameplay.
static func compute_tilt_basis(star_id: int, tilt_max_degrees: float) -> Basis:
	if tilt_max_degrees <= 0.0:
		return Basis.IDENTITY
	var rng := RandomNumberGenerator.new()
	rng.seed = star_id
	var ang := rng.randf_range(0.0, TAU)
	var axis := Vector3(cos(ang), 0.0, sin(ang))   # horizontal axis tilts the disc
	var tilt := rng.randf_range(0.0, deg_to_rad(tilt_max_degrees))
	return Basis(axis, tilt)


## Deterministic visual tilt derived purely from the current system's id. Visual
## only — it rotates the container backdrop, never any gameplay node (Y = 0 stays).
func _recompute_system_tilt() -> void:
	var sf := StarField
	if sf == null or sf.current_system == null:
		_system_tilt_basis = Basis.IDENTITY
		return
	_system_tilt_basis = GalaxyContainer.compute_tilt_basis(sf.current_system.id, system_tilt_max_degrees)


# ─── Route line (system-galaxy_map.md §11, Q5) ────────────────────────────────

func _build_route() -> void:
	_route = MeshInstance3D.new()
	_route.name = "Route"
	_route.mesh = BoxMesh.new()   # 1 × 1 × 1, stretched along the route each frame
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = UITokens.ACCENT
	mat.no_depth_test = true
	_route.material_override = mat
	_route.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_route.layers = 1 << 1
	_route.visible = false
	add_child(_route)


## Visible only in the map with a reachable star other than the current one selected.
func _update_route() -> void:
	var sel := _active_selection
	var cur: SFStarRecord = StarField.current_system
	_route.visible = _state == State.MAP_FREE and sel != null and cur != null \
		and sel.id != cur.id and _is_reachable(sel)
	if not _route.visible:
		return
	var a := _current_star_local()
	var z := _scaled_pos(sel) - a
	var mid := a + z * 0.5
	var w := route_width * (to_local(_camera.global_position).distance_to(mid) if _camera else 1.0)
	var fwd := z.normalized()
	var b := Basis.looking_at(fwd, Vector3.UP if absf(fwd.y) < 0.99 else Vector3.RIGHT)
	_route.transform = Transform3D(Basis(b.x * w, b.y * w, b.z * z.length()), mid)


# ─── Current-star crossfade (§10) ─────────────────────────────────────────────

## Sun ↔ galaxy-star crossfade. The current system's galaxy star sits over the sun
## (§6): a = 0 hides its billboard in pilot (the sun stands in), a = 1 shows it in map. The sun is faded separately by
## GameCamera via LocationBackdrop.set_fade_alpha.
func set_current_star_crossfade(a: float) -> void:
	var sf := StarField
	if sf and sf.current_system and _billboard_field:
		_billboard_field.set_instance_alpha(sf.current_system.id, a)

