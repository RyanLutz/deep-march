extends Node

## Headless check of the map window (system-galaxy_map.md §4.1): M opens on LOCAL, 1 / 2 / 3
## switch tabs, the window holds the keys (Tab does nothing), M / Esc close back to the mode at open.

var _failed := false


func _ready() -> void:
	SiteGenerator.set_start_mode("authored")
	TestFleet.add_escorts()
	add_child(load("res://Main.tscn").instantiate())
	for i in 30:
		await get_tree().physics_frame
	var map: SystemMap = get_node("Main/UILayer/SystemMap")
	await _act(&"toggle_map")
	_check("M opens on LOCAL", map._open and map._panel.visible and map._local)
	await _act(&"toggle_mode")
	_check("Tab ignored while open", PlayerState.game_mode == "pilot")
	await _act(&"map_tab_3")
	_check("3 shows GALAXY", PlayerState.game_mode == "galaxy_map" and not map._panel.visible and map._open)
	await _act(&"map_tab_2")
	_check("2 shows SYSTEM", PlayerState.game_mode == "pilot" and map._panel.visible and not map._local)
	await _key(KEY_ESCAPE)
	_check("Esc closes", not map._open and not map._panel.visible)
	PlayerState.request_mode("tactical")
	await _act(&"toggle_map")
	await _act(&"map_tab_3")
	await _act(&"toggle_map")
	_check("close from GALAXY returns to Tactical", not map._open and PlayerState.game_mode == "tactical")
	print("MapWindowCheck: %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)


func _act(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func _check(label: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", label])
	_failed = _failed or not ok
