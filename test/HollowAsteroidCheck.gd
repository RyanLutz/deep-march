extends Node3D

## Hollow asteroid hideouts (system-hollow_asteroid.md). Headless:
## Godot --headless --path . res://test/HollowAsteroidCheck.tscn [-- --only shell|dock|gate|sizes]
## Shell: same key same pieces, each piece closed with black cut faces, sector shapes, rock colour of the
## system, solid ring and open entry, cap fade. Dock: ring layout (back edges on one ring, arms into the
## wall, sky bridges broken at the gap), floor parts, berths inside, a path through the entry, a leader
## and an escort from behind the rock dock by thrust and undock out of the shell. Gate: opens for a friend
## and a dock grant, stays shut to an enemy, a shot destroys it and it stays open. Sizes: medium and large
## build, hideout layouts in the faction lists.

const SMALL := &"corsair_hollow_small"
const GATED := &"independent_hollow_medium"
const LARGE := &"rust_hollow_large"
const KEY_SMALL := "test_hub/hollow_1#0"
const KEY_GATED := "test_hub/hollow_2#0"
const KEY_LARGE := "test_hub/hollow_3#0"
const DOCK_LIMIT_SEC := 300.0

var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--only") + 1] if args.has("--only") and args.find("--only") + 1 < args.size() else ""
	LocationEventBus.of(self)   # the first use installs the instance services
	await get_tree().physics_frame
	await get_tree().physics_frame
	if only in ["", "shell"]:
		await _check_shell()
	if only in ["", "dock"]:
		await _check_dock()
	if only in ["", "gate"] and ContentRegistry.get_station(GATED) != null:
		await _check_gate()
	if only in ["", "sizes"] and ContentRegistry.get_station(LARGE) != null:
		await _check_sizes()
	print("[HollowAsteroidCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[HollowAsteroidCheck] %s: %s" % ["ok  " if ok else "FAIL", what])


func _build(id: StringName, key: String, at := Vector3.ZERO) -> Station:
	var st := Station.build(self, ContentRegistry.get_station(id), at, "Station_" + key.replace("/", "_"), key)
	st.station_key = key
	return st


## A hash of every piece's faces.
static func _shell_hash(built: Dictionary) -> int:
	var names: Array = built["faces"].keys()
	names.sort()
	var h := 0
	for n: String in names:
		h = hash([h, n, var_to_bytes(built["faces"][n])])
	return h


# ─── Shell (H1) ──────────────────────────────────────────────────────────────

