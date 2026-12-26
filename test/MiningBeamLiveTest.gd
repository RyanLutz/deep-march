extends Node

## Windowed look of mining (system-mining.md §4.5, §4.6, §5): the ore looks side by side, the beam on a rock,
## the hover label, HOLD FULL and the marked bodies on the local map. Not headless.
## Godot --path . res://test/MiningBeamLiveTest.tscn --resolution 1280x720 -- --start test_hub --start-location test_hub/belt_1 --shots <dir>

const _MAIN := preload("res://Main.tscn")
const BEAM := "mining_beam-small"

var _shots := "user://mining_live"
var _shown := false
var _target: SiteBody
var _ship: Ship


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots))
	for id: String in ContentRegistry.ships:   # test setup: every default weapon is the mining beam
		var w: Dictionary = (ContentRegistry.ships[id] as ShipDefinition).default_loadout.get("weapons", {})
		for hp in w:
			w[hp] = BEAM
	add_child(_MAIN.instantiate())
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void: _shown = true)
	_run()


## After Session wrote the player command, before the ship reads it.
func _physics_process(_delta: float) -> void:
	if is_instance_valid(_target) and is_instance_valid(_ship):
		_ship.input_aim_target = _target.global_position
		_ship.input_fire.fill(true)


func _run() -> void:
	while not _shown or PlayerState.get_active_ship() == null:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	_ship = PlayerState.get_active_ship() as Ship
	var inst := _ship.get_parent()
	var base := _ship.global_position
	# Looks: columns metallic, crystalline, ice, strange; near row richness 0.9, far row 0.2.
	var bodies: Array = []
	var cols := [["rock", "metallic"], ["rock", "crystalline"], ["ice", "volatile"], ["strange", "exotic"]]
	for r in 2:
		for c in 4:
			var rich := 0.9 if r == 0 else 0.2
			bodies.append(LocationSpawner.spawn_asteroid(inst, base + Vector3((c - 1.5) * 50.0, 0, -70.0 - r * 60.0), "medium",
					ResourceLoader.load("res://data/world_config.tres"), 0, {"shape": "sphere", "site_key": "", "name": "Asteroid",
					"asteroid_type": cols[c][0], "ore_type": cols[c][1], "richness": rich, "obj_index": 5, "scale": 1.0,
					"grade": Mining.grade_of(rich, ContentRegistry.get_mining_config()),
					"drops": {"medium": 4}, "harvest_mult": 3.0, "static": true}))
	await get_tree().create_timer(2.0).timeout
	var layers := get_tree().root.find_children("*", "CanvasLayer", true, false).filter(func(n: CanvasLayer) -> bool: return n.visible)
	for l: CanvasLayer in layers:
		l.visible = false
	var cam := get_viewport().get_camera_3d()
	cam.set("_target_height", 90.0)
	await get_tree().create_timer(2.0).timeout
	await _shot("looks")
	cam.set("_target_height", 200.0)
	for l: CanvasLayer in layers:
		l.visible = true
	await get_tree().create_timer(1.0).timeout
	var hover := get_tree().root.find_children("*", "OreHover", true, false)[0] as OreHover
	hover.set_physics_process(false)
	_target = bodies[1]
	GameEventBus.request_scan.emit()
	await get_tree().create_timer(SiteGenerator.config().scan_time_sec + 2.0).timeout
	var at := get_viewport().get_camera_3d().unproject_position(_target.global_position)
	hover.hover(at)
	print("[MiningBeamLive] hover '%s', hold %s, units %d, heat %.0f, power %.0f" % [hover._text, _ship.cargo, _target.units_left(),
			(_ship.get_hardpoints()[0] as HardpointComponent).heat_current, _ship.power_current])
	await _shot("beam_hover")
	_ship.cargo_volume = Cargo.volume(_ship.cargo, ContentRegistry.goods)
	await get_tree().create_timer(1.5).timeout
	await _shot("hold_full")
	_target = null
	var ev := InputEventAction.new()
	ev.action = "toggle_map"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().create_timer(1.0).timeout
	await _shot("local_map")
	print("[MiningBeamLive] DONE")
	get_tree().quit()


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, what])
