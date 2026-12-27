extends Node3D

## Corsair hideouts, both layouts (system-pirates.md "Corsair hideout"); `-- --flank` checks the second. Headless: the location takes the fixed
## layout, the rock is solid, the cove is open, and a leader and an escort behind the rock dock in the
## cove by real flight and undock. Windowed with `-- --shots <dir>`: Main at test_hub, warp to corsair_1,
## pictures of the flight in, the station view, and a top-down camera.
## Godot --headless --path . res://test/CorsairCoveCheck.tscn
## Godot --path . res://test/CorsairCoveCheck.tscn --resolution 1920x1080 -- --start test_hub --shots <dir>

const KEY := "test#cove"
# Plan points of each layout: [location, station, core centre, solid, open, berths].
const LAYOUTS := [
	["test_hub/corsair_1", &"corsair_station_a", Vector2(200, 225),
		[Vector2(200, 60), Vector2(124, 138), Vector2(276, 140), Vector2(30, 160), Vector2(50, 330), Vector2(350, 330)],
		[Vector2(125, 330), Vector2(275, 330), Vector2(125, 420), Vector2(275, 420), Vector2(200, 480), Vector2(-60, 200), Vector2(460, 200)], 1],
	["test_hub/corsair_2", &"corsair_station_b", Vector2(300, 225),
		[Vector2(175, 500), Vector2(300, 500), Vector2(425, 530)],
		[Vector2(120, 500), Vector2(480, 500), Vector2(300, 640), Vector2(300, 540)], 2]]
const DOCK_LIMIT_SEC := 300.0
# Station keys that seed the flank rock: the test location and keys like generated hideouts.
const ROCK_SEEDS := ["test_hub/corsair_2#0", "sys_00054/hideout_1#0", "sys_00120/hideout_1#0",
		"sys_00311/hideout_1#0", "sys_01042/hideout_1#0", "sys_07777/hideout_1#0"]

var _fail := 0
var _shots := ""
var _layout: Array = LAYOUTS[0]   # `-- --flank` picks the second


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--flank" in args:
		_layout = LAYOUTS[1]
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		await _pictures()
		return
	await _check()
	print("[CorsairCoveCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[CorsairCoveCheck] %s: %s" % ["ok  " if ok else "FAIL", what])


func _check() -> void:
	var def := LocationDirectory.get_definition(StringName(_layout[0]))
	var st_entry: Array = LocationSpawner.tables_of(def).filter(func(e: Dictionary) -> bool: return e.type == "station")
	_expect(st_entry.size() == 1 and String(st_entry[0].get("station_id")) == String(_layout[1]),
			"%s takes the fixed layout (%s)" % [_layout[0], st_entry.map(func(e: Dictionary) -> Variant: return e.get("station_id"))])

	LocationEventBus.of(self)   # the first use installs the instance services
	await get_tree().physics_frame
	await get_tree().physics_frame
	var svc := get_node_or_null("DockingService") as DockingService
	var rec := Session.local_record()
	var st := Station.build(self, ContentRegistry.get_station(_layout[1]), Vector3.ZERO, "Station_cove", String(_layout[0]) + "#0")
	st.station_key = KEY
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Plan points to world: the core centre is at the world origin.
	var mid: Vector2 = _layout[2]
	var solid: Array = _layout[3]
	var open: Array = _layout[4]
	var hit := func(p: Vector2) -> bool:
		var q := PhysicsPointQueryParameters3D.new()
		q.position = Vector3(p.x - mid.x, 0.0, p.y - mid.y)
		return get_world_3d().direct_space_state.intersect_point(q).any(func(r: Dictionary) -> bool: return r.collider == st)
	_expect(solid.all(hit), "the rock and the structures are solid")
	_expect(not open.any(hit), "the lanes and the space round the rock are open")
	if int(_layout[5]) == 2:
		for key: String in ROCK_SEEDS:
			await _check_rock(key)
	var berths := st.landing_berths()
	_expect(berths.size() == int(_layout[5]) and berths.all(func(b: Dictionary) -> bool: return b["reachable"]),
			"%d reachable berths (holds %s)" % [berths.size(), berths.map(func(b: Dictionary) -> Vector3: return b["hold"])])

	# Real flight from behind the rock.
	var factory := ShipFactory.new()
	add_child(factory)
	var ships: Array[Ship] = []
	for k in 2:
		var leader := k == 0
		var s := factory.spawn_ship("axum-fighter-1", "axum_fighter_interceptor" if leader else "axum_fighter_patrol",
				Vector3(-200.0 + k * 150.0, 0, -900), "independent", leader, {}, "default" if leader else "fleet_default", self) as Ship
		s.owner_peer = rec.peer_id
		if not leader:
			s.add_to_group("player_fleet")
		ships.append(s)
	for _f in 3:
		await get_tree().physics_frame
	rec.set_controlled(ships[0])
	rec.pilot = true
	GameEventBus.request_tactical_add_to_escort.emit(ships[1].net_id)
	await get_tree().physics_frame
	var ids: Array = ships.map(func(s: Ship) -> int: return s.net_id)
	GameEventBus.request_dock.emit(KEY)
	var frames := 0
	var tps := Engine.physics_ticks_per_second
	while not ids.all(func(id: int) -> bool: return svc.state_of(id) == &"DOCKED") and frames < DOCK_LIMIT_SEC * tps:
		await get_tree().physics_frame
		frames += 1
	_expect(ids.all(func(id: int) -> bool: return svc.state_of(id) == &"DOCKED"),
			"leader and escort fly from behind the rock and dock in %.0f s (%s)" % [float(frames) / tps, ids.map(func(id: int) -> StringName: return svc.state_of(id))])
	var free := {}
	GameEventBus.dock_state_changed.connect(func(id: int, state: StringName, _info: Dictionary) -> void:
		if state == &"free":
			free[id] = true)
	GameEventBus.request_undock.emit([])
	frames = 0
	while free.size() < 2 and frames < 150 * tps:
		await get_tree().physics_frame
		frames += 1
	_expect(free.size() == 2, "both undock in %.0f s" % (float(frames) / tps))


