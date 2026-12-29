extends Node
## Headless check of the kit classes that have a core (system-shipgen.md, Civic Transit Union classes): every part
## fits, touches its parent, has the mounts its data names, and does not drain its own energy (made per second >= constant draw).
## `-- --class <id>` checks one class.

const TOUCH_M := 0.05   # largest gap between the boxes of two joined parts

var _fails := 0


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("[KitClassCheck] FAIL: ", what)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--class") + 1] if args.has("--class") else ""
	var factory := ShipFactory.new()
	add_child(factory)
	for class_id: String in ContentRegistry.ships:
		var def: ShipDefinition = ContentRegistry.get_ship(class_id)
		if def.kit.is_empty() or not def.default_loadout.has("core") or (only != "" and only != class_id):
			continue
		var slots: Array = def.kit["slots"]
		var seen := {}
		var least_balance := INF
		var tris := 0
		for id: String in slots[0]["ids"]:   # one ship of each shape and tier, all parts alike
			var ids: Array = slots.map(func(s: Dictionary) -> String: return id if s["ids"].has(id) else s["ids"][0])
			seen["-".join(ids)] = true
		for i in slots.size():   # each part alone on the default ship
			for id: String in slots[i]["ids"]:
				var ids: Array = slots.map(func(s: Dictionary) -> String: return s["ids"][0])
				ids[i] = id
				seen["-".join(ids)] = true
		for ids: String in seen:
			var variant := "kit:" + ids
			var ship := factory.spawn_ship(class_id, variant, Vector3.ZERO, "civic_transit_union") as Ship
			if ship == null:
				_expect(false, "%s %s does not build" % [class_id, variant])
				continue
			var loadout := ShipFactory.resolve_loadout(def, {}, variant)
			var stats := factory.stats_of(class_id, variant)
			var balance := float(stats["power_regen"]) - float(stats.get("power_draw", 0.0))
			least_balance = minf(least_balance, balance)
			_expect(balance >= 0.0, "%s %s drains %s energy / s" % [class_id, ids, -balance])
			var want := Fit.hardpoints(def, loadout)
			var have := {}
			for hp: HardpointComponent in ship.find_children("*", "HardpointComponent", true, false):   # empty mounts too
				_expect(not have.has(hp.hardpoint_id), "%s %s: two mounts '%s'" % [class_id, ids, hp.hardpoint_id])
				have[hp.hardpoint_id] = hp.size
				_expect((hp.turret != null) == hp.hardpoint_type.ends_with("turret"),
					"%s %s: mount '%s' type %s, on a turret node: %s" % [class_id, ids, hp.hardpoint_id, hp.hardpoint_type, hp.turret != null])
				_expect(loadout["weapons"].has(hp.hardpoint_id), "%s %s: mount '%s' starts empty" % [class_id, ids, hp.hardpoint_id])
			_expect(have == want, "%s %s: mounts in the model %s, in the data %s" % [class_id, ids, have, want])
			_expect(not ship.find_children("EnginePoint*", "", true, false).is_empty() or not ship.find_children("*ngine*", "Node3D", true, false).is_empty(),
				"%s %s has no engine" % [class_id, ids])
			var boxes := {}
			var parts: Dictionary = def.get_variant(variant)["parts"]
			for category: String in parts:
				var part := ship.get_node("ShipVisual").find_child(parts[category], false, false) as MeshInstance3D
				if part == null:
					_expect(false, "%s %s: no part %s" % [class_id, ids, parts[category]])
					continue
				boxes[category] = part.transform * part.get_aabb()
			if boxes.size() == parts.size():
				for join: Array in def.kit.get("joins", []):
					_expect((boxes[join[0]] as AABB).grow(TOUCH_M).intersects(boxes[join[1]]), "%s %s: %s does not touch %s" % [class_id, ids, join[0], join[1]])
			var count := 0
			for mi: MeshInstance3D in ship.get_node("ShipVisual").find_children("*", "MeshInstance3D", true, false):
				if mi.mesh is ArrayMesh:
					for s in mi.mesh.get_surface_count():
						count += (mi.mesh as ArrayMesh).surface_get_array_index_len(s) / 3
			tris = maxi(tris, count)
			ship.queue_free()
			await get_tree().process_frame
		# Worst mix: in every slot the part with the worst balance of output and draw.
		var base := factory.stats_of(class_id, def.kit_variant_id(0))
		var worst := float(base["power_regen"]) - float(base.get("power_draw", 0.0))
		var picked: PackedStringArray = def.kit_variant_id(0).trim_prefix("kit:").split("-")
		for i in slots.size():
			var balance_of := func(id: String) -> float:
				var out := 0.0
				for name_format: String in slots[i]["parts"].values():
					var entry: Dictionary = def.part_stats.get(name_format % id, {})
					out += float(entry.get("power_regen", 0.0)) - float(entry.get("power_draw", 0.0))
				return out
			var lowest := INF
			for id: String in slots[i]["ids"]:
				lowest = minf(lowest, balance_of.call(id))
			worst += lowest - float(balance_of.call(picked[i]))
		_expect(worst >= 0.0, "%s: the hungriest mix drains %s energy / s" % [class_id, -worst])
		print("[KitClassCheck] %s: %d ships, least energy balance %s, most triangles %d" % [class_id, seen.size(), least_balance, tris])
	print("[KitClassCheck] ", "PASS" if _fails == 0 else "RESULT FAIL (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
