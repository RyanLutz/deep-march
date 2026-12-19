extends Node3D

## Asteroid mesher bench (system-asteroids.md). Windowed, prints a table; stops on its own.
## Godot --path . res://test/AsteroidBench.tscn --resolution 1280x720 [-- --lod-px 1,4,8 --frames 300]
## For each mesher: (1) render: 100 asteroids (tiers 0.6 / 1.0 / 1.8 of radius 5, shared meshes, the real
## material, no physics) seen by the pilot camera at 200 m and 500 m, `frames` frames each: GPU time of the
## viewport (RenderingServer.viewport_get_measured_render_time_gpu), draw calls and triangles drawn
## (RenderingServer.get_rendering_info); the LOD meshers at each mesh LOD threshold (pixels) of --lod-px.
## (2) physics: 100 RigidBody3D with the convex hull of the mesher (hull_points_max, then the full hull) and
## 10 moving bodies that bump them, `frames` physics frames: Performance.TIME_PHYSICS_PROCESS average and max.
## The frame rate is not capped here: GPU time is the measure, frame time is printed beside it.

const HEIGHTS: Array[float] = [200.0, 500.0]
const TIERS: Array[float] = [0.75, 1.5, 3.0]    # middle of world_config.asteroid_size / 10
const TIER_COUNTS: Array[int] = [40, 40, 20]   # 100 asteroids
const RADIUS := 5.0                            # Asteroid._build_generated
const BUMPERS := 10
const BUMPER_SPEED := 60.0
const BUMPER_RADIUS := 3.0
const BUMPER_MASS := 50.0
const FIELD_SIZE := 300.0                      # physics: asteroids on a grid this wide
const WARMUP := 30
const FIELD_FILL := 0.8                        # render: share of the view the asteroids fill

var _frames: int = 300
var _lod_px: Array[float] = [1.0, 4.0, 8.0]
var _camera := Camera3D.new()
var _holder := Node3D.new()
var _rows: Array[String] = []
var _meshes: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--frames")
	if i >= 0 and i + 1 < args.size():
		_frames = int(args[i + 1])
	i = args.find("--lod-px")
	if i >= 0 and i + 1 < args.size():
		_lod_px.clear()
		for v in args[i + 1].split(","):
			_lod_px.append(float(v))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.5)
	env.ambient_light_energy = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40.0, 35.0, 0.0)
	light.light_energy = 1.6
	add_child(light)
	add_child(_holder)
	_camera.far = 20000.0
	_camera.current = true
	add_child(_camera)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await get_tree().process_frame
	await _run()
	get_tree().quit()