## The flank layout for one seed: the rock is the game's generated asteroid, much larger than the base,
## it stops at the back of the base, and every strut ends on its real surface.
func _check_rock(key: String) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.position = Vector3(20000, 0, 0)   # clear of the docking station
	var st := Station.build(holder, ContentRegistry.get_station(_layout[1]), Vector3.ZERO, "Station_rock", key)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var core: StationModuleDefinition = st.layout.modules[0]["def"]
	var mi := st.module_node(0).get_node("AsteroidRock") as MeshInstance3D
	var same := mi.mesh == AsteroidMeshBuilder.large_mesh(key, StarField.get_galaxy_seed())
	var cs := st.get_node("RockShape") as CollisionShape3D
	var lo := Vector3.ONE * INF
	var hi := -lo
	var front := -INF   # farthest the surface comes toward the base, over the base's width and heights
	var half := core.rock_face_width_m * 0.5
	for v: Vector3 in (cs.shape as ConcavePolygonShape3D).get_faces():
		var p := cs.transform * v   # module space of the core (cell 0, no turn)
		lo = lo.min(p)
		hi = hi.max(p)
		if absf(p.x - core.rock_face.x) <= half and p.y >= core.rock_face_heights.x and p.y <= core.rock_face_heights.y:
			front = maxf(front, p.z)
	var braces := st.module_node(0).find_children("Brace_*", "Node3D", false, false)
	var worst := 0.0   # strut end against a physics ray on the collision shape
	var longest := 0.0
	var others := st.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D and n != cs)
	for o: CollisionShape3D in others:   # the strut ends are tested against the rock alone
		o.disabled = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	for brace: Node3D in braces:
		var length := float(brace.get_meta(&"surface_m"))
		longest = maxf(longest, length)
		var from := brace.global_position
		var dir := -brace.global_basis.z
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (length + 50.0))
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		worst = maxf(worst, absf(from.distance_to(r.position) - length) if r.get("collider") == st else INF)
	for o: CollisionShape3D in others:
		o.disabled = false
	var mid := st.to_global(mi.position)
	var q2 := PhysicsRayQueryParameters3D.create(mid + Vector3(0, 0, -900), mid)
	var solid: bool = get_world_3d().direct_space_state.intersect_ray(q2).get("collider") == st
	_expect(same and solid, "%s: the rock is large_mesh of the key, with collision" % key)
	_expect(front <= core.rock_face.z and front > core.rock_face.z - 5.0,
			"%s: the surface meets the base and buries none of it (%.1f m short of the back edge)" % [key, core.rock_face.z - front])
	_expect(braces.size() == core.rock_braces.size() and worst < 0.5,
			"%s: %d of %d struts and gangways end on the surface (worst %.2f m off, longest %.0f m)" % [key, braces.size(), core.rock_braces.size(), worst, longest])
	_expect(hi.x - lo.x >= core.rock_face_width_m * 1.4 and hi.z - lo.z >= core.rock_face_width_m * 1.2,
			"%s: rock %.0f x %.0f x %.0f m against a %.0f m base" % [key, hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, core.rock_face_width_m])
	_expect(st.landing_berths().all(func(b: Dictionary) -> bool: return b["reachable"]), "%s: both berth lanes are clear" % key)
	holder.queue_free()
	await get_tree().physics_frame


