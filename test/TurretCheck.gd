extends Node3D

## Headless check (weapons spec §5, Built-in Turrets): a turret_ node built in code under a hull
## part (as a parts.blend would carry it) turns toward the aim point within its arc; its two
## hardpoints share the yaw; their weapon models keep zero local yaw; the ship's other hardpoints
## still aim by themselves. Prints [TurretCheck] and quits 0 on PASS.

const ARC := 120.0   # partial_turret

var _ok := true


func _check(good: bool, what: String) -> void:
	print("[TurretCheck] %s %s" % [what, "OK" if good else "FAIL"])
	_ok = _ok and good


func _ready() -> void:
	var factory := ShipFactory.new()
	add_child(factory)
	var a: Ship = factory.spawn_ship("zenith", "zenith_sol_c01", Vector3.ZERO, "sol",
		false, {}, "default", self)
	# The ship enters the tree deferred: add a turret to its first part now, then let the
	# factory configure it like a turret from parts.blend.
	var part := a.get_node("ShipVisual").get_child(0) as Node3D
	var turret := MeshInstance3D.new()
	turret.name = "turret_test_T01_1"
	turret.position = Vector3(0.0, 0.5, -2.0)
	turret.rotation.y = deg_to_rad(20.0)   # rest heading off the ship's forward
	part.add_child(turret)
	var empties: Array[Node3D] = []
	for n in [1, 2]:
		var e := Node3D.new()
		e.name = "HardpointEmpty_turret_test_T01_1_hp_%d_small" % n
		e.position = Vector3(-0.4 if n == 1 else 0.4, 0.5, 0.0)
		turret.add_child(e)
		empties.append(e)
	var def := (ContentRegistry.get_ship("zenith") as ShipDefinition).duplicate() as ShipDefinition
	def.hardpoint_types = {"turret_test_T01_1_hp_1": "partial_turret", "turret_test_T01_1_hp_2": "partial_turret"}
	factory._configure_hardpoints(a, empties, def, {"weapons": {
		"turret_test_T01_1_hp_1": "autocannon_light", "turret_test_T01_1_hp_2": "autocannon_light"}})
	factory._configure_turrets(a, a.get_node("ShipVisual"))

	a.set_physics_process(false)
	for c in a.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.3).timeout

	var turrets := a.get_turrets()
	var own := a.get_hardpoints().size() - 2   # the ship's own, without the two added above
	_check(turrets.size() == 1, "one turret found (%d)" % turrets.size())
	if turrets.size() != 1:
		return _finish()
	var tc: TurretComponent = turrets[0]
	var on_turret: Array = []
	var others: Array = []
	for hp: HardpointComponent in a.get_hardpoints():
		(on_turret if hp.turret == tc else others).append(hp)
	_check(on_turret.size() == 2 and own > 0 and others.size() == own, "2 turret + own hardpoints (%d, %d)" % [on_turret.size(), others.size()])
	var model_rest: Array = on_turret.map(func(hp): return hp.get_weapon_model().basis)
	var rest_fwd := _fwd(empties[0]).rotated(Vector3.UP, -tc.yaw)   # the turret already aims

	# Target 1 inside the arc (40 deg right of rest); target 2 behind (outside; clamps to the edge).
	for case in [[-40.0, false], [170.0, true]]:
		var dir := rest_fwd.rotated(Vector3.UP, deg_to_rad(case[0]))
		a.input_aim_target = turret.global_position + dir * 500.0
		await get_tree().physics_frame
		await get_tree().physics_frame
		var want := deg_to_rad(clampf(case[0], -ARC * 0.5, ARC * 0.5))
		_check(absf(tc.yaw - want) < 0.01, "aim %.0f deg -> turret yaw %.1f (want %.1f)" % [case[0], rad_to_deg(tc.yaw), rad_to_deg(want)])
		var f1 := _fwd(empties[0])
		var f2 := _fwd(empties[1])
		_check(f1.dot(f2) > 0.9999 and absf(rest_fwd.signed_angle_to(f1, Vector3.UP) - want) < 0.01,
			"both turret hardpoints face the turret yaw")
		for i in on_turret.size():
			var hp: HardpointComponent = on_turret[i]
			_check(not hp.turns() and hp.aim_yaw == 0.0 and hp.get_weapon_model().basis.is_equal_approx(model_rest[i])
				and hp.get_aim_direction().dot(_fwd(hp.get_parent())) > 0.9999,
				"%s weapon model keeps zero local yaw, fires along the turret" % hp.hardpoint_id)
		for hp: HardpointComponent in others:
			var exp := _fwd(hp.get_parent()).signed_angle_to(hp.get_aim_direction(), Vector3.UP)
			_check(hp.turns() and absf(hp.aim_yaw - exp) < 0.001, "%s aims by itself (yaw %.1f)" % [hp.hardpoint_id, rad_to_deg(hp.aim_yaw)])
	_finish()


## World forward of a hardpoint empty on the play plane (rest, not counting the weapon model).
func _fwd(n: Node3D) -> Vector3:
	var f := -n.global_basis.z
	f.y = 0.0
	return f.normalized()


func _finish() -> void:
	print("[TurretCheck] %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)
