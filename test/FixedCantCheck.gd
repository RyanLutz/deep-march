extends Node3D

## Headless check (weapons spec §5, Fixed Cant): a fixed hardpoint turns toward the aim point,
## clamped to half its arc (±2 degrees). Prints [FixedCantCheck] and quits 0 on PASS.

func _ready() -> void:
	var factory := ShipFactory.new()
	add_child(factory)
	var a: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3.ZERO, "independent",
		false, {}, "default", self)
	a.set_physics_process(false)
	for c in a.get_children():
		if c is AIController:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.3).timeout
	var ok := true
	# This variant has gimbal hardpoints only: make them fixed with the factory's fixed arc.
	for h: HardpointComponent in a.get_hardpoints():
		h.hardpoint_type = "fixed"
		h.fire_arc_degrees = 4.0
	var seen := 0
	for target in [Vector3(300, 0, -2000), Vector3(-300, 0, -2000), Vector3(5000, 0, -100)]:
		a.input_aim_target = target
		await get_tree().physics_frame
		await get_tree().physics_frame
		for hp: HardpointComponent in a.get_hardpoints():
			if hp.hardpoint_type != "fixed":
				continue
			seen += 1
			var deg := absf(rad_to_deg(hp.aim_yaw))
			var good := deg <= 2.01 and (deg > 0.1)
			print("[FixedCantCheck] %s aim %s -> yaw %.2f deg %s" % [hp.hardpoint_id, target, rad_to_deg(hp.aim_yaw), "OK" if good else "FAIL"])
			ok = ok and good
	ok = ok and seen > 0
	print("[FixedCantCheck] %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
