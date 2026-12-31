extends Node
class_name ShipFactory

## Spawns ships from JSON data. One Ship.tscn for all types — configuration
## happens entirely at spawn time from class/variant data.

var _content_registry: Node
var _perf: Node

func _ready() -> void:
	_content_registry = ContentRegistry
	_perf = PerformanceMonitor


## The loadout a ship is built with: the class default with `override` on top. An override marked
## "fitted" (a refit, system-loadout.md §8) is complete and replaces the default. The parts of a kit variant
## count as fitted, so its own hardpoints and slots keep their default items.
## Override for a ship that the world spawns: its weapons come from the faction loadout table.
const NPC_DRAW := {"draw": true}


static func resolve_loadout(def: ShipDefinition, override: Dictionary, variant_id: String) -> Dictionary:
	if override.get("fitted", false):
		return override.duplicate(true)
	var loadout: Dictionary = def.default_loadout.duplicate(true)
	var kit_parts := def.kit_parts(variant_id)
	if not kit_parts.is_empty():
		loadout["parts"] = kit_parts
	for key in ["weapons", "projectiles", "fire_groups", "parts"]:   # merged per entry
		if override.has(key):
			if not loadout.has(key):
				loadout[key] = {}
			loadout[key].merge(override[key], true)
	for key in ["core", "modules", "weapon_modules", "off"]:   # replaced whole, so a removed module stays removed
		if override.has(key):
			loadout[key] = override[key]
	if loadout.has("core"):   # weapons for mounts this ship does not have weigh nothing
		var mounts := Fit.hardpoints(def, loadout)
		for hp_id: String in loadout.get("weapons", {}).keys():
			var sized := Fit.sized_weapon(loadout["weapons"][hp_id], mounts[hp_id]) if mounts.has(hp_id) else ""
			if sized == "":
				loadout["weapons"].erase(hp_id)
			else:
				loadout["weapons"][hp_id] = sized
	return loadout


# ─── Public API ─────────────────────────────────────────────────────────────

