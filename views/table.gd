@tool
class_name TwkTable
extends VBoxContainer
## Spreadsheet view: one row per object (resources…), one column per property.
## Editable cells are the form widgets (TwkFormWidgets, TwkResourceField) and edits
## go through `undo_redo` like TwkParamForm. Click a header to sort by it, "Columns"
## shows / hides columns; the first column stays in place while scrolling sideways.
##
##   var t := TwkTable.new()
##   t.undo_redo = plugin.get_undo_redo()          # optional
##   t.set_rows(items)                             # objects, usually of one class
##   t.auto_columns({"skip": [&"notes"]})          # every export (TwkParam.auto_all options)
##   # or pick them: t.set_columns([&"display_name", {"prop": &"speed", "width": 90}])
##   t.edited.connect(func(o, _p): o.emit_changed())
##
## A column: a property name, or {prop, label, width, read_only,
## param: Callable(row: Object) -> TwkParam} (param builds the cell's field, e.g.
## TwkParam.num(row, &"speed").limits(0, 20)). Rows without the property show an
## empty cell; lists and types without a widget show their value as text.

## A cell was changed by the user (also fires on undo / redo).
signal edited(target: Object, prop: StringName)
## The row order changed (sort_by()).
signal sorted(prop: StringName, ascending: bool)

## Background of every other row.
const STRIPE := Color(1, 1, 1, 0.035)
const HEADER := Color(0.2, 0.22, 0.27)

## Undo / redo of cell edits: EditorUndoRedoManager in the editor, UndoRedo at runtime.
var undo_redo: Object:
	set(v):
		undo_redo = v
		if _form:
			_form.undo_redo = v
## Prefix of undo action names.
var action_prefix := "Edit":
	set(v):
		action_prefix = v
		if _form:
			_form.action_prefix = v
## Tool id under which hidden columns are remembered (TwkLayoutState).
var state_key := ""
## Keep the first shown column in place while scrolling sideways.
var freeze_first_column := true:
	set(v):
		freeze_first_column = v
		rebuild()
## Height of every row (cells clip what is taller).
var row_height := 30
## Width of columns that don't give one.
var column_width := 140
## Property the rows are sorted by (&"" = the order of set_rows). Read-only: use sort_by().
var sort_prop: StringName = &""
## Read-only: use sort_by().
var sort_ascending := true

## [{prop, label, width, read_only, param}]
var _columns: Array = []
var _rows: Array = []
## Indices into _rows, in shown order.
var _order: Array = []
## prop -> true
var _hidden := {}
## "<shown row>:<prop>" -> cell
var _cells := {}
var _form: _CellForm
var _frozen: GridContainer
var _grid: GridContainer
var _hscroll: ScrollContainer
var _count: Label
var _cols_btn: MenuButton
var _stripe: StyleBoxFlat
var _plain: StyleBoxFlat


## The form the cells are built with: not shown, rows have no label, no reset
## arrow, no hint; rebuild() rebuilds the table.
class _CellForm extends TwkParamForm:
	var table: TwkTable

	func _ready() -> void:
		pass

	func rebuild() -> void:
		if table:
			table.rebuild()

	func row(slot: Control, p: TwkParam) -> HBoxContainer:
		var h := HBoxContainer.new()
		h.size_flags_horizontal = SIZE_EXPAND_FILL
		h.tooltip_text = p.tooltip
		slot.add_child(h)
		h.gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				TwkMenu.popup(h, h.get_screen_position() + mb.position, row_menu(p))
				h.accept_event())
		return h

	func add_hint(_slot: Control, _p: TwkParam) -> void:
		pass


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	_count = Label.new()
	_count.size_flags_horizontal = SIZE_EXPAND_FILL
	_count.add_theme_color_override(&"font_color", TwkFormStyle.HINT)
	bar.add_child(_count)
	_cols_btn = MenuButton.new()
	_cols_btn.text = "Columns ▾"
	_cols_btn.flat = false
	_cols_btn.tooltip_text = "Show / hide columns"
	_cols_btn.about_to_popup.connect(_fill_column_menu)
	_cols_btn.get_popup().hide_on_checkable_item_selection = false
	_cols_btn.get_popup().id_pressed.connect(func(id: int) -> void:
		if id >= 0 and id < _columns.size():
			var prop: StringName = _columns[id].prop
			set_column_visible(prop, not is_column_visible(prop))
			_fill_column_menu())
	bar.add_child(_cols_btn)
	add_child(bar)
	var vscroll := ScrollContainer.new()
	vscroll.size_flags_vertical = SIZE_EXPAND_FILL
	vscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(vscroll)
	var body := HBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 2)
	vscroll.add_child(body)
	_frozen = _make_grid()
	body.add_child(_frozen)
	_hscroll = ScrollContainer.new()
	_hscroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_hscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_hscroll)
	_grid = _make_grid()
	_hscroll.add_child(_grid)
	_stripe = StyleBoxFlat.new()
	_stripe.bg_color = STRIPE
	_plain = StyleBoxFlat.new()
	_plain.bg_color = Color(0, 0, 0, 0)
	for sb in [_stripe, _plain]:
		sb.content_margin_left = 4
		sb.content_margin_right = 4
	_form = _CellForm.new()
	_form.table = self
	_form.visible = false
	_form.style = TwkFormStyle.new()
	_form.style.reset_buttons = false
	_form.edited.connect(func(o: Object, p: StringName) -> void: edited.emit(o, p))
	add_child(_form)


