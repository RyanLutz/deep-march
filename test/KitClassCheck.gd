extends Node
## Headless check of the kit classes that have a core (system-shipgen.md, Civic Transit Union classes): every part
## fits, touches its parent, has the mounts its data names, and keeps the ship within the core's power.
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
		var most_power := 0.0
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
			var power := Fit.power_used(def, loadout)
			most_power = maxf(most_power, power)
			var core := ContentRegistry.get_core(loadout["core"])
			_expect(power <= core.fit_power, "%s %s uses %s of %s power" % [class_id, ids, power, core.fit_power])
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
		# Worst mix: the hungriest part of every slot, a weapon on each of its mounts.
		var worst := Fit.power_used(def, {"parts": {}, "modules": def.default_loadout.get("modules", {})})
		for slot: Dictionary in slots:
			var most := 0.0
			var first := 0.0
			for id: String in slot["ids"]:
				var need := 0.0
				for name_format: String in slot["parts"].values():
					var entry: Dictionary = def.part_stats.get(name_format % id, {})
					need += float(entry.get("power_draw", 0.0))
					if id == slot["ids"][0]:
						first += float(entry.get("power_draw", 0.0))
					for hp_id: String in entry.get("hardpoints", {}):
						var weapon := ContentRegistry.get_weapon(def.default_loadout["weapons"].get(hp_id, ""))
						need += weapon.power_draw if weapon != null else 0.0
				most = maxf(most, need)
			worst += most - first
		var limit := ContentRegistry.get_core(def.default_loadout["core"]).fit_power
		_expect(worst <= limit, "%s: the hungriest mix uses %s of %s power" % [class_id, worst, limit])
		print("[KitClassCheck] %s: %d ships, most power %s, most triangles %d" % [class_id, seen.size(), most_power, tris])
	print("[KitClassCheck] ", "PASS" if _fails == 0 else "RESULT FAIL (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
