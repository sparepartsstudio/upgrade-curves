@tool
class_name UCPanel
extends VBoxContainer
## The Upgrades screen: pick a Resource class, edit its resources as a table,
## see the selected one level by level, and graph a stat across levels.

signal inspect_requested(res: Resource)

const PRO_TOOLS := "res://addons/upgrade_curves/pro/uc_pro_tools.gd"

var edit := UCEdit.new()
## Resource classes found in the project (see UCScan.resource_classes()).
var classes: Array[Dictionary] = []
var _stat_class := ""
var current_class := ""
var paths := PackedStringArray()
var resources: Array[Resource] = []
## Editable properties of the current class (from its first resource).
var props: Array[Dictionary] = []
## Pro tools, or null in the free version.
var pro: Object = null

var class_pick: OptionButton
var folder_edit: LineEdit
var rescan_button: Button
var save_button: Button
var inspect_button: Button
var status: Label
var toolbar: HFlowContainer
var table: Tree
var level_title: Label
var level_table: Tree
var stat_pick: OptionButton
var chart: UCChart
var empty_label: Label

var _refreshing := false
var _level_res: Resource = null


func _init() -> void:
	name = "UpgradeCurves"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build()
	edit.changed.connect(_on_resource_changed)
	if ResourceLoader.exists(PRO_TOOLS):
		pro = load(PRO_TOOLS).new(self)


func _build() -> void:
	toolbar = HFlowContainer.new()
	add_child(toolbar)
	toolbar.add_child(_label("Class"))
	class_pick = OptionButton.new()
	class_pick.custom_minimum_size.x = 200
	class_pick.tooltip_text = "Any script with a class_name that extends Resource"
	class_pick.item_selected.connect(func(i): open_class(class_pick.get_item_text(i)))
	toolbar.add_child(class_pick)
	toolbar.add_child(_label("Folder"))
	folder_edit = LineEdit.new()
	folder_edit.text = "res://"
	folder_edit.custom_minimum_size.x = 160
	folder_edit.tooltip_text = "Only look for resources in this folder (and the folders inside it)"
	folder_edit.text_submitted.connect(func(_t): rescan())
	toolbar.add_child(folder_edit)
	rescan_button = Button.new()
	rescan_button.text = "Rescan"
	rescan_button.pressed.connect(rescan)
	toolbar.add_child(rescan_button)
	inspect_button = Button.new()
	inspect_button.text = "Open in Inspector"
	inspect_button.disabled = true
	inspect_button.pressed.connect(func():
		var sel := selected_resources()
		if sel.size() > 0:
			inspect_requested.emit(sel[0]))
	toolbar.add_child(inspect_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)
	status = _label("")
	status.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.custom_minimum_size.x = 60
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toolbar.add_child(status)
	save_button = Button.new()
	save_button.text = "Save"
	save_button.disabled = true
	save_button.tooltip_text = "Save every changed resource to its file"
	save_button.pressed.connect(save)
	toolbar.add_child(save_button)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 140
	add_child(split)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.3
	split.add_child(left)
	empty_label = _label("")
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	empty_label.visible = false
	left.add_child(empty_label)
	table = Tree.new()
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.hide_root = true
	table.select_mode = Tree.SELECT_MULTI
	table.column_titles_visible = true
	table.item_edited.connect(_on_table_edited)
	table.multi_selected.connect(func(_i, _c, _s): _on_selection())
	left.add_child(table)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	level_title = _label("Levels")
	right.add_child(level_title)
	level_table = Tree.new()
	level_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	level_table.hide_root = true
	level_table.column_titles_visible = true
	level_table.item_edited.connect(_on_level_edited)
	right.add_child(level_table)
	var chart_bar := HBoxContainer.new()
	right.add_child(chart_bar)
	chart_bar.add_child(_label("Graph"))
	stat_pick = OptionButton.new()
	stat_pick.custom_minimum_size.x = 160
	stat_pick.item_selected.connect(func(_i): refresh_chart())
	chart_bar.add_child(stat_pick)
	chart = UCChart.new()
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart.custom_minimum_size.y = 200
	right.add_child(chart)


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


