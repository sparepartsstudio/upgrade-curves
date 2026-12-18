@tool
class_name UCScan
extends RefCounted
## Finds the Resource classes in a project and the saved resources of each class.
##
## Works on any project: a "class" is any script with a class_name that extends Resource
## (directly or through other classes), and its resources are the .tres and .res files
## whose script is that class or a class that extends it.

const NUMERIC_ARRAY_TYPES := [TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY,
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY]
const EDITABLE_TYPES := [TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_STRING, TYPE_STRING_NAME, TYPE_ARRAY,
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT32_ARRAY,
		TYPE_PACKED_INT64_ARRAY]
const SKIP_DIRS := [".godot", ".git", ".import", "android", "addons"]


## Every class_name in the project that extends Resource, sorted by name.
## Each entry: {"name": String, "path": String (script), "base": String}.
static func resource_classes() -> Array[Dictionary]:
	var all := ProjectSettings.get_global_class_list()
	var by_name := {}
	for c in all:
		by_name[String(c["class"])] = c
	var out: Array[Dictionary] = []
	for c in all:
		var name := String(c["class"])
		if _extends_resource(name, by_name):
			out.append({"name": name, "path": String(c["path"]), "base": String(c["base"])})
	out.sort_custom(func(a, b): return a["name"] < b["name"])
	return out


static func _extends_resource(name: String, by_name: Dictionary) -> bool:
	var seen := {}
	var cur := name
	while by_name.has(cur):
		if seen.has(cur):
			return false
		seen[cur] = true
		cur = String(by_name[cur]["base"])
	# cur is now a built-in class
	if cur == "Resource":
		return true
	return ClassDB.class_exists(cur) and ClassDB.is_parent_class(cur, "Resource")


## The class names that count as `class_name` itself or anything that extends it.
static func class_and_children(class_name_: String) -> PackedStringArray:
	var all := ProjectSettings.get_global_class_list()
	var out := PackedStringArray([class_name_])
	var changed := true
	while changed:
		changed = false
		for c in all:
			var n := String(c["class"])
			if not out.has(n) and out.has(String(c["base"])):
				out.append(n)
				changed = true
	return out


## Paths of every .tres/.res under `root` whose script is `class_name_` or extends it.
## Folders named in SKIP_DIRS are skipped (so the addon's own files never show up).
static func find_resources(class_name_: String, root: String = "res://") -> PackedStringArray:
	var wanted := {}
	for c in ProjectSettings.get_global_class_list():
		if class_and_children(class_name_).has(String(c["class"])):
			wanted[String(c["path"])] = true
	var out := PackedStringArray()
	_walk(root, wanted, out)
	out.sort()
	return out


static func _walk(dir_path: String, wanted: Dictionary, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := dir_path.path_join(name)
		if dir.current_is_dir():
			if not SKIP_DIRS.has(name):
				_walk(full, wanted, out)
		elif name.ends_with(".tres") or name.ends_with(".res"):
			if _mentions_script(full, wanted) and _script_path_of(full) in wanted:
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


## Cheap check before loading: does the file depend on one of the wanted scripts at all?
## This keeps big meshes, scenes and other resources from being loaded during a scan.
static func _mentions_script(path: String, wanted: Dictionary) -> bool:
	for d in ResourceLoader.get_dependencies(path):
		for w in wanted:
			if String(d).contains(w):
				return true
	return false


static func _script_path_of(path: String) -> String:
	var res := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
	if res == null:
		return ""
	var s: Script = res.get_script()
	return s.resource_path if s != null else ""


## The properties of a resource that the table can show and edit, in script order.
## Each entry: {"name": String, "type": int, "hint": int, "hint_string": String}.
static func editable_properties(res: Resource) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if res == null or res.get_script() == null:
		return out
	for p in res.get_script().get_script_property_list():
		var usage: int = p["usage"]
		if usage & PROPERTY_USAGE_EDITOR == 0 or usage & PROPERTY_USAGE_STORAGE == 0:
			continue
		var t: int = p["type"]
		if not EDITABLE_TYPES.has(t):
			continue
		if t == TYPE_ARRAY and not is_numeric_array(res.get(p["name"])):
			continue
		# Enums (and named number lists) are left to the Inspector, which shows them as dropdowns.
		if p["hint"] == PROPERTY_HINT_ENUM or p["hint"] == PROPERTY_HINT_ENUM_SUGGESTION:
			continue
		out.append({"name": String(p["name"]), "type": t, "hint": p["hint"], "hint_string": p["hint_string"]})
	return out


static func is_numeric_array(v) -> bool:
	if typeof(v) in NUMERIC_ARRAY_TYPES:
		return true
	if typeof(v) != TYPE_ARRAY:
		return false
	var a: Array = v
	if a.is_typed():
		return a.get_typed_builtin() in [TYPE_INT, TYPE_FLOAT]
	for e in a:
		if typeof(e) != TYPE_INT and typeof(e) != TYPE_FLOAT:
			return false
	return true


static func is_array_type(t: int) -> bool:
	return t == TYPE_ARRAY or NUMERIC_ARRAY_TYPES.has(t)
