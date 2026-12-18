@tool
extends EditorPlugin
## Adds the Upgrades screen next to 2D, 3D, Script and AssetLib.

var panel: UCPanel


func _enter_tree() -> void:
	panel = UCPanel.new()
	panel.edit.undo = get_undo_redo()
	panel.inspect_requested.connect(func(res): EditorInterface.edit_resource(res))
	EditorInterface.get_editor_main_screen().add_child(panel)
	_make_visible(false)
	var fs := EditorInterface.get_resource_filesystem()
	fs.filesystem_changed.connect(_on_filesystem_changed)
	panel.rescan.call_deferred()


func _exit_tree() -> void:
	var fs := EditorInterface.get_resource_filesystem()
	if fs.filesystem_changed.is_connected(_on_filesystem_changed):
		fs.filesystem_changed.disconnect(_on_filesystem_changed)
	if is_instance_valid(panel):
		if panel.get_parent():
			panel.get_parent().remove_child(panel)
		panel.free()
	panel = null


func _on_filesystem_changed() -> void:
	# Pick up new classes and resources, but don't throw away unsaved edits.
	if is_instance_valid(panel) and panel.visible and panel.edit.dirty.is_empty():
		panel.rescan()


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if is_instance_valid(panel):
		panel.visible = visible
		if visible and panel.edit.dirty.is_empty():
			panel.rescan()


func _get_plugin_name() -> String:
	return "Upgrades"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("Curve", "EditorIcons")


func _save_external_data() -> void:
	# Ctrl+S in the editor also saves the table's changes.
	if is_instance_valid(panel) and not panel.edit.dirty.is_empty():
		panel.save()
