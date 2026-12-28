class_name Station
extends StaticBody3D

## A station in a location (system-stations.md §13.4). One static body for the whole station.
## Each module adds its visual and one collision shape per hitbox. The body is placed once,
## before it enters the tree. Nothing moves it later. Only visual nodes spin.

## Entity id from EntityRegistry.register().
var net_id: int = 0
var definition: StationDefinition = null
var layout: StationLayout = null
## Radius (m) of the circle around the core centre that contains all modules, for group paths.
var nav_radius: float = 0.0
## "<location id>#<n>": the name both sides use for this station. Set by the spawner.
var station_key: String = ""
## Site key of the station site it was built from (system-sites.md §6), "" when not from a site.
var site_key: String = ""
## Role id of a generated station. Set by the spawner.
var role: StringName = &""

## Per model path: {"parts": {part name: visual prototype}, "hitboxes": {part name: Array of
## {"shape": Shape3D, "xform": Transform3D}}}. Loaded once, shared by all stations.
static var _models: Dictionary = {}

## Hollow asteroid shape (system-hollow_asteroid.md), set by HollowRock.build; empty otherwise. Keys:
## centre (station frame), outer_r, radius_m, cavity_r, segments, kinds, walls, band_m, entry_h, class_max.
var hollow: Dictionary = {}
var _cap_fade: float = 1.0

var _nav_local: Vector3 = Vector3.ZERO
## One entry per spin node: {"node": Node3D, "base": Basis, "axis": Vector3, "rate": float (rad/s)}.
var _spins: Array[Dictionary] = []
## Transform of each module in the station frame, by module index.
var _module_xforms: Array[Transform3D] = []
var _module_nodes: Array[Node3D] = []
var _berths: Array[Dictionary] = []
var _berths_built: bool = false


## Builds a station under `parent` with the core centre at `center` (y = 0), yaw 0.
## A replica builds the same shapes: its own projectile rays must stop at the station.
## Returns null on a bad definition.
static func build(parent: Node3D, definition: StationDefinition, center: Vector3,
		node_name: String = "Station", key: String = "") -> Station:
	var cfg: StationConfig = ContentRegistry.get_station_config()
	var layout: StationLayout = StationLayout.from_definition(definition,
			func(id: StringName) -> StationModuleDefinition: return ContentRegistry.get_station_module(id), cfg)
	if layout == null or layout.modules.is_empty():
		push_error("Station: layout of '%s' is not valid" % definition.id)
		return null

	var station := Station.new()
	station.name = node_name
	station.definition = definition
	station.layout = layout
	station.station_key = key   # seeds a generated rock
	var core_centre: Vector3 = station._build_modules(cfg.grid_unit)
	# Placed once, before the node enters the tree (the core centre lands on `center`).
	station.position = Vector3(center.x - core_centre.x, 0.0, center.z - core_centre.z)
	parent.add_child(station)
	var reg: EntityRegistry = EntityRegistry.of(station)
	if reg == null:
		push_warning("Station: no entity registry; the station is not registered")
	else:
		reg.register(station, &"station")
	return station


## The station child of `parent` with this key, or null.
static func find_by_key(parent: Node, key: String) -> Station:
	for c in parent.get_children():
		if c is Station and (c as Station).station_key == key:
			return c
	return null


## One module visual with the faction material: no collision, no spin. For the builder.
## `faction` is the layout faction; a module with its own faction keeps it. Null if the part is missing.
static func build_module_visual(def: StationModuleDefinition, faction: StringName) -> Node3D:
	if def.model == "":
		return null
	var proto: Node = _load_model(def.model)["parts"].get(def.part)
	if proto == null:
		return null
	var visual: Node3D = proto.duplicate()
	apply_material(visual, def.faction if def.faction != &"" else faction)
	return visual


## Module transform in the station frame (same formula as in `_build_modules`).
static func module_xform_at(def: StationModuleDefinition, cell: Vector3i, rotation: int, unit: float) -> Transform3D:
	var origin: Vector3i = StationLayout.module_origin(def, cell, rotation)
	return Transform3D(Basis(Vector3.UP, -rotation * PI / 2.0), Vector3(origin) * unit)


## Centre of the core footprint in the station frame.
func core_centre() -> Vector3:
	var m: Dictionary = layout.modules[_core_index()]
	var cells: Array[Vector3i] = StationLayout.placed_cells(m["def"], m["cell"], m["rotation"])
	return _box_of(cells, ContentRegistry.get_station_config().grid_unit)["centre"]


