extends Node

## Every data studio tool and back, then menu to arena, back to menu, to the main game and again: each scene must start.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null   # outlive the scene changes
	reparent(tree.root)
	var fails := 0
	var studio: CanvasLayer = preload("res://ui/Studio.gd").new()
	tree.root.add_child.call_deferred(studio)
	await tree.process_frame
	for i in studio.TOOLS.size():
		studio.open(i)
		for f in 90:
			await tree.process_frame
		var path: String = studio.TOOLS[i][1]
		var loaded: bool = tree.current_scene != null and tree.current_scene.scene_file_path == path
		loaded = loaded and (tree.root.disable_3d == path.ends_with("EffectsLab.tscn"))
		print("[MainMenuCheck] %s %s" % ["PASS" if loaded else "FAIL", path])
		if not loaded:
			fails += 1
	studio.close()
	for f in 90:
		await tree.process_frame
	for step: String in ["MainMenu", "Arena", "MainMenu", "Main", "MainMenu", "Arena"]:
		if step == "MainMenu":
			Session.to_menu()
		else:
			tree.change_scene_to_file("res://%s.tscn" % ("Main" if step == "Main" else "test/Arena"))
		for i in 90:
			await tree.process_frame
		var ok: bool = tree.current_scene != null and tree.current_scene.name == step and Session.local_record() != null
		print("[MainMenuCheck] %s %s" % ["PASS" if ok else "FAIL", step])
		if not ok:
			fails += 1
	print("[MainMenuCheck] RESULT %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	tree.quit(0 if fails == 0 else 1)
