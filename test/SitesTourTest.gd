extends Node

## Live tour of the hand-authored test system (test_hub): warps to each location kind, frames the camera on
## its sites and saves screenshots + MANIFEST.txt. Windowed; not a pass/fail test.
## Godot --path . res://test/SitesTourTest.tscn --resolution 1280x720 -- --start test_hub --shots <dir>

const _MAIN := preload("res://Main.tscn")
## [file name, location, site id (first match, or "" = location centre), camera height, occurrence, action]
const _SHOTS := [
	["01a_hub_station", "planet_1", "hub_station", 600.0, 0, ""],
	["01b_patrol_checkpoint", "planet_1", "patrol_checkpoint", 400.0, 0, ""],
	["02_belt_cluster_dense", "belt_1", "asteroid_field", 1000.0, 0, ""],
	["03a_very_large_asteroid", "belt_1", "very_large_asteroid", 300.0, 0, ""],
	["03b_ice_pocket", "belt_1", "ice_pocket", 400.0, 0, ""],
	["04a_graveyard", "belt_2", "graveyard", 600.0, 0, ""],
	["04b_derelict_ship", "belt_2", "derelict_ship", 150.0, 0, ""],
	["04c_derelict_trap", "belt_2", "derelict_ship", 150.0, 1, ""],
	["04d_dead_satellite", "belt_2", "dead_satellite", 150.0, 0, ""],
	["05_pirate_hideout", "hideout_1", "pirate_outpost", 500.0, 0, ""],
	["06a_minefield_before_scan", "minefield_1", "minefield", 250.0, 0, ""],
	["06b_minefield_after_scan", "minefield_1", "minefield", 250.0, 0, "scan"],
	["07_radiation_zone", "radiation_1", "radiation_zone", 1200.0, 0, ""],
	["08_gas_cloud", "planet_2", "gas_cloud", 1200.0, 0, ""],
	["09_common_gate_ring", "jump_gate_1", "jump_gate_structure", 1200.0, 0, ""],
	["10a_ancient_gate", "ancient_gate_1", "ancient_gate_structure", 1200.0, 0, ""],
	["10d_ancient_mystery", "ancient_gate_1", "ancient_mystery", 150.0, 0, ""],
	["10b_collapsed_gate", "deep_space_1", "ancient_ruin", 700.0, 0, ""],
	["10c_collapsed_gate_near", "deep_space_1", "ancient_ruin", 260.0, 0, ""],
	["11_strange_planet", "strange_3", "strange_planet_landmark", 150.0, 0, ""],
	["11b_crystal_field", "strange_3", "crystal_field", 450.0, 0, ""],
	["11c_crystal_spire", "strange_3", "crystal_spire", 350.0, 0, ""],
	["11d_crystal_labyrinth", "strange_3", "crystal_labyrinth", 500.0, 0, ""],
	["11e_leviathan_ribs", "strange_3", "leviathan_ribs", 600.0, 0, ""],
	["11f_mote_veil", "strange_3", "mote_veil", 500.0, 0, ""],
	["12_rogue_body", "rogue_4", "rogue_body_landmark", 150.0, 0, ""],
	["12b_frozen_wreck", "rogue_4", "frozen_wreck", 150.0, 0, ""],
	["12c_ice_shard_field", "rogue_4", "ice_shard_field", 400.0, 0, ""],
	["13_natural_wonder", "wonder_1", "natural_wonder_landmark", 150.0, 0, ""],
	["14_spatial_rift", "rift_1", "spatial_rift_landmark", 150.0, 0, ""],
	["15a_research_probe", "strange_3", "research_probe", 80.0, 0, ""],
	["15b_memorial_buoy", "wonder_1", "memorial_buoy", 60.0, 0, ""],
	["15c_dead_probe", "rift_1", "dead_probe", 80.0, 0, ""],
	["15d_flotsam_debris_field", "rogue_4", "debris_field", 250.0, 0, ""],
]

var _shots := "user://sites_tour"
var _shown: Array[StringName] = []
var _manifest: Array[String] = []
var _cam: Camera3D
var _hidden: Array[CanvasLayer] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(id: StringName) -> void:
		_shown.append(id)
		print("[SitesTour] shown %s" % id))
	GameEventBus.warp_request_rejected.connect(func(r: String) -> void: print("[SitesTour] rejected %s" % r))
	_run()