## Finds the Resource classes again and reopens the current one.
func rescan() -> void:
	classes = UCScan.resource_classes()
	class_pick.clear()
	for c in classes:
		class_pick.add_item(c["name"])
	if classes.is_empty():
		_show_empty("No Resource classes yet. Make a script like this, then save a few resources of it:\n\n" +
				"class_name WeaponUpgrade\nextends Resource\n@export var max_level := 5\n@export var damage: Array[float] = [10, 12, 15, 19, 24]")
		return
	var want := current_class
	var idx := 0
	for i in classes.size():
		if classes[i]["name"] == want:
			idx = i
	class_pick.select(idx)
	open_class(classes[idx]["name"])


## Shows every resource of `class_name_` under the folder box's folder.
func open_class(class_name_: String) -> void:
	current_class = class_name_
	for i in class_pick.item_count:
		if class_pick.get_item_text(i) == class_name_:
			class_pick.select(i)
	var root := folder_edit.text.strip_edges()
	if root == "":
		root = "res://"
	paths = UCScan.find_resources(class_name_, root)
	resources.clear()
	for p in paths:
		resources.append(load(p))
	props.clear()
	if resources.size() > 0:
		# Columns come from a resource of the class itself when there is one, so subclasses
		# don't add or hide columns. Cells a resource doesn't have are shown blank.
		var base: Resource = resources[0]
		for r in resources:
			if _script_class(r) == class_name_:
				base = r
				break
		props = UCScan.editable_properties(base)
	if resources.is_empty():
		_show_empty("No saved %s resources under %s yet. Right click a folder in the FileSystem dock, then Create New > Resource > %s." % [class_name_, root, class_name_])
	else:
		empty_label.visible = false
		table.visible = true
	_fill_table()
	_fill_stat_pick()
	_select_first()
	_update_status()


func _show_empty(text: String) -> void:
	empty_label.text = text
	empty_label.visible = true
	table.visible = false
	resources.clear()
	props.clear()
	_fill_table()
	_show_levels(null)
	stat_pick.clear()
	chart.set_lines([], "")


func _script_class(res: Resource) -> String:
	var s: Script = res.get_script()
	if s == null:
		return ""
	for c in ProjectSettings.get_global_class_list():
		if String(c["path"]) == s.resource_path:
			return String(c["class"])
	return ""


func _has_prop(res: Resource, prop: String) -> bool:
	for p in res.get_property_list():
		if p["name"] == prop:
			return true
	return false


func _fill_table() -> void:
	_refreshing = true
	table.clear()
	table.columns = props.size() + 1
	table.set_column_title(0, "Resource")
	table.set_column_expand(0, true)
	table.set_column_custom_minimum_width(0, 140)
	for c in props.size():
		table.set_column_title(c + 1, props[c]["name"])
		table.set_column_expand(c + 1, true)
		table.set_column_custom_minimum_width(c + 1, 70)
	var root := table.create_item()
	for r in resources.size():
		var item := table.create_item(root)
		item.set_text(0, paths[r].get_file().get_basename())
		item.set_tooltip_text(0, paths[r])
		item.set_metadata(0, r)
		_fill_row(item, resources[r])
	_refreshing = false


func _fill_row(item: TreeItem, res: Resource) -> void:
	for c in props.size():
		var p: Dictionary = props[c]
		var col := c + 1
		if not _has_prop(res, p["name"]):
			item.set_text(col, "")
			item.set_tooltip_text(col, "This resource's script has no %s" % p["name"])
			item.set_editable(col, false)
			continue
		var v = res.get(p["name"])
		if p["type"] == TYPE_BOOL:
			item.set_cell_mode(col, TreeItem.CELL_MODE_CHECK)
			item.set_checked(col, bool(v))
		elif UCScan.is_array_type(p["type"]):
			item.set_text(col, UCEdit.array_text(v))
			item.set_tooltip_text(col, "One value per level, separated by commas")
		else:
			item.set_text(col, UCLevels.format(v) if typeof(v) == TYPE_FLOAT else str(v))
		item.set_editable(col, true)


