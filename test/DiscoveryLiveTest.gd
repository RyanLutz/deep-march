extends Node

## Live test (Build 10, system-discovery.md): Main, the start location, then the map window by real
## input: LOCAL zoomed out (contact ring, contacts and known site bodies), C (scan ring while it runs),
## the result, then SYSTEM (pips). Not headless (needs a renderer). Logs [DiscoveryLive] lines.
## Godot --path . res://test/DiscoveryLiveTest.tscn --resolution 1600x900 -- [--shots <dir>]

const _MAIN := preload("res://Main.tscn")

var _shots := "user://discovery_live"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	SiteGenerator.set_start_mode("authored")
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(_run, CONNECT_ONE_SHOT)
	GameEventBus.scan_completed.connect(func(sites: int, pips: int) -> void:
		print("[DiscoveryLive] scan_completed sites=%d pips=%d" % [sites, pips]))


func _run(id: StringName) -> void:
	print("[DiscoveryLive] shown %s" % id)
	await get_tree().create_timer(3.0).timeout
	_action(&"toggle_map")
	await get_tree().create_timer(0.5).timeout
	var map := _find(get_tree().root) as LocalMapView
	map.zoom_at(map.size * 0.5, SiteGenerator.config().contact_range_m * 1.3 / UITokens.LOCAL_MAP_START_HALF_M)
	await _shot("1_tiers")
	_log_tiers(map)
	_action(&"scan")
	await get_tree().create_timer(1.0).timeout
	await _shot("2_scanning")
	await get_tree().create_timer(SiteGenerator.config().scan_time_sec + 0.5).timeout
	map.zoom_at(map.size * 0.5, SiteGenerator.config().scan_range_m * 1.1 / (SiteGenerator.config().contact_range_m * 1.3))
	await _shot("3_scanned")
	_log_tiers(map)
	_action(&"map_tab_2")
	await get_tree().create_timer(0.5).timeout
	await _shot("4_system_pips")
	print("[DiscoveryLive] pips %s" % [PlayerState.location_pips.keys()])
	print("[DiscoveryLive] DONE")
	get_tree().quit()


func _log_tiers(map: LocalMapView) -> void:
	var n := [0, 0, 0]
	for a in EntityRegistry.of(map).query(&"asteroid"):
		n[map.tier_of(a)] += 1
	print("[DiscoveryLive] bodies hidden=%d contact=%d known=%d" % n)


func _action(a: StringName) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	Input.parse_input_event(e)
	var up := InputEventAction.new()
	up.action = a
	Input.parse_input_event(up)


func _find(n: Node) -> Node:
	if n is LocalMapView:
		return n
	for c in n.get_children():
		var f := _find(c)
		if f != null:
			return f
	return null


func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_shots, name_]
	get_viewport().get_texture().get_image().save_png(path)
	print("[DiscoveryLive] shot %s" % ProjectSettings.globalize_path(path))
