extends Node3D

## Headless check (weapons spec §5, Muzzle Height): a dumb shot spawned 1.6 m above the plane is
## drawn there, falls to the plane after h / tan(2 deg) metres, and simulates at Y = 0.
## Run windowed: the headless renderer does not keep MultiMesh transforms.
## Prints [MuzzleHeightCheck] and quits 0 on PASS.

func _ready() -> void:
	var bus := LocationEventBus.of(self)   # default instance, with a ProjectileManager
	var factory := ShipFactory.new()   # a spawn makes the default instance build its services
	add_child(factory)
	var a: Ship = factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, 500), "independent", false, {}, "default", self)
	a.set_physics_process(false)
	await get_tree().create_timer(0.3).timeout
	bus.request_spawn_dumb.emit(Vector3(0, 1.6, 0), Vector3(0, 0, -100), 0, "autocannon_shell-small", 0, 1.0)
	await get_tree().physics_frame
	var mmi: MultiMeshInstance3D = null
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MultiMeshInstance3D and n.get_parent().name == "ProjectileManager":
			mmi = n
			break
		stack.append_array(n.get_children())
	var ok := mmi != null
	var h0 := -1.0
	var h_mid := -1.0
	var h_end := -1.0
	if mmi != null:
		await get_tree().physics_frame
		h0 = mmi.multimesh.get_instance_transform(0).origin.y - 0.5
		var z0 := mmi.multimesh.get_instance_transform(0).origin.z
		for i in 20:   # about 33 m at 100 m/s: halfway down 46 m
			await get_tree().physics_frame
		h_mid = mmi.multimesh.get_instance_transform(0).origin.y - 0.5
		for i in 40:   # about 100 m: past the plane
			await get_tree().physics_frame
		h_end = mmi.multimesh.get_instance_transform(0).origin.y - 0.5
		ok = h0 > 1.4 and h_mid > 0.1 and h_mid < h0 and absf(h_end) < 0.01
	print("[MuzzleHeightCheck] drawn height: start %.2f, mid %.2f, end %.2f -> %s" % [h0, h_mid, h_end, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)
