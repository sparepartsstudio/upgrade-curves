extends SceneTree
## Upgrade Curves tests. Run from the project folder:
##   godot --headless --script res://tests/run_tests.gd
## The Pro checks run only when addons/upgrade_curves/pro is present.

const PRO := "res://addons/upgrade_curves/pro/"
const TMP := "res://tests/_tmp"

var passed := 0
var failed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func near(a, b, eps := 0.001) -> bool:
	return absf(float(a) - float(b)) <= eps


func _initialize() -> void:
	_prepare_tmp()
	test_scan()
	test_levels()
	test_edit()
	test_save()
	var has_pro := DirAccess.dir_exists_absolute(PRO)
	if has_pro:
		test_csv()
		test_bulk()
		test_fill()
		test_formula()
		test_presets()
	await test_panel(has_pro)
	_cleanup_tmp()
	print("Pro checks: ", "yes" if has_pro else "no (free edition)")
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _prepare_tmp() -> void:
	_cleanup_tmp()
	DirAccess.make_dir_recursive_absolute(TMP)


func _cleanup_tmp(dir := TMP) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		_cleanup_tmp(dir.path_join(sub))
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(dir)


# ----------------------------------------------------------------- scan

func test_scan() -> void:
	var names := []
	for c in UCScan.resource_classes():
		names.append(c["name"])
	check(names.has("ExampleWeapon") and names.has("ExamplePassive"), "both example classes are found")
	check(not names.has("UCPanel") and not names.has("UCEdit"), "non Resource classes are left out")
	check(UCScan.find_resources("ExampleWeapon").size() == 5, "5 weapon resources found")
	check(UCScan.find_resources("ExamplePassive").size() == 4, "4 passive resources found")
	check(UCScan.find_resources("ExampleWeapon", "res://examples/weapons").size() == 5, "folder box: weapons folder")
	check(UCScan.find_resources("ExampleWeapon", "res://examples/passives").size() == 0, "folder box: other folder has none")
	check(UCScan.find_resources("ExampleWeapon", "res://nope").size() == 0, "missing folder gives nothing")
	var whip: Resource = load("res://examples/weapons/whip.tres")
	var props := []
	for p in UCScan.editable_properties(whip):
		props.append(p["name"])
	check(props == ["display_name", "max_level", "damage", "cooldown", "count", "area", "pierce", "unlocked"],
			"weapon columns in script order: " + str(props))
	check(UCScan.is_numeric_array([1, 2.5]) and not UCScan.is_numeric_array(["a"]), "numeric array test")
	check(UCScan.is_numeric_array(PackedFloat32Array([1])), "packed arrays count as numeric")


# ----------------------------------------------------------------- levels

