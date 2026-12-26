extends Node

## Physics-only motion guard (system-physics_and_movement.md §2.1). Any line in gameplay/, core/ or
## ui/ that sets a position, rotation, transform or velocity fails unless test/motion_lines.txt holds
## that exact line. An object moves only by force or torque; each exception needs the user's approval.
## Headless: Godot --headless --path . res://test/PhysicsOnlyCheck.tscn
## Source scan with DirAccess: editor / headless only (exports remap files).

const ROOTS: Array[String] = ["res://gameplay", "res://core", "res://ui"]
const LINES_FILE := "res://test/motion_lines.txt"

const PATTERN := "(global_position|position|Position|global_rotation|rotation_degrees|rotation|global_basis|basis|global_transform|transform|velocity|Velocity|origin)(\\.[xyzXYZ])?\\s*(=|\\+=|-=|\\*=)(?!=)|apply_(central_)?impulse|apply_torque_impulse|look_at(_from_position)?\\(|set_axis_velocity|\\b(translate|translate_object_local|global_translate|rotate|rotate_[xyz]|rotate_object_local|global_rotate|set_position|set_global_position|set_transform|set_global_transform|set_rotation|set_linear_velocity|set_angular_velocity)\\(|body_set_state|area_set_transform|body_set_shape_transform|move_and_(slide|collide)\\(|tween_property\\([^)]*(position|rotation|transform)"


func _ready() -> void:
	var re := RegEx.create_from_string(PATTERN)
	var accepted: Dictionary = {}   # "path\tcode" -> occurrences left
	for l in FileAccess.get_file_as_string(LINES_FILE).split("\n"):
		var part := l.split("\t")
		if part.size() == 3 and not l.begins_with("#"):
			var key := "res://%s\t%s" % [part[1], part[2]]
			accepted[key] = int(accepted.get(key, 0)) + 1
	var fails: Array[String] = []
	for root in ROOTS:
		_scan(root, re, accepted, fails)
	for f in fails:
		print("[PhysicsOnlyCheck] FAIL not approved: %s" % f)
	for key: String in accepted:
		if accepted[key] > 0:
			print("[PhysicsOnlyCheck] note, line is gone (remove the entry): %s" % key.replace("\t", ": "))
	print("[PhysicsOnlyCheck] %s (%d lines not approved)" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	get_tree().quit(0 if fails.is_empty() else 1)


func _scan(dir_path: String, re: RegEx, accepted: Dictionary, fails: Array[String]) -> void:
	for d in DirAccess.get_directories_at(dir_path):
		_scan(dir_path.path_join(d), re, accepted, fails)
	for f in DirAccess.get_files_at(dir_path):
		if not (f.ends_with(".gd") or f.ends_with(".cs")):
			continue
		var path := dir_path.path_join(f)
		var comment := "//" if f.ends_with(".cs") else "#"
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var code := lines[i].split(comment)[0].strip_edges()
			if code.begins_with("var ") or re.search(code) == null:
				continue
			var key := "%s\t%s" % [path, code]
			if int(accepted.get(key, 0)) > 0:
				accepted[key] -= 1
			else:
				fails.append("%s:%d %s" % [path, i + 1, code])
