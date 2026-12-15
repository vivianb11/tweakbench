@tool
class_name TwkTrackView
extends TwkGraph
## Rows of steps (progression branches, skill rows, pipelines…): round or square
## badges with an icon and a label, linked in order, an optional "+" at the end.
##
##   var tv := TwkTrackView.new()
##   tv.set_rows([{"id": &"speed", "title": "Speed", "color": Color.ORANGE, "items": [
##       {"id": &"s1", "title": "Tier 1", "icon": tex, "state": &"normal", "tip": "+10 %"},
##       {"id": &"s2", "title": "Tier 2", "state": &"locked"}]}])
##   tv.set_state_style(&"done", {"color": Color.GREEN})           # your own states
##   tv.item_selected.connect(func(row, item) -> void: show_item(row, item))
##   tv.add_requested.connect(func(row, index) -> void: add_tier(row, index))
##   tv.item_moved.connect(func(row, from, to, to_row) -> void: move_tier(...))
##
## States are free StringNames styled by set_state_style(state, {color, border,
## alpha, icon_overlay (Texture2D or short text)}); defaults: normal, selected,
## locked, warning, empty. The selection is drawn with the "selected" style on top.
## Mouse: click selects, double-click activates, drag an item to reorder (in its row
## or to another: can_move_fn decides), right-click asks for a context menu; wheel
## zooms, drag on empty space pans. Keys: arrows move the selection, Enter activates.

signal item_selected(row_id: StringName, item_id: StringName)
signal item_activated(row_id: StringName, item_id: StringName)
signal add_requested(row_id: StringName, index: int)
signal item_moved(row_id: StringName, from: int, to: int, to_row_id: StringName)
signal context_requested(row_id: StringName, item_id: StringName, screen_pos: Vector2)

enum Layout { HORIZONTAL, VERTICAL }

## Drag payload key.
const DRAG := &"twk_track"

var layout := Layout.HORIZONTAL:
	set(v):
		layout = v
		queue_redraw()
## &"round" or &"square" badges.
var shape: StringName = &"round"
## A "+" slot at the end of each row.
var show_add := true
## Badge diameter and the distance between steps (unzoomed pixels).
var badge_size := 44.0
var spacing := 92.0
var row_spacing := 96.0
## Room for the row titles.
var title_width := 120.0
## Callable(row_id, item_id, to_row_id, to_index) -> bool. Default: same row only.
var can_move_fn := Callable()
## Tool id for TwkLayoutState: the selected step is remembered and restored by set_rows().
var state_key := ""

var selected_row: StringName = &""
var selected_item: StringName = &""

var _rows: Array = []
var _styles := {
	&"normal": {"alpha": 1.0},
	&"selected": {"border": Color.WHITE, "border_width": 3.0},
	&"locked": {"alpha": 0.4, "border": Color(1, 1, 1, 0.15)},
	&"warning": {"border": Color(1.0, 0.7, 0.25), "icon_overlay": "!"},
	&"empty": {"alpha": 0.3, "fill": false},
	&"error": {"border": Color(1.0, 0.42, 0.38), "icon_overlay": "!!"},
}
## "row_id/item_id" -> validation issues
var _validation := {}
var _drop_marker := {}  # {row, index} while a drag hovers


func _init() -> void:
	super()
	navigable = true
	focus_mode = FOCUS_ALL
	set_tip("Click: select · double-click: open · drag a step: move it")


# ------------------------------------------------------------------ data

## rows: [{id, title, color, items: [{id, title, icon, state, tip}]}]
func set_rows(rows: Array) -> void:
	_rows = rows.duplicate(true)
	if find_item(selected_row, selected_item).is_empty():
		selected_row = &""
		selected_item = &""
		var saved := str(TwkLayoutState.get_value(state_key, "selected", "")).split("/")
		if saved.size() == 2 and not find_item(StringName(saved[0]), StringName(saved[1])).is_empty():
			selected_row = StringName(saved[0])
			selected_item = StringName(saved[1])
	queue_redraw()


func get_rows() -> Array:
	return _rows.duplicate(true)


## Style of a state: {color, border, border_width, alpha, icon_overlay, fill}.
func set_state_style(state: StringName, style: Dictionary) -> void:
	_styles[state] = style
	queue_redraw()


