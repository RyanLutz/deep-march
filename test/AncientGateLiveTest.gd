extends Node

## Windowed run of the ancient gate flow (system-sites_ancient_gate.md §6.3): prompt, wake (G), open, gate menu (G), select.
## Godot --path . res://test/AncientGateLiveTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/ancient_gate_1 --shots <dir>

const _MAIN := preload("res://Main.tscn")
var _shots := "user://gate_live"
var _shown := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _shown = true)
	_run()


func _place(ship: Ship, to: Vector3) -> void:
	PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(ship.global_basis, to))
	ship.global_position = to
	ship.linear_velocity = Vector3.ZERO


func _shot(name: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("[GateLive] ", name, " choice=", PlayerState.gate_choice, " ship=", PlayerState.get_active_ship().global_position)


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	e.pressed = false
	Input.parse_input_event(e)


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var ship := PlayerState.get_active_ship() as Ship
	var cam := get_viewport().get_camera_3d() as GameCamera
	cam._target_height = 3200.0
	var rec: PlayerRecord = Session.records.values()[0]
	var gs := StarField.get_galaxy_seed()
	for sys in GateNetwork.ancient_systems(gs).slice(0, 3):   # a few known gates for the menu
		if sys != &"test_hub":
			DiscoveryService.learn_code(rec, {"params": {"gate_code": GateNetwork.code_of(sys, gs)}})
	DiscoveryService.send_gate_codes(rec)
	_place(ship, Vector3(0, 0, 1500))   # inside 2 km of the gate, outside the sphere
	await _shot("0_prompt", 2.0)
	await _press(&"dock")               # wake
	await _shot("1_waking", 3.0)
	await _shot("2_open", 14.0)
	await _press(&"dock")               # gate menu
	await _shot("3_menu", 1.5)
	var gc := get_tree().root.find_children("*", "GalaxyContainer", true, false)[0] as GalaxyContainer
	var vc := get_viewport().get_camera_3d()
	for code: String in PlayerState.known_gate_codes:
		var st := StarField.record_for(GateNetwork.system_of_code(code, gs))
		var w := gc.get_star_world_position(st)
		print("[GateLive] gate ", code, " screen ", vc.unproject_position(w), " behind ", vc.is_position_behind(w), " dist_gu ", StarField.current_system.galaxy_position.distance_to(st.galaxy_position), " cam_h ", vc.global_position.y)
	var ids: Array = PlayerState.known_gate_codes.keys()
	var target := GateNetwork.system_of_code(ids[0], gs)
	GameEventBus.galaxy_select_requested.emit(target)
	await _shot("4_selected", 1.0)
	print("[GateLive] DONE woken=", PlayerState.woken_gates, " mode=", PlayerState.game_mode)
	get_tree().quit()
