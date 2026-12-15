extends Node3D

## Headless check (weapons spec §5, Built-in Turrets): turrets that come from a real parts.blend
## (test/turret_parts/parts.blend, made by make_parts.py) import as `turret_` nodes under their hull
## parts, keep their hardpoints, share one mesh per model, get a TurretComponent, carry weapons, and
## turn toward the aim point. Adds a test-only variant to the loaded accord_frigate class in memory.
## Prints [TurretImportCheck] and quits 0 on PASS.

const PARTS := "../../../test/turret_parts/parts.blend"   # relative to the class folder
const WANT := {"turret_prow_M01_3": 2, "turret_spine_M01_2": 2, "turret_engine_S01_1": 1}

var _ok := true


func _check(good: bool, what: String) -> void:
	print("[TurretImportCheck] %s %s" % [what, "OK" if good else "FAIL"])
	_ok = _ok and good


func _ready() -> void:
	var def := ContentRegistry.get_ship("accord_frigate") as ShipDefinition
	var parts: Dictionary = def.get_variant("accord_s04")["parts"]
	def.variants["turret_import_test"] = {"display_name": "Turret test", "rarity": "common",
		"parts_file": PARTS, "parts": parts}
	var weapons := {}
	for t in WANT:
		for n in range(1, WANT[t] + 1):
			var id := "%s_hp_%d" % [t, n]
			def.hardpoint_types[id] = "full_turret" if t.contains("M01") else "partial_turret"
			weapons[id] = "autocannon_light"
	var factory := ShipFactory.new()
	add_child(factory)
	var ship: Ship = factory.spawn_ship("accord_frigate", "turret_import_test", Vector3.ZERO, "iron_accord",
		false, {"weapons": weapons}, "default", self)
	_check(ship != null, "ship spawned")
	if ship == null:
		return _finish()
	ship.set_physics_process(false)
	for c in ship.get_children():
		if c is AIController or c is AIPilot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.3).timeout

	var turrets := ship.get_turrets()
	_check(turrets.size() == 3, "three turrets found (%d)" % turrets.size())
	var meshes := {}
	for tc: TurretComponent in turrets:
		var node := tc.get_parent() as Node3D
		var want: int = WANT.get(String(node.name), -1)
		var armed := tc.hardpoints.filter(func(hp): return hp.has_weapon()).size()
		_check(want == tc.hardpoints.size() and armed == want,
			"%s under %s: %d hardpoints, %d armed (want %d)" % [node.name, node.get_parent().name, tc.hardpoints.size(), armed, want])
		_check(String(node.get_parent().name).begins_with(("prow" if node.name.contains("prow") else "spine" if node.name.contains("spine") else "engine")),
			"%s sits on its hull part" % node.name)
		if node is MeshInstance3D:
			meshes[node.name] = (node as MeshInstance3D).mesh
	_check(meshes.size() == 3 and meshes["turret_prow_M01_3"] == meshes["turret_spine_M01_2"]
		and meshes["turret_prow_M01_3"] != meshes["turret_engine_S01_1"], "M01 turrets share one mesh, S01 has its own")

	# Aim to the right and ahead: every turret turns toward it (all within their arcs).
	ship.input_aim_target = Vector3(30.0, 0.0, -30.0)
	await get_tree().create_timer(0.2).timeout
	for tc: TurretComponent in turrets:
		var node := tc.get_parent() as Node3D
		var fwd := -(tc.hardpoints[0].get_parent() as Node3D).global_basis.z
		fwd.y = 0.0
		var to := ship.input_aim_target - node.global_position
		to.y = 0.0
		var off := rad_to_deg(fwd.normalized().angle_to(to.normalized()))
		_check(off < 2.0 and absf(tc.yaw) > 0.1, "%s aims at the target (off %.1f deg, yaw %.1f)" % [node.name, off, rad_to_deg(tc.yaw)])
	_finish()


func _finish() -> void:
	print("[TurretImportCheck] %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)