func spawn_ship(
	class_id: String,
	variant_id: String,
	pos: Vector3,
	faction: String,
	is_player: bool = false,
	weapon_loadout_override: Dictionary = {},
	ai_profile_id: String = "default",
	parent: Node = null,
	net_id: int = 0,
	replica: bool = false,
	yaw: float = 0.0,
	velocity: Vector3 = Vector3.ZERO
) -> RigidBody3D:
	## parent: the location instance node (null = scene root, used by test scenes).
	## net_id: keep an existing id when a warp rebuilds a ship (system-warp_transition.md §5).
	## replica: client copy driven by snapshots (system-netcode.md §5.3): frozen, no AI.
	## velocity: initial velocity (warp arrival exit speed, system-warp_transition.md §5).
	var class_data: ShipDefinition = _content_registry.get_ship(class_id)
	if class_data == null:
		push_error("ShipFactory: unknown class '%s'" % class_id)
		return null

	if variant_id == "kit" and not class_data.kit.is_empty():
		variant_id = class_data.kit_variant_id(_kit_seed(parent, faction, class_id))
	if class_data.get_variant(variant_id).is_empty():
		push_error("ShipFactory: unknown variant '%s' for class '%s'" % [variant_id, class_id])
		return null

	_perf.begin("ShipFactory.assemble")

	# 1. Resolve loadout (stats after the hardpoints: a drawn loadout needs their sizes)
	var loadout := resolve_loadout(class_data, weapon_loadout_override, variant_id)
	if parent == null:
		parent = get_tree().get_root()
	var new_ai := not is_player and not replica and net_id == 0
	var seed_value := Pilots.spawn_seed(parent) if new_ai else 0

	# 2. Instantiate base scene
	var ship_scene := preload("res://gameplay/entities/Ship.tscn")
	var ship: RigidBody3D = ship_scene.instantiate()
	# Spawn state (the only allowed motion write besides replicas, physics spec §2.1): position,
	# heading and initial velocity are set once here, before the body enters the tree.
	ship.position = pos
	ship.position.y = 0.0
	ship.rotation.y = yaw
	ship.linear_velocity = Vector3(velocity.x, 0.0, velocity.z)

	# 4. Assemble parts from GLB
	var variant_data: Dictionary = class_data.get_variant(variant_id).duplicate(true)
	var chosen: Dictionary = loadout.get("parts", {})
	var fitted := Fit.parts(class_data, loadout)
	for position: String in chosen:
		variant_data["parts"].merge(fitted.get(position, {}), true)
	var ship_visual := ship.get_node("ShipVisual")

	# Clear placeholder hardpoints from base scene immediately — queue_free() leaves
	# nodes in get_children() until end-of-frame, which corrupts hardpoint discovery.
	for child in ship_visual.get_children():
		child.free()

	var parts_path: String = _parts_path(class_data, variant_data)
	if not parts_path.is_empty() and ResourceLoader.exists(parts_path):
		_assemble_parts(ship, ship_visual, variant_data, parts_path)
	else:
		push_warning("ShipFactory: no parts.glb found for %s" % class_id)

	# 5. Discover and configure hardpoints
	var discovered := _discover_hardpoints(ship_visual)
	var npc_loadout := {}
	if weapon_loadout_override.get("draw", false):
		_draw_loadout(loadout, class_data, faction, discovered, seed_value)
		npc_loadout = {"weapons": loadout.get("weapons", {}).duplicate(), "npc": true}
	elif weapon_loadout_override.get("npc", false):   # rebuild or replica of a drawn ship
		npc_loadout = weapon_loadout_override.duplicate(true)
	var resolved_stats := _resolve_stats(class_data, variant_id, loadout)
	_configure_hardpoints(ship, discovered, class_data, loadout)
	_configure_turrets(ship, ship_visual)

	var ship_script: Ship = ship as Ship
	# Part armor and HP (phase-damage_resolution.md §Part damage).
	ship_script.parts = ShipParts.build(ship, class_data, variant_data["parts"])

	# 6. Shield mesh — only for ships with shields
	if _resolve_stats(class_data, variant_id, loadout.merged({"off": []}, true)).get("shield_max", 0.0) > 0.0:
		var class_effects: Dictionary = class_data.effects
		_create_shield_mesh(ship_script, ship_visual,
				class_effects.get("shield_hit", ""),
				resolved_stats.get("mass", 1000.0))

	# 7. Resolve name
	var display_name := _resolve_display_name(variant_data, class_data.size_class, faction, variant_id)

	# 8. Apply color material
	_apply_color_material(ship, class_data, faction)

	# 9. Apply resolved stats
	ship_script.initialize_stats(resolved_stats)

	# Set identity
	ship_script.class_id = class_id
	ship_script.variant_id = variant_id
	ship_script.faction = faction
	ship_script.display_name = display_name
	ship_script.is_player = is_player
	ship_script.npc_loadout = npc_loadout
	ship_script.set_crew_limits(resolved_stats)   # full crew (system-crew_and_boarding.md §3)

	_perf.end("ShipFactory.assemble")

	# 10. Identity and groups
	if is_player:
		ship.add_to_group("player")
		ship.add_to_group("player_fleet")
		ship.collision_layer |= AIController.PLAYER_DETECT_LAYER
	else:
		ship.add_to_group("ai_ships")
	if replica:
		ship_script.replica = true
		ship.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		ship.freeze = true
		ship.set_physics_process(false)
	else:
		# Collision damage reads the contacts (phase-damage_resolution.md §Collision damage).
		ship.contact_monitor = true
		ship.max_contacts_reported = ShipParts.CFG.collision_contacts_max
		# Player ship gets an AIPilot (tactical move orders, formation, emergency stop)
		# and an attack-only AIController (tactical attack orders).
		_attach_ai_components(ship, ai_profile_id, is_player)

	ship.add_to_group("ships")
	ship.add_to_group("physics_bodies")

	# WarpDrive — attached to all ships for scalability (player + AI)
	const _WARP_SCENE := preload("res://gameplay/world/WarpDrive.tscn")
	var warp := _WARP_SCENE.instantiate() as WarpDrive
	warp.name = "WarpDrive"
	warp.setup(resolved_stats.get("warp", {}))
	ship.add_child(warp)

	# Identity: net_id from the instance registry (system-instance_isolation.md §4).
	ship_script.net_id = net_id
	# A new AI ship gets its pilot; a rebuild (net_id) restores it from the record (ShipTransfer).
	if new_ai:
		Pilots.assign(ship_script, seed_value)
	EntityRegistry.of(parent if parent.is_inside_tree() else self).register(ship, &"ship")

	parent.add_child.call_deferred(ship)
	# The controlled ship reaches the client through Session (ship_spawned → PlayerState).
	LocationEventBus.of(parent if parent.is_inside_tree() else self).ship_spawned.emit.call_deferred(ship)

	print("[ShipFactory] Spawned %s (%s) for %s at %s" % [display_name, variant_id, faction, pos])
	return ship


## Visual-only hull (parts + faction colours; no body, weapons, stats or registry entry), for
## client stand-ins such as the warp streak view (system-warp_transition.md §2.2).
## `keep_hulls` keeps the collision hulls as meta `hulls` ([{shape, xform}]) for the Ship Viewer (system-ship_viewer.md §4).
func build_visual(class_id: String, variant_id: String, faction: String, keep_hulls: bool = false, loadout: Dictionary = {}, show_weapons: bool = false) -> Node3D:
	var class_data: ShipDefinition = _content_registry.get_ship(class_id)
	if class_data == null or class_data.get_variant(variant_id).is_empty():
		return null
	var root := Node3D.new()
	var visual := Node3D.new()
	visual.name = "ShipVisual"
	root.add_child(visual)
	var variant_data: Dictionary = class_data.get_variant(variant_id).duplicate(true)
	var fitted := Fit.parts(class_data, loadout)
	for position: String in loadout.get("parts", {}):
		variant_data["parts"].merge(fitted.get(position, {}), true)
	var parts_path: String = _parts_path(class_data, variant_data)
	if not parts_path.is_empty() and ResourceLoader.exists(parts_path):
		var tmp := RigidBody3D.new()   # receives the -colonly collision shapes; dropped
		_assemble_parts(tmp, visual, variant_data, parts_path)
		if keep_hulls:
			var hulls: Array = []
			for c in tmp.get_children():
				if c is CollisionShape3D and c.shape != null:
					hulls.append({ "shape": c.shape, "xform": c.transform, "part": c.name })
			root.set_meta("hulls", hulls)
		tmp.free()
	if show_weapons:   # models only, for the Ship Viewer: no components
		var guns: Dictionary = resolve_loadout(class_data, loadout, variant_id).get("weapons", {})
		for hp_node in _discover_hardpoints(visual):
			var gun: WeaponDefinition = _content_registry.get_weapon(guns.get(_parse_hardpoint_name(hp_node.name)["id"], ""))
			if gun != null:
				if ResourceLoader.exists(gun.model):
					hp_node.add_child((load(gun.model) as PackedScene).instantiate())
	_apply_color_material(root, class_data, faction)
	return root


