class_name AsteroidField
extends Node3D

## One asteroid field site (system-asteroids/system-asteroid_fields.md). Every rock is drawn; a rock is a physics
## body (`SiteBody`) only while a ship is near. The server field makes and frees the bodies; a replica field
## (remote client) is a picture: it draws the rocks that have no replica body and follows `field_changed`.

const META := &"asteroid_fields"   # instance meta: {site key: AsteroidField}

var site_key: String = ""
## The rocks with rank < population exist (the repopulation count N); `alive()` is that minus the destroyed.
var population: int = 0
var replica: bool = false

var _cfg: AsteroidFieldConfig
var _world_cfg: WorldConfig
var _entry: Dictionary = {}
var _center := Vector3.ZERO
var _radius: float = 0.0
var _rocks: Array = []
var _by_cell: Dictionary = {}   # cell id -> index into _rocks
var _gone: Dictionary = {}      # cell id -> true (destroyed while the instance lives)
var _bodies: Dictionary = {}    # cell id -> SiteBody
var _units: Dictionary = {}     # cell id -> ore units left of a partly mined rock (system-mining.md §4.4)
var _visual: Dictionary = {}    # cell id -> MeshInstance3D
var _timer: float = 0.0
var _bus: LocationEventBus
var _registry: EntityRegistry
var _warned: bool = false


## `entry`: an `asteroid_field` entry of LocationSpawner.fields_of (with `population` after the catch-up).
func setup(entry: Dictionary, world_cfg: WorldConfig, is_replica: bool) -> void:
	_entry = entry
	_world_cfg = world_cfg
	replica = is_replica
	site_key = String(entry["site_key"])
	_cfg = AsteroidFieldGen.config()
	var c: Array = entry.get("center", [0.0, 0.0])
	_center = Vector3(float(c[0]), 0.0, float(c[1]))
	_radius = float(entry["radius"])
	_rocks = AsteroidFieldGen.rocks(site_key, _radius, float(entry["density"]), entry.get("size_weights", {}),
			world_cfg, _cfg)
	for k in _rocks.size():
		_by_cell[_rocks[k]["cell"]] = k
		var look := _look_of(_rocks[k])
		_rocks[k]["type"] = Mining.look_type(look)
		_rocks[k]["richness"] = look["richness"]
	population = clampi(int(entry.get("population", _rocks.size())), 0, _rocks.size())


func _ready() -> void:
	var inst := _instance()
	if inst != null:
		var fields: Dictionary = inst.get_meta(META, {})
		fields[site_key] = self
		inst.set_meta(META, fields)
	if not replica:
		_registry = EntityRegistry.of(self)
		_registry.register(self, &"asteroid_field")
		_bus = LocationEventBus.of(self)
	else:
		GameEventBus.field_changed.connect(_on_field_changed)
	set_physics_process(not replica)
	if DisplayServer.get_name() != "headless":
		_build_visuals()


func _exit_tree() -> void:
	var inst := _instance()
	if inst != null and inst.has_meta(META):
		(inst.get_meta(META) as Dictionary).erase(site_key)


## The field of `site_key` in the instance of `node` (null when there is none).
static func of(node: Node, key: String) -> AsteroidField:
	var n := node
	while n != null and not (n is LocationInstance):
		n = n.get_parent()
	if n == null:
		return null
	return (n.get_meta(META, {}) as Dictionary).get(key) as AsteroidField


func rock_count() -> int:
	return _rocks.size()


## Rocks alive now (rank under the repopulation count, not destroyed).
func alive() -> int:
	return maxi(0, population - _gone.size())


## The body of rock `cell` now, or null (no ship near, or the rock is gone).
func body_of(cell: int) -> SiteBody:
	var b: Variant = _bodies.get(cell)
	return b if is_instance_valid(b) and not (b as Node).is_queued_for_deletion() else null


func rock_exists(cell: int) -> bool:
	return _by_cell.has(cell) and _exists(_by_cell[cell])


func live_bodies() -> int:
	return _bodies.size()


## {site_key, population, gone cells} for a peer that enters (SnapshotServer).
func state() -> Array:
	return [site_key, population, PackedInt32Array(_gone.keys())]


func _instance() -> LocationInstance:
	var n: Node = get_parent()
	while n != null and not (n is LocationInstance):
		n = n.get_parent()
	return n as LocationInstance


# ─── Rocks ───────────────────────────────────────────────────────────────────

func _exists(k: int) -> bool:
	var r: Dictionary = _rocks[k]
	return int(r["rank"]) < population and not _gone.has(int(r["cell"]))


func _home(r: Dictionary) -> Vector3:
	return _center + Vector3(float(r["x"]), 0.0, float(r["z"]))