## Validation issues of a step ([{level, msg}], see TwkValidation): it takes the
## &"warning" or &"error" look on top of its state, and the messages in its tooltip.
func set_validation(row_id: StringName, item_id: StringName, issues: Array) -> void:
	var k := "%s/%s" % [row_id, item_id]
	if issues.is_empty():
		_validation.erase(k)
	else:
		_validation[k] = issues
	queue_redraw()


func validation_of(row_id: StringName, item_id: StringName) -> Array:
	return _validation.get("%s/%s" % [row_id, item_id], [])


## {row: index, item: index} of an item, or {} if absent.
func find_item(row_id: StringName, item_id: StringName) -> Dictionary:
	for r in _rows.size():
		if _rows[r].get("id") == row_id:
			var items: Array = _rows[r].get("items", [])
			for i in items.size():
				if items[i].get("id") == item_id:
					return {"row": r, "item": i}
	return {}


## Selects an item (emits item_selected unless silent).
func select(row_id: StringName, item_id: StringName, silent := false) -> void:
	selected_row = row_id
	selected_item = item_id
	TwkLayoutState.set_value(state_key, "selected", "%s/%s" % [row_id, item_id])
	queue_redraw()
	if not silent:
		item_selected.emit(row_id, item_id)


## Moves an item (as a drop does); false when can_move_fn refuses.
func move_item(row_id: StringName, from: int, to: int, to_row_id: StringName) -> bool:
	var fr := _row_index(row_id)
	var tr := _row_index(to_row_id)
	if fr < 0 or tr < 0 or from < 0 or from >= _rows[fr].items.size():
		return false
	var item: Dictionary = _rows[fr].items[from]
	if not _may_move(row_id, item.get("id"), to_row_id, to):
		return false
	_rows[fr].items.remove_at(from)
	if fr == tr and to > from:
		to -= 1
	to = clampi(to, 0, _rows[tr].items.size())
	_rows[tr].items.insert(to, item)
	queue_redraw()
	item_moved.emit(row_id, from, to, to_row_id)
	return true


# ------------------------------------------------------------------ layout (unzoomed space)

## Centre of an item (index == items.size() is the "+" slot).
func item_center(r: int, i: int) -> Vector2:
	var along := title_width + badge_size * 0.5 + 16.0 + i * spacing
	var across := 34.0 + r * row_spacing
	return Vector2(along, across) if layout == Layout.HORIZONTAL else Vector2(across + 40.0, along - title_width + 60.0)


## {row, item} under a local point (item == -1 for the "+" slot), or {}.
func hit(at: Vector2) -> Dictionary:
	var rad := badge_size * 0.5 * zoom
	for r in _rows.size():
		var n: int = _rows[r].get("items", []).size()
		for i in range(n + (1 if show_add else 0)):
			if nav(item_center(r, i)).distance_to(at) <= rad + 4.0:
				return {"row": r, "item": i if i < n else -1}
	return {}


func _content_rect() -> Rect2:
	var rect := Rect2(Vector2.ZERO, Vector2(title_width, 0))
	for r in _rows.size():
		var n: int = _rows[r].get("items", []).size() + (1 if show_add else 0)
		rect = rect.expand(item_center(r, maxi(n - 1, 0)) + Vector2.ONE * (badge_size + 30.0))
	return rect


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	keep_in_view(_content_rect())
	var f := font()
	var rad := badge_size * 0.5 * zoom
	for r in _rows.size():
		var row: Dictionary = _rows[r]
		var col: Color = row.get("color", Color(0.55, 0.62, 0.8))
		var items: Array = row.get("items", [])
		var title_at := nav(item_center(r, 0)) - (Vector2(title_width * zoom, -4) if layout == Layout.HORIZONTAL else Vector2(rad, rad + 14))
		draw_string(f, title_at, str(row.get("title", row.get("id", ""))), HORIZONTAL_ALIGNMENT_LEFT, title_width * zoom - 8, int(13 * zoom), col)
		var n := items.size() + (1 if show_add else 0)
		for i in range(n - 1):
			var a := nav(item_center(r, i))
			var b := nav(item_center(r, i + 1))
			var d := (b - a).normalized()
			draw_line(a + d * rad, b - d * rad, Color(col, 0.6 if i < items.size() - 1 else 0.25), 2.0 * zoom, true)
		for i in items.size():
			_draw_item(r, i, items[i], col, rad, f)
		if show_add:
			var c := nav(item_center(r, items.size()))
			_draw_badge(c, rad * 0.7, Color(col, 0.12), Color(col, 0.5), 1.0, false)
			draw_string(f, c + Vector2(-6, 6) * zoom, "+", HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * zoom), Color(col, 0.8))
	if not _drop_marker.is_empty():
		var p := nav(item_center(_drop_marker.row, _drop_marker.index)) - (Vector2(spacing * 0.5, 0) if layout == Layout.HORIZONTAL else Vector2(0, spacing * 0.5)) * zoom
		var off := Vector2(0, rad) if layout == Layout.HORIZONTAL else Vector2(rad, 0)
		draw_line(p - off, p + off, TwkFormStyle.ACCENT, 3.0, true)


