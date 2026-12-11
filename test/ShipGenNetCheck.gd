extends Node3D

## Headless check of generated ships over the network (system-netcode.md §5.3 Generated ships).
## Server side: the seed prewarm, genome_list() and spawns from the seed. The genomes go
## through var_to_bytes / bytes_to_var (the wire). Client side: receive_genomes() prewarms,
## replicas build from the received genome. Each replica mesh must equal the server mesh, the
## client side must not call pick (ShipGen.pick_count), and a prewarmed replica spawn must not
## wait for a build (MAX_SPAWN_MS).
## Run: timeout 300 Godot --headless --path . res://test/ShipGenNetCheck.tscn

const CLASS_ID := "zenith"
const MAX_SPAWN_MS := 50.0
const WATCHDOG_SEC := 120.0

var _phase := 0
var _tasks: Array = []
var _items: Array = []
var _factory: ShipFactory


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SEC).timeout.connect(func(): print("SUMMARY FAIL (watchdog)"); get_tree().quit(2))
	_factory = ShipFactory.new()
	add_child(_factory)
	_tasks = ShipGen._tasks.values()


func _process(_delta: float) -> void:
	for t: int in _tasks:
		if not WorkerThreadPool.is_task_completed(t):
			return
	if _phase == 0:   # server prewarm done: send the list, client starts its builds
		_phase = 1
		var bytes := var_to_bytes(ShipFactory.genome_list())
		_items = bytes_to_var(bytes)
		print("genome list: %d genomes, %d bytes (%d per genome)" % [_items.size(), bytes.size(),
				var_to_bytes(_items[0][2]).size()])
		ShipGen.pick_count = 0
		ShipFactory.receive_genomes(_items)
		_tasks = ShipGen._tasks.values()
		print("client prewarm tasks: %d" % _tasks.size())
		return
	set_process(false)
	_finish()


func _finish() -> void:
	var ok := _items.size() == ContentRegistry.get_ship(CLASS_ID).variants.size()
	var x := 0.0
	for it: Array in _items:
		var vid: String = it[1]
		var server := _factory.spawn_ship(CLASS_ID, vid, Vector3(x, 0, 0), "sol", false, {}, "default", self) as Ship
		var picks_before := ShipGen.pick_count
		var d: Dictionary = bytes_to_var(var_to_bytes({"genome": server.genome}))   # client_spawn data
		var t0 := Time.get_ticks_usec()
		var replica := _factory.spawn_ship(CLASS_ID, vid, Vector3(x, 0, 60), "sol", false, {}, "default",
				self, 0, true, 0.0, Vector3.ZERO, d.genome) as Ship
		var spawn_ms := (Time.get_ticks_usec() - t0) / 1000.0
		var picks := ShipGen.pick_count - picks_before
		x += 40.0
		var same := 0
		var total := 0
		for mi in server.get_node("ShipVisual").get_children():
			if not mi is MeshInstance3D:
				continue
			total += 1
			var rm := replica.get_node("ShipVisual").get_node_or_null(NodePath(mi.name)) as MeshInstance3D
			if rm != null and rm.mesh != mi.mesh and rm.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] \
					== mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				same += 1
		var good: bool = total > 0 and same == total and picks == 0 and spawn_ms <= MAX_SPAWN_MS \
				and replica.genome == server.genome
		ok = ok and good
		print("%s  replica spawn %.1f ms  same meshes %d/%d  client picks %d  %s" % [vid, spawn_ms,
				same, total, picks, "ok" if good else "FAIL"])
	print("SUMMARY PASS" if ok else "SUMMARY FAIL")
	get_tree().quit(0 if ok else 1)
