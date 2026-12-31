extends Node
## Headless: the `size_class` of each ship agrees with the longest horizontal side of its hull
## (system-ship.md §13.1). A ship with no mesh is skipped.

func _ready() -> void:
	var cfg: StationConfig = ContentRegistry.get_station_config()
	var factory: Node = load("res://gameplay/entities/ShipFactory.gd").new()
	add_child(factory)
	var failures := 0
	for id: String in DirAccess.get_directories_at("res://content/ships"):
		var def: ShipDefinition = ContentRegistry.get_ship(id)
		if def == null or def.variants.is_empty():
			continue
		var root: Node3D = factory.build_visual(id, def.variants.keys()[0], String(def.faction))
		var length := 0.0 if root == null else _longest(root)
		if root != null:
			root.free()
		if length <= 0.0:
			print("[ShipSizeCheck] skip %s: no mesh" % id)
			continue
		var want: StringName = cfg.ship_size_order[_rank(length, cfg.ship_size_max_m)]
		if def.size_class != want:
			failures += 1
			print("[ShipSizeCheck] FAIL %s: size_class %s, hull %.1f m is %s" % [id, def.size_class, length, want])
	print("[ShipSizeCheck] RESULT %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)


## Index in ship_size_order for a hull of `length` m. The last limit is inclusive.
static func _rank(length: float, limits: Array[float]) -> int:
	for i in limits.size():
		if length < limits[i] or (i == limits.size() - 1 and length <= limits[i]):
			return i
	return limits.size()


func _longest(root: Node3D) -> float:
	var box := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var node: Node = e[0]
		var xf: Transform3D = e[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var b: AABB = xf * (node as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		for c in node.get_children():
			stack.append([c, xf])
	return maxf(box.size.x, box.size.z)