## A variant built from the kit has its own parts file (`parts_file`, relative to the class folder);
## older ships use one file for the class (`assets.parts`).
func _parts_path(class_data: ShipDefinition, variant_data: Dictionary) -> String:
	if variant_data.has("parts_file"):
		return "%s/%s" % [class_data.get_base_path(), variant_data["parts_file"]]
	return _content_registry.get_asset_path(class_data, "parts")


# ─── AI Component Attachment ────────────────────────────────────────────────

func _attach_ai_components(ship: RigidBody3D, profile_id: String, is_player: bool) -> void:
	var profile_data: AIProfile = _content_registry.get_ai_profile(profile_id)
	if profile_data == null:
		push_warning("ShipFactory: AI profile '%s' not found, using empty profile" % profile_id)
		profile_data = AIProfile.new()  # default values; avoids null deref below

	# DetectionVolume — only for combat AI ships, not the player.
	if not is_player:
		var detection := Area3D.new()
		detection.name = "DetectionVolume"
		detection.collision_layer = 0
		# Player ships only (P7 budget: a mask of 1 overlapped every body in a battle);
		# AIController widens it for escort fleet ships (system-ai_behavior.md §9).
		detection.collision_mask = AIController.PLAYER_DETECT_LAYER
		detection.monitoring = true
		detection.monitorable = false

		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = profile_data.detection_range
		shape.shape = sphere
		detection.add_child(shape)
		ship.add_child(detection)

	# AIPilot flies the ship (system-ai_pilot.md); AIController is the behavior node
	# (attack-only on player ships). AIController must come before AIPilot in the tree
	# (it sets the goal, then the pilot writes inputs in the same physics frame) and after
	# DetectionVolume so its _ready() can find both siblings.
	var pilot := AIPilot.new()
	pilot.name = "AIPilot"
	pilot.profile = profile_data
	ship.add_child(pilot)
	const _AI_SCENE := preload("res://gameplay/ai/AIController.tscn")
	var ai := _AI_SCENE.instantiate() as AIController
	ai.name = "AIController"
	ai.profile = profile_data
	ship.add_child(ai)
	ship.move_child(ai, pilot.get_index())


# ─── Stat Resolution ────────────────────────────────────────────────────────

## Top speed of a class variant: max_speed, or the speed where full thrust equals drag
## (warp arrival exit speed cap, system-warp_transition.md §5). INF when unknown.
func top_speed(class_id: String, variant_id: String, loadout: Dictionary = {}) -> float:
	var class_data: ShipDefinition = _content_registry.get_ship(class_id)
	if class_data == null or class_data.get_variant(variant_id).is_empty():
		return INF
	var st := _resolve_stats(class_data, variant_id, resolve_loadout(class_data, loadout, variant_id))
	var top := float(st.get("max_speed", 300.0))
	var drag := float(st.get("linear_drag", 0.05))
	if drag > 0.0:
		top = minf(top, float(st.get("thruster_force", 12000.0)) / float(st.get("mass", 1000.0)) / drag)
	return top


## Resolved stats of a class variant (base stats plus part deltas), {} when unknown.
func stats_of(class_id: String, variant_id: String, loadout: Dictionary = {}) -> Dictionary:
	var class_data: ShipDefinition = _content_registry.get_ship(class_id)
	if class_data == null or class_data.get_variant(variant_id).is_empty():
		return {}
	return _resolve_stats(class_data, variant_id, resolve_loadout(class_data, loadout, variant_id))


