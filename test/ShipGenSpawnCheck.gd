extends Node3D

## Headless check: ShipFactory spawns every Zenith variant from its generator template
## (system-ship.md §5 Generated parts). Each ship must have all parts, its hitbox shapes,
## its mount hardpoints and engine points. Also spawns an Axum fighter: the parts-file path.
## Run: Godot --headless --path . res://test/ShipGenSpawnCheck.tscn

const CLASS_ID := "zenith"
const PART_COUNT := 7
const HITBOX_SHAPES := 6      # core, nose, engine, block, halos x2
const WATCHDOG_SEC := 300.0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SEC).timeout.connect(func(): print("SUMMARY FAIL (watchdog)"); get_tree().quit(2))
	var factory := ShipFactory.new()
	add_child(factory)
	var ok := true
	var def: ShipDefinition = ContentRegistry.get_ship(CLASS_ID)
	if def == null:
		print("FAIL: class %s not in ContentRegistry" % CLASS_ID)
		get_tree().quit(1)
		return
	var x := 0.0
	for vid: String in def.variants:
		var t0 := Time.get_ticks_usec()
		var ship := factory.spawn_ship(CLASS_ID, vid, Vector3(x, 0, 0), "sol", false, {}, "default", self)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		x += 40.0
		var meshes := 0
		var hardpoints := 0
		var engines := 0
		var shapes := 0
		for n in ship.find_children("*", "", true, false):
			if n is MeshInstance3D and not n is ShieldMesh and n.get_parent().name == "ShipVisual":
				meshes += 1
			if n is HardpointComponent:
				hardpoints += 1
			if n.name.begins_with("EngineEmpty_"):
				engines += 1
			if n is CollisionShape3D and n.has_meta("part_category"):
				shapes += 1
		var good := meshes == PART_COUNT and shapes == HITBOX_SHAPES and hardpoints >= 2 and engines >= 1
		ok = ok and good
		print("%s  %.0f ms  parts %d  shapes %d  hardpoints %d  engines %d  %s" % [vid, ms, meshes, shapes,
				hardpoints, engines, "ok" if good else "FAIL"])
	var axum := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, 60), "axum", false, {}, "default", self)
	var axum_ok := axum != null and axum.get_node("ShipVisual").get_child_count() > 0
	ok = ok and axum_ok
	print("axum parts-file path ", "ok" if axum_ok else "FAIL")
	print("SUMMARY PASS" if ok else "SUMMARY FAIL")
	get_tree().quit(0 if ok else 1)
