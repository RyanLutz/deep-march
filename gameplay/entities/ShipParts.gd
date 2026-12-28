extends RefCounted
class_name ShipParts

## Armor and HP of each part of one ship (phase-damage_resolution.md §Part damage). Built by ShipFactory;
## server state. Never writes motion. Ship turns a broken part into broken systems and signals.

const CFG: DamageConfig = preload("res://data/damage_config.tres")

## category -> {hp, max, armor, systems: Array[StringName], hardpoints: Array, box: AABB (ship space),
## outline: PackedVector3Array (XZ convex outline of the collision shape, ship space, Y = 0)}
var parts := {}


## Parts of `ship` from its variant parts (category -> part node name). Call after hulls and hardpoints exist.
static func build(ship: Node3D, def: ShipDefinition, nodes: Dictionary) -> ShipParts:
	var out := ShipParts.new()
	var visual := ship.get_node_or_null("ShipVisual")
	for category: String in nodes:
		var stats: Dictionary = def.part_stats.get(nodes[category], {})
		var hp_max := float(stats.get("hp", 0.0))
		if hp_max <= 0.0:
			hp_max = CFG.part_hp_default
		var p := {"hp": hp_max, "max": hp_max, "armor": armor_of(category, stats),
			"systems": systems_of(stats), "hardpoints": [], "box": AABB(), "outline": PackedVector3Array()}
		var shape := ship.get_node_or_null("CollisionShape3D_" + category) as CollisionShape3D
		if shape != null and shape.shape is ConvexPolygonShape3D:
			var pts := (shape.shape as ConvexPolygonShape3D).points
			if not pts.is_empty():
				var box := AABB(pts[0], Vector3.ZERO)
				for v in pts:
					box = box.expand(v)
				p["box"] = box
				p["outline"] = outline(pts)
		if visual != null:
			for node in visual.get_children():
				if node.get_meta(&"part_category", "") == category:
					p["hardpoints"].assign(node.find_children("*", "HardpointComponent", true, false))
		out.parts[StringName(category)] = p
	return out


## Armor of a part: its part_stats "armor", else the longest matching category prefix, else the default.
static func armor_of(category: String, stats: Dictionary) -> float:
	if stats.has("armor"):
		return clampf(float(stats["armor"]), 0.0, 1.0)
	var best := -1
	var armor := CFG.part_armor_default
	for prefix: String in CFG.part_armor:
		if category.begins_with(prefix) and prefix.length() > best:
			best = prefix.length()
			armor = float(CFG.part_armor[prefix])
	return clampf(armor, 0.0, 1.0)


## Systems a part carries: its part_stats "systems", else derived from its stats and module slots.
static func systems_of(stats: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	if stats.has("systems"):
		for s in stats["systems"]:
			out.append(StringName(s))
		return out
	for key: String in CFG.stat_systems:
		if float(stats.get(key, 0.0)) > 0.0 and not out.has(StringName(CFG.stat_systems[key])):
			out.append(StringName(CFG.stat_systems[key]))
	for slot: Dictionary in stats.get("module_slots", []):
		for c: String in slot.get("categories", []):
			if CFG.module_systems.has(c) and not out.has(StringName(CFG.module_systems[c])):
				out.append(StringName(CFG.module_systems[c]))
	return out


## The part whose collision outline is nearest to `local` (ship space, XZ); inside counts below 0, so on
## overlapping parts the deeper one wins. &"" when no part has a shape.
func at(local: Vector3) -> StringName:
	var best := INF
	var out := &""
	for category: StringName in parts:
		var o: PackedVector3Array = parts[category]["outline"]
		if o.size() < 3:
			continue
		var d := -INF   # signed distance to the convex outline (CCW): the largest edge distance
		for i in o.size():
			var a := o[i]
			var e := o[(i + 1) % o.size()] - a
			if e.length_squared() < 1e-8:
				continue
			var n := Vector3(e.z, 0.0, -e.x).normalized()   # outward for a counter-clockwise outline in (x, z)
			d = maxf(d, (Vector3(local.x, 0.0, local.z) - a).dot(n))
		if d < best:
			best = d
			out = category
	return out


## XZ convex outline of points (monotone chain), Y = 0, counter-clockwise in (x, z).
static func outline(points: PackedVector3Array) -> PackedVector3Array:
	var pts: Array = []
	for v in points:
		pts.append(Vector3(v.x, 0.0, v.z))
	pts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x or (a.x == b.x and a.z < b.z))
	var hull: Array = []
	for pass_i in 2:
		var start := hull.size()
		for v: Vector3 in pts:
			while hull.size() >= start + 2 and _cross(hull[-2], hull[-1], v) <= 0.0:
				hull.pop_back()
			hull.append(v)
		hull.pop_back()
		pts.reverse()
	return PackedVector3Array(hull)


static func _cross(o: Vector3, a: Vector3, b: Vector3) -> float:
	return (a.x - o.x) * (b.z - o.z) - (a.z - o.z) * (b.x - o.x)


## Applies a hit: returns [hull damage after armor, broke now].
func hit(category: StringName, amount: float) -> Array:
	var p: Dictionary = parts.get(category, {})
	if p.is_empty():
		return [amount, false]
	var cut := amount * (1.0 - float(p["armor"]))
	if p["hp"] <= 0.0:
		return [cut, false]
	p["hp"] = maxf(float(p["hp"]) - cut, 0.0)
	return [cut, p["hp"] <= 0.0]


func is_broken(category: StringName) -> bool:
	return parts.has(category) and parts[category]["hp"] <= 0.0


## Systems whose every carrying part is broken.
func broken_systems() -> Array[StringName]:
	var whole := {}
	var any := {}
	for p: Dictionary in parts.values():
		for s: StringName in p["systems"]:
			any[s] = true
			if p["hp"] > 0.0:
				whole[s] = true
	var out: Array[StringName] = []
	for s: StringName in any:
		if not whole.has(s):
			out.append(s)
	return out


## category -> missing HP (only damaged parts), for the ship transfer record.
func missing() -> Dictionary:
	var out := {}
	for category: StringName in parts:
		var lost := float(parts[category]["max"]) - float(parts[category]["hp"])
		if lost > 0.0:
			out[String(category)] = lost
	return out


## A whole part with armor of at least ram_armor_min.
func has_ram() -> bool:
	for p: Dictionary in parts.values():
		if p["hp"] > 0.0 and float(p["armor"]) >= CFG.ram_armor_min:
			return true
	return false