## Base stats plus fitted parts, core, modules and weapon mass (system-loadout.md §5). Additive only.
func _resolve_stats(class_data: ShipDefinition, variant_id: String, loadout: Dictionary = {}) -> Dictionary:
	if loadout.is_empty():
		loadout = resolve_loadout(class_data, {}, variant_id)
	var stats: Dictionary = class_data.base_stats.duplicate(true)
	var parts: Dictionary = class_data.get_variant(variant_id)["parts"].duplicate()
	var fitted := Fit.parts(class_data, loadout)
	for position: String in loadout.get("parts", {}):
		parts.merge(fitted.get(position, {}), true)

	for category in parts:
		var node_name: String = parts[category]
		var deltas: Dictionary = class_data.part_stats.get(node_name, {})
		if deltas.is_empty():
			push_warning("ShipFactory: no part_stats entry for '%s'" % node_name)
		_add_stats(stats, deltas)

	var core: CoreDefinition = _content_registry.get_core(loadout.get("core", ""))
	if core != null:
		_add_stats(stats, core.stats)
		_add_stats(stats, {"mass": core.mass})
	var slots := Fit.module_slots(class_data, loadout)
	var modules: Dictionary = loadout.get("modules", {})
	for slot_id: String in modules:
		var module: ModuleDefinition = _content_registry.get_module(modules[slot_id]) if slots.has(slot_id) else null
		if module != null:
			if not loadout.get("off", []).has(slot_id):   # switched off in flight: mass only
				_add_stats(stats, module.stats)
				_add_stats(stats, {"power_draw": module.power_draw})
			_add_stats(stats, {"mass": module.mass})
	for weapon_id: String in loadout.get("weapons", {}).values():
		var weapon: WeaponDefinition = _content_registry.get_weapon(weapon_id)
		if weapon != null and weapon.mass > 0.0:
			_add_stats(stats, {"mass": weapon.mass})
	for place: String in loadout.get("weapon_modules", {}):
		var module: ModuleDefinition = _content_registry.get_module(loadout["weapon_modules"][place])
		if module != null and Fit.weapon_module_slots(loadout).has(place):
			_add_stats(stats, {"mass": module.mass,
					"power_draw": 0.0 if loadout.get("off", []).has(place) else module.power_draw})

	return stats


func _add_stats(stats: Dictionary, deltas: Dictionary) -> void:
	for stat: String in deltas:
		if not Fit.PART_KEYS.has(stat):
			stats[stat] = stats.get(stat, 0.0) + deltas[stat]


# ─── Part Assembly ──────────────────────────────────────────────────────────

func _assemble_parts(ship: RigidBody3D, ship_visual: Node3D, variant_data: Dictionary, parts_path: String) -> void:
	var parts_scene: PackedScene = load(parts_path)
	if parts_scene == null:
		push_error("ShipFactory: failed to load parts from %s" % parts_path)
		return

	var parts_root := parts_scene.instantiate()
	var has_per_part_collision := false

	var placed: Dictionary = _kit_positions(parts_root, variant_data) if variant_data.get("kit", false) else {}

	for category in variant_data["parts"]:
		var node_name: String = variant_data["parts"][category]
		var part_node := parts_root.find_child(node_name, true, false)
		if part_node == null:
			push_error("ShipFactory: part '%s' not found in parts.glb" % node_name)
			continue
		var part := part_node.duplicate()
		part.set_meta(&"part_category", category)   # ShipParts finds the hardpoints of a part by it
		ship_visual.add_child(part)
		if placed.has(category):
			(part as Node3D).position = placed[category]
		_find_detail_images(part, node_name, parts_path.get_base_dir())
		var shared_normal: String = variant_data.get("detail_normals", {}).get(category, "")
		if shared_normal != "":   # relative to the class folder, one up from the parts file
			# Relative to the class folder; a kit file sits in it.
			part.set_meta("detail_normal", load(parts_path.get_base_dir().path_join(shared_normal)))
		_add_engine_points(part, category)

		# Collision is built here from the part outline; hulls made in Blender are ignored
		# (system-ship.md "Collision Shapes").
		var hull_points := _part_hull("%s|%s" % [parts_path, node_name], part)
		if not hull_points.is_empty():
			_attach_hull(ship, hull_points, part as Node3D, category)
			has_per_part_collision = true

	parts_root.queue_free()

	# Remove placeholder collision if we have per-part collisions
	if has_per_part_collision:
		var placeholder_col := ship.get_node_or_null("CollisionShape3D")
		if placeholder_col != null:
			placeholder_col.queue_free()


## Where each kit part goes (system-shipgen.md, Kit assembly in the game): at the ship origin, then each join in
## order moves a part so that its mount meets the parent's. A mount name suffix on the part (`Mount_hull_forward`)
## picks the parent mount with the same suffix. `centre` centres the ship on its length.
func _kit_positions(parts_root: Node, variant_data: Dictionary) -> Dictionary:
	var nodes := {}
	var out := {}
	var parts: Dictionary = variant_data["parts"]
	for category in parts:
		nodes[category] = parts_root.find_child(parts[category], true, false)
		if nodes[category] == null:
			return {}
		out[category] = Vector3.ZERO
	for join in variant_data.get("joins", []):   # [category, parent category, parent mount, own mount]
		var own := _mount(nodes[join[0]], join[3])
		if own == null:
			continue
		var suffix := String(own.name).get_slice("__", 0).trim_prefix(join[3])
		var there := _mount(nodes[join[1]], join[2] + suffix)
		if there != null:
			out[join[0]] = out[join[1]] + there.position - own.position
	if variant_data.get("centre", false):
		var z_min := INF
		var z_max := -INF
		for category in out:
			var box: AABB = (nodes[category] as MeshInstance3D).get_aabb()
			z_min = minf(z_min, out[category].z + box.position.z)
			z_max = maxf(z_max, out[category].z + box.end.z)
		for category in out:
			out[category] -= Vector3(0.0, 0.0, (z_min + z_max) * 0.5)
	return out


