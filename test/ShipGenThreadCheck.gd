extends Node3D

## Headless check of the thread build (system-ship.md §5 Thread build). ContentRegistry starts
## the Zenith prewarms at startup. While they run, no main-thread frame may pass MAX_FRAME_MS.
## Then ShipFactory spawns every variant; each mesh must equal a main-thread build.
## Run: timeout 300 Godot --headless --path . res://test/ShipGenThreadCheck.tscn

const CLASS_ID := "zenith"
const MAX_FRAME_MS := 50.0
const WATCHDOG_SEC := 120.0

var _tasks: Array = []
var _last_us := 0
var _max_frame_ms := 0.0
var _frames := 0
var _t0 := 0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SEC).timeout.connect(func(): print("SUMMARY FAIL (watchdog)"); get_tree().quit(2))
	_tasks = ShipGen._tasks.values()
	print("prewarm tasks in flight: %d" % _tasks.size())
	_t0 = Time.get_ticks_usec()
	_last_us = _t0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	_max_frame_ms = maxf(_max_frame_ms, (now - _last_us) / 1000.0)
	_last_us = now
	_frames += 1
	for t: int in _tasks:
		if not WorkerThreadPool.is_task_completed(t):
			return
	set_process(false)
	_finish((now - _t0) / 1000.0)


func _finish(build_ms: float) -> void:
	var def: ShipDefinition = ContentRegistry.get_ship(CLASS_ID)
	var ok := _tasks.size() == def.variants.size()
	var frames_ok := _max_frame_ms <= MAX_FRAME_MS
	print("thread build: %.0f ms, %d frames, max frame %.1f ms  %s" % [build_ms, _frames, _max_frame_ms,
			"ok" if frames_ok else "FAIL"])
	ok = ok and frames_ok
	var tpl: ShipGenTemplate = load(ContentRegistry.get_asset_path(def, "template"))
	var factory := ShipFactory.new()
	add_child(factory)
	var x := 0.0
	for vid: String in def.variants:
		var t0 := Time.get_ticks_usec()
		var ship := factory.spawn_ship(CLASS_ID, vid, Vector3(x, 0, 0), "sol", false, {}, "default", self)
		var spawn_ms := (Time.get_ticks_usec() - t0) / 1000.0
		x += 40.0
		var sync := ShipGen.build(tpl, int(def.variants[vid].get("seed", 0)))
		var same := 0
		for name: String in sync.parts:
			var mi := ship.get_node("ShipVisual").get_node_or_null(name) as MeshInstance3D
			var want: PackedVector3Array = MeshWriter.arrays(sync.parts[name], ShipGen.COLORS)[Mesh.ARRAY_VERTEX]
			if mi != null and mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == want:
				same += 1
		var good: bool = same == sync.parts.size() and spawn_ms <= MAX_FRAME_MS
		ok = ok and good
		print("%s  spawn %.1f ms  same meshes %d/%d  %s" % [vid, spawn_ms, same, sync.parts.size(), "ok" if good else "FAIL"])
	print("SUMMARY PASS" if ok else "SUMMARY FAIL")
	get_tree().quit(0 if ok else 1)