func _check_shell() -> void:
	var sdef := ContentRegistry.get_station(SMALL)
	var p := HollowRock.params(sdef)
	var seed := StarField.get_galaxy_seed()
	var a := _shell_hash(AsteroidMeshBuilder.hollow_collect(AsteroidMeshBuilder.hollow_request(KEY_SMALL, seed, p)))
	var data := AsteroidMeshBuilder.build_hollow(hash([seed, KEY_SMALL, "/hollow"]) & 0x7fffffff, AsteroidMeshBuilder.config(), p)
	var again := {"faces": {}}
	for n: String in data:
		again["faces"][n] = data[n]["faces"]
	var other := _shell_hash(AsteroidMeshBuilder.hollow_collect(AsteroidMeshBuilder.hollow_request("sys_00054/hideout_1#0", seed, p)))
	_expect(a == _shell_hash(again) and a != other, "same key and seed give the same shell (a second build matches), another key another shell")

	# Closed: each piece on its own is a closed solid (every edge used an even number of times; surface
	# nets can join two sheets on one edge). Cut faces are in their own surface.
	var built := AsteroidMeshBuilder.hollow_collect(AsteroidMeshBuilder.hollow_request(KEY_SMALL, seed, p))
	var open := 0
	var tris := 0
	var cut_pieces := 0
	for n: String in built["faces"]:
		var edges := {}
		var f: PackedVector3Array = built["faces"][n]
		tris += f.size() / 3
		for t in range(0, f.size(), 3):
			for k in 3:
				var u := _q(f[t + k])
				var v := _q(f[t + (k + 1) % 3])
				var key := [u, v] if u < v else [v, u]
				edges[key] = int(edges.get(key, 0)) + 1
		open += edges.values().filter(func(c: int) -> bool: return c % 2 == 1).size()
		var m: ArrayMesh = built["meshes"][n]
		for k in m.get_surface_count():
			if m.surface_get_name(k) == "cut":
				cut_pieces += 1
	var names: Array = built["meshes"].keys()
	var want := ["top", "bottom"]
	for i in 8:
		if String(sdef.hollow_sectors[i].get("kind", "rock")) != "gap":
			want.append("s%d" % i)
	_expect(open == 0 and cut_pieces == names.size(), "each piece is a closed solid with black cut faces: %d triangles, %d open edges, %d of %d pieces with a cut surface" % [tris, open, cut_pieces, names.size()])
	_expect(want.all(func(n: String) -> bool: return names.has(n)),
			"pieces: top cap, bottom cap and the 7 ring sectors that are not the gap (%s)" % [names])

	var st := _build(SMALL, KEY_SMALL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var shapes := st.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("SectorShape_"))
	var kinds: Array = st.hollow["kinds"]
	var solid := kinds.filter(func(k: String) -> bool: return k in ["rock", "station"]).size()
	_expect(shapes.size() == solid and not st.has_node("SectorShape_2"),
			"one collision shape per rock or station sector (%d), none for the gap" % shapes.size())
	var system := String(LocationDirectory.system_of(StringName(KEY_SMALL.get_slice("#", 0))))
	var rock := AsteroidMeshBuilder.rock_color(system, seed)
	_expect(st.hollow.get("rock_color") == rock and rock != AsteroidMeshBuilder.rock_color("sys_00054", seed),
			"the rock takes the system rock colour of %s (%s)" % [system, rock])
	var cap_mesh := (st.get_node("HollowRock/Cap") as MeshInstance3D).mesh
	var mats_ok := st.get_node("HollowRock/Floor") is MeshInstance3D and cap_mesh.get_surface_count() == 2
	for k in cap_mesh.get_surface_count():
		mats_ok = mats_ok and cap_mesh.surface_get_material(k) == (HollowRock.cut_material() if cap_mesh.surface_get_name(k) == "cut" else HollowRock.material())
	_expect(mats_ok, "rock drawn with the asteroid shader (hollow variant), cut faces flat black")

	# Rays on the play plane from outside to the centre: rock sectors stop them, the gap does not.
	var space := get_world_3d().direct_space_state
	var c := st.nav_center()
	var hits := []
	for i in 8:
		var th := i * TAU / 8.0
		var from := c + Vector3(cos(th), 0.0, sin(th)) * (st.nav_radius + 100.0)
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, c))
		hits.append(r.get("collider") == st)
	_expect(hits.count(true) == 7 and not hits[2], "rays into the centre: 7 sectors stop them, the gap sector is open (%s)" % [hits])
	var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3(0, 400, 0), c))
	_expect(up.is_empty(), "the caps have no collision")

	# Cap fade (client view): inside, docked and outside.
	var ship := ShipFactory.new()
	add_child(ship)
	var probe := Node3D.new()
	add_child(probe)
	PlayerState.active_ship = null
	st._fade_cap(10.0)
	var closed := st._cap_fade
	PlayerState.docked_at = st.station_key
	st._fade_cap(10.0)
	var docked := st._cap_fade
	PlayerState.docked_at = ""
	st._fade_cap(10.0)
	_expect(closed == 1.0 and docked == 0.0 and st._cap_fade == 1.0 and not st._local_inside(),
			"the top cap is solid from outside, fades out while docked here and back in after (%.1f %.1f %.1f)" % [closed, docked, st._cap_fade])
	ship.queue_free()
	probe.queue_free()
	st.queue_free()
	await get_tree().physics_frame


static func _q(v: Vector3) -> Vector3i:
	return Vector3i(roundi(v.x * 1e5), roundi(v.y * 1e5), roundi(v.z * 1e5))


# ─── Station parts and docking (H2) ──────────────────────────────────────────