func _mount(part: Node, mount: String) -> Node3D:
	var node := part.find_child(mount + "*__*", false, false) as Node3D
	if node == null:
		push_error("ShipFactory: kit part '%s' has no %s" % [part.name, mount])
	return node


## Seed of a kit ship: (galaxy seed, system of the location, faction, class).
func _kit_seed(parent: Node, faction: String, class_id: String) -> int:
	var system := ""
	if parent is LocationInstance and (parent as LocationInstance).definition != null:
		system = String((parent as LocationInstance).definition.system_id)
	return hash([StarField.get_galaxy_seed(), system, faction, class_id])


## Smallest height of a collision shape, so a flat part still has volume (numerical guard, not a tunable).
const _HULL_MIN_HEIGHT := 0.001
## Parts that were never rotated: the outline is taken in the part's own axes, then moved with the part.
static var _hull_cache: Dictionary = {}   # "<parts file>|<node name>" -> PackedVector3Array (part space)


## Outline of a part seen from above, as convex shape points between the part's lowest and highest Y.
## Turret meshes are left out (the turret has no own collision). Empty when the part has no mesh.
func _part_hull(key: String, part: Node) -> PackedVector3Array:
	if _hull_cache.has(key):
		return _hull_cache[key]
	var outline := PackedVector2Array()
	var low := INF
	var high := -INF
	var meshes: Array[Node] = part.find_children("*", "MeshInstance3D", true, false)
	if part is MeshInstance3D:
		meshes.append(part)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null or _is_under_turret(mi, part):
			continue
		var to_part := _transform_to(part, mi)
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var q := to_part * v
				outline.append(Vector2(q.x, q.z))
				low = minf(low, q.y)
				high = maxf(high, q.y)
	var points := PackedVector3Array()
	var hull2 := Geometry2D.convex_hull(outline)
	if hull2.size() > 1 and hull2[0] == hull2[hull2.size() - 1]:
		hull2.remove_at(hull2.size() - 1)
	if hull2.size() >= 3:
		high = maxf(high, low + _HULL_MIN_HEIGHT)
		for q in hull2:
			points.append(Vector3(q.x, low, q.y))
			points.append(Vector3(q.x, high, q.y))
	_hull_cache[key] = points
	return points


func _is_under_turret(node: Node, part: Node) -> bool:
	var n := node
	while n != null and n != part:
		if String(n.name).begins_with("turret_"):
			return true
		n = n.get_parent()
	return false