## Obstacle centre on the play plane (the core centre, which is the station centre).
func nav_center() -> Vector3:
	var p: Vector3 = global_position + _nav_local if is_inside_tree() else position + _nav_local
	return Vector3(p.x, 0.0, p.z)


## Visual node of module `index` (for tests).
func module_node(index: int) -> Node3D:
	return _module_nodes[index]


## Module transform in the station frame (for tests).
func module_transform(index: int) -> Transform3D:
	return _module_xforms[index]


## Index of the module whose placed cells hold the play-plane point `world` (global), or -1
## (station view picking, system-docking.md §12.3).
func module_at(world: Vector3) -> int:
	var unit: float = ContentRegistry.get_station_config().grid_unit
	var local := to_local(Vector3(world.x, 0.0, world.z)) if is_inside_tree() else world - position
	var cell := Vector3i(floori(local.x / unit), 0, floori(local.z / unit))
	for i in layout.modules.size():
		var m: Dictionary = layout.modules[i]
		for c in StationLayout.placed_cells(m["def"], m["cell"], m["rotation"]):
			if c.x == cell.x and c.z == cell.z:
				return i
	return -1


## One entry per landing berth of every module, in module order then berth order (system-docking.md
## §3.4). The index in this array is the berth index used by docking. Computed once, then cached.
## Keys: module, berth, def, rank, entry, hold, exit, out, mouth, reachable.
func landing_berths() -> Array[Dictionary]:
	if _berths_built:
		return _berths
	_berths_built = true
	var cfg: StationConfig = ContentRegistry.get_station_config()
	var unit := cfg.grid_unit
	var occupied: Dictionary = {}
	for m in layout.modules:
		for c in StationLayout.placed_cells(m["def"], m["cell"], m["rotation"]):
			occupied[Vector3i(c.x, 0, c.z)] = true
	var centre := _flat(_nav_local + position)
	var circle := nav_radius + cfg.mouth_clearance_m
	for mi in layout.modules.size():
		var mdef: StationModuleDefinition = layout.modules[mi]["def"]
		if not mdef.has_function(&"landing"):
			continue
		var xf := transform * _module_xforms[mi]
		for bi in mdef.berths.size():
			var bd: BerthDefinition = mdef.berths[bi]
			if bd.kind != "landing":
				continue
			var rank := cfg.ship_size_order.find(StringName(bd.ship_class_max))
			if rank < 0:
				push_warning("Station: berth %d of '%s' has unknown ship_class_max '%s'; skipped" % [bi, mdef.id, bd.ship_class_max])
				continue
			var entry := _flat(xf * bd.entry)
			var hold := _flat(xf * bd.hold)
			var out := (entry - hold).normalized()
			var mouth := _lane_mouth(entry, out, centre, circle)
			var reachable := _lane_clear(entry - position, mouth - position, occupied, unit)
			if is_hollow():   # lanes inside the cavity: the mouth is the lane entry (system-hollow_asteroid.md §5)
				mouth = entry
				reachable = Vector2(entry.x - centre.x, entry.z - centre.z).length() < float(hollow["cavity_r"])
			_berths.append({"module": mi, "berth": bi, "def": bd, "rank": rank,
				"entry": entry, "hold": hold, "exit": _flat(xf * bd.exit), "out": out,
				"mouth": mouth, "reachable": reachable})
	return _berths


## Point `p` with y = 0.
static func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0.0, p.z)


## First point of the ray `from + out * t` (t >= 0) outside the circle; `from` itself when it is outside.
static func _lane_mouth(from: Vector3, out: Vector3, centre: Vector3, radius: float) -> Vector3:
	var d := from - centre
	var c := d.dot(d) - radius * radius
	if c >= 0.0:
		return from
	var b := d.dot(out)
	return from + out * (-b + sqrt(b * b - c))


## True when no sample point of the segment lies in an occupied cell.
static func _lane_clear(from: Vector3, to: Vector3, occupied: Dictionary, unit: float) -> bool:
	var n := int(ceil(from.distance_to(to) / (unit * 0.25)))
	for i in n + 1:
		var p := from.lerp(to, float(i) / maxf(n, 1))
		if occupied.has(Vector3i(floori(p.x / unit), 0, floori(p.z / unit))):
			return false
	return true