func test_levels() -> void:
	var whip: Resource = load("res://examples/weapons/whip.tres")
	var orbit: Resource = load("res://examples/weapons/orbit.tres")
	var might: Resource = load("res://examples/passives/might.tres")
	check(UCLevels.level_count(whip) == 8, "whip has 8 levels")
	check(UCLevels.level_count(orbit) == 6, "orbit has 6 levels")
	check(UCLevels.level_count(might) == 5, "might has 5 levels")
	var st := {}
	for s in UCLevels.stats(whip):
		st[s["name"]] = s["source"]
	check(st.get("damage") == "array" and st.get("count") == "array", "per level arrays detected")
	check(st.get("pierce") == "constant", "plain number is constant")
	check(not st.has("max_level"), "max_level is not a stat")
	check(not st.has("display_name") and not st.has("unlocked"), "text and bools are not stats")
	var pst := {}
	for s in UCLevels.stats(might):
		pst[s["name"]] = s
	check(pst["bonus"]["source"] == "step" and pst["bonus"]["helper"] == "bonus_per_level", "base + per level detected")
	check(pst["cost"]["source"] == "growth" and pst["cost"]["helper"] == "cost_growth", "growth detected")
	check(not pst.has("bonus_per_level") and not pst.has("cost_growth"), "helpers are not shown as stats")
	var dmg := {"name": "damage", "source": "array", "helper": ""}
	check(near(UCLevels.value_at(whip, dmg, 1), 10) and near(UCLevels.value_at(whip, dmg, 8), 34), "array values by level")
	check(near(UCLevels.value_at(whip, dmg, 12), 34), "past the end repeats the last level")
	check(near(UCLevels.value_at(might, pst["bonus"], 3), 0.3), "step value at level 3")
	check(near(UCLevels.value_at(might, pst["cost"], 3), 256.0), "growth value at level 3 (100 x 1.6 x 1.6)")
	var t := UCLevels.table(whip)
	check(t["levels"] == 8 and t["rows"].size() == 8 and t["rows"][0].size() == t["stats"].size(), "level table shape")
	check(UCLevels.table(whip, 3)["rows"].size() == 3, "level table with a set number of levels")
	var s := UCLevels.series(whip, "cooldown")
	check(s.size() == 8 and near(s[7], 0.8), "series for the graph")
	var aura: Resource = load("res://examples/weapons/aura.tres")
	var gap := UCLevels.series(aura, "damage", 8)
	check(gap.size() == 8 and near(gap[4], 8) and is_nan(gap[5]), "levels past a resource's last level are gaps in the graph")
	var empty: Resource = load("res://examples/scripts/example_weapon.gd").new()
	empty.damage.clear()
	empty.max_level = 3
	var es := UCLevels.series(empty, "damage")
	check(es.size() == 3 and is_nan(es[0]), "empty array gives gaps, not errors")
	check(UCLevels.format(2.0) == "2" and UCLevels.format(0.125) == "0.125" and UCLevels.format(null) == "-", "number formatting")
	check(UCLevels.format(0.0625) == "0.0625" and UCLevels.format(0.12345) == "0.12345" and UCLevels.format(1.1 * 1.1) == "1.21", "formatting keeps real decimals")
	check(UCLevels.format(4.6875, 3) == "4.688", "short formatting for previews")
	var gs := GDScript.new()
	gs.source_code = "extends Resource\nenum Kind {A, B}\n@export var kind: Kind = Kind.A\n@export_enum(\"X\", \"Y\") var pick: int = 0\n@export var damage: Array[float] = [1.0, 2.0]\n@export var damage_mult := 1.5\n@export var speed := 2.0\n@export var speed_step := 0.5\n"
	gs.reload()
	var odd: Resource = gs.new()
	var onames := []
	for p in UCScan.editable_properties(odd):
		onames.append(p["name"])
	check(not onames.has("kind") and not onames.has("pick") and onames.has("speed"), "enums are left to the Inspector")
	var ost := {}
	for x in UCLevels.stats(odd):
		ost[x["name"]] = x["source"]
	check(ost.get("damage") == "array" and ost.has("damage_mult") and ost.get("speed") == "step", "a helper name only hides itself when its base is a single number")


# ----------------------------------------------------------------- edit

func test_edit() -> void:
	check(UCEdit.parse("12", TYPE_INT)["value"] == 12, "parse int")
	check(UCEdit.parse("12.6", TYPE_INT)["value"] == 13, "parse int rounds a decimal")
	check(not UCEdit.parse("abc", TYPE_INT)["ok"], "parse int rejects text")
	check(near(UCEdit.parse(" 1.5 ", TYPE_FLOAT)["value"], 1.5), "parse float trims")
	check(UCEdit.parse("yes", TYPE_BOOL)["value"] == true and UCEdit.parse("0", TYPE_BOOL)["value"] == false, "parse bool")
	check(UCEdit.parse("Hi", TYPE_STRING)["value"] == "Hi", "parse text")
	var typed: Array[float] = [1.0]
	var r := UCEdit.parse("[3, 4.5, 6]", TYPE_ARRAY, typed)
	check(r["ok"] and r["value"].size() == 3 and r["value"].is_typed() and near(r["value"][1], 4.5), "parse typed float array")
	var ints: Array[int] = [1]
	var ri := UCEdit.parse("1, 2.4, 3", TYPE_ARRAY, ints)
	check(ri["ok"] and ri["value"][1] == 2 and ri["value"].get_typed_builtin() == TYPE_INT, "parse typed int array rounds")
	check(not UCEdit.parse("1, x", TYPE_ARRAY, typed)["ok"], "parse array rejects text")
	check(UCEdit.parse("", TYPE_ARRAY, typed)["value"].size() == 0, "empty text gives an empty array")
	check(typeof(UCEdit.make_array_like(PackedFloat32Array(), [1, 2])) == TYPE_PACKED_FLOAT32_ARRAY, "packed array kept packed")
	check(UCEdit.array_text([10.0, 12.5]) == "10, 12.5", "array cell text")

	var res: Resource = load("res://examples/scripts/example_weapon.gd").new()
	var e := UCEdit.new()
	var got := []
	e.changed.connect(func(x): got.append(x))
	e.set_prop(res, "pierce", 3)
	check(res.pierce == 3 and got.size() == 1, "set_prop without the editor applies it")
	e.set_prop(res, "pierce", 3)
	check(got.size() == 1, "setting the same value does nothing")
	e.set_many([[res, "pierce", 4], [res, "max_level", 9]])
	check(res.pierce == 4 and res.max_level == 9 and got.size() == 3, "set_many applies every change")