func _run() -> void:
	while _shown.is_empty() or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	_cam = get_viewport().get_camera_3d()
	print("[SitesTour] camera %s (%s)" % [_cam, _cam.get_script().resource_path if _cam.get_script() else "no script"])
	var cur := &""
	var scanned_here := false
	var only := OS.get_cmdline_user_args().find("--only")   # comma list of shot name starts
	for s in _SHOTS:
		if only >= 0 and not Array(OS.get_cmdline_user_args()[only + 1].split(",")).any(func(p: String) -> bool: return s[0].begins_with(p)):
			continue
		var loc := StringName("test_hub/" + s[1])
		if loc != cur:
			var ok := await _warp(loc)
			cur = loc
			scanned_here = false
			if not ok:
				_manifest.append("%s.png | %s | warp did not arrive | PROBLEM: warp timeout" % [s[0], loc])
				continue
		_hud(false)
		await _frame(loc, s)
		if s[5] == "scan" and not scanned_here:
			scanned_here = true
			GameEventBus.request_scan.emit()
			await get_tree().create_timer(SiteGenerator.config().scan_time_sec + 2.0).timeout
		for h: AncientHum in get_tree().get_nodes_in_group(AncientHum.GROUP):
			print("[SitesTour] hum %s playing %s, %.0f dB, pitch %.2f" % [h.stream.resource_path, h.playing, h.volume_db, h.pitch_scale])
		await _shot(s[0], loc, s)
	_hud(true)
	await _maps()
	var f := FileAccess.open("%s/MANIFEST.txt" % _shots, FileAccess.WRITE)
	f.store_string("\n".join(_manifest) + "\n")
	f.close()
	print("[SitesTour] DONE")
	get_tree().quit()


func _warp(id: StringName) -> bool:
	if _shown.back() == id:
		return true
	var n := _shown.size()
	GameEventBus.request_warp.emit(id)
	var t := 0.0
	while _shown.size() == n and t < 400.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(3.0).timeout
	return _shown.size() > n


## Camera over the site: release the follow target, then place it with the camera's own height/tilt rules.
## Hide every CanvasLayer that is shown (remembering which), or show those again.
func _hud(on: bool) -> void:
	if on:
		for n in _hidden:
			if is_instance_valid(n):
				n.visible = true
		_hidden.clear()
		return
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			n.visible = false
			_hidden.append(n)


func _frame(loc: StringName, s: Array) -> void:
	var p := _near_body(_site_pos(loc, s[2], s[4]))
	var h: float = s[3]
	_cam = get_viewport().get_camera_3d()
	_cam.release()
	_cam.set("_target_height", h)
	_cam.set("_current_height", h)
	_cam.rotation_degrees = Vector3(-_cam.call("_tilt"), 0, 0)
	_cam.global_position = Vector3(p.x, h, p.z + GameCamera._depth_back(h, _cam.call("_tilt")))
	await get_tree().create_timer(1.5).timeout


## The asteroid-registered body (site bodies, mines) nearest to `p` within 1500 m, else `p`.
func _near_body(p: Vector3) -> Vector3:
	var best := 1500.0
	var out := p
	for a: Node3D in EntityRegistry.of(PlayerState.get_active_ship()).query(&"asteroid"):
		if not is_instance_valid(a):
			continue
		var d := (a.global_position - p).length()
		if d < best:
			best = d
			out = a.global_position
	return out


func _site_pos(loc: StringName, site_id: String, nth: int) -> Vector3:
	var def := LocationDirectory.get_definition(loc)
	var k := 0
	for d in def.sites:
		if String(d.get("site_id", "")) == site_id:
			if k == nth:
				return d.get("position", Vector3.ZERO)
			k += 1
	return Vector3.ZERO


func _shot(name_: String, loc: StringName, s: Array) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name_])
	var p := _site_pos(loc, s[2], s[4])
	var ship := PlayerState.get_active_ship()
	var reg := EntityRegistry.of(ship)
	var near_a := 0
	var near_s := 0
	for a in reg.query(&"asteroid"):
		if is_instance_valid(a) and (a.global_position - p).length() < s[3] * 1.5:
			near_a += 1
	for sh in reg.query(&"ship"):
		if is_instance_valid(sh) and (sh.global_position - p).length() < s[3] * 1.5:
			near_s += 1
	var prob := "" if near_a + near_s > 0 else "PROBLEM: no asteroid/site bodies or ships within view radius"
	_manifest.append("%s.png | %s | site %s, camera h=%d %s | %d bodies, %d ships in view radius %s" % [
		name_, loc, s[2], int(s[3]), s[5], near_a, near_s, prob])
	print("[SitesTour] shot %s" % _manifest.back())


func _maps() -> void:
	await _warp(&"test_hub/planet_1")
	GameEventBus.request_scan.emit()
	await get_tree().create_timer(SiteGenerator.config().scan_time_sec + 2.0).timeout
	_action(&"toggle_map")
	await get_tree().create_timer(0.7).timeout
	_action(&"map_tab_2")
	await get_tree().create_timer(0.7).timeout
	await _plain("16_system_map", "test_hub", "system map, all locations")
	_action(&"map_tab_1")
	await get_tree().create_timer(0.7).timeout
	await _plain("17_local_map", "test_hub/planet_1", "local map with contacts after a scan")


func _plain(name_: String, loc: String, what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name_])
	_manifest.append("%s.png | %s | %s | " % [name_, loc, what])


func _action(a: StringName) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	Input.parse_input_event(e)
	var up := InputEventAction.new()
	up.action = a
	Input.parse_input_event(up)
