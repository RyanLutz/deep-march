extends VBoxContainer

## New, duplicate and delete of the selected composite, weapon or projectile (system-weapon_lab.md §11, §13).

## `made` is null after a delete.
signal changed(id: String, made: Resource)

const Panel_ := preload("res://test/WeaponLabPanel.gd")
const Files := preload("res://test/WeaponLabFiles.gd")
const FIELD_W := 160.0

var _ui: Panel_
var _files: Files
var _kind := ""
var _id := ""


func setup(ui: Panel_, files: Files, kind: String, id: String) -> void:
	_ui = ui
	_files = files
	_kind = kind
	_id = id
	add_theme_constant_override("separation", UITokens.SPACE_XS)
	_build()


func _build() -> void:
	for c in get_children():
		c.free()
	_ui.text(self, "selected: " + _id, UITokens.TEXT_MUTED).clip_text = true
	var width := _ui.field_w
	_ui.field_w = FIELD_W
	_ui.value(self, "new id", "", func(_text: String) -> void: pass)
	_ui.field_w = width
	var field: LineEdit = get_child(-1).get_child(-1)
	field.name = "NewId"
	var h := HBoxContainer.new()
	add_child(h)
	var note := _ui.text(self, "", UITokens.STATUS_WARNING)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.hide()
	for caption: String in ["NEW", "DUPLICATE"]:
		_ui.button(h, caption, func() -> void:
			var id := field.text.strip_edges()
			note.text = Files.refusal(id, _kind)
			note.visible = note.text != ""
			if note.text == "":
				changed.emit(id, _files.make(_kind, id, Files.registry(_kind)[_id], caption == "DUPLICATE")), true) \
				.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.button(self, "DELETE", _ask, true)


## The warning with the users; only its second button deletes.
func _ask() -> void:
	for c in get_children():
		c.free()
	var users := _files.users(_id, _kind)
	_ui.warning(self, "Nothing uses %s." % _id if users.is_empty()
			else "%s is used by %d: %s. They do not change, and lose it." % [_id, users.size(), ", ".join(users)])
	_ui.text(self, "Save moves the folder to the trash.", UITokens.TEXT_MUTED)
	_ui.button(self, "KEEP", _build, true)
	_ui.button(self, "DELETE " + _id, func() -> void:
		_files.delete(_id, _kind)
		changed.emit(_id, null), true).clip_text = true
