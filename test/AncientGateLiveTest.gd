extends Node

## Windowed look at the three-ring ancient gate (system-sites_ancient_gate.md §6.2): closed (tumbling), then open (aligned).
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


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var ship := PlayerState.get_active_ship() as Ship
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var cam := get_viewport().get_camera_3d() as GameCamera
	cam._target_height = 3200.0
	_place(ship, Vector3(0, 0, 1500))   # outside 1 km: closed
	await _shot("0_closed", 2.0)
	var rec: PlayerRecord = Session.records.values()[0]
	var gs := StarField.get_galaxy_seed()
	var code := ""
	for sys in GateNetwork.ancient_systems(gs):
		if sys != &"test_hub":
			code = GateNetwork.code_of(sys, gs)
			break
	rec.gate_choice = code
	PlayerState.gate_choice = code
	_place(ship, Vector3(0, 0, 900))    # inside 1 km, in front of the gate
	await _shot("1_red", 2.5)
	await _shot("2_yellow", 2.0)
	await _shot("3_white", 2.0)
	await _shot("4_blue", 1.2)
	await _shot("5_burst", 0.8)
	await _shot("6_burst2", 0.5)
	await _shot("7_toroid", 1.5)
	await _shot("8_cooling", 3.0)
	await _shot("9_cool", 9.0)
	# A side camera (test only): the game camera looks straight down, so the hole is edge-on there.
	var side := Camera3D.new()
	side.far = 100000.0
	add_child(side)
	side.global_position = Vector3(1900, 700, 2000)
	side.look_at(Vector3.ZERO)
	side.current = true
	await _shot("10_side", 1.0)
	side.global_position = Vector3(700, 300, 1800)
	side.look_at(Vector3.ZERO)
	await _shot("11_side_close", 1.0)
	print("[GateLive] DONE")
	get_tree().quit()