func _draw_item(r: int, i: int, item: Dictionary, row_col: Color, rad: float, f: Font) -> void:
	var st := style_of(item.get("state", &"normal"))
	var sel: bool = _rows[r].get("id") == selected_row and item.get("id") == selected_item and selected_item != &""
	var level := TwkValidation.worst(validation_of(_rows[r].get("id", &""), item.get("id", &"")))
	if level != &"":
		st.merge(_styles.get(level, {}), true)
	if sel:
		st.merge(_styles[&"selected"], true)
	var c := nav(item_center(r, i))
	var alpha: float = st.get("alpha", 1.0)
	var fill: Color = st.get("color", row_col)
	var border: Color = st.get("border", Color(1, 1, 1, 0.25))
	_draw_badge(c, rad, Color(fill, fill.a * 0.85 * alpha), Color(border, border.a * maxf(alpha, 0.5)),
			float(st.get("border_width", 1.5)) * zoom, st.get("fill", true))
	var icon: Texture2D = item.get("icon")
	if icon:
		var s := rad * 1.2
		draw_texture_rect(icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, alpha))
	var ov: Variant = st.get("icon_overlay")
	if ov is Texture2D:
		draw_texture_rect(ov, Rect2(c + Vector2(rad * 0.3, -rad), Vector2(rad, rad) * 0.7), false)
	elif ov is String and ov != "":
		draw_string(f, c + Vector2(rad * 0.45, -rad * 0.4), ov, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * zoom), border)
	var label := str(item.get("title", item.get("id", "")))
	var w := spacing * zoom - 4.0
	draw_string(f, c + Vector2(-w * 0.5, rad + 14.0 * zoom), label, HORIZONTAL_ALIGNMENT_CENTER, w, int(11 * zoom), Color(C_TEXT, maxf(alpha, 0.5)))


func _draw_badge(c: Vector2, rad: float, fill: Color, border: Color, bw: float, filled: bool) -> void:
	if shape == &"square":
		var r := Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0)
		if filled:
			draw_rect(r, fill)
		draw_rect(r, border, false, bw)
	else:
		if filled:
			draw_circle(c, rad, fill, true, -1.0, true)
		draw_arc(c, rad, 0.0, TAU, 48, border, bw, true)


## The style of a state, defaults filled in.
func style_of(state: StringName) -> Dictionary:
	var st: Dictionary = (_styles.get(&"normal", {}) as Dictionary).duplicate()
	st.merge(_styles.get(state, {}), true)
	return st


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var h := hit(mb.position)
		if not h.is_empty():
			grab_focus()
			var row_id: StringName = _rows[h.row].get("id")
			if h.item < 0:
				if mb.button_index == MOUSE_BUTTON_LEFT:
					add_requested.emit(row_id, _rows[h.row].items.size())
			else:
				var item_id: StringName = _rows[h.row].items[h.item].get("id")
				if mb.button_index == MOUSE_BUTTON_RIGHT:
					select(row_id, item_id)
					context_requested.emit(row_id, item_id, get_screen_position() + mb.position)
				elif mb.double_click:
					item_activated.emit(row_id, item_id)
				else:
					select(row_id, item_id)
			accept_event()
			return
	var k := event as InputEventKey
	if k and k.pressed and _key(k):
		accept_event()
		return
	super(event)