func _check_dock() -> void:
	var st := _build(SMALL, KEY_SMALL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var c := st.nav_center()
	var cav := float(st.hollow["cavity_r"])
	var unit: float = ContentRegistry.get_station_config().grid_unit
	var ring: Dictionary = st.hollow["ring"]
	var r_back := float(ring.get("r_back", 0.0))
	var wall_ok := 0
	var wall_n := 0
	var floor_ok := 0
	var floor_n := ContentRegistry.get_station(SMALL).hollow_floor.size()
	var boxes: Array = []   # [inverse xform, size] of the wall parts
	for i in range(1, st.layout.modules.size()):
		var def: StationModuleDefinition = st.layout.modules[i]["def"]
		var xf := st.transform * st.module_transform(i)
		var size := Vector3(def.size_cells.x, 0, def.size_cells.z) * unit
		var mid := xf * (size * 0.5)
		var back := xf * Vector3(size.x * 0.5, 0, 0)
		if xf.origin.y > -1.0:   # a wall part: its back edge on the ring, its middle nearer the centre, facing it
			wall_n += 1
			boxes.append([xf.affine_inverse(), size])
			var r := Vector2(back.x - c.x, back.z - c.z).length()
			var faces_in := xf.basis.z.dot((c - back).normalized()) > 0.95
			if absf(r - r_back) < 1.0 and r_back < cav and Vector2(mid.x - c.x, mid.z - c.z).length() < r and faces_in:
				wall_ok += 1
		elif xf.origin.y < -float(st.hollow["band_m"]):
			floor_ok += 1
	var wall_want := ContentRegistry.get_station(SMALL).hollow_sectors.filter(func(x: Dictionary) -> bool:
		return x["kind"] == "station" and not (x.get("modules", []) as Array).is_empty()).size()
	_expect(wall_n == wall_want and wall_ok == wall_n, "%d of %d wall parts with their back edge on one ring (%.0f m), facing the centre" % [wall_ok, wall_n, r_back])
	var arms: Array = ring.get("arms", [])
	var arms_ok := arms.filter(func(x: Array) -> bool:
		var e := st.transform * (x[1] as Vector3)
		var d := Vector2(e.x - c.x, e.z - c.z).length()
		return d >= float(x[2]) + HollowRock.config().arm_embed_m - 0.5).size()
	_expect(arms.size() == wall_n and arms_ok == arms.size() and st.get_node_or_null("HollowArms") is MultiMeshInstance3D,
			"%d of %d arms reach %.0f m into the wall" % [arms_ok, arms.size(), HollowRock.config().arm_embed_m])
	# Sky bridges: 7 modules round the ring, the pair across the gap has none: 6 bridges; each end inside a module.
	var bridges: Array = ring.get("bridges", [])
	var ends_in := 0
	for br: Array in bridges:
		for e: Vector3 in br:
			for bx: Array in boxes:
				var l: Vector3 = (bx[0] as Transform3D) * (st.transform * e)
				var sz: Vector3 = bx[1]
				if l.x > -0.5 and l.x < sz.x + 0.5 and l.z > -0.5 and l.z < sz.z + 0.5:
					ends_in += 1
					break
	var gap_axis := Vector3(0, 0, 1)
	var none_over_gap := bridges.all(func(x: Array) -> bool:
		return (st.transform * (((x[0] as Vector3) + (x[1] as Vector3)) * 0.5) - c).normalized().dot(gap_axis) < 0.9)
	_expect(bridges.size() == wall_n - 1 and ends_in == bridges.size() * 2 and none_over_gap and st.get_node_or_null("HollowBridges") is MultiMeshInstance3D,
			"%d sky bridges join the modules into a ring broken at the gap; %d of %d ends inside a module" % [bridges.size(), ends_in, bridges.size() * 2])
	_expect(floor_ok == floor_n, "%d of %d decorations on the cavity floor, below the ring band" % [floor_ok, floor_n])
	var berths := st.landing_berths()
	_expect(berths.size() == 1 and berths[0]["reachable"] and st.inside_hollow(berths[0]["mouth"]) and st.inside_hollow(berths[0]["hold"]),
			"the pier berth is reachable, hold and lane mouth in the cavity (%s)" % [berths.map(func(b: Dictionary) -> Vector3: return b["hold"])])
	var services := st.services(ContentRegistry.get_station_config().service_functions)
	_expect(services.has(&"market"), "the hideout trades (services %s)" % [services])

	# The path from behind the rock to the berth goes through the entry and never through rock.
	var obs := GroupPath.obstacles(EntityRegistry.of(st), 0.0)
	var behind := c + Vector3(0, 0, -1200)
	var path := GroupPath.plan(behind, berths[0]["mouth"], obs, 40.0, 6)
	var bad := _rock_crossings(st, behind, path)
	var gap_dir := Vector3(0, 0, 1)   # sector 2 of 8
	var through := path.size() >= 2 and (path[path.size() - 2] - c).normalized().dot(gap_dir) > 0.9
	_expect(bad == 0 and through, "path from behind the rock enters by the gap (%d points, %d in rock)" % [path.size(), bad])
	var out_path := GroupPath.plan(berths[0]["hold"], behind, obs, 40.0, 6)
	_expect(_rock_crossings(st, berths[0]["hold"], out_path) == 0, "path out of the cavity leaves by the gap")

	# Real flight: a leader and an escort from behind the rock dock in the cavity, then undock out.
	var svc := get_node_or_null("DockingService") as DockingService
	var rec := Session.local_record()
	var factory := ShipFactory.new()
	add_child(factory)
	var ships: Array[Ship] = []
	for k in 2:
		var leader := k == 0
		var s := factory.spawn_ship("axum-fighter-1", "axum_fighter_interceptor" if leader else "axum_fighter_patrol",
				c + Vector3(-150.0 + k * 150.0, 0, -900), "independent", leader, {}, "default" if leader else "fleet_default", self) as Ship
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
	var bumps := [0]
	for s in ships:
		s.body_entered.connect(func(b: Node) -> void:
			if b == st:
				bumps[0] += 1)
		s.contact_monitor = true
		s.max_contacts_reported = 4
	GameEventBus.request_dock.emit(st.station_key)
	var frames := 0
	var tps := Engine.physics_ticks_per_second
	var cavity_seen := {}
	while not ids.all(func(id: int) -> bool: return svc.state_of(id) == &"DOCKED") and frames < DOCK_LIMIT_SEC * tps:
		await get_tree().physics_frame
		frames += 1
		for s in ships:
			if is_instance_valid(s) and st.inside_hollow(s.global_position):
				cavity_seen[s.net_id] = true
	_expect(ids.all(func(id: int) -> bool: return svc.state_of(id) == &"DOCKED") and cavity_seen.size() == 2,
			"leader and escort fly from behind the rock through the gap and dock inside in %.0f s (%s)" % [float(frames) / tps, ids.map(func(id: int) -> StringName: return svc.state_of(id))])
	_expect(bumps[0] == 0, "no ship touched the rock on the way in (%d contacts)" % bumps[0])
	var free := {}
	var outside := {}
	GameEventBus.dock_state_changed.connect(func(id: int, state: StringName, _info: Dictionary) -> void:
		if state == &"free":
			free[id] = true
			var s := EntityRegistry.of(st).get_entity(id) as Node3D
			if s != null and s.global_position.distance_to(c) > st.nav_radius:
				outside[id] = true)
	GameEventBus.request_undock.emit([])
	frames = 0
	while free.size() < 2 and frames < 150 * tps:
		await get_tree().physics_frame
		frames += 1
	_expect(free.size() == 2 and outside.size() == 2, "both undock and leave the shell by the gap in %.0f s (%d outside)" % [float(frames) / tps, outside.size()])
	for s in EntityRegistry.of(st).query(&"ship"):
		s.queue_free()
	st.queue_free()
	factory.queue_free()
	await get_tree().physics_frame


## Path points (and points between them) that lie in the ring rock: inside the nav circle, outside the
## cavity, and not in an entry sector.
static func _rock_crossings(st: Station, from: Vector3, path: PackedVector3Array) -> int:
	var c := st.nav_center()
	var w := TAU / int(st.hollow["segments"])
	var n := 0
	var at := from
	for p in path:
		for k in 20:
			var q := at.lerp(p, k / 20.0)
			var d := Vector2(q.x - c.x, q.z - c.z)
			if d.length() < st.nav_radius - 30.0 and d.length() > float(st.hollow["cavity_r"]) - 10.0:
				var sector := int(fposmod(atan2(d.y, d.x) + w * 0.5, TAU) / w) % int(st.hollow["segments"])
				var off := absf(wrapf(atan2(d.y, d.x) - sector * w, -PI, PI))
				if not String(st.hollow["kinds"][sector]) in ["gap", "gate"] or off > w * 0.42:
					n += 1
		at = p
	return n


# ─── Gates (H3) ──────────────────────────────────────────────────────────────

func _check_gate() -> void:
	var at := Vector3(30000, 0, 0)
	var st := _build(GATED, KEY_GATED, at)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var gates: Array = st.find_children("Gate_*", "HollowGate", false, false)
	_expect(gates.size() == 1, "one gate on the medium layout (%d)" % gates.size())
	if gates.is_empty():
		st.queue_free()
		return
	var g := gates[0] as HollowGate
	var cfg := HollowRock.config()
	var c := st.nav_center()
	var dir := (g.global_position - c).normalized()
	var outside := c + dir * (st.nav_radius + 250.0)
	var changes: Array = []
	LocationEventBus.of(st).hollow_gate_changed.connect(func(k: String, i: int, s: StringName) -> void: changes.append([k, i, s]))
	var settle := func(sec: float) -> void:
		for _f in int(sec * Engine.physics_ticks_per_second):
			await get_tree().physics_frame
	var factory := ShipFactory.new()
	add_child(factory)
	var enemy := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", outside, "corsair_fleet", false, {}, "default", self) as Ship
	enemy.freeze = true
	await settle.call(1.0)
	_expect(g.state == &"shut" and _gate_blocks(st, g, outside, c), "an enemy at the gate: it stays shut and blocks the entry (%s)" % g.state)
	var friend := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", outside + dir.cross(Vector3.UP) * 60.0, "independent", false, {}, "default", self) as Ship
	friend.freeze = true
	await settle.call(cfg.gate_door_sec + 1.0)
	_expect(g.state == &"open" and g.door_open >= 1.0 and not _gate_blocks(st, g, outside, c),
			"a friend at the gate: it opens and the entry is clear (%s, doors %.2f)" % [g.state, g.door_open])
	friend.queue_free()
	await settle.call(cfg.gate_close_delay_sec + cfg.gate_door_sec + 1.0)
	_expect(g.state == &"shut" and _gate_blocks(st, g, outside, c), "the friend gone: it shuts again after the delay (%s)" % g.state)
	LocationEventBus.of(st).request_dock_goal.emit(enemy.net_id, {"station_key": st.station_key})
	await settle.call(1.0)
	_expect(g.state == &"open", "a ship with docking permission opens it (%s)" % g.state)
	LocationEventBus.of(st).request_dock_goal.emit(enemy.net_id, {})
	await settle.call(cfg.gate_close_delay_sec + cfg.gate_door_sec + 1.0)
	_expect(g.state == &"shut", "permission gone: it shuts (%s)" % g.state)
	_expect(changes.size() >= 4 and changes.all(func(x: Array) -> bool: return x[0] == st.station_key and x[1] == g.index),
			"each change goes out as hollow_gate_changed (%d)" % changes.size())
	var shots := 0
	while g.state != &"destroyed" and shots < 2000:
		LocationEventBus.of(st).projectile_impact.emit(g.global_position, "autocannon_shell-large", enemy.net_id, g, Vector3.UP, Vector3.ZERO, 1.0, 0)
		shots += 1
	await settle.call(cfg.gate_door_sec + 1.0)
	_expect(g.state == &"destroyed" and not _gate_blocks(st, g, outside, c), "weapon fire destroys it after %d hits and the entry is open" % shots)
	await settle.call(cfg.gate_close_delay_sec + 1.0)
	_expect(g.state == &"destroyed" and is_instance_valid(enemy), "it stays open, the enemy can pass (%s)" % g.state)
	enemy.queue_free()

	# A friend docks through the gate by thrust: the gate opens on the dock grant and lets it in.
	var g2 := _build(GATED, KEY_GATED + "b", at + Vector3(0, 0, 6000))
	await settle.call(0.2)
	var gate2 := g2.find_children("Gate_*", "HollowGate", false, false)[0] as HollowGate
	var c2 := g2.nav_center()
	var dir2 := (gate2.global_position - c2).normalized()
	var svc := get_node_or_null("DockingService") as DockingService
	var rec := Session.local_record()
	var s := factory.spawn_ship("axum-fighter-1", "axum_fighter_interceptor", c2 + dir2 * 1300.0, "independent", true, {}, "default", self) as Ship
	s.owner_peer = rec.peer_id
	await settle.call(0.1)
	rec.set_controlled(s)
	rec.pilot = true
	var bumps := [0]
	s.contact_monitor = true
	s.max_contacts_reported = 4
	s.body_entered.connect(func(b: Node) -> void:
		if b == g2 or b is HollowGate:
			bumps[0] += 1)
	var was_open := [false]
	var sid := s.net_id
	GameEventBus.request_dock.emit(g2.station_key)
	var frames := 0
	var tps := Engine.physics_ticks_per_second
	while svc.state_of(sid) != &"DOCKED" and frames < DOCK_LIMIT_SEC * tps:
		await get_tree().physics_frame
		frames += 1
		if gate2.state == &"open":
			was_open[0] = true
	_expect(svc.state_of(sid) == &"DOCKED" and was_open[0] and bumps[0] == 0,
			"a ship flies through the opened gate and docks inside in %.0f s (%s, %d contacts)" % [float(frames) / tps, svc.state_of(sid), bumps[0]])
	if is_instance_valid(s):
		s.queue_free()
	g2.queue_free()
	st.queue_free()
	factory.queue_free()
	await get_tree().physics_frame


## A ray at the play plane from outside to the cavity centre is stopped at the gate.
func _gate_blocks(st: Station, g: HollowGate, from: Vector3, c: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, c)
	var hit := st.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit["collider"] == g


# ─── Sizes and generation (H4) ───────────────────────────────────────────────

func _check_sizes() -> void:
	var cfg := HollowRock.config()
	var made := {}
	for id: StringName in [GATED, LARGE]:
		var def := ContentRegistry.get_station(id)
		var st := _build(id, KEY_LARGE if id == LARGE else KEY_GATED, Vector3(-30000, 0, 0))
		await get_tree().physics_frame
		var info := cfg.size_info(def.hollow_size)
		var gates := st.find_children("Gate_*", "HollowGate", false, false).size()
		var want_gates := def.hollow_sectors.filter(func(x: Dictionary) -> bool: return x["kind"] == "gate").size()
		var parts := st.layout.modules.size() - 1
		var want_parts := def.hollow_floor.size()
		for sec: Dictionary in def.hollow_sectors:
			want_parts += (sec.get("modules", []) as Array).size() + (1 if sec["kind"] == "gate" else 0)
		made[id] = st.nav_radius
		_expect(int(st.hollow["segments"]) == int(info["segments"]) and def.hollow_sectors.size() == int(info["segments"])
				and gates == want_gates and parts == want_parts and st.landing_berths().all(func(b: Dictionary) -> bool: return b["reachable"]),
				"%s (%s): %d sectors, %d gates, %d parts, nav radius %.0f m, %d berths reachable" % [id, def.hollow_size, int(st.hollow["segments"]), gates, parts, st.nav_radius, st.landing_berths().size()])
		st.queue_free()
		await get_tree().physics_frame
	_expect(made.get(LARGE, 0.0) > made.get(GATED, 0.0), "the large shell is larger than the medium one")
	# Hideout layouts in the faction lists, and guards start outside the shell.
	var listed := 0
	for f: StringName in [&"corsair_fleet", &"rust_warlords"]:
		for sid: StringName in ContentRegistry.get_faction(String(f)).hideout_stations:
			var sd := ContentRegistry.get_station(sid)
			if sd != null and sd.hollow_size != &"":
				listed += 1
	_expect(listed == 1, "only the small hollow layout generates (%d)" % listed)
	var def3: LocationDefinition = null
	for d in ContentRegistry.get_locations_for_system(&"test_hub"):
		if d.id == &"test_hub/hollow_3":
			def3 = d
	var outer := float(cfg.size_info(&"large")["outer_radius_m"])
	var ok := def3 != null
	for e: Dictionary in LocationSpawner.tables_of(def3) if ok else []:
		if String(e.get("type", "")) == "ships" and float(e.get("min_radius", 0.0)) <= outer:
			ok = false
	_expect(ok, "the guards of test_hub/hollow_3 start outside the shell (min radius > %.0f m)" % outer)