func test_save() -> void:
	var src: Resource = load("res://examples/weapons/axe.tres").duplicate()
	var path := TMP + "/axe_copy.tres"
	check(ResourceSaver.save(src, path) == OK, "make a copy to edit")
	var res: Resource = load(path)
	var e := UCEdit.new()
	e.set_prop(res, "pierce", 7)
	check(e.dirty.has(path), "changed resource is marked unsaved")
	check(e.save_all().is_empty(), "save_all saves")
	check(e.dirty.is_empty(), "nothing unsaved after saving")
	var fresh: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	check(fresh.pierce == 7 and fresh.damage.size() == 8, "the file on disk has the change and kept the rest")


# ----------------------------------------------------------------- pro

func test_csv() -> void:
	var csv = load(PRO + "uc_csv.gd")
	var rows: Array = csv.parse("a,\"b, c\",\"say \"\"hi\"\"\"\r\nd,e,f\r\n")
	check(rows.size() == 2 and rows[0][1] == "b, c" and rows[0][2] == "say \"hi\"", "CSV quotes, commas and CRLF")
	var src: Resource = load("res://examples/weapons/whip.tres").duplicate()
	var path := TMP + "/whip_copy.tres"
	ResourceSaver.save(src, path)
	var text: String = csv.export_csv(PackedStringArray([path]), PackedStringArray(["damage", "pierce", "unlocked"]))
	var lines := text.strip_edges().split("\n")
	check(lines[0] == "path,damage,pierce,unlocked", "CSV header")
	check(lines[1].begins_with(path + ",\"10, 12, 14"), "CSV array cell is quoted: " + lines[1])
	var e := UCEdit.new()
	var r: Dictionary = csv.import_csv(text, e)
	check(r["changed"] == 0 and r["rows"] == 1 and r["errors"].is_empty(), "importing an unchanged file changes nothing")
	var edited := text.replace(",0,", ",2,")
	r = csv.import_csv(edited, e)
	check(r["changed"] == 1 and load(path).pierce == 2, "import changes only the edited cell")
	r = csv.import_csv("path,damage\nres://missing.tres,1\n", e)
	check(r["errors"].size() == 1 and r["rows"] == 0, "import reports a missing file")
	r = csv.import_csv("path,nope\n%s,1\n" % path, e)
	check(r["errors"].size() == 1, "import reports an unknown column")
	r = csv.import_csv("name,damage\n", e)
	check(r["errors"].size() == 1, "import needs a path column")
	r = csv.import_csv("path,pierce\n%s,lots\n" % path, e)
	check(r["errors"].size() == 1 and load(path).pierce == 2, "a bad number is reported and not applied")
	var fine: Resource = load(path)
	fine.cooldown[0] = 1.0625
	fine.area[1] = 0.12345
	ResourceSaver.save(fine, path)
	var t2: String = csv.export_csv(PackedStringArray([path]), PackedStringArray(["cooldown", "area"]))
	r = csv.import_csv(t2, e)
	check(r["changed"] == 0 and near(load(path).cooldown[0], 1.0625, 0.000001) and near(load(path).area[1], 0.12345, 0.000001), "export then import keeps every decimal")
	r = csv.import_csv("\ufeff" + "path,pierce\n%s,3\n" % path, e)
	check(r["errors"].is_empty() and load(path).pierce == 3, "a file with a UTF-8 BOM imports")
	r = csv.import_csv("path;pierce\n%s;4\n" % path, e)
	check(r["errors"].is_empty() and load(path).pierce == 4, "a semicolon separated file imports")