func _key(k: InputEventKey) -> bool:
	var at := find_item(selected_row, selected_item)
	if at.is_empty():
		if k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN] and not _rows.is_empty() and not _rows[0].get("items", []).is_empty():
			select(_rows[0].id, _rows[0].items[0].id)
			return true
		return false
	var along := 0
	var across := 0
	match k.keycode:
		KEY_LEFT: along = -1 if layout == Layout.HORIZONTAL else 0; across = 0 if layout == Layout.HORIZONTAL else -1
		KEY_RIGHT: along = 1 if layout == Layout.HORIZONTAL else 0; across = 0 if layout == Layout.HORIZONTAL else 1
		KEY_UP: across = -1 if layout == Layout.HORIZONTAL else 0; along = 0 if layout == Layout.HORIZONTAL else -1
		KEY_DOWN: across = 1 if layout == Layout.HORIZONTAL else 0; along = 0 if layout == Layout.HORIZONTAL else 1
		KEY_ENTER, KEY_KP_ENTER:
			item_activated.emit(selected_row, selected_item)
			return true
		_:
			return false
	var r: int = clampi(at.row + across, 0, _rows.size() - 1)
	var items: Array = _rows[r].get("items", [])
	if items.is_empty():
		return true
	var i: int = clampi(at.item + along, 0, items.size() - 1)
	select(_rows[r].id, items[i].id)
	return true


func _get_tooltip(at: Vector2) -> String:
	var h := hit(at)
	if h.is_empty():
		return tooltip_text
	if h.item < 0:
		return "Add a step"
	var item: Dictionary = _rows[h.row].items[h.item]
	var tip := str(item.get("tip", item.get("title", "")))
	var issues := validation_of(_rows[h.row].get("id", &""), item.get("id", &""))
	return tip if issues.is_empty() else tip + "\n" + TwkValidation.messages(issues)


func _get_drag_data(at: Vector2) -> Variant:
	var h := hit(at)
	if h.is_empty() or h.item < 0:
		return null
	var item: Dictionary = _rows[h.row].items[h.item]
	if get_viewport().gui_is_dragging():
		var pv := Label.new()
		pv.text = "  ⠿ %s  " % item.get("title", "")
		set_drag_preview(pv)
	return {DRAG: get_instance_id(), "row": _rows[h.row].id, "index": h.item}


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	_drop_marker = {}
	if not (data is Dictionary and data.get(DRAG) == get_instance_id()):
		queue_redraw()
		return false
	var spot := _drop_spot(at)
	var from_row: StringName = data.row
	var item_id: StringName = _rows[_row_index(from_row)].items[data.index].get("id")
	var ok := not spot.is_empty() and _may_move(from_row, item_id, _rows[spot.row].id, spot.index)
	if ok:
		_drop_marker = spot
	queue_redraw()
	return ok


func _drop_data(at: Vector2, data: Variant) -> void:
	var spot := _drop_spot(at)
	_drop_marker = {}
	if not spot.is_empty():
		move_item(data.row, data.index, spot.index, _rows[spot.row].id)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _drop_marker.is_empty():
		_drop_marker = {}
		queue_redraw()


## {row, index} where a drop at `at` would insert, or {}.
func _drop_spot(at: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for r in _rows.size():
		var n: int = _rows[r].get("items", []).size()
		for i in range(n + 1):
			var p := nav(item_center(r, i)) - (Vector2(spacing * 0.5, 0) if layout == Layout.HORIZONTAL else Vector2(0, spacing * 0.5)) * zoom
			var d := p.distance_to(at)
			if d < best_d:
				best_d = d
				best = {"row": r, "index": i}
	return best if best_d < spacing * zoom else {}


func _may_move(row_id: StringName, item_id: StringName, to_row_id: StringName, to: int) -> bool:
	if can_move_fn.is_valid():
		return can_move_fn.call(row_id, item_id, to_row_id, to)
	return row_id == to_row_id


func _row_index(row_id: StringName) -> int:
	for r in _rows.size():
		if _rows[r].get("id") == row_id:
			return r
	return -1