## Transform of `node` in the space of `part` (an ancestor, or the node itself).
func _transform_to(part: Node, node: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != part and n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _attach_hull(ship: RigidBody3D, part_points: PackedVector3Array, part: Node3D, category: String) -> void:
	var points := PackedVector3Array()
	for p in part_points:
		points.append(part.transform * p)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collision_shape := CollisionShape3D.new()
	collision_shape.shape = shape
	collision_shape.name = "CollisionShape3D_" + category
	ship.add_child(collision_shape)
	collision_shape.owner = ship
	# Store part category on the shape for hit resolution
	collision_shape.set_meta("part_category", category)


## Baked images beside the parts file: `<part>_normal.png`, `<part>_glow.png`. Found images are kept on the part
## as meta and used when the colour material is applied.
func _find_detail_images(part: Node, node_name: String, dir: String) -> void:
	for kind in ["normal", "glow"]:
		var path := "%s/%s_%s.png" % [dir, node_name, kind]
		if ResourceLoader.exists(path):
			part.set_meta("detail_" + kind, load(path))


# ─── Hardpoint Discovery ────────────────────────────────────────────────────

func _discover_hardpoints(ship_visual: Node3D) -> Array[Node3D]:
	var found: Array[Node3D] = []
	_find_hardpoints_recursive(ship_visual, found)
	return found


func _find_hardpoints_recursive(node: Node, result: Array[Node3D]) -> void:
	if node.name.begins_with("HardpointEmpty_"):
		result.append(node as Node3D)
	for child in node.get_children():
		_find_hardpoints_recursive(child, result)


func _parse_hardpoint_name(node_name: String) -> Dictionary:
	# "HardpointEmpty_sharps_hp_wing_port_OMF120" → { id: "sharps_hp_wing_port", size: &"OMF120" }
	# Format: HardpointEmpty_{part}_{location}_{size} — part prefix ensures uniqueness across tree
	# A kit file adds `__<part>` to keep object names unique.
	var tokens := node_name.get_slice("__", 0).split("_")
	var size := Fit.HARDPOINT_SIZES.from_name(tokens[-1])   # models before the scale end in small/medium/large
	if size == &"":
		push_warning("ShipFactory: '%s' has no hardpoint size" % node_name)
	# Remove "HardpointEmpty" prefix and size suffix; everything in between is the id
	var id := "_".join(tokens.slice(1, tokens.size() - 1))
	return { "id": id, "size": size }


# ─── Hardpoint Configuration ────────────────────────────────────────────────

func _configure_hardpoints(ship: RigidBody3D, discovered: Array[Node3D],
						  class_data: ShipDefinition, loadout: Dictionary) -> void:
	var type_map: Dictionary = class_data.hardpoint_types
	var weapon_map: Dictionary = loadout.get("weapons", {})
	var group_map: Dictionary = loadout.get("fire_groups", {})

	var ship_script: Ship = ship as Ship
	var has_spinal := false

	for hp_node in discovered:
		var parsed := _parse_hardpoint_name(hp_node.name)
		var hp_id := parsed["id"] as String
		if parsed["size"] == Fit.HARDPOINT_SIZES.spinal:
			if has_spinal or type_map.get(hp_id, "fixed") != "fixed" or _on_turret(hp_node):
				push_error("ShipFactory: '%s': one spinal mount per ship, fixed, not on a turret (%s)" % [class_data.ship_class, hp_id])
				continue
			has_spinal = true

		var component := HardpointComponent.new()
		hp_node.add_child(component)
		component.owner_ship = ship_script
		component.hardpoint_id = hp_id
		component.hardpoint_type = type_map.get(hp_id, "fixed")
		component.size = parsed["size"]

		# Fire groups: convert from 1-based JSON to 0-based internal
		var groups_1based: Array = group_map.get(hp_id, [1])
		component.fire_groups.clear()
		for g in groups_1based:
			component.fire_groups.append(int(g) - 1)

		# Set arc based on type
		match component.hardpoint_type:
			"fixed":
				component.fire_arc_degrees = 4.0   # cant, +-2 degrees
			"gimbal":
				component.fire_arc_degrees = 25.0
			"partial_turret":
				component.fire_arc_degrees = 120.0
			"full_turret":
				component.fire_arc_degrees = 360.0
		component.fire_arc_degrees = class_data.turret_arcs.get(hp_id, component.fire_arc_degrees)

		# Attach weapon if specified
		var weapon_id: String = weapon_map.get(hp_id, "")
		if not weapon_id.is_empty():
			_attach_weapon(hp_node, component, weapon_id, loadout)


## Replaces the weapons of `loadout` with a draw from the faction's table; utility pins stay.
func _draw_loadout(loadout: Dictionary, class_data: ShipDefinition, faction: String,
		discovered: Array[Node3D], seed_value: int) -> void:
	var data := ContentRegistry.get_faction(faction)
	if data == null or data.loadout_table.is_empty():
		return
	var pinned: Dictionary = {}
	for hp_id: String in loadout.get("weapons", {}):
		var weapon := ContentRegistry.get_weapon(loadout["weapons"][hp_id])
		var type := ContentRegistry.get_weapon_type(weapon.type) if weapon != null else null
		if type != null and type.utility:
			pinned[hp_id] = weapon.id
	var sizes := {}
	for hp_node in discovered:
		var parsed := _parse_hardpoint_name(hp_node.name)
		if not pinned.has(parsed["id"]):
			sizes[parsed["id"]] = parsed["size"]
	var weapons := Fit.draw_weapons(data.loadout_table, class_data.roles, sizes, seed_value)
	for hp_id: String in weapons:
		loadout.get("projectiles", {}).erase(hp_id)   # chosen for the default weapon
	weapons.merge(pinned)
	loadout["weapons"] = weapons


func _on_turret(node: Node) -> bool:
	while node != null:
		if node.name.begins_with("turret_"):
			return true
		node = node.get_parent()
	return false


## Built-in turrets (system-ship.md §5 Turret Nodes): a TurretComponent on each `turret_` node that
## has hardpoints under it. Its hardpoints share its aim; the arc comes from their type.
func _configure_turrets(ship: RigidBody3D, node: Node) -> void:
	if node.name.begins_with("turret_") and node is Node3D:
		var hps: Array[HardpointComponent] = []
		hps.assign(node.find_children("*", "HardpointComponent", true, false))
		if not hps.is_empty():
			hps.sort_custom(func(a: HardpointComponent, b: HardpointComponent) -> bool:
				return a.hardpoint_id < b.hardpoint_id)
			var tc := TurretComponent.new()
			tc.name = "TurretComponent"
			tc.owner_ship = ship as Ship
			tc.hardpoints = hps
			tc.hardpoint_type = hps[0].hardpoint_type
			tc.fire_arc_degrees = hps[0].fire_arc_degrees
			for hp in hps:
				if hp.hardpoint_type != tc.hardpoint_type:
					push_warning("ShipFactory: turret '%s' mixes hardpoint types (%s, %s); uses %s" %
						[node.name, tc.hardpoint_type, hp.hardpoint_type, tc.hardpoint_type])
				hp.turret = tc
			node.add_child(tc)
			node.move_child(tc, 0)   # aims before its weapons fire in the same physics tick
			return
	for child in node.get_children():
		_configure_turrets(ship, child)


## The weapon gets the changes of its fitted modules and the loaded projectile of this hardpoint.
func _attach_weapon(hp_node: Node3D, hardpoint: HardpointComponent, weapon_id: String, loadout: Dictionary) -> void:
	var weapon_data: WeaponDefinition = _content_registry.get_weapon(weapon_id)
	if weapon_data == null:
		push_warning("ShipFactory: weapon '%s' not found in ContentRegistry" % weapon_id)
		return

	if weapon_data.size != hardpoint.size:
		push_warning("ShipFactory: weapon '%s' (%s) does not fit hardpoint '%s' (%s)" %
			[weapon_id, weapon_data.size, hardpoint.hardpoint_id, hardpoint.size])
		return

	var model_scene := load(weapon_data.model) as PackedScene if ResourceLoader.exists(weapon_data.model) else null
	if model_scene == null:
		push_warning("ShipFactory: weapon model not found for '%s'" % weapon_id)
		return

	var weapon_model: Node3D = model_scene.instantiate()
	hp_node.add_child(weapon_model)

	# The component builds the muzzle flash and beam of its projectile (WeaponComponent._build_looks). It enters
	# the tree with the ship, after the hardpoint link.
	var weapon_component := WeaponComponent.new()
	weapon_component.initialize(weapon_id, Fit.modded(weapon_data, hardpoint.hardpoint_id, loadout),
			loadout.get("projectiles", {}).get(hardpoint.hardpoint_id, ""))
	hardpoint.set_weapon_model(weapon_model, weapon_component)
	weapon_model.add_child(weapon_component)


# ─── Name Resolution ────────────────────────────────────────────────────────

func _resolve_display_name(variant_data: Dictionary, size_class: StringName,
						   faction: String, variant_id: String) -> String:
	# 1. Explicit faction name
	var faction_names: Dictionary = variant_data.get("faction_display_names", {})
	if faction_names.has(faction):
		return faction_names[faction]

	# 2. Faction vocabulary fallback
	var faction_data: FactionData = _content_registry.get_faction(faction)
	if faction_data == null:
		return variant_data.get("display_name", "Unknown Ship")
	var vocab: Dictionary = faction_data.name_vocabulary
	var class_vocab: Dictionary = vocab.get(String(size_class), {})
	var name_pool: Array = []

	if not class_vocab.is_empty():
		var category := _dominant_part_category(variant_data)
		name_pool = class_vocab.get(category, [])
		if name_pool.is_empty():
			# Fallback to first available category
			var keys := class_vocab.keys()
			if not keys.is_empty():
				name_pool = class_vocab[keys[0]]

	if not name_pool.is_empty():
		# Deterministic selection
		var idx: int = abs(variant_id.hash() + faction.hash()) % name_pool.size()
		return name_pool[idx]

	# 3. Default display_name
	return variant_data.get("display_name", "Unknown Ship")


func _dominant_part_category(variant_data: Dictionary) -> String:
	# Simple heuristic: look at part names for keywords
	var parts: Dictionary = variant_data.get("parts", {})
	for category in parts:
		var part_name: String = parts[category]
		if part_name.find("heavy") != -1:
			return "heavy_hull"
		if part_name.find("fast") != -1 or part_name.find("overdriven") != -1:
			return "fast_engine"

	# Default to standard
	return "standard"


# ─── Color Material Application ─────────────────────────────────────────────

## One shared material per (class, faction) (system-ship.md §Faction colour scheme).
static var _material_cache: Dictionary = {}   # "class|faction" -> ShaderMaterial


func _apply_color_material(ship: Node3D, class_data: ShipDefinition, faction: String) -> void:
	var key := "%s|%s" % [class_data.get_id(), faction]
	var material: ShaderMaterial = _material_cache.get(key)
	if material == null:
		material = _build_color_material(class_data, faction)
		_material_cache[key] = material
	_apply_material_recursive(ship.get_node("ShipVisual"), material)


func _build_color_material(class_data: ShipDefinition, faction: String) -> ShaderMaterial:
	var bal: GameplayBalance = preload("res://core/resources/default_balance.tres")
	return FactionMaterial.build(faction, class_data.color_scheme, bal.engine_glow_strength)


## The shared material, or a copy carrying this part's baked images (parts that have none keep the shared one).
func _with_detail(part: Node, material: Material) -> Material:
	var normal: Texture2D = part.get_meta("detail_normal") if part.has_meta("detail_normal") else null
	var glow: Texture2D = part.get_meta("detail_glow") if part.has_meta("detail_glow") else null
	if normal == null and glow == null:
		return material
	var copy := material.duplicate() as ShaderMaterial
	if normal != null:
		copy.set_shader_parameter("detail_normal", normal)
		copy.set_shader_parameter("detail_normal_strength", 1.0)
	if glow != null:
		copy.set_shader_parameter("detail_glow", glow)
		copy.set_shader_parameter("detail_glow_strength", 1.0)
	return copy


func _apply_material_recursive(node: Node, material: Material) -> void:
	if node is ShieldMesh:
		return  # ShieldMesh manages its own shader; colorize must not override it
	if node is EngineStreamer:
		(node as EngineStreamer).color = material.get_shader_parameter("engine_color")
		return  # own additive material; takes the faction engine colour
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = _with_detail(node, material)
	for child in node.get_children():
		_apply_material_recursive(child, material)


# ─── Engine Points ──────────────────────────────────────────────────────────

## Engine points per mesh, computed once (system-ship.md §Faction colour scheme).
static var _engine_point_cache: Dictionary = {}   # Mesh -> Array[Transform3D]


## Adds EngineEmpty_<category>_<n> markers (-Z = exhaust) for each island of B-coded faces.
func _add_engine_points(part: Node, category: String) -> void:
	if not part is MeshInstance3D or (part as MeshInstance3D).mesh == null:
		return
	var mesh: Mesh = (part as MeshInstance3D).mesh
	if not _engine_point_cache.has(mesh):
		_engine_point_cache[mesh] = _find_engine_points(mesh)
	var n := 0
	for xform: Transform3D in _engine_point_cache[mesh]:
		n += 1
		var marker := Marker3D.new()
		marker.name = "EngineEmpty_%s_%d" % [category, n]
		marker.transform = xform
		part.add_child(marker)
		var streamer := EngineStreamer.new()   # system-effects.md §6 Engine streamer
		streamer.name = "EngineStreamer"
		marker.add_child(streamer)


static func _find_engine_points(mesh: Mesh) -> Array[Transform3D]:
	# Faces whose three corners carry the B code, grouped into islands that share a vertex position.
	var centres: Array[Vector3] = []
	var normals: Array[Vector3] = []   # area-weighted (length = 2 × area)
	var parent: Array[int] = []
	var by_pos: Dictionary = {}        # snapped position -> first face index
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols = arr[Mesh.ARRAY_COLOR]
		if cols == null or (cols as PackedColorArray).is_empty():
			continue
		var idx = arr[Mesh.ARRAY_INDEX]
		var count: int = (idx as PackedInt32Array).size() if idx != null else verts.size()
		for t in range(0, count, 3):
			var c: Array[int] = []
			for i in 3:
				c.append(idx[t + i] if idx != null else t + i)
			var engine := true
			for i in c:
				var col: Color = cols[i]
				if not (col.b > 0.5 and col.r <= 0.5 and col.g <= 0.5):
					engine = false
			if not engine:
				continue
			var f := centres.size()
			var a := verts[c[0]]; var b := verts[c[1]]; var d := verts[c[2]]
			centres.append((a + b + d) / 3.0)
			# Godot front faces wind clockwise: (d - a) × (b - a) points out.
			normals.append((d - a).cross(b - a))
			parent.append(f)
			for i in c:
				var key := verts[i].snapped(Vector3.ONE * 0.001)
				if by_pos.has(key):
					_union(parent, f, by_pos[key])
				else:
					by_pos[key] = f
	var sum_c: Dictionary = {}; var sum_n: Dictionary = {}; var sum_w: Dictionary = {}
	for f in centres.size():
		var r := _root(parent, f)
		var w := normals[f].length()
		sum_c[r] = sum_c.get(r, Vector3.ZERO) + centres[f] * w
		sum_w[r] = sum_w.get(r, 0.0) + w
		sum_n[r] = sum_n.get(r, Vector3.ZERO) + normals[f]
	var out: Array[Transform3D] = []
	for r in sum_c:
		var dir: Vector3 = (sum_n[r] as Vector3).normalized()
		if dir == Vector3.ZERO or sum_w[r] <= 0.0:
			continue
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
		out.append(Transform3D(Basis.looking_at(dir, up), sum_c[r] / sum_w[r]))
	return out


static func _root(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _union(parent: Array[int], a: int, b: int) -> void:
	parent[_root(parent, a)] = _root(parent, b)


# ─── Shield Mesh Creation ────────────────────────────────────────────────────

func _create_shield_mesh(ship: Ship, ship_visual: Node3D,
		shield_hit_effect_id: String, mass: float) -> void:
	var shader: Shader = load("res://assets/shaders/shield_ripple.gdshader")
	if shader == null:
		push_warning("ShipFactory: shield_ripple.gdshader not found — skipping shield mesh")
		return

	# Radius heuristic from mass (GameplayBalance shield_radius_*; R2: was hardcoded).
	var bal: GameplayBalance = preload("res://core/resources/default_balance.tres")
	var radius: float = maxf(bal.shield_radius_min,
		pow(mass / bal.shield_radius_mass_ref, bal.shield_radius_exponent) * bal.shield_radius_scale)

	const _SHIELD_MESH_SCENE := preload("res://gameplay/entities/ShieldMesh.tscn")
	var shield_mesh := _SHIELD_MESH_SCENE.instantiate() as ShieldMesh
	shield_mesh.setup(radius, shader, shield_hit_effect_id)
	shield_mesh.name = "ShieldMesh"

	ship_visual.add_child(shield_mesh)
	ship.shield_mesh = shield_mesh