func test_bulk() -> void:
	var bulk = load(PRO + "uc_bulk.gd")
	var a: Resource = load("res://examples/weapons/whip.tres").duplicate()
	var b: Resource = load("res://examples/weapons/axe.tres").duplicate()
	var ch: Array = bulk.changes([a, b], "damage", "multiply", 2.0)
	check(ch.size() == 2 and near(ch[0][2][0], 20) and near(ch[1][2][7], 120), "multiply every level")
	check(ch[0][2].is_typed(), "bulk keeps the array typed")
	ch = bulk.changes([a], "damage", "add", 5.0, 2)
	check(near(ch[0][2][0], 10) and near(ch[0][2][1], 17), "add to one level only")
	ch = bulk.changes([a], "pierce", "add", 1.4)
	check(ch[0][2] == 1 and typeof(ch[0][2]) == TYPE_INT, "int stays int")
	ch = bulk.changes([a], "cooldown", "round", 0.0)
	check(near(ch[0][2][0], 1.0) and near(ch[0][2][7], 1.0), "round to whole numbers")
	ch = bulk.changes([a], "cooldown", "set", 0.5)
	check(near(ch[0][2][3], 0.5), "set every level")
	ch = bulk.changes([a], "display_name", "add", 1.0)
	check(ch.is_empty(), "text columns are skipped")


func test_fill() -> void:
	var fill = load(PRO + "uc_fill.gd")
	var r: Dictionary = fill.make("linear", 5, 10, 50)
	check(r["ok"] and near(r["values"][0], 10) and near(r["values"][2], 30) and near(r["values"][4], 50), "linear fill")
	r = fill.make("growth", 3, 10, 1.5)
	check(near(r["values"][2], 22.5), "growth fill")
	r = fill.make("formula", 4, 0, 0, "10 + 2 * L")
	check(near(r["values"][0], 12) and near(r["values"][3], 18), "formula fill")
	r = fill.make("growth", 3, 10, 1.15, "", 0)
	check(near(r["values"][2], 13), "fill rounds to whole numbers")
	check(not fill.make("formula", 3, 0, 0, "10 +")["ok"], "broken formula is reported")
	check(not fill.make("formula", 3, 0, 0, "nope * L")["ok"], "unknown name is reported")
	check(fill.make("linear", 1, 7, 9)["values"] == [7.0], "one level gives A")


func test_formula() -> void:
	var formula = load(PRO + "uc_formula.gd")
	var whip: Resource = load("res://examples/weapons/whip.tres")
	var r: Dictionary = formula.evaluate(whip, "damage * count / cooldown")
	check(r["ok"] and r["values"].size() == 8, "formula over every level")
	check(near(r["values"][0], 10.0 / 1.2) and near(r["values"][7], 34.0 * 3 / 0.8), "damage per second values")
	r = formula.evaluate(whip, "damage * level")
	check(near(r["values"][2], 42), "level can be used")
	check(not formula.evaluate(whip, "speed * 2")["ok"], "unknown stat is reported")
	r = formula.evaluate(load("res://examples/weapons/aura.tres"), "damage", 8)
	check(r["ok"] and is_nan(r["values"][6]) and not is_nan(r["values"][4]), "formula leaves gaps past the last level")
	var might: Resource = load("res://examples/passives/might.tres")
	r = formula.evaluate(might, "cost")
	check(near(r["values"][1], 160), "formula sees worked out stats too")