func _make_grid() -> GridContainer:
	var g := GridContainer.new()
	g.add_theme_constant_override(&"h_separation", 2)
	g.add_theme_constant_override(&"v_separation", 1)
	return g


# ------------------------------------------------------------------ public API

## The objects shown, one per row (non-objects are skipped with a warning).
func set_rows(rows: Array) -> void:
	_rows = []
	for r in rows:
		if r is Object and is_instance_valid(r):
			_rows.append(r)
		else:
			push_warning("Tweakbench: TwkTable.set_rows: %s is not an object" % [r])
	_apply_sort()
	rebuild()


## The objects, in the order set_rows got them.
func get_rows() -> Array:
	return _rows.duplicate()


## The objects in shown (sorted) order.
func shown_rows() -> Array:
	return _order.map(func(i: int) -> Object: return _rows[i])


## Columns: property names or {prop, label, width, read_only, param} (see the class doc).
func set_columns(columns: Array) -> void:
	_columns = []
	for c in columns:
		var d: Dictionary
		if c is StringName or c is String:
			d = {"prop": StringName(c)}
		elif c is Dictionary and c.has("prop"):
			d = (c as Dictionary).duplicate()
			d.prop = StringName(d.prop)
		else:
			push_warning("Tweakbench: TwkTable.set_columns: bad column %s" % [c])
			continue
		if _columns.any(func(x: Dictionary) -> bool: return x.prop == d.prop):
			push_warning("Tweakbench: TwkTable.set_columns: '%s' given twice" % d.prop)
			continue
		d.label = d.get("label", String(d.prop).capitalize())
		d.width = int(d.get("width", column_width))
		d.read_only = bool(d.get("read_only", false))
		d.param = d.get("param", Callable())
		_columns.append(d)
	_hidden = {}
	for prop in TwkLayoutState.get_value(state_key, "table_hidden", []):
		_hidden[StringName(prop)] = true
	if sort_prop != &"" and not has_column(sort_prop):
		sort_prop = &""
	_apply_sort()
	rebuild()


## Columns from the exported properties of `sample` (default: the first row), in
## declaration order; `opts` as TwkParam.auto_all (skip, only, groups, label_fn).
func auto_columns(opts := {}, sample: Object = null) -> void:
	if sample == null:
		sample = _rows[0] if not _rows.is_empty() else null
	if sample == null:
		push_warning("Tweakbench: TwkTable.auto_columns: no row to read the columns from")
		return
	var o := opts.duplicate()
	o.sections = false
	var cols: Array = []
	for p: TwkParam in TwkParam.auto_all(sample, o):
		if TwkParamForm.is_value_param(p):
			cols.append({"prop": p.prop, "label": p.label})
	set_columns(cols)


## Property names of every column, in order.
func columns() -> Array:
	return _columns.map(func(c: Dictionary) -> StringName: return c.prop)


func has_column(prop: StringName) -> bool:
	return _columns.any(func(c: Dictionary) -> bool: return c.prop == prop)


## Property names of the shown columns.
func visible_columns() -> Array:
	return columns().filter(func(p: StringName) -> bool: return not _hidden.has(p))


func is_column_visible(prop: StringName) -> bool:
	return has_column(prop) and not _hidden.has(prop)


## Shows / hides a column (remembered with state_key). The last shown column stays.
func set_column_visible(prop: StringName, on: bool) -> void:
	if not has_column(prop):
		push_warning("Tweakbench: TwkTable: no column '%s'" % prop)
		return
	if not on and visible_columns() == [prop]:
		return
	if on:
		_hidden.erase(prop)
	else:
		_hidden[prop] = true
	TwkLayoutState.set_value(state_key, "table_hidden", _hidden.keys().map(func(k: StringName) -> String: return String(k)))
	rebuild()


## Sorts the shown rows by a column (the data itself is not reordered).
## `prop` &"" goes back to the order of set_rows.
func sort_by(prop: StringName, ascending := true) -> void:
	if prop != &"" and not has_column(prop):
		push_warning("Tweakbench: TwkTable.sort_by: no column '%s'" % prop)
		return
	sort_prop = prop
	sort_ascending = ascending
	_apply_sort()
	rebuild()
	sorted.emit(prop, ascending)


## The cell control of a shown row (sorted order) and column, or null.
func cell(row: int, prop: StringName) -> Control:
	return _cells.get("%d:%s" % [row, prop])


## Re-reads every cell (call after the data changed elsewhere).
func refresh() -> void:
	_form.refresh()


