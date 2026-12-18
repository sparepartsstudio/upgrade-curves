@tool
class_name UCEdit
extends RefCounted
## Changes resources: turns typed text into values, sets properties with undo, and saves.
##
## In the editor, every change goes through the editor's own undo history (Ctrl+Z works).
## Outside the editor (tests, a running scene) changes are applied directly.

signal changed(res: Resource)

## The editor's EditorUndoRedoManager, or null outside the editor.
var undo: Object = null
## Resources changed since the last save, by path.
var dirty := {}


## Turns the text typed in a cell into a value of the property's type.
## Returns {"ok": bool, "value": Variant, "error": String}.
static func parse(text: String, type: int, current = null) -> Dictionary:
	var t := text.strip_edges()
	match type:
		TYPE_INT:
			if t.is_valid_int():
				return {"ok": true, "value": t.to_int(), "error": ""}
			if t.is_valid_float():
				return {"ok": true, "value": int(round(t.to_float())), "error": ""}
			return {"ok": false, "value": null, "error": "Not a whole number: " + t}
		TYPE_FLOAT:
			if t.is_valid_float() or t.is_valid_int():
				return {"ok": true, "value": t.to_float(), "error": ""}
			return {"ok": false, "value": null, "error": "Not a number: " + t}
		TYPE_BOOL:
			var l := t.to_lower()
			if l in ["true", "1", "yes", "on"]:
				return {"ok": true, "value": true, "error": ""}
			if l in ["false", "0", "no", "off", ""]:
				return {"ok": true, "value": false, "error": ""}
			return {"ok": false, "value": null, "error": "Use true or false"}
		TYPE_STRING:
			return {"ok": true, "value": text, "error": ""}
		TYPE_STRING_NAME:
			return {"ok": true, "value": StringName(text), "error": ""}
		_:
			if UCScan.is_array_type(type):
				return parse_array(t, current)
	return {"ok": false, "value": null, "error": "This column can't be typed into"}


## "10, 12, 15" (brackets optional) into an array of the same kind as `current`.
static func parse_array(text: String, current) -> Dictionary:
	var t := text.strip_edges().trim_prefix("[").trim_suffix("]")
	var parts: Array = []
	if t.strip_edges() != "":
		for piece in t.split(",", false):
			var s := String(piece).strip_edges()
			if not (s.is_valid_float() or s.is_valid_int()):
				return {"ok": false, "value": null, "error": "Not a number: " + s}
			parts.append(s.to_float())
	return {"ok": true, "value": make_array_like(current, parts), "error": ""}


## A new array of the same kind as `like` (typed Array or packed array) holding `values`.
static func make_array_like(like, values: Array):
	var ints := _holds_ints(like)
	var vals := []
	for v in values:
		vals.append(int(round(v)) if ints else float(v))
	match typeof(like):
		TYPE_PACKED_FLOAT32_ARRAY:
			return PackedFloat32Array(vals)
		TYPE_PACKED_FLOAT64_ARRAY:
			return PackedFloat64Array(vals)
		TYPE_PACKED_INT32_ARRAY:
			return PackedInt32Array(vals)
		TYPE_PACKED_INT64_ARRAY:
			return PackedInt64Array(vals)
	if typeof(like) == TYPE_ARRAY and (like as Array).is_typed():
		var out := (like as Array).duplicate()
		out.clear()
		out.append_array(vals)
		return out
	return vals


static func _holds_ints(like) -> bool:
	match typeof(like):
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY:
			return true
		TYPE_ARRAY:
			var a: Array = like
			if a.is_typed():
				return a.get_typed_builtin() == TYPE_INT
			if a.is_empty():
				return false
			for e in a:
				if typeof(e) != TYPE_INT:
					return false
			return true
	return false


## Text for a whole array cell: "10, 12, 15".
static func array_text(a) -> String:
	var parts := PackedStringArray()
	for v in a:
		parts.append(UCLevels.format(v))
	return ", ".join(parts)


## Sets one property, through the editor's undo history when there is one.
func set_prop(res: Resource, prop: String, value, action := "") -> void:
	var old = res.get(prop)
	if typeof(old) == typeof(value) and old == value:
		return
	if undo != null:
		undo.create_action(action if action != "" else "Upgrade Curves: set " + prop, 0, res)
		undo.add_do_property(res, prop, value)
		undo.add_undo_property(res, prop, old)
		undo.add_do_method(self, "_mark", res)
		undo.add_undo_method(self, "_mark", res)
		undo.commit_action()
	else:
		res.set(prop, value)
		_mark(res)


## Sets several properties (possibly on several resources) as one undo step.
## `changes` is an Array of [Resource, property name, new value].
func set_many(changes: Array, action := "Upgrade Curves: edit") -> void:
	var real := []
	for c in changes:
		var old = c[0].get(c[1])
		if not (typeof(old) == typeof(c[2]) and old == c[2]):
			real.append([c[0], c[1], c[2], old])
	if real.is_empty():
		return
	if undo != null:
		undo.create_action(action, 0, real[0][0])
		for c in real:
			undo.add_do_property(c[0], c[1], c[2])
			undo.add_undo_property(c[0], c[1], c[3])
			undo.add_do_method(self, "_mark", c[0])
			undo.add_undo_method(self, "_mark", c[0])
		undo.commit_action()
	else:
		for c in real:
			c[0].set(c[1], c[2])
			_mark(c[0])


func _mark(res: Resource) -> void:
	if res.resource_path != "":
		dirty[res.resource_path] = res
	changed.emit(res)


## Saves every changed resource. Returns the paths that failed (empty when all saved).
func save_all() -> PackedStringArray:
	var failed := PackedStringArray()
	for path in dirty.keys():
		var err := ResourceSaver.save(dirty[path], path)
		if err != OK:
			failed.append(path)
	for path in dirty.keys():
		if not failed.has(path):
			dirty.erase(path)
	return failed