func _run() -> void:
	var cfg := AsteroidMeshBuilder.config()
	var keep := cfg.mesher
	_rows.append("mesher            | tris LOD0/1/2    | lod px | GPU ms 200 m | GPU ms 500 m | draws 200/500 | tris drawn 200/500 | frame ms 200/500")
	var phys: Array[String] = ["mesher            | hull       | points | physics ms avg | max   | bodies moved"]
	for m in AsteroidGenConfig.Mesher.size():
		cfg.mesher = m as AsteroidGenConfig.Mesher
		AsteroidMeshBuilder.clear()
		_meshes = AsteroidMeshBuilder.meshes("bench", 7, false)
		var name: String = String(AsteroidGenConfig.Mesher.keys()[m]).to_lower()
		var d: Dictionary = AsteroidMeshBuilder.build_data(AsteroidMeshBuilder.mesh_seed(7, "bench", 0), cfg, false)
		var lod_text := "%d" % ((d.arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		for k: float in d.lods.keys():
			lod_text += "/%d" % ((d.lods[k] as PackedInt32Array).size() / 3)
		var px_list: Array[float] = _lod_px.duplicate()
		if d.lods.is_empty():
			px_list = [_lod_px[0]]
		for px in px_list:
			get_viewport().mesh_lod_threshold = px
			var r: Array[Dictionary] = []
			for h in HEIGHTS:
				r.append(await _render_run(h))
			_rows.append("%-17s | %-16s | %6.1f | %12.2f | %12.2f | %5d/%-5d | %9d/%-9d | %.2f/%.2f" % [
				name, lod_text, px, r[0].gpu, r[1].gpu, r[0].draws, r[1].draws, r[0].tris, r[1].tris, r[0].frame, r[1].frame])
		_clear_holder()
		for full in [false, true]:
			var p := await _physics_run(full)
			phys.append("%-17s | %-10s | %6d | %14.3f | %5.2f | %d of %d" % [
				name, "full" if full else "limit %d" % cfg.hull_points_max, p.points, p.avg, p.max, p.moved, p.total])
	cfg.mesher = keep
	AsteroidMeshBuilder.clear()
	print("[AsteroidBench] ---- render: %d frames each, 100 asteroids, pilot camera, no shadows" % _frames)
	for row in _rows:
		print("[AsteroidBench] ", row)
	print("[AsteroidBench] ---- physics: %d physics frames, 100 asteroids + %d bumpers" % [_frames, BUMPERS])
	for row in phys:
		print("[AsteroidBench] ", row)


func _clear_holder() -> void:
	for c in _holder.get_children():
		c.free()


func _place_camera(h: float) -> float:
	var gc := GameCamera.new()
	var t := clampf((h - gc.zoom_height_min) / (gc.zoom_height_max - gc.zoom_height_min), 0.0, 1.0)
	var tilt := lerpf(gc.angle_at_min_height, gc.angle_at_max_height, pow(t, gc.angle_curve))
	_camera.fov = gc.fov
	gc.free()
	_camera.position = Vector3(0.0, h, h * tan(deg_to_rad(90.0 - tilt)))
	_camera.rotation_degrees = Vector3(-tilt, 0.0, 0.0)
	return tilt


func _render_run(h: float) -> Dictionary:
	_clear_holder()
	var tilt := _place_camera(h)
	# The part of the plane the camera sees: wide as the view at the look point, deep as its vertical span.
	var dist := h / sin(deg_to_rad(tilt))
	var vp := get_viewport().get_visible_rect().size
	var half_x := dist * tan(deg_to_rad(_camera.fov * 0.5)) * vp.x / vp.y * FIELD_FILL
	var half_z := dist * tan(deg_to_rad(_camera.fov * 0.5)) / sin(deg_to_rad(tilt)) * FIELD_FILL * 0.8
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var n := 0
	for tier in TIERS.size():
		for j in TIER_COUNTS[tier]:
			var mi := MeshInstance3D.new()
			mi.mesh = _meshes[n % _meshes.size()]
			mi.scale = Vector3.ONE * RADIUS * TIERS[tier]
			mi.position = Vector3(rng.randf_range(-half_x, half_x), 0.0, rng.randf_range(-half_z, half_z))
			mi.rotation.y = rng.randf() * TAU
			_holder.add_child(mi)
			AsteroidMeshBuilder.apply_look(mi, "rock", rng.randf())
			n += 1
	var rid := get_viewport().get_viewport_rid()
	var gpu := 0.0
	var draws := 0.0
	var tris := 0.0
	var frame := 0.0
	var t_prev := Time.get_ticks_usec()
	for i in WARMUP + _frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i >= WARMUP:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			frame += (now - t_prev) / 1000.0
		t_prev = now
	return {"gpu": gpu / _frames, "draws": int(draws / _frames), "tris": int(tris / _frames), "frame": frame / _frames}


func _physics_run(full: bool) -> Dictionary:
	_clear_holder()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var bodies: Array[RigidBody3D] = []
	var points := 0
	var side := 10
	var spacing := FIELD_SIZE / side
	var n := 0
	for tier in TIERS.size():
		for j in TIER_COUNTS[tier]:
			var b := RigidBody3D.new()
			b.axis_lock_linear_y = true
			b.axis_lock_angular_x = true
			b.axis_lock_angular_z = true
			b.gravity_scale = 0.0
			var col := CollisionShape3D.new()
			var size := RADIUS * TIERS[tier]
			col.shape = AsteroidMeshBuilder.shape_for(_meshes[n % _meshes.size()], size, full)
			points += (col.shape as ConvexPolygonShape3D).points.size()
			b.add_child(col)
			b.mass = 10.0 * TIERS[tier] * TIERS[tier]
			b.position = Vector3((n % side - (side - 1) * 0.5) * spacing + rng.randf_range(-4.0, 4.0), 0.0,
					(n / side - (side - 1) * 0.5) * spacing + rng.randf_range(-4.0, 4.0))
			b.rotation.y = rng.randf() * TAU
			_holder.add_child(b)
			bodies.append(b)
			n += 1
	var asteroids := bodies.size()
	for i in BUMPERS:
		var b := RigidBody3D.new()
		b.axis_lock_linear_y = true
		b.axis_lock_angular_x = true
		b.axis_lock_angular_z = true
		b.gravity_scale = 0.0
		var col := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = BUMPER_RADIUS
		col.shape = s
		b.add_child(col)
		b.mass = BUMPER_MASS
		var z := (i - (BUMPERS - 1) * 0.5) * (FIELD_SIZE / BUMPERS)
		b.position = Vector3(FIELD_SIZE * 0.5 + 20.0, 0.0, z + rng.randf_range(-6.0, 6.0))
		_holder.add_child(b)
		b.linear_velocity = Vector3(-BUMPER_SPEED, 0.0, rng.randf_range(-6.0, 6.0))
		bodies.append(b)
	var start: Array[Vector3] = []
	for b in bodies:
		start.append(b.position)
	var sum := 0.0
	var mx := 0.0
	for i in _frames + 5:
		await get_tree().physics_frame
		if i >= 5:   # Performance reports the previous physics frame
			var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			sum += ms
			mx = maxf(mx, ms)
	var moved := 0
	for i in asteroids:
		if bodies[i].position.distance_to(start[i]) > 0.5:
			moved += 1
	_clear_holder()
	return {"points": points / asteroids, "avg": sum / _frames, "max": mx, "moved": moved, "total": asteroids}
