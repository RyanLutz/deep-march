extends Node

## Menu to arena, back to menu, to the main game and again: each scene must start.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null   # outlive the scene changes
	reparent(tree.root)
	var fails := 0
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