func test_presets() -> void:
	var presets = load(PRO + "uc_presets.gd")
	var path := TMP + "/presets.json"
	var data: Dictionary = presets.load_all(path)
	check(data["curves"].size() >= 3 and data["formulas"].size() >= 1, "defaults when there's no file")
	check(presets.put("curves", {"name": "Mine", "kind": "linear", "a": 1.0, "b": 2.0, "expr": "", "decimals": 0}, path) == OK, "save a preset")
	var names := []
	for c in presets.load_all(path)["curves"]:
		names.append(c["name"])
	check(names.has("Mine") and names.has("Gentle +10% a level"), "saved preset is kept with the defaults")
	presets.put("curves", {"name": "Mine", "kind": "growth", "a": 1.0, "b": 2.0, "expr": "", "decimals": 0}, path)
	var mine := []
	for c in presets.load_all(path)["curves"]:
		if c["name"] == "Mine":
			mine.append(c)
	check(mine.size() == 1 and mine[0]["kind"] == "growth", "same name replaces")
	presets.remove("curves", "Mine", path)
	names.clear()
	for c in presets.load_all(path)["curves"]:
		names.append(c["name"])
	check(not names.has("Mine"), "remove a preset")
	var f := FileAccess.open(TMP + "/bad.json", FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	check(presets.load_all(TMP + "/bad.json")["curves"].size() >= 3, "a broken file falls back to defaults")


# ----------------------------------------------------------------- panel

func test_panel(has_pro: bool) -> void:
	var root_win := get_root()
	var panel := UCPanel.new()
	panel.size = Vector2(1280, 720)
	root_win.add_child(panel)
	await process_frame
	panel.folder_edit.text = "res://examples"
	panel.rescan()
	check(panel.class_pick.item_count >= 2, "class list filled")
	panel.open_class("ExampleWeapon")
	check(panel.resources.size() == 5 and panel.table.columns == 9, "weapon table: 5 rows, 8 columns plus the name")
	check(panel.selected_resources().size() == 1, "first row selected on open")
	check(panel.level_table.get_root().get_child_count() == 5, "level table shows 5 levels for the first weapon (aura)")
	var first: TreeItem = panel.table.get_root().get_child(0)
	check(first.get_text(0) == "aura", "rows sorted by file name")
	panel.table.deselect_all()
	panel.table.get_root().get_child(2).select(3)
	check(panel.selected_resources().size() == 1 and panel.selected_resources()[0] == panel.resources[2], "clicking any cell of a row selects that row")
	panel.select_rows([1, 4])
	check(panel.selected_resources().size() == 2, "two rows selected")
	check(panel.chart.lines.size() == 2, "graph shows both")
	var axe: Resource = panel.resources[1]
	var old_dmg: float = axe.damage[1]
	check(panel.set_level_value(axe, "damage", 2, "99") == "", "edit one level in the level table")
	check(near(axe.damage[1], 99) and panel.edit.dirty.size() == 1, "level edit changed the array and is unsaved")
	check(panel.save_button.disabled == false and panel.save_button.text == "Save (1)", "save button shows 1 change")
	check(panel.set_level_value(axe, "damage", 2, "x") != "", "bad level text is refused")
	axe.damage[1] = old_dmg
	panel.edit.set_prop(axe, "pierce", 5)
	var axe_item: TreeItem = panel.table.get_root().get_child(1)
	check(axe_item.get_text(7) == "5", "table cell updates after a change")
	panel.edit.dirty.clear()
	axe.pierce = 2
	panel.open_class("ExamplePassive")
	check(panel.resources.size() == 4 and panel.level_table.get_root().get_child_count() == 4, "passive table (armor has 4 levels)")
	var stat_names := []
	for i in panel.stat_pick.item_count:
		stat_names.append(panel.stat_pick.get_item_text(i))
	check(stat_names.has("bonus") and stat_names.has("cost"), "graph list has the passive stats")
	panel.folder_edit.text = "res://examples/weapons"
	panel.open_class("ExamplePassive")
	check(panel.resources.is_empty() and panel.empty_label.visible, "no passives in the weapons folder: help text shown")
	panel.folder_edit.text = "res://examples"
	panel.open_class("ExampleWeapon")
	check((panel.pro != null) == has_pro, "Pro tools load only when the pro folder is there")
	var buttons := []
	for c in panel.toolbar.get_children():
		if c is Button:
			buttons.append(c.text)
	check(buttons.has("Bulk edit") == has_pro and buttons.has("Export CSV") == has_pro, "Pro buttons only in Pro")
	if has_pro:
		await _test_pro_panel(panel)
	panel.queue_free()
	await process_frame


func _test_pro_panel(panel: UCPanel) -> void:
	var pro = panel.pro
	# work on copies so the examples stay as they are
	var copies := []
	var pdir := TMP + "/panel"
	DirAccess.make_dir_recursive_absolute(pdir)
	for name in ["whip", "axe"]:
		var c: Resource = load("res://examples/weapons/%s.tres" % name).duplicate()
		var p := pdir + "/%s_panel.tres" % name
		ResourceSaver.save(c, p)
		copies.append(p)
	panel.folder_edit.text = pdir
	panel.open_class("ExampleWeapon")
	check(panel.resources.size() == 2, "panel on the copies")
	panel.select_rows([0, 1])
	check(pro.apply_bulk("damage", "multiply", 2.0) == 2, "bulk edit through the panel")
	check(near(panel.resources[0].damage[0], 40), "bulk edit applied (axe 20 x 2)")
	check(pro.fill("cooldown", "linear", 2.0, 1.0, "", 2) == 2, "fill through the panel")
	check(near(panel.resources[1].cooldown[0], 2.0) and near(panel.resources[1].cooldown[7], 1.0), "fill applied over 8 levels")
	check(pro.fill("cooldown", "formula", 0, 0, "1 +", -1) == -1 and pro.last_error != "", "fill error shown")
	panel.select_rows([1])
	pro.open_fill()
	pro._fill_dialog.hide()
	check(pro._fill_scope.text == "Changes 1 selected row", "fill dialog says which rows it changes")
	panel.table.deselect_all()
	check(pro._scope_text().begins_with("Changes all 2 rows"), "with nothing selected the dialogs say every row")
	panel.select_rows([1])
	var presets_existed := FileAccess.file_exists("res://upgrade_curves_presets.json")
	pro.save_curve_preset("Temp curve")
	var had := false
	for i in pro._fill_preset.item_count:
		had = had or pro._fill_preset.get_item_text(i) == "Temp curve"
	check(had and pro.delete_curve_preset("Temp curve") == OK, "save and delete a curve preset")
	var gone := true
	for i in pro._fill_preset.item_count:
		gone = gone and pro._fill_preset.get_item_text(i) != "Temp curve"
	check(gone, "deleted preset leaves the list")
	if not presets_existed:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("res://upgrade_curves_presets.json"))
	check(pro._fill_prop.get_item_text(pro._fill_prop.selected) != "" and pro._fill_a.text == UCLevels.format(float(panel.resources[1].get(pro._fill_prop.get_item_text(pro._fill_prop.selected))[0])), "fill dialog starts from the current first value")
	pro.open_bulk()
	pro._bulk_dialog.hide()
	check(pro._bulk_prop.get_item_text(pro._bulk_prop.selected) != "max_level" and pro._bulk_op.selected == 2, "bulk dialog opens on a stat, multiply")
	panel.select_rows([0, 1])
	var csv_path := pdir + "/table.csv"
	check(pro.export_csv_to(csv_path) == OK and FileAccess.file_exists(csv_path), "export CSV file")
	var text := FileAccess.get_file_as_string(csv_path)
	text = text.replace(",0,true", ",6,true")
	var f := FileAccess.open(csv_path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var r: Dictionary = pro.import_csv_from(csv_path)
	check(r["changed"] >= 1 and r["errors"].is_empty(), "import CSV file: " + str(r))
	check(panel.save_button.text.begins_with("Save ("), "pro edits count as unsaved")
	var found := -1
	for i in panel.stat_pick.item_count:
		if panel.stat_pick.get_item_text(i) == "Formula: Damage per second":
			found = i
	check(found >= 0, "formula presets in the graph list")
	panel.stat_pick.select(found)
	panel.refresh_chart()
	check(panel.chart.lines.size() == 2 and pro.last_error == "", "formula graph for both rows")
	check(near(panel.chart.lines[0]["values"][0], panel.resources[0].damage[0] * panel.resources[0].count[0] / panel.resources[0].cooldown[0]),
			"formula graph value")
	pro.custom_expr = "speed * 2"
	panel.stat_pick.select(panel.stat_pick.item_count - 1)
	panel.refresh_chart()
	check(pro.last_error != "" and panel.chart.lines.is_empty(), "bad custom formula shows an error, not a crash")
	check(panel.edit.save_all().is_empty(), "save the copies")
	var fresh: Resource = ResourceLoader.load(copies[1], "", ResourceLoader.CACHE_MODE_IGNORE)
	check(near(fresh.damage[0], 40) and near(fresh.cooldown[7], 1.0), "saved file has the bulk and fill changes")
	panel.folder_edit.text = "res://"
