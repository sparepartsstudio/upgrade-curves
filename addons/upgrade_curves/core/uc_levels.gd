@tool
class_name UCLevels
extends RefCounted
## Works out what every numeric stat of an upgrade is at each level.
##
## It understands the usual ways upgrades are written, with no setup:
##   damage: Array[float] = [10, 12, 15]      one value per level (the last one repeats)
##   damage = 10, damage_per_level = 2        a flat step each level
##   damage = 10, damage_growth = 1.15        a multiplier each level (also _mult, _multiplier)
##   damage = 10                              the same at every level
## The number of levels comes from an int called max_level (or max_levels, levels),
## or else from the longest per-level array.

const LEVEL_COUNT_NAMES := ["max_level", "max_levels", "levels", "level_count"]
const STEP_SUFFIXES := ["_per_level", "_step"]
const GROWTH_SUFFIXES := ["_growth", "_mult", "_multiplier"]


## How many levels the resource has (at least 1).
static func level_count(res: Resource) -> int:
	if res == null:
		return 1
	var props := UCScan.editable_properties(res)
	for p in props:
		if LEVEL_COUNT_NAMES.has(p["name"]) and p["type"] == TYPE_INT and int(res.get(p["name"])) > 0:
			return int(res.get(p["name"]))
	var longest := 0
	for p in props:
		if UCScan.is_array_type(p["type"]):
			longest = maxi(longest, (res.get(p["name"]) as Variant).size())
	return maxi(longest, 1)


## The numeric stats shown in the level table, in script order, with how each one is worked out.
## Each entry: {"name": String, "source": "array" | "step" | "growth" | "constant", "helper": String}.
static func stats(res: Resource) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if res == null:
		return out
	var props := UCScan.editable_properties(res)
	var names := {}
	for p in props:
		names[p["name"]] = p
	var helpers := {}
	for p in props:
		var n: String = p["name"]
		if not _is_number_type(p["type"]):
			continue
		for suf in STEP_SUFFIXES + GROWTH_SUFFIXES:
			# Only a helper when its base is a single number (an array base already has every level).
			if n.ends_with(suf) and names.has(n.trim_suffix(suf)) and _is_number_type(names[n.trim_suffix(suf)]["type"]):
				helpers[n] = true
	for p in props:
		var n: String = p["name"]
		if helpers.has(n) or LEVEL_COUNT_NAMES.has(n):
			continue
		if UCScan.is_array_type(p["type"]):
			out.append({"name": n, "source": "array", "helper": ""})
		elif _is_number_type(p["type"]):
			var entry := {"name": n, "source": "constant", "helper": ""}
			for suf in STEP_SUFFIXES:
				if names.has(n + suf) and _is_number_type(names[n + suf]["type"]):
					entry = {"name": n, "source": "step", "helper": n + suf}
			for suf in GROWTH_SUFFIXES:
				if names.has(n + suf) and _is_number_type(names[n + suf]["type"]):
					entry = {"name": n, "source": "growth", "helper": n + suf}
			out.append(entry)
	return out


## The value of one stat at one level (1 based). Returns null if an array is empty.
static func value_at(res: Resource, stat: Dictionary, level: int):
	var n: String = stat["name"]
	var v = res.get(n)
	match stat["source"]:
		"array":
			var a = v
			if a.size() == 0:
				return null
			return a[clampi(level - 1, 0, a.size() - 1)]
		"step":
			return v + res.get(stat["helper"]) * (level - 1)
		"growth":
			return float(v) * pow(float(res.get(stat["helper"])), level - 1)
		_:
			return v


## The whole level table: {"levels": int, "stats": Array, "rows": Array of Arrays (one per level)}.
static func table(res: Resource, levels: int = 0) -> Dictionary:
	var n := levels if levels > 0 else level_count(res)
	var st := stats(res)
	var rows := []
	for lv in range(1, n + 1):
		var row := []
		for s in st:
			row.append(value_at(res, s, lv))
		rows.append(row)
	return {"levels": n, "stats": st, "rows": rows}


## One stat across every level, as floats. Levels past the resource's own last level, and empty
## arrays, become NAN so the chart leaves a gap. Used by the chart.
static func series(res: Resource, stat_name: String, levels: int = 0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var own := level_count(res)
	var n := levels if levels > 0 else own
	for s in stats(res):
		if s["name"] == stat_name:
			for lv in range(1, n + 1):
				var v = value_at(res, s, lv) if lv <= own else null
				out.append(NAN if v == null else float(v))
			return out
	return out


## Short text for a value in a cell: whole numbers without decimals, others to 3 places.
## Numbers as text: whole numbers without decimals, others with up to `decimals` places
## (6 by default, so a value read back from the text is unchanged in practice).
static func format(v, decimals := 6) -> String:
	if v == null:
		return "-"
	if typeof(v) == TYPE_FLOAT:
		if is_nan(v):
			return "-"
		if is_equal_approx(v, round(v)) and absf(v) < 1e9:
			return str(int(round(v)))
		return String.num(v, decimals)
	return str(v)


static func _is_number_type(t: int) -> bool:
	return t == TYPE_INT or t == TYPE_FLOAT
