extends Node

## Windowed probe: Main at the start, prints frame cost every 3 s for 21 s, then quits.
## Godot --path . res://test/PerfProbe.tscn -- [--start <system>] [--vsync-off]

const _MAIN := preload("res://Main.tscn")


func _ready() -> void:
	if "--vsync-off" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--fps60" in OS.get_cmdline_user_args():
		Engine.max_fps = 60
	add_child(_MAIN.instantiate())
	for i in 7:
		await get_tree().create_timer(3.0).timeout
		print("[PerfProbe] t=%d fps=%d proc=%.1fms phys=%.1fms draws=%d prims=%d objs=%d nodes=%d ships=%d ai=%d ents=%d ai_ms=%.2f proj_ms=%.2f phys_ms=%.2f mem=%dMB vram=%dMB" % [
			(i + 1) * 3, Performance.get_monitor(Performance.TIME_FPS),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_custom_monitor("DeepMarch/ships_active"),
			Performance.get_custom_monitor("DeepMarch/ai_ships_active"),
			Performance.get_custom_monitor("DeepMarch/location_entities"),
			Performance.get_custom_monitor("DeepMarch/ai_ms"), Performance.get_custom_monitor("DeepMarch/projectile_ms"), Performance.get_custom_monitor("DeepMarch/physics_ms"),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	get_tree().quit()