## Orders two cell values: numbers by value, the rest as text (natural order);
## nulls last. Returns -1, 0 or 1.
static func compare_values(a: Variant, b: Variant) -> int:
	if a == null or b == null:
		return 0 if a == b else (1 if a == null else -1)
	var nums := [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]
	if typeof(a) in nums and typeof(b) in nums:
		return signi(int(sign(float(a) - float(b))))
	return signi(_sort_text(a).naturalnocasecmp_to(_sort_text(b)))


static func _sort_text(v: Variant) -> String:
	if v is Resource:
		var r := v as Resource
		return r.resource_name if r.resource_name != "" else r.resource_path.get_file()
	if v is Array:
		return "%06d" % (v as Array).size()
	return str(v)


# ------------------------------------------------------------------ building

## Rebuilds every cell (set_rows / set_columns / sort_by do it).
func rebuild() -> void:
	if _form == null:
		return
	TwkParamForm._ensure_builtins()
	for g in [_frozen, _grid]:
		for c in g.get_children():
			g.remove_child(c)
			c.queue_free()
	_form._refreshers.clear()
	_form._rows.clear()
	_cells.clear()
	var cols: Array = _columns.filter(func(c: Dictionary) -> bool: return not _hidden.has(c.prop))
	var frozen: Array = cols.slice(0, 1) if freeze_first_column and cols.size() > 1 else []
	var rest: Array = cols.slice(frozen.size())
	_frozen.visible = not frozen.is_empty()
	_frozen.columns = maxi(frozen.size(), 1)
	_grid.columns = maxi(rest.size(), 1)
	for c in frozen:
		_frozen.add_child(_header(c))
	for c in rest:
		_grid.add_child(_header(c))
	for shown in _order.size():
		var r: Object = _rows[_order[shown]]
		for c in frozen:
			_frozen.add_child(_cell(shown, c, r))
		for c in rest:
			_grid.add_child(_cell(shown, c, r))
	_count.text = "%d row%s, %d / %d columns" % [_rows.size(), "" if _rows.size() == 1 else "s", cols.size(), _columns.size()]
	_form.refresh()


func _header(c: Dictionary) -> Control:
	var b := Button.new()
	var arrow := ""
	if c.prop == sort_prop:
		arrow = " ▲" if sort_ascending else " ▼"
	b.text = c.label + arrow
	b.tooltip_text = "Sort by %s (click again: reverse)" % c.label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(c.width, row_height)
	var sb := StyleBoxFlat.new()
	sb.bg_color = HEADER
	sb.content_margin_left = 4
	b.add_theme_stylebox_override(&"normal", sb)
	b.pressed.connect(func() -> void:
		sort_by(c.prop, not sort_ascending if sort_prop == c.prop else true))
	return b


func _cell(shown: int, c: Dictionary, r: Object) -> Control:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(c.width, row_height)
	cell.clip_contents = true
	cell.add_theme_stylebox_override(&"panel", _stripe if shown % 2 else _plain)
	_cells["%d:%s" % [shown, c.prop]] = cell
	if not _has_prop(r, c.prop):
		return cell
	var p: TwkParam = null
	if (c.param as Callable).is_valid():
		p = c.param.call(r)
	elif not c.read_only:
		p = TwkParam.auto(r, c.prop, c.label)
	if p and TwkParamForm.is_value_param(p) and p.kind != &"list" and TwkParamForm._builders.has(p.kind):
		_form.add_params(cell, [p])
		for cb in cell.find_children("*", "CheckBox", true, false):
			(cb as CheckBox).text = ""
		return cell
	var l := Label.new()  # read-only: the value as text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_child(l)
	var prop: StringName = c.prop
	_form.on_refresh(func() -> void:
		if is_instance_valid(l):
			var v: Variant = r.get(prop)
			l.text = "%d items" % v.size() if v is Array else TwkParamForm.fmt_value(v)
			l.tooltip_text = l.text)
	return cell


static func _has_prop(obj: Object, prop: StringName) -> bool:
	for info in obj.get_property_list():
		if info.name == String(prop):
			return true
	return false


func _apply_sort() -> void:
	_order = range(_rows.size())
	if sort_prop == &"":
		return
	var vals := _rows.map(func(r: Object) -> Variant: return r.get(sort_prop) if _has_prop(r, sort_prop) else null)
	var asc := sort_ascending
	_order.sort_custom(func(a: int, b: int) -> bool:
		var va: Variant = vals[a]
		var vb: Variant = vals[b]
		if va == null or vb == null:  # missing values last, whatever the direction
			return vb == null and (va != null or a < b)
		var cmp := compare_values(va, vb)
		if cmp == 0:
			return a < b
		return cmp < 0 if asc else cmp > 0)


func _fill_column_menu() -> void:
	var pm := _cols_btn.get_popup()
	pm.clear()
	for i in _columns.size():
		var c: Dictionary = _columns[i]
		pm.add_check_item(c.label, i)
		pm.set_item_checked(pm.get_item_index(i), not _hidden.has(c.prop))
