extends Node

## Grapple and tractor, playable (system-tethers_and_disruption.md §6, §7): a Civic Roadster with all three
## items in test_hub, with three idle target ships ahead. How to play: `_HELP`.
##   Godot --path . res://test/TetherLiveTest.tscn -- --start test_hub
## Real mouse and key input, one picture per tool:
##   Godot --path . res://test/TetherLiveTest.tscn --resolution 1280x720 -- --start test_hub --shots <dir>

const _MAIN := preload("res://Main.tscn")
const _HELP := """[TetherLive] Grapple and tractor test:
  - Left mouse: grapple. Right mouse: electric grapple. Aim with the mouse. Hold to reel in.
  - R: select the target under the cursor. T: tractor beam on it (again: off). X: release all tethers.
  - Targets: two without shields, one with a shield (the hook bounces off it)."""

var _shots := ""
var _targets: Array[Ship] = []
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		DirAccess.make_dir_recursive_absolute(_shots)
	var rec := Session.local_record()   # made before this scene: change it before Main spawns the ship
	rec.ship_class = "civic_roadster"
	rec.ship_variant = "civic_roadster_a"
	rec.loadout = {
		"weapons": {"flank_l_gimbal": "grapple-small", "flank_r_gimbal": "grapple_electric-small", "spine_full": "autocannon-small"},
		"fire_groups": {"flank_l_gimbal": [1], "flank_r_gimbal": [2]},
		"modules": {"hull_shield": "shield_standard", "tail_utility": "tractor_beam"}}
	add_child(_MAIN.instantiate())
	_run()


func _run() -> void:
	while PlayerState.get_active_ship() == null:
		await get_tree().physics_frame
	await _sec(3.0)
	var ship := PlayerState.get_active_ship() as Ship
	var factory := ShipFactory.new()
	add_child(factory)
	var ahead := ship.get_heading()
	var side := ship.global_transform.basis.x
	for spot: Vector3 in [ahead * 55.0, ahead * 35.0 + side * 45.0, ahead * 35.0 - side * 45.0]:
		var t: Ship = factory.spawn_ship("civic_shuttle", "civic_shuttle_a", ship.position + spot, "independent",
				false, {}, "default", ship.get_parent())
		_targets.append(t)
	await _sec(1.0)
	for t in _targets:
		for c in t.get_children():
			if c is AIController or c is AIPilot:
				c.process_mode = Node.PROCESS_MODE_DISABLED
		t.input_forward = 0.0
		t.input_strafe = 0.0
		t.input_fire.fill(false)
		t.input_aim_target = t.global_position + ahead * 1000.0
	for t: Ship in [_targets[0], _targets[1]]:
		t.shield_max = 0.0
		t.shield_hp = 0.0
	print(_HELP)
	if _shots == "":
		return

	# A miss: the cable pays out, the hook stops at max range and reels back. The HUD is hidden for these pictures.
	_hud(false)
	var empty := ship.global_position - ahead * 80.0   # behind: no target there, a miss
	await _click_at(empty, MOUSE_BUTTON_LEFT)
	_expect(_views() == 1, "the cable flies with the hook")
	await _shot("0_flight")
	await _sec(2.0)
	_expect(_views() == 1, "a missed hook reels back")
	await _shot("0_retract")
	await _sec(3.0)
	_expect(_views() == 0, "the cable is back")

	await _click(_targets[0], MOUSE_BUTTON_LEFT)
	await _sec(0.4)
	await _shot("1_slack")
	await _sec(0.6)
	_expect(_views() == 1, "left mouse attaches the cable")
	_hud(true)
	_targets[0].apply_central_impulse(ahead * 25.0 * _targets[0].mass)
	await _sec(1.0)
	await _shot("1_cable")
	await _key(KEY_X)
	await _sec(0.5)
	_expect(_views() == 0, "X releases")

	await _click(_targets[1], MOUSE_BUTTON_RIGHT)
	await _sec(3.0)
	_expect(_views() == 1 and _targets[1].systems.is_disrupted(), "right mouse: electric grapple disrupts")
	await _shot("2_electric")
	await _key(KEY_X)

	await _sec(1.0)
	await _aim(_targets[2])
	await _key(KEY_R)
	await _key(KEY_T)
	await _sec(2.0)
	_expect(_views() == 1, "R selects, T locks the tractor beam")
	await _shot("3_tractor")
	await _key(KEY_T)
	await _sec(0.5)
	_expect(_views() == 0, "T releases")

	await _sec(5.0)
	_hud(false)
	await _click(_targets[2], MOUSE_BUTTON_LEFT)
	await _sec(0.1)
	_expect(_views() == 1, "the shield bounces the hook; the cable stays while it coasts")
	await _shot("4_bounce", true)
	await _sec(0.3)
	await _shot("4_bounce_coast", true)
	await _sec(3.0)
	_expect(_views() == 0, "the bounced hook is back")
	print("[TetherLive] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail else 0)


func _hud(on: bool) -> void:
	for kind: String in ["PilotHUD", "NetPanel"]:
		for hud: Control in get_tree().root.find_children("*", kind, true, false):
			hud.visible = on


func _views() -> int:
	return PlayerState.get_active_ship().find_children("*", "TetherView", false, false).size()


## Puts the mouse on `target` and waits for the ship and camera to settle.
func _aim(target: Ship) -> void:
	var end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < end:
		get_viewport().warp_mouse(get_viewport().get_camera_3d().unproject_position(target.global_position))
		await get_tree().process_frame


func _click(target: Ship, button: MouseButton) -> void:
	await _aim(target)
	await _press(button)


## Puts the mouse on a world point, waits for the ship to turn, then clicks.
func _click_at(at: Vector3, button: MouseButton) -> void:
	var end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < end:
		get_viewport().warp_mouse(get_viewport().get_camera_3d().unproject_position(at))
		await get_tree().process_frame
	await _press(button)


func _press(button: MouseButton) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = get_viewport().get_mouse_position()
		Input.parse_input_event(e)
		await _sec(0.1)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await _sec(0.1)


func _sec(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[TetherLive] %s: %s" % ["ok  " if ok else "FAIL", what])


## `zoom`: also a 3x crop of the middle, above the player ship (`<what>_zoom.png`).
func _shot(what: String, zoom := false) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_shots, what])
	if zoom:
		var size := img.get_size() / 3
		var crop := img.get_region(Rect2i((img.get_size() - size) / 2 - Vector2i(0, size.y / 4), size))   # the camera follows the ship
		crop.resize(size.x * 3, size.y * 3, Image.INTERPOLATE_NEAREST)
		crop.save_png("%s/%s_zoom.png" % [_shots, what])
