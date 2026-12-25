extends Node

## Collapsed ancient gate (system-sites_ancient_gate.md §6.4). Headless: every folded shard sends a ship to its partner
## with the same speed and a clear exit; cruise passes; ships slow down and shots are late in the time zone.
## Godot --headless --path . res://test/AncientFoldCheck.tscn

var _fail := 0
var _factory: ShipFactory
var _inst: LocationInstance
var _hits: Array = []


func _ready() -> void:
	var def := (LocationDirectory.get_definition(&"test_hub/deep_space_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_fold"
	def.sites.assign([{"site_id": &"ancient_ruin", "position": Vector3.ZERO, "heading_deg": 30.0, "owner": &""}])
	_inst = LocationInstance.create(self, def, LocationDirectory.config())
	_inst.set_state(LocationInstance.State.ACTIVE)
	await get_tree().process_frame
	LocationSpawner.run(_inst, LocationSpawner.tables_of(def), RandomNumberGenerator.new(), null, 1000, 0)
	_factory = ShipFactory.new()
	add_child(_factory)
	var body: SiteBody = _inst.registry.query(&"asteroid").filter(func(n: Node) -> bool: return n is SiteBody)[0]
	var ends: Array = (body.get_node("Fold") as AncientFold)._ends
	_expect(ends.size() == 6, "three pairs (%d ends)" % ends.size())
	for i in ends.size():
		var from: Vector3 = body.to_global(ends[i][0])
		var to: Vector3 = body.to_global(ends[i ^ 1][0])
		var bad := 0
		for k in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
			var s := await _ship(from - dir * 40.0)
			s.linear_velocity = dir * 150.0
			var before := 150.0   # one tick of slow time at the exit can take about 10 %
			for f in 20:
				before = s.linear_velocity.length()
				await get_tree().physics_frame
				if s.has_meta(&"fold_ms"):
					break
			var near := s.global_position.distance_to(to)
			var speed := s.linear_velocity.length()
			var turn := float(ends[i ^ 1][1]) - float(ends[i][1])
			var straight := s.linear_velocity.normalized().dot(dir.rotated(Vector3.UP, turn))
			var q := PhysicsTestMotionParameters3D.new()
			q.from = s.global_transform
			if not s.has_meta(&"fold_ms") or near > 60.0 or absf(speed - before) > before * 0.12 or straight < 0.95 \
					or PhysicsServer3D.body_test_motion(s.get_rid(), q):
				bad += 1
				print("[AncientFoldCheck]   end %d dir %d: folded %s, %.0f m from partner, speed %.0f, straight %.2f" % [i, k, s.has_meta(&"fold_ms"), near, speed, straight])
			s.queue_free()
			await get_tree().physics_frame
		_expect(bad == 0, "end %d: 8 directions come out at the partner, same speed, clear exit (%d bad)" % [i, bad])
	var c := await _ship(body.to_global(ends[0][0]))
	c.collision_layer = 0
	c.remove_meta(&"fold_ms")
	c.global_position = body.to_global(ends[0][0])
	for f in 3:
		await get_tree().physics_frame
	_expect(not c.has_meta(&"fold_ms"), "a ship in cruise is not folded")
	c.queue_free()

	var a := await _ship(body.to_global(Vector3(-150, 0, 40)))
	var b := await _ship(Vector3(4000, 0, 0))
	a.linear_velocity = Vector3(0, 0, -60)
	b.linear_velocity = Vector3(0, 0, -60)
	for f in 20:
		await get_tree().physics_frame
	_expect(a.linear_velocity.length() < b.linear_velocity.length() * 0.6 and a.linear_velocity.length() > 0.5,
			"slow time: ship at %.0f m/s inside, %.0f m/s outside" % [a.linear_velocity.length(), b.linear_velocity.length()])
	_inst.bus.projectile_impact.connect(func(_p: Vector3, _w: String, _o: int, t: Node) -> void: _hits.append([t, Engine.get_physics_frames()]))
	var t0 := Engine.get_physics_frames()
	for s: Ship in [a, b]:
		s.freeze = true
		_inst.bus.request_spawn_dumb.emit(s.global_position + Vector3(0, 0, 70), Vector3(0, 0, -300), 5.0, "autocannon-small", 0)
	for f in 90:
		await get_tree().physics_frame
	var fa := _frames(a, t0)
	var fb := _frames(b, t0)
	_expect(fa > fb * 1.3 and fb > 0, "slow time: shot needs %d frames inside, %d outside" % [fa, fb])
	print("[AncientFoldCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(_fail)


func _frames(s: Node, t0: int) -> int:
	for h: Array in _hits:
		if h[0] == s:
			return h[1] - t0
	return -1


func _ship(at: Vector3) -> Ship:
	var s := _factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", at, "independent", false, {}, "default", _inst)
	if not s.is_inside_tree():
		await s.tree_entered
	var ai := s.get_node_or_null("AIController")
	if ai != null:
		ai.process_mode = Node.PROCESS_MODE_DISABLED
	s.global_position = at
	return s


func _expect(ok: bool, what: String) -> void:
	print("[AncientFoldCheck] %s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fail += 1
