class_name ShipGen

## Seed to ship parts, for any class template (system-shipgen §12). The class rules live in the
## template's builder script, which has three static functions:
##   pick(tpl, seed, attempt) -> genome   hero_genome(tpl) -> genome   build_parts(p) -> {name: Part} or {}
## The server calls build() and sends the genome; clients call build_genome() with it.

## literal choice (GODOT_PLAN §4): tries before the base ship is used
const MAX_TRIES := 16


## Template constants with the genome on top: the `p` every builder function reads.
static func params(tpl: ShipGenTemplate, genome: Dictionary) -> Dictionary:
	var p := tpl.constants.duplicate(true)
	p.merge(genome, true)
	return p


## {genome, parts, attempt}. attempt = -1 means every try failed and this is the base ship.
static func build(tpl: ShipGenTemplate, seed: int) -> Dictionary:
	PerformanceMonitor.begin("ShipGen.build")
	var out := _build(tpl, seed)
	PerformanceMonitor.end("ShipGen.build")
	return out


## build() without the metric: PerformanceMonitor is not thread-safe, worker builds skip it.
static func _build(tpl: ShipGenTemplate, seed: int) -> Dictionary:
	var out := {}
	for attempt in MAX_TRIES:
		pick_count += 1
		var genome: Dictionary = tpl.builder.call("pick", tpl, seed, attempt)
		var parts := build_genome(tpl, genome)
		if not parts.is_empty():
			out = {"genome": genome, "parts": parts, "attempt": attempt}
			break
	if out.is_empty():
		var hero: Dictionary = tpl.builder.call("hero_genome", tpl)
		out = {"genome": hero, "parts": build_genome(tpl, hero), "attempt": -1}
	return out


static func build_genome(tpl: ShipGenTemplate, genome: Dictionary) -> Dictionary:
	return tpl.builder.call("build_parts", params(tpl, genome))


## FNV-1a seed of one ship class in one system (GODOT_PLAN §4).
static func variant_seed(galaxy_seed: int, system_id: String, faction: String, class_id: String, version: int) -> int:
	return ShipGenRng.fnv("%d/%s/%s/%s/%d" % [galaxy_seed, system_id, faction, class_id, version])


## literal choice: hull points are merged on this grid (m) before the convex hull
const HULL_CELL := 0.15

## vertex colour per face code (MeshWriter.commit)
const COLORS: Array[Color] = [Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1)]

# Keys are "template path|seed" or "template path|g<genome hash>". _lock guards all four
# (system-ship §5 Thread build).
static var _scenes := {}   # key -> parts root Node3D (never in the tree)
static var _tasks := {}    # key -> WorkerThreadPool task id of a prewarm still to collect
static var _done := {}     # key -> {genome, parts, surfaces}: a finished worker build
static var _genomes := {}  # key -> genome of the built root (the server sends it, netcode §5.3)
static var _lock := Mutex.new()
## Calls of the builder's pick() (test hook: a client build from a genome must not add any).
## ponytail: not locked, worker builds may lose a count; tests only read zero / non-zero.
static var pick_count := 0


static func _key(tpl: ShipGenTemplate, seed: int) -> String:
	return "%s|%d" % [tpl.resource_path, seed]


## ponytail: 32-bit Dictionary.hash(); a collision would show the wrong cached ship.
## Key order counts: a genome that went through var_to_bytes keeps its order.
static func _gkey(tpl: ShipGenTemplate, genome: Dictionary) -> String:
	return "%s|g%d" % [tpl.resource_path, genome.hash()]


static func _from_genome(tpl: ShipGenTemplate, genome: Dictionary) -> Dictionary:
	return {"genome": genome, "parts": build_genome(tpl, genome)}


## Start the build on a worker thread, so a later scene() does not wait for it.
static func prewarm(tpl: ShipGenTemplate, seed: int) -> void:
	_prewarm(_key(tpl, seed), func() -> Dictionary: return _build(tpl, seed))


## Client: worker build of a genome the server sent (no pick); scene_from_genome() collects it.
static func prewarm_genome(tpl: ShipGenTemplate, genome: Dictionary) -> void:
	var g := genome.duplicate(true)
	_prewarm(_gkey(tpl, genome), func() -> Dictionary: return _from_genome(tpl, g))


static func _prewarm(key: String, make: Callable) -> void:
	_lock.lock()
	if not _scenes.has(key) and not _tasks.has(key):
		_tasks[key] = WorkerThreadPool.add_task(func(): _thread_build(key, make), false, "ShipGen " + key)
	_lock.unlock()


