@tool
class_name TwkCompareTable
extends ScrollContainer
## Read-only table comparing values across columns (base, step 1, step 2…). A cell
## that changed from the previous column is green when better, red when worse,
## highlighted otherwise. The caller computes every value.
##
##   var t := TwkCompareTable.new()
##   t.set_columns(["Base", "Tier 1", "Tier 2"])
##   t.set_rows([
##       {"label": "Speed", "values": [5.0, 5.5, 6.0], "unit": &"m/s", "better": &"higher"},
##       {"label": "Cooldown", "values": [2.0, 2.0, 1.5], "unit": &"s", "better": &"lower"},
##       {"label": "Element", "values": ["none", "fire", "fire"], "better": &"none"},
##       {"label": "Damage", "values": [10, 12, 15], "fmt": func(v) -> String: return "%d dmg" % v},
##   ])
##   t.hide_unchanged_rows = true

## Cell colours.
const BETTER := Color(0.45, 0.85, 0.5)
const WORSE := Color(1.0, 0.5, 0.45)
const CHANGED := Color(1.0, 0.85, 0.5)
const SAME := Color(0.72, 0.74, 0.8)

## Hide rows whose value is the same in every column.
var hide_unchanged_rows := false:
	set(v):
		hide_unchanged_rows = v
		_rebuild()

var _columns: Array = []
var _rows: Array = []
var _grid: GridContainer


func _init() -> void:
	horizontal_scroll_mode = SCROLL_MODE_AUTO
	_grid = GridContainer.new()
	_grid.add_theme_constant_override(&"h_separation", 18)
	_grid.add_theme_constant_override(&"v_separation", 4)
	add_child(_grid)


func set_columns(columns: Array) -> void:
	_columns = columns.duplicate()
	_rebuild()


## rows: [{label, values: [...], unit, better: &"higher" | &"lower" | &"none", fmt}]
func set_rows(rows: Array) -> void:
	_rows = rows.duplicate()
	_rebuild()


## &"first", &"same", &"better", &"worse" or &"changed" for a cell.
func cell_state(row: Dictionary, col: int) -> StringName:
	var vals: Array = row.get("values", [])
	if col <= 0 or col >= vals.size():
		return &"first"
	var a: Variant = vals[col - 1]
	var b: Variant = vals[col]
	if TwkParamForm.same(a, b):
		return &"same"
	var better: StringName = row.get("better", &"higher")
	if (a is float or a is int) and (b is float or b is int) and better != &"none":
		var up := float(b) > float(a)
		return &"better" if up == (better == &"higher") else &"worse"
	return &"changed"


## Text shown in a cell.
func cell_text(row: Dictionary, v: Variant) -> String:
	var fmt: Callable = row.get("fmt", Callable())
	if fmt.is_valid():
		return str(fmt.call(v))
	if v is float or v is int:
		return TwkFormat.value(float(v), row.get("unit", &""))
	return TwkParamForm.fmt_value(v).trim_prefix("\"").trim_suffix("\"")


## Rows currently shown (after hide_unchanged_rows).
func shown_rows() -> Array:
	if not hide_unchanged_rows:
		return _rows
	return _rows.filter(func(r: Dictionary) -> bool:
		var vals: Array = r.get("values", [])
		for i in range(1, vals.size()):
			if not TwkParamForm.same(vals[i], vals[0]):
				return true
		return false)


func _rebuild() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_grid.columns = _columns.size() + 1
	_grid.add_child(Control.new())
	for c in _columns:
		var h := _label(str(c), TwkFormStyle.ACCENT)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_grid.add_child(h)
	for r: Dictionary in shown_rows():
		_grid.add_child(_label(str(r.get("label", "")), SAME))
		var vals: Array = r.get("values", [])
		for i in _columns.size():
			if i >= vals.size():
				_grid.add_child(Control.new())
				continue
			var st := cell_state(r, i)
			var col: Color = {&"better": BETTER, &"worse": WORSE, &"changed": CHANGED}.get(st, SAME)
			var l := _label(cell_text(r, vals[i]), col)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.set_meta(&"twk_state", st)
			if st in [&"better", &"worse", &"changed"]:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(col, 0.12)
				sb.set_corner_radius_all(3)
				sb.content_margin_left = 4
				sb.content_margin_right = 4
				l.add_theme_stylebox_override(&"normal", sb)
			elif st == &"same":
				l.modulate.a = 0.55
			_grid.add_child(l)


func _label(text: String, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override(&"font_color", col)
	return l