# ─── Pictures (windowed) ─────────────────────────────────────────────────────

func _pictures() -> void:
	DirAccess.make_dir_recursive_absolute(_shots)
	add_child((load("res://Main.tscn") as PackedScene).instantiate())
	await _wait(4.0)
	await _shot("game_0_hub")
	GameEventBus.request_warp.emit(StringName(_layout[0]))
	var at := func() -> String:
		var sh := PlayerState.get_active_ship()
		var inst := sh.get_parent() as LocationInstance if sh != null and sh.is_inside_tree() else null
		return String(inst.definition.id) if inst != null else ""
	var w := 0.0
	while at.call() != String(_layout[0]) and w < 120.0:
		await _wait(2.0)
		w += 2.0
	await _wait(8.0)   # arrival flown out
	print("[CorsairCoveCheck] at %s after %.0f s" % [at.call(), w])
	var ship := PlayerState.get_active_ship()
	var station: Station = EntityRegistry.of(ship).query(&"station")[0]
	var si := OS.get_cmdline_user_args().find("--seed")
	if si >= 0:   # picture of another seed: the same layout, built again with that key
		var parent := station.get_parent() as Node3D
		var key_now := station.station_key
		var at_pos := station.nav_center()
		station.free()
		station = Station.build(parent, ContentRegistry.get_station(_layout[1]), at_pos, "Station_0", OS.get_cmdline_user_args()[si + 1])
		station.station_key = key_now
	var key := station.station_key
	ship.hull_max = 1.0e9   # picture run only: the guards stay, the test ship lives
	ship.hull_hp = ship.hull_max
	await _shot("game_1_in_location")
	GameEventBus.request_dock.emit(key)
	var docked := [false]
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false) and state == &"docked":
			docked[0] = true)
	for _z in 12:   # farthest pilot zoom
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var t := 0.0
	var n := 2
	while not docked[0] and t < 60.0:
		await _wait(6.0)
		t += 6.0
		await _shot("game_%d_flight" % n)
		n += 1
	print("[CorsairCoveCheck] docked %s after %.0f s" % [docked[0], t])
	await _wait(3.0)
	await _shot("game_docked")
	_action(&"station_overview")
	await _wait(3.0)
	await _shot("game_overview")

	# Own camera straight down, and one tilted, over the rock; the HUD stays off these.
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var cam := get_viewport().get_camera_3d()   # the game camera, taken over for the pictures
	cam.set_process(false)
	cam.set_physics_process(false)
	var mid := station.nav_center()
	for view: Array in [["above", 800.0, 1.0], ["tilt", 480.0, 520.0], ["cove", 260.0, 560.0], ["eyes", 260.0, 110.0]]:
		var far := 1.0 if _layout[5] == 1 or view[0] == "cove" else 1.45   # the flank layout is longer
		cam.global_position = mid + Vector3(0, view[1], view[2]) * far
		cam.look_at(mid + Vector3(0, 0, (90 if _layout[5] == 1 else 250) if view[0] == "cove" else 0), Vector3(0, 0, -1))
		await _wait(1.0)
		await _shot("top_%s" % view[0])
	get_tree().quit(0)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("[CorsairCoveCheck] shot %s" % name)


func _wheel(button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	Input.parse_input_event(ev)


func _action(name: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)