func _fill_stat_pick() -> void:
	# Keep the graph choice when the same class is reopened, not when switching classes.
	var keep := ""
	if _stat_class == current_class and stat_pick.selected >= 0 and stat_pick.item_count > 0:
		keep = stat_pick.get_item_text(stat_pick.selected)
	_stat_class = current_class
	stat_pick.clear()
	var st: Array[Dictionary] = []
	if resources.size() > 0:
		st = UCLevels.stats(resources[0])
	for s in st:
		stat_pick.add_item(s["name"])
	if pro != null and not st.is_empty():
		pro.add_chart_options(stat_pick)
	if stat_pick.item_count > 0:
		stat_pick.select(0)
	for i in stat_pick.item_count:
		if stat_pick.get_item_text(i) == keep and not stat_pick.is_item_separator(i):
			stat_pick.select(i)


func _select_first() -> void:
	var root := table.get_root()
	if root != null and root.get_child_count() > 0:
		var first := root.get_child(0)
		first.select(0)
	_on_selection()


## Selects rows by resource index (used by the Pro tools and the tests).
func select_rows(indices: Array) -> void:
	table.deselect_all()
	var root := table.get_root()
	if root == null:
		return
	for i in indices:
		if i >= 0 and i < root.get_child_count():
			root.get_child(i).select(0)
	_on_selection()


## The selected resources, in table order.
func selected_resources() -> Array[Resource]:
	var out: Array[Resource] = []
	var root := table.get_root()
	if root == null:
		return out
	for item in root.get_children():
		# A click on any cell of a row counts as selecting that row.
		for c in table.columns:
			if item.is_selected(c):
				out.append(resources[item.get_metadata(0)])
				break
	return out


func _on_selection() -> void:
	var sel := selected_resources()
	inspect_button.disabled = sel.is_empty()
	_show_levels(sel[0] if sel.size() > 0 else null)
	refresh_chart()


func _show_levels(res: Resource) -> void:
	_level_res = res
	_refreshing = true
	level_table.clear()
	if res == null:
		level_title.text = "Levels"
		level_table.columns = 1
		_refreshing = false
		return
	var t := UCLevels.table(res)
	var st: Array = t["stats"]
	level_title.text = "%s: %d levels" % [res.resource_path.get_file().get_basename(), t["levels"]]
	level_table.columns = st.size() + 1
	level_table.set_column_title(0, "Level")
	level_table.set_column_expand(0, false)
	level_table.set_column_custom_minimum_width(0, 52)
	for c in st.size():
		level_table.set_column_title(c + 1, st[c]["name"])
		level_table.set_column_expand(c + 1, true)
	var root := level_table.create_item()
	for lv in t["rows"].size():
		var item := level_table.create_item(root)
		item.set_text(0, str(lv + 1))
		for c in st.size():
			var s: Dictionary = st[c]
			item.set_text(c + 1, UCLevels.format(t["rows"][lv][c]))
			match s["source"]:
				"array":
					item.set_editable(c + 1, true)
					item.set_tooltip_text(c + 1, "Level %d of %s (click to change it)" % [lv + 1, s["name"]])
				"step":
					item.set_custom_color(c + 1, Color(1, 1, 1, 0.65))
					item.set_tooltip_text(c + 1, "%s + %s for each level after 1" % [s["name"], s["helper"]])
				"growth":
					item.set_custom_color(c + 1, Color(1, 1, 1, 0.65))
					item.set_tooltip_text(c + 1, "%s times %s for each level after 1" % [s["name"], s["helper"]])
				_:
					item.set_custom_color(c + 1, Color(1, 1, 1, 0.45))
					item.set_tooltip_text(c + 1, "The same at every level")
	_refreshing = false


