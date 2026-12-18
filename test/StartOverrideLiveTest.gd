extends Node

## Live test (system-start_systems.md, Start override): Main started in test_hub by `--start`, the system
## map lists every location, warps to 3 kinds, then the common gate jump to test_gates. Not headless.
## Godot --path . res://test/StartOverrideLiveTest.tscn --resolution 1600x900 -- --start test_hub [--shots <dir>]

const _MAIN := preload("res://Main.tscn")
var _shots := "user://start_override_live"
var _shown: Array[StringName] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(id: StringName) -> void:
		_shown.append(id)
		print("[StartOverrideLive] shown %s" % id))
	GameEventBus.warp_request_rejected.connect(func(r: String) -> void: print("[StartOverrideLive] rejected %s" % r))
	_run()


func _run() -> void:
	while _shown.is_empty() or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var sys := LocationDirectory.system_of(_shown[0])
	var all := LocationDirectory.get_system(sys)
	var known := 0
	for d in all:
		if PlayerState.knows_location(d):
			known += 1
	print("[StartOverrideLive] start %s system %s: %d locations, %d known (docked hub ok if planet_1)" % [_shown[0], sys, all.size(), known])
	await _shot("1_start")
	_action(&"toggle_map")
	await get_tree().create_timer(0.5).timeout
	_action(&"map_tab_2")
	await get_tree().create_timer(0.5).timeout
	await _shot("2_system_map")
	_action(&"toggle_map")
	for id in [&"test_hub/belt_2", &"test_hub/strange_3", &"test_hub/jump_gate_1"]:
		if _shown[0] != &"test_hub/jump_gate_1":   # `--start-location test_hub/jump_gate_1`: only the gate jump runs
			await _warp(id)
	await _shot("3_at_gate")
	var ship := PlayerState.get_active_ship()
	var def := LocationDirectory.get_definition(_shown.back())
	var gi := GateNetwork.gate_site_index(def)
	print("[StartOverrideLive] gate site %d, ship %s" % [gi, ship.position])
	# Test-only: put the ship at the gate and mark it found (approach discovery needs the real flight).
	var rec := Session.local_record()
	var ring := GateNetwork.ring_of(def)
	ship.position = (ring.pos as Vector3) + (ring.axis as Vector3) * 3000.0   # on the approach side, inside the use radius
	ship.linear_velocity = Vector3.ZERO
	rec.discovered_sites[SiteGenerator.site_key(def.id, gi)] = true
	print("[StartOverrideLive] gate check: %s" % RequestRouter.gate_jump_check(rec, [""]))
	GameEventBus.request_gate_jump.emit("")
	await get_tree().create_timer(2.0).timeout
	var n := _shown.size()
	var t := 0.0
	while _shown.size() == n and t < 200.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if fmod(t, 10.0) == 0.0 and is_instance_valid(ship):
			print("[StartOverrideLive] t=%.0f pos %s vel %.0f pass %s" % [t, ship.position, ship.linear_velocity.length(), (ship.get_node("AIPilot") as AIPilot).has_gate_pass()])
	print("[StartOverrideLive] after gate: %s" % _shown.back())
	await get_tree().create_timer(2.0).timeout
	await _shot("4_test_gates")
	print("[StartOverrideLive] DONE")
	get_tree().quit()


func _warp(id: StringName) -> void:
	var n := _shown.size()
	GameEventBus.request_warp.emit(id)
	var t := 0.0
	while _shown.size() == n and t < 90.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(1.0).timeout
	await _shot("w_" + String(id).replace("/", "_"))


func _action(a: StringName) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	Input.parse_input_event(e)
	var up := InputEventAction.new()
	up.action = a
	Input.parse_input_event(up)


func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name_])