## Worker thread: plain data only (genome, parts, mesh arrays). No nodes, no PerformanceMonitor.
static func _thread_build(key: String, make: Callable) -> void:
	var result: Dictionary = make.call()
	var surfaces := {}
	for name: String in result.parts:
		surfaces[name] = MeshWriter.arrays(result.parts[name], COLORS)
	result["surfaces"] = surfaces
	_lock.lock()
	_done[key] = result
	_lock.unlock()


## Parts root for ShipFactory (system-ship §5 Generated parts). A fresh duplicate each call.
## Main thread only. Waits for a running prewarm; builds here when there was none. Server side:
## this picks the genome from the seed.
static func scene(tpl: ShipGenTemplate, seed: int) -> Node3D:
	return _scene(tpl, _key(tpl, seed), func() -> Dictionary: return build(tpl, seed))


## Client replica: parts root from the genome the server sent. Never picks (netcode §5.3).
static func scene_from_genome(tpl: ShipGenTemplate, genome: Dictionary) -> Node3D:
	return _scene(tpl, _gkey(tpl, genome), func() -> Dictionary:
		PerformanceMonitor.begin("ShipGen.build")
		var out := _from_genome(tpl, genome)
		PerformanceMonitor.end("ShipGen.build")
		return out)


## The genome scene(tpl, seed) picked (builds the root first if needed). Main thread only.
static func genome(tpl: ShipGenTemplate, seed: int) -> Dictionary:
	var key := _key(tpl, seed)
	_lock.lock()
	var has := _genomes.has(key)
	_lock.unlock()
	if not has:
		scene(tpl, seed).free()
	_lock.lock()
	var g: Dictionary = _genomes[key]
	_lock.unlock()
	return g


static func _scene(tpl: ShipGenTemplate, key: String, make: Callable) -> Node3D:
	_lock.lock()
	var root: Node3D = _scenes.get(key)
	var task: int = _tasks.get(key, -1)
	_tasks.erase(key)
	_lock.unlock()
	if root == null:
		var result: Dictionary
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			_lock.lock()
			result = _done[key]
			_done.erase(key)
			_lock.unlock()
		else:
			result = make.call()
		root = to_scene(tpl, result.genome, result.parts, result.get("surfaces", {}))
		_lock.lock()
		_scenes[key] = root
		_genomes[key] = result.genome
		_lock.unlock()
	return root.duplicate()


## surfaces: MeshWriter.arrays per part name from a worker build; {} = make them here.
static func to_scene(tpl: ShipGenTemplate, genome: Dictionary, parts: Dictionary, surfaces := {}) -> Node3D:
	var p := params(tpl, genome)
	var hitbox: Dictionary = tpl.builder.get_script_constant_map().get("HITBOX", {})
	var root := Node3D.new()
	root.name = "ShipGenParts"
	for name: String in parts:
		var part: MeshWriter.Part = parts[name]
		var mi := MeshInstance3D.new()
		mi.name = name
		mi.mesh = MeshWriter.to_mesh(surfaces[name]) if surfaces.has(name) else MeshWriter.commit(part, COLORS)
		if not part.glow_pattern.is_empty():
			mi.set_meta("glow_pattern", part.glow_pattern)
		root.add_child(mi)
		if hitbox.has(name):
			root.add_child(_hitbox(name, part, hitbox[name], p))
	var hp_part: Node3D = root.get_node(tpl.builder.get_script_constant_map().HARDPOINT_PART)
	for hp: Array in tpl.builder.call("hardpoints", p):
		var marker := Node3D.new()
		marker.name = hp[0]
		marker.transform = hp[1]
		hp_part.add_child(marker)
	return root


static func _hitbox(name: String, part: MeshWriter.Part, kind: String, p: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name + "-hitbox"
	var groups: Array = []
	if kind == "sphere":
		var s := SphereShape3D.new()
		s.radius = p.CORE_RADIUS
		var cs := CollisionShape3D.new()
		cs.shape = s
		body.add_child(cs)
		return body
	if kind == "sides":
		groups = [PackedVector3Array(), PackedVector3Array()]
		for v in part.verts:
			groups[0 if v.x >= 0 else 1].append(v)
	else:
		groups = [part.verts]
	for pts: PackedVector3Array in groups:
		var seen := {}
		var hull := PackedVector3Array()
		for v in pts:
			var g := MeshWriter.to_godot(v)
			var cell := Vector3i((g / HULL_CELL).round())
			if not seen.has(cell):
				seen[cell] = true
				hull.append(g)
		var s := ConvexPolygonShape3D.new()
		s.points = hull
		var cs := CollisionShape3D.new()
		cs.shape = s
		body.add_child(cs)
	return body
