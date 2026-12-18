@tool
class_name UCChart
extends Control
## A small line chart: one line per resource, levels along the bottom.

const COLORS := [Color("4fc3f7"), Color("ffb74d"), Color("81c784"), Color("e57373"),
		Color("ba68c8"), Color("fff176"), Color("4db6ac"), Color("f06292")]
const PAD_L := 56.0
const PAD_R := 16.0
const PAD_T := 28.0
const PAD_B := 30.0

## [{"name": String, "values": PackedFloat32Array}]
var lines: Array = []
var title := ""
var empty_text := "Select one or more rows to graph them"


func _init() -> void:
	custom_minimum_size = Vector2(240, 180)
	clip_contents = true


func set_lines(new_lines: Array, new_title: String) -> void:
	lines = new_lines
	title = new_title
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var bg := Color(0, 0, 0, 0.18)
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	var text_col := Color(1, 1, 1, 0.85)
	var dim := Color(1, 1, 1, 0.12)
	if title != "":
		draw_string(font, Vector2(PAD_L, 18), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD_L - PAD_R, fs, text_col)
	var count := 0
	var lo := INF
	var hi := -INF
	for l in lines:
		var vals: PackedFloat32Array = l["values"]
		count = maxi(count, vals.size())
		for v in vals:
			if not is_nan(v):
				lo = minf(lo, v)
				hi = maxf(hi, v)
	if count == 0 or lo == INF:
		draw_string(font, Vector2(PAD_L, size.y * 0.5), empty_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD_L, fs, Color(1, 1, 1, 0.5))
		return
	if lo > 0.0 and lo < hi * 0.5:
		lo = 0.0
	if is_equal_approx(lo, hi):
		lo -= 1.0
		hi += 1.0
	# legend rows under the title
	var legend := []
	var lx := PAD_L
	var ly := 38.0
	for li in lines.size():
		var lname: String = lines[li]["name"]
		var w := font.get_string_size(lname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2).x + 24
		if lx + w > size.x - PAD_R and lx > PAD_L:
			lx = PAD_L
			ly += fs + 4
		legend.append([lx, ly, lname, COLORS[li % COLORS.size()]])
		lx += w
	for e in legend:
		draw_rect(Rect2(e[0], e[1] - 10, 10, 10), e[3])
		draw_string(font, Vector2(e[0] + 14, e[1]), e[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, text_col)
	var top := ly + 12.0
	var plot := Rect2(PAD_L, top, size.x - PAD_L - PAD_R, size.y - top - PAD_B)
	# grid and value labels
	for i in 5:
		var f := float(i) / 4.0
		var y := plot.end.y - plot.size.y * f
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), dim)
		var v := lerpf(lo, hi, f)
		draw_string(font, Vector2(4, y + fs * 0.35), _axis(v, hi - lo), HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 10, fs - 2, Color(1, 1, 1, 0.6))
	# level labels
	var step := maxi(1, int(ceil(count / 12.0)))
	for i in range(0, count, step):
		var x := _x(plot, i, count)
		draw_string(font, Vector2(x - 8, plot.end.y + fs + 4), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 16, fs - 2, Color(1, 1, 1, 0.6))
	# lines
	for li in lines.size():
		var vals: PackedFloat32Array = lines[li]["values"]
		var col: Color = COLORS[li % COLORS.size()]
		var prev := Vector2.INF
		for i in vals.size():
			if is_nan(vals[i]):
				prev = Vector2.INF
				continue
			var p := Vector2(_x(plot, i, count), plot.end.y - plot.size.y * inverse_lerp(lo, hi, vals[i]))
			if prev != Vector2.INF:
				draw_line(prev, p, col, 2.0, true)
			draw_circle(p, 3.0, col)
			prev = p


func _x(plot: Rect2, i: int, count: int) -> float:
	if count <= 1:
		return plot.position.x + plot.size.x * 0.5
	return plot.position.x + plot.size.x * float(i) / float(count - 1)


func _axis(v: float, span: float) -> String:
	if span >= 50.0:
		return str(int(round(v)))
	if span >= 5.0:
		return String.num(v, 1)
	return String.num(v, 2)