## The `look` of a rock (system-asteroids.md richness and types): the site template plus the rock's own values.
func _look_of(r: Dictionary) -> Dictionary:
	var look: Dictionary = (_entry["look"] as Dictionary).duplicate(true)
	var cell := int(r["cell"])
	look["obj_index"] = cell
	look["field_cell"] = cell
	var gen := AsteroidMeshBuilder.config()
	var ar := RandomNumberGenerator.new()
	ar.seed = hash([site_key, cell, "/asteroid"])
	look["richness"] = clampf(float(_entry["rich"]) + float(_entry["lean"]) * gen.lean_gain
			+ ar.randfn(0.0, gen.spread), 0.0, 1.0)
	var type := String(look["asteroid_type"])
	var chance := ar.randf()
	if bool(_entry.get("strange_kind", false)) or (type == "rock" and bool(_entry.get("strange_sys", false))
			and chance < gen.strange_fraction):
		type = "strange"
	look["asteroid_type"] = type
	Mining.stamp(look)
	return look


# ─── Drawing ─────────────────────────────────────────────────────────────────

func _build_visuals() -> void:
	var inst := _instance()
	var sys := String(LocationDirectory.system_of(inst.definition.id)) if inst != null and inst.definition != null else ""
	var gs: int = StarField.get_galaxy_seed() if StarField != null else 0
	var rock := AsteroidMeshBuilder.rock_color(sys, gs)
	var normal := AsteroidMeshBuilder.meshes(sys, gs, false)
	var strange: Array = []
	for r: Dictionary in _rocks:
		var is_strange := AsteroidMeshBuilder.has_crystals(String(r["type"]))
		if is_strange and strange.is_empty():
			strange = AsteroidMeshBuilder.meshes(sys, gs, true)
		var list: Array = strange if is_strange else normal
		if list.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = list[posmod(int(r["pick"]), list.size())]
		mi.scale = Vector3.ONE * (float(r["diameter"]) * 0.5)
		mi.position = _home(r)
		mi.rotation.y = float(r["yaw"])
		mi.visibility_range_end = _cfg.draw_distance_m
		mi.visible = _exists(_by_cell[int(r["cell"])]) and not _bodies.has(int(r["cell"]))
		AsteroidMeshBuilder.apply_look(mi, String(r["type"]), float(r["richness"]), rock)
		add_child(mi)
		_visual[int(r["cell"])] = mi


func _show_rock(cell: int) -> void:
	var mi: MeshInstance3D = _visual.get(cell)
	if mi != null:
		mi.visible = _by_cell.has(cell) and _exists(_by_cell[cell]) and not _bodies.has(cell)


# ─── Bodies on demand (server) ───────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	_timer += delta
	if _timer < _cfg.check_interval_s:
		return
	_timer = 0.0
	PerformanceMonitor.begin("AsteroidField.check")
	_check()
	PerformanceMonitor.end("AsteroidField.check")


func _ship_positions() -> Array:
	var out: Array = []
	var reach := _radius + _cfg.release_radius_m + _cfg.cell_m
	var seen: Dictionary = {}
	for s in _registry.query(&"ship"):
		if not is_instance_valid(s) or (s as Node).is_queued_for_deletion():
			continue
		var p := to_local((s as Node3D).global_position)
		p.y = 0.0
		if p.distance_to(_center) > reach:
			continue
		var key := Vector2i(floori(p.x / _cfg.cell_m), floori(p.z / _cfg.cell_m))
		if seen.has(key):
			continue
		seen[key] = true
		out.append(p)
	return out