## S4 hook (system-docking.md §10): a damaged berth module will stop working. Always true until S4.
func module_working(_index: int) -> bool:
	return true


## Production lines of the working modules (system-economy.md §9.3), in module then line order:
## {"module": index, "inputs": {good: units}, "outputs": {good: units}, "cycles": int}. A module that
## does not work offers none.
func economy_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in layout.modules.size():
		if not module_working(i):
			continue
		for line: Dictionary in (layout.modules[i]["def"] as StationModuleDefinition).production:
			out.append({"module": i, "inputs": (line.get("inputs", {}) as Dictionary).duplicate(),
				"outputs": (line.get("outputs", {}) as Dictionary).duplicate(), "cycles": int(line.get("cycles", 0))})
	return out


## Tells the instance bus the current lines. Call on spawn and whenever a module's working state
## changes (the S4 damage hook calls it; module_working is a stub until then).
func announce_economy() -> void:
	if station_key != "" and is_inside_tree():
		LocationEventBus.of(self).station_economy_changed.emit(station_key, market_role(), economy_lines())


## A station of a black market faction trades as one, whatever its build role (system-trade.md §7).
func market_role() -> StringName:
	return &"black_market" if definition != null and FactionData.has_black_market(definition.faction) else role


## Service functions of the working modules: the union of their functions, kept only when listed in
## `shown`, sorted (system-docking.md §8.3).
func services(shown: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = []
	for i in layout.modules.size():
		if not module_working(i):
			continue
		for f in (layout.modules[i]["def"] as StationModuleDefinition).functions:
			if shown.has(f) and not out.has(f):
				out.append(f)
	# A refinery buys the materials it makes (system-mining.md §7).
	if (market_role() == &"black_market" or out.has(&"ore_processing")) and shown.has(&"market") and not out.has(&"market"):
		out.append(&"market")
	out.sort()
	return out


func _ready() -> void:
	set_process(spin_wanted(not _spins.is_empty() or not hollow.is_empty(), DisplayServer.get_name()))


## Spin runs only with a spin node and a display (a headless server skips it).
static func spin_wanted(has_spin: bool, display_name: String) -> bool:
	return has_spin and display_name != "headless"


func _process(delta: float) -> void:
	# No server clock exists yet, so spin runs on the local clock.
	spin_to(Time.get_ticks_msec() / 1000.0)
	if not hollow.is_empty():
		_fade_cap(delta)


# ─── Hollow asteroid (system-hollow_asteroid.md) ─────────────────────────────

func is_hollow() -> bool:
	return not hollow.is_empty()


## True when the play-plane point `p` (global) is inside the cavity.
func inside_hollow(p: Vector3) -> bool:
	var c := nav_center()
	return is_hollow() and Vector2(p.x - c.x, p.z - c.z).length() < float(hollow["cavity_r"])


## The open ways in, for paths (GroupPath): [direction (y = 0), cavity radius] per gap or gate sector.
func hollow_entries() -> Array:
	var out: Array = []
	if not is_hollow():
		return out
	var w := TAU / int(hollow["segments"])
	for i in int(hollow["segments"]):
		if String(hollow["kinds"][i]) in ["gap", "gate"]:
			out.append([Vector3(cos(i * w), 0.0, sin(i * w)), float(hollow["cavity_r"])])
	return out


## The ways in as path points: [outer point, inner point, half width, direction] per entry (global, y = 0).
## Outer: entry_outer_m outside the nav circle. Inner: entry_inner_ratio of the cavity radius.
func hollow_points() -> Array:
	var out: Array = []
	if not is_hollow():
		return out
	var c := nav_center()
	var hc := HollowRock.config()
	var half := sin(PI / int(hollow["segments"])) * float(hollow["cavity_r"]) * 0.8
	for e: Array in hollow_entries():
		var dir: Vector3 = e[0]
		out.append([c + dir * (nav_radius + hc.entry_outer_m), c + dir * float(e[1]) * hc.entry_inner_ratio, half, dir])
	return out


## The entry whose inner point is nearest `near` (global), as in hollow_points. [] when none.
func hollow_exit(near: Vector3) -> Array:
	var best: Array = []
	for e: Array in hollow_points():
		if best.is_empty() or near.distance_to(e[1]) < near.distance_to(best[1]):
			best = e
	return best


## §7: the top cap fades out while the local player's ship or camera is inside the outer radius, or the
## player is docked here. Client view only: the instance shader parameter `fade` and visibility.
func _fade_cap(delta: float) -> void:
	var cap := get_node_or_null("HollowRock/Cap") as MeshInstance3D
	if cap == null:
		return
	var want := 0.0 if _local_inside() else 1.0
	_cap_fade = move_toward(_cap_fade, want, delta / maxf(HollowRock.config().fade_sec, 0.01))
	cap.set_instance_shader_parameter(&"fade", _cap_fade)
	cap.visible = _cap_fade > 0.001


func _local_inside() -> bool:
	if station_key != "" and PlayerState.docked_at == station_key:
		return true
	var c := nav_center()
	var r := float(hollow["outer_r"])
	var ship := PlayerState.get_active_ship()
	var looks: Array[Node3D] = [ship, get_tree().root.get_camera_3d()]   # the shown world is drawn by the root camera
	for n in looks:
		if n != null and n.is_inside_tree() and n.get_world_3d() == get_world_3d() \
				and Vector2(n.global_position.x - c.x, n.global_position.z - c.z).length() < r:
			return true
	return false


## Sets every spin node to its angle at time `t` (seconds). Visual nodes only.
func spin_to(t: float) -> void:
	for s in _spins:
		(s["node"] as Node3D).basis = (s["base"] as Basis) * Basis(s["axis"], float(s["rate"]) * t)


func _core_index() -> int:
	for i in layout.modules.size():
		if layout.modules[i]["def"].role == "core":
			return i
	return 0


## Min corner, max corner and centre (m) of a set of cells.
static func _box_of(cells: Array[Vector3i], unit: float) -> Dictionary:
	var lo := Vector3i(cells[0].x, 0, cells[0].z)
	var hi := lo
	for c in cells:
		lo = Vector3i(mini(lo.x, c.x), 0, mini(lo.z, c.z))
		hi = Vector3i(maxi(hi.x, c.x), 0, maxi(hi.z, c.z))
	var lo_m := Vector3(lo.x, 0.0, lo.z) * unit
	var hi_m := Vector3(hi.x + 1, 0.0, hi.z + 1) * unit
	return {"min": lo_m, "max": hi_m, "centre": (lo_m + hi_m) * 0.5}


## Named visual prototypes of a parts file.
static func load_parts(path: String) -> Dictionary:
	return _load_model(path)["parts"]


## Adds visuals, shapes and spin nodes. Returns the core centre in the station frame.
func _build_modules(unit: float) -> Vector3:
	var rock := {}   # generated rock: centre (station frame) and reach
	for m in layout.modules:
		var def: StationModuleDefinition = m["def"]
		var origin: Vector3i = StationLayout.module_origin(def, m["cell"], m["rotation"])
		var xform := Transform3D(Basis(Vector3.UP, -int(m["rotation"]) * PI / 2.0), Vector3(origin) * unit)
		var node := _module_node(def, xform)

		if def.rock_radius_m > 0.0:
			rock = StationRock.build(def, station_key, self, node, xform, def.faction)
			rock["centre"] = xform * (rock["centre"] as Vector3)
			continue
		_add_visual(def, node, xform, true)

	# The nav circle is centred on the core centre and reaches the farthest module corner.
	_nav_local = core_centre()
	nav_radius = layout.radius_m(unit)
	if definition.hollow_size != &"":   # a hollow asteroid round the core (system-hollow_asteroid.md)
		rock = HollowRock.build(self, _nav_local)
		for m: Dictionary in rock.get("modules", []):
			var mi := add_free_module(m["def"], m["xform"], m["collide"], unit)
			if m.has("gate"):
				HollowGate.attach(self, _module_nodes[mi], m["gate"], (m["def"] as StationModuleDefinition).hull_hp)
	if not rock.is_empty():   # the rock may reach past its footprint cells
		var d: Vector3 = (rock["centre"] as Vector3) - _nav_local
		nav_radius = maxf(nav_radius, Vector2(d.x, d.z).length() + float(rock["reach"]))
	return core_centre()


## The holder node of the next module, placed once at `xform` (station frame).
func _module_node(def: StationModuleDefinition, xform: Transform3D) -> Node3D:
	var node := Node3D.new()
	node.name = "Module_%d_%s" % [_module_nodes.size(), def.id]
	node.transform = xform
	add_child(node)
	_module_xforms.append(xform)
	_module_nodes.append(node)
	return node


## Visual, spin nodes and (with `collide`) hitbox shapes of one module at `xform` under `node`.
## A module with no model (a hollow asteroid core) adds nothing.
func _add_visual(def: StationModuleDefinition, node: Node3D, xform: Transform3D, collide: bool) -> void:
	if def.model == "":
		return
	var model: Dictionary = _load_model(def.model)
	var proto: Node = model["parts"].get(def.part)
	if proto == null:
		push_warning("Station: part '%s' not found in %s" % [def.part, def.model])
	else:
		var visual: Node3D = proto.duplicate()
		apply_material(visual, def.faction if def.faction != &"" else definition.faction)
		node.add_child(visual)
		for s in def.spin:
			var spin_node := visual.find_child(String(s.get("node", "")), true, false) as Node3D
			if spin_node == null:
				push_warning("Station: spin node '%s' not found in part '%s'" % [s.get("node", ""), def.part])
				continue
			_spins.append({"node": spin_node, "base": spin_node.basis,
				"axis": (s.get("axis", Vector3.UP) as Vector3).normalized(),
				"rate": deg_to_rad(float(s.get("rate_deg_sec", 0.0)))})
	if not collide:
		return
	# Default layer and mask 1, the same as asteroids and ships.
	for h: Dictionary in model["hitboxes"].get(def.part, []):
		var cs := CollisionShape3D.new()
		cs.shape = h["shape"]
		cs.transform = xform * (h["xform"] as Transform3D)
		add_child(cs)


## A module placed off the grid at `xform` (station frame): a part on a hollow asteroid wall or floor
## (system-hollow_asteroid.md §4). It joins the layout (services, berths, picking): its "cell" and
## "rotation" are the nearest grid cell and quarter turn, for picking only.
func add_free_module(def: StationModuleDefinition, xform: Transform3D, collide: bool, unit: float) -> int:
	_add_visual(def, _module_node(def, xform), xform, collide)
	var fwd := xform.basis.z
	var rot := posmod(roundi(-atan2(fwd.x, fwd.z) / (PI / 2.0)), 4)
	var size := Vector3(def.size_cells.x, 0, def.size_cells.z) if rot % 2 == 0 else Vector3(def.size_cells.z, 0, def.size_cells.x)
	var mid := xform * (Vector3(def.size_cells.x, 0, def.size_cells.z) * unit * 0.5)
	var cell := Vector3i(roundi(mid.x / unit - size.x * 0.5), 0, roundi(mid.z / unit - size.z * 0.5))
	layout.modules.append({"id": def.id, "def": def, "cell": cell, "rotation": rot, "stage": 0, "free": true})
	_berths_built = false
	return layout.modules.size() - 1


## One faction material per faction id, shared by all stations (no engine glow).
static var _materials: Dictionary = {}


static func faction_material(faction: StringName) -> ShaderMaterial:
	if not _materials.has(faction):
		_materials[faction] = FactionMaterial.build(String(faction), {}, 0.0)
	return _materials[faction]


static func apply_material(node: Node, faction: StringName) -> void:
	var mat := faction_material(faction)
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		# A "_rock" mesh keeps its own vertex colours (system-pirates.md "Corsair hideout").
		if n is MeshInstance3D and not String(n.name).ends_with("_rock"):
			(n as MeshInstance3D).material_override = mat
		stack.append_array(n.get_children())


## Loads the parts file once. Keeps one detached visual prototype per part and the hitbox shapes.
static func _load_model(path: String) -> Dictionary:
	if _models.has(path):
		return _models[path]
	var model := {"parts": {}, "hitboxes": {}}
	_models[path] = model
	if not ResourceLoader.exists(path):
		push_error("Station: model not found: %s" % path)
		return model
	var root: Node = (ResourceLoader.load(path) as PackedScene).instantiate()
	var hitbox_bodies: Array[Node] = []
	for child in root.get_children():
		if "-hitbox" in String(child.name):
			hitbox_bodies.append(child)
	for child in hitbox_bodies:
		var body := child as Node3D
		var part: String = String(child.name).split("-hitbox")[0]
		if not model["hitboxes"].has(part):
			model["hitboxes"][part] = []
		for cs in child.get_children():
			if cs is CollisionShape3D:
				model["hitboxes"][part].append({"shape": cs.shape,
					"xform": body.transform * (cs as CollisionShape3D).transform})
	for child in root.get_children():
		if child is Node3D and not child in hitbox_bodies:
			root.remove_child(child)
			model["parts"][String(child.name)] = child
	root.free()
	return model