## Redraws the graph for the selected rows and the stat (or Pro formula) in the Graph box.
func refresh_chart() -> void:
	if stat_pick.item_count == 0:
		chart.set_lines([], "")
		return
	var stat := stat_pick.get_item_text(stat_pick.selected)
	if pro != null and pro.last_error != "":
		# Clear an old formula error once the graph changes.
		if status.text == pro.last_error:
			_update_status()
		pro.last_error = ""
	chart.empty_text = "Select one or more rows to graph them"
	if pro != null and pro.handles_chart_option(stat):
		pro.draw_chart(stat)
		return
	var lines := []
	var longest := 0
	for res in selected_resources():
		longest = maxi(longest, UCLevels.level_count(res))
	for res in selected_resources():
		lines.append({"name": res.resource_path.get_file().get_basename(), "values": UCLevels.series(res, stat, longest)})
	chart.set_lines(lines, stat + " by level")


func _on_table_edited() -> void:
	if _refreshing:
		return
	var item := table.get_edited()
	var col := table.get_edited_column()
	if item == null or col < 1:
		return
	var res := resources[item.get_metadata(0)]
	var p: Dictionary = props[col - 1]
	var value
	if p["type"] == TYPE_BOOL:
		value = item.is_checked(col)
	else:
		var parsed := UCEdit.parse(item.get_text(col), p["type"], res.get(p["name"]))
		if not parsed["ok"]:
			status.text = parsed["error"]
			_refreshing = true
			_fill_row(item, res)
			_refreshing = false
			return
		value = parsed["value"]
	edit.set_prop(res, p["name"], value)


func _on_level_edited() -> void:
	if _refreshing or _level_res == null:
		return
	var item := level_table.get_edited()
	var col := level_table.get_edited_column()
	var lv := int(item.get_text(0))
	var st: Array = UCLevels.stats(_level_res)
	var s: Dictionary = st[col - 1]
	set_level_value(_level_res, s["name"], lv, item.get_text(col))


## Changes one level of a per-level array from typed text. Returns the error text ("" if it worked).
func set_level_value(res: Resource, prop: String, level: int, text: String) -> String:
	var arr = res.get(prop)
	var t := text.strip_edges()
	if not (t.is_valid_float() or t.is_valid_int()):
		status.text = "Not a number: " + t
		_show_levels(res)
		return status.text
	var vals := []
	for v in arr:
		vals.append(float(v))
	while vals.size() < level:
		vals.append(vals[-1] if vals.size() > 0 else 0.0)
	vals[level - 1] = t.to_float()
	edit.set_prop(res, prop, UCEdit.make_array_like(arr, vals), "Upgrade Curves: set %s level %d" % [prop, level])
	return ""


func _on_resource_changed(res: Resource) -> void:
	var root := table.get_root()
	if root != null:
		_refreshing = true
		for item in root.get_children():
			if resources[item.get_metadata(0)] == res:
				_fill_row(item, res)
		_refreshing = false
	if res == _level_res:
		_show_levels(res)
	refresh_chart()
	_update_status()


## Saves every changed resource.
func save() -> void:
	var failed := edit.save_all()
	if failed.is_empty():
		status.text = "Saved"
	else:
		status.text = "Couldn't save: " + ", ".join(failed)
	save_button.disabled = edit.dirty.is_empty()


func _update_status() -> void:
	var n := edit.dirty.size()
	save_button.disabled = n == 0
	save_button.text = "Save (%d)" % n if n > 0 else "Save"
	if n == 0 and resources.size() > 0:
		status.text = "%d resources" % resources.size()
	elif n > 0:
		status.text = "%d changed, not saved yet" % n
