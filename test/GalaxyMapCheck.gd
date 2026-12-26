extends Node

## Headless check of galaxy map navigation: the current system opens at screen centre,
## turn and zoom keep it there, a drag moves it with the cursor, pitch spans zenith to nadir,
## a selected star is the turn pivot.

var _failed := false


func _ready() -> void:
	SiteGenerator.set_start_mode("authored")
	TestFleet.add_escorts()
	var main: Node = load("res://Main.tscn").instantiate()
	add_child(main)
	for i in 30:
		await get_tree().physics_frame
	PlayerState.request_mode("galaxy_map")
	await get_tree().physics_frame
	var cam: GameCamera = get_viewport().get_camera_3d() as GameCamera
	var map: GalaxyContainer = cam._galaxy_container
	var centre := get_viewport().get_visible_rect().size * 0.5
	var star := StarField.current_system
	_check("authored start system is a catalog star (drawn)", StarField.get_catalog().has(star))
	_check("opens centred", cam.unproject_position(map.get_star_world_position(star)).distance_to(centre) < 1.0)
	# Hover at open zoom picks the star under the cursor, not a neighbour (hover sphere follows zoom).
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hits := 0
	var near_list := map.nearest_stars(6)
	for s: SFStarRecord in near_list:
		cam._update_galaxy_hover(cam.unproject_position(map.get_star_world_position(s)))
		if map.hovered_star == s:
			hits += 1
		else:
			var w := map.get_star_world_position(s)
			print("  miss %s depth %.2f got %s has_node %s" % [s.system_id, cam.global_position.distance_to(w),
				map.hovered_star.system_id if map.hovered_star else "none", map._mesh_star_nodes.has(s.id)])
	_check("hover picks the star under the cursor (%d / %d)" % [hits, near_list.size()], hits == near_list.size())
	cam._update_galaxy_hover(Vector2(-100.0, -100.0))
	cam._rotate_container(0.7, -0.4)
	cam._zoom_container(-1.0)
	cam._zoom_container(-1.0)
	_check("turn and zoom keep centre", cam.unproject_position(map.get_star_world_position(star)).distance_to(centre) < 1.0)
	map.global_transform.origin += cam._drag_to_world(Vector3(8.0, 0.0, 3.0))
	var moved := cam.unproject_position(map.get_star_world_position(star)) - centre
	var want := Vector2(8.0, 3.0) * cam._container_drag_speed
	_check("drag moves drag_speed x cursor %s" % moved, moved.distance_to(want) < 0.2)
	for i in 100:
		cam._rotate_container(0.0, 0.1)
	_check("pitch stops at zenith", map.global_transform.basis.y.normalized().y > 0.9999)
	for i in 100:
		cam._rotate_container(0.3, -0.1)
	_check("pitch stops at nadir", map.global_transform.basis.y.normalized().y < -0.9999)
	# Selected star is the pivot: it stays still on screen while the map turns.
	var other: SFStarRecord = null
	for s in StarField.get_destinations():
		if s.id != star.id and (other == null or star.galaxy_position.distance_to(s.galaxy_position) \
				< star.galaxy_position.distance_to(other.galaxy_position)):
			other = s
	if other != null:
		cam._active_selection = other
		var before := cam.unproject_position(map.get_star_world_position(other))
		cam._rotate_container(1.3, 0.5)
		cam._rotate_container(2.0, -0.2)
		var after := cam.unproject_position(map.get_star_world_position(other))
		_check("selected star is pivot %s %s" % [before, after], before.distance_to(after) < 0.5)
		cam._active_selection = null
	else:
		_check("found a second star", false)
	# Panel (system-galaxy_map.md §11.1): NEARBY filled; a row click selects and centres; JUMP shown.
	var ui: GalaxyMapUI = map._ui
	_check("panel shown with NEARBY rows", ui.visible and ui._nearby.get_child_count() > 0)
	var near: SFStarRecord = map.nearest_stars(1)[0]
	GameEventBus.galaxy_select_requested.emit(near.system_id)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("row click centres the star", cam.unproject_position(map.get_star_world_position(near)).distance_to(centre) < 1.0)
	_check("JUMP enabled for a near star %s %s %s" % [ui._sel_box.visible, ui._jump.disabled, ui._jump.text], ui._sel_box.visible and not ui._jump.disabled and ui._jump.text == "JUMP")
	print("GalaxyMapCheck: %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)


func _check(label: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", label])
	_failed = _failed or not ok

