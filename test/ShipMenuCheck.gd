extends Node

## In-flight ship menu (system-loadout.md §9) on Main: open with I, switch the shield module off and
## on, change a fire group. Windowed for pictures: -- --shots <dir>
## Godot --path . res://test/ShipMenuCheck.tscn --resolution 1920x1080

const _MAIN := preload("res://Main.tscn")

var _fail := 0
var _shots := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		DirAccess.make_dir_recursive_absolute(_shots)
	SiteGenerator.set_start_mode("authored")
	TestFleet.add_escorts()
	add_child(_MAIN.instantiate())
	_run()


func _run() -> void:
	await _wait(3.0)
	var ship := PlayerState.get_active_ship() as Ship
	var menu := get_tree().root.find_children("*", "ShipMenu", true, false)[0] as ShipMenu
	await _press(KEY_I)
	_expect(menu.visible, "I opens the menu")
	await _shot("1_menu")

	var full := ship.shield_max
	var mass := ship.mass
	ship.hull_hp -= 10.0
	var hull := ship.hull_hp
	GameEventBus.request_ship_setting.emit("module:hull_shield", false)
	await _wait(0.5)
	_expect(ship.shield_max < full and ship.shield_hp <= ship.shield_max, "shield off: %s -> %s" % [full, ship.shield_max])
	_expect(is_equal_approx(ship.mass, mass) and is_equal_approx(ship.hull_hp, hull), "mass and hull damage stay")
	await _shot("2_off")
	GameEventBus.request_ship_setting.emit("module:hull_shield", true)
	await _wait(0.5)
	_expect(is_equal_approx(ship.shield_max, full), "shield on: %s" % ship.shield_max)

	var gun: HardpointComponent = null
	for hp: HardpointComponent in ship.get_hardpoints():
		if Session.local_record().loadout.get("weapons", {}).has(hp.hardpoint_id) or hp.get_parent().find_children("*", "WeaponComponent", true, false).size() > 0:
			gun = hp
			break
	_expect(gun != null, "a weapon is fitted")
	GameEventBus.request_ship_setting.emit("weapon:" + gun.hardpoint_id, [2, 3])
	await _wait(0.5)
	_expect(gun.fire_groups == ([1, 2] as Array[int]), "fire groups 2+3: %s" % str(gun.fire_groups))
	GameEventBus.request_ship_setting.emit("weapon:" + gun.hardpoint_id, [9])
	await _wait(0.5)
	_expect(gun.fire_groups == ([1, 2] as Array[int]), "bad group refused")
	await _shot("3_groups")

	await _press(KEY_ESCAPE)
	_expect(not menu.visible, "Esc closes")
	print("[ShipMenuCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _press(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.2)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	await _wait(0.5)
	if _shots != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[ShipMenuCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