func _check() -> void:
	var ships := _ship_positions()
	var act2 := _cfg.activate_radius_m * _cfg.activate_radius_m
	var rel2 := _cfg.release_radius_m * _cfg.release_radius_m
	var c := _cfg.cell_m
	# release: settled bodies with no ship near
	for cell: int in _bodies.keys():
		var b: SiteBody = _bodies[cell]
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			_bodies.erase(cell)
			continue
		var near := false
		for p: Vector3 in ships:
			if _flat2(p, b.position) <= rel2:
				near = true
				break
		if near or not _settled(b, _rocks[_by_cell[cell]]):
			continue
		_bodies.erase(cell)
		b.queue_free()
		_show_rock(cell)
	# activate: rocks within reach of a ship, nearest first
	var wanted: Array = []
	for p: Vector3 in ships:
		var i0 := floori((p.x - _center.x - _cfg.activate_radius_m) / c)
		var i1 := floori((p.x - _center.x + _cfg.activate_radius_m) / c)
		var j0 := floori((p.z - _center.z - _cfg.activate_radius_m) / c)
		var j1 := floori((p.z - _center.z + _cfg.activate_radius_m) / c)
		for i in range(i0, i1 + 1):
			for j in range(j0, j1 + 1):
				var cell := AsteroidFieldGen.cell_id(i, j)
				var k: int = _by_cell.get(cell, -1)
				if k < 0 or _bodies.has(cell) or not _exists(k):
					continue
				var d2 := _flat2(p, _home(_rocks[k]))
				if d2 <= act2:
					wanted.append([d2, cell])
	if wanted.is_empty():
		return
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var budget := _cfg.spawns_per_check
	var room := _cfg.bodies_max - _instance_bodies()
	for w: Array in wanted:
		if budget <= 0:
			break
		if room <= 0:
			if not _warned:
				_warned = true
				push_warning("[AsteroidField] %d bodies: no more rock bodies are made" % _cfg.bodies_max)
			break
		var cell: int = w[1]
		if _bodies.has(cell):
			continue   # a duplicate wanted entry
		var r: Dictionary = _rocks[_by_cell[cell]]
		var clear := float(r["diameter"]) * 0.5 + _cfg.spawn_clear_m
		var blocked := false
		for s in _registry.query(&"ship"):
			if is_instance_valid(s) and _flat2(to_local((s as Node3D).global_position), _home(r)) < clear * clear:
				blocked = true
				break
		if blocked:
			continue
		_make_body(r)
		budget -= 1
		room -= 1
	PerformanceMonitor.set_count("AsteroidField.bodies", _instance_bodies())


func _instance_bodies() -> int:
	var n := 0
	for f in _registry.query(&"asteroid_field"):
		n += (f as AsteroidField).live_bodies()
	return n


func _settled(b: SiteBody, r: Dictionary) -> bool:
	return _flat2(b.position, _home(r)) < _cfg.settle_move_m * _cfg.settle_move_m \
			and absf(angle_difference(b.rotation.y, float(r["yaw"]))) < _cfg.settle_yaw_rad \
			and b.linear_velocity.length() < _cfg.settle_speed_mps and b.angular_velocity.length() < 0.2


func _make_body(r: Dictionary) -> void:
	var cell := int(r["cell"])
	var look := _look_of(r)
	if _units.has(cell):
		look["units"] = _units[cell]
	var body := LocationSpawner.spawn_asteroid(_instance(), _home(r), String(r["tier"]), _world_cfg, 0, look,
			float(r["yaw"]))
	_bodies[cell] = body
	_show_rock(cell)
	if _bus != null:
		_bus.asteroid_spawned.emit(body)


static func _flat2(a: Vector3, b: Vector3) -> float:
	return (a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)


## Ore units left of the rock of `cell`: a body freed and made again is not full again.
func set_units(cell: int, left: int) -> void:
	_units[cell] = left


## A body of this field was destroyed (SiteBody._destroy): the rock stays gone while the instance lives.
func rock_destroyed(cell: int) -> void:
	_gone[cell] = true
	_bodies.erase(cell)
	_show_rock(cell)
	if _bus != null:
		_bus.field_changed.emit(site_key, population, PackedInt32Array([cell]))


## A body (server or replica) of cell `cell` is in the tree / has left it.
func body_up(cell: int, body: SiteBody) -> void:
	_bodies[cell] = body
	_show_rock(cell)


func body_down(cell: int, body: SiteBody) -> void:
	if _bodies.get(cell) == body:
		_bodies.erase(cell)
		_show_rock(cell)


# ─── Replica (remote client) ─────────────────────────────────────────────────

func _on_field_changed(key: String, pop: int, gone_cells: PackedInt32Array) -> void:
	if key != site_key or not replica:
		return
	var changed := pop != population
	population = pop
	for cell in gone_cells:
		_gone[cell] = true
		_show_rock(cell)
	if changed:
		for cell: int in _visual.keys():
			_show_rock(cell)


## Rocks without a body, as [centre, radius] (group paths, arrival scatter): the virtual rocks.
func virtual_obstacles(min_radius: float) -> Array:
	var out: Array = []
	for k in _rocks.size():
		var r: Dictionary = _rocks[k]
		var rad := float(r["diameter"]) * 0.5
		if rad >= min_radius and _exists(k) and not _bodies.has(int(r["cell"])):
			out.append([_home(r), rad])
	return out


## True when a rock (with or without a body) is within `radius` of `pos`.
func rock_near(pos: Vector3, radius: float) -> bool:
	if _flat2(pos, _center) > pow(_radius + _cfg.cell_m + radius, 2.0):
		return false
	for k in _rocks.size():
		var r: Dictionary = _rocks[k]
		if _exists(k) and _flat2(pos, _home(r)) < pow(float(r["diameter"]) * 0.5 + radius, 2.0):
			return true
	return false
