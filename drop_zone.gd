@tool
class_name TweakDropZone
extends PanelContainer
## Drag and drop between items of a screen, in two pieces:
##   - a ⠿ grip that starts the drag:  TweakDropZone.handle(&"cycle", cycle, "Tide", color)
##   - a "Drop here" strip, hidden until a matching drag starts, then shown where
##     the item may go, lit under the mouse:
##       var z := TweakDropZone.new()
##       z.type = &"cycle"
##       z.accepts = func(c: Cycle) -> bool: return c != my_cycle
##       z.describe = func(c: Cycle) -> String: return "put %s inside %s" % [c.display_name, my_cycle.display_name]
##       z.on_drop = func(c: Cycle) -> void: move(c, my_cycle)
##       z.color = col
## The payload is {"tweak_drag": type, "item": item}: zones only react to their type.

## What this zone takes (matches the grip's type).
var type: StringName
## The item a drop goes into (informative, for the caller / tests).
var target: Variant
## Callable(item) -> bool: may the item be dropped here? (default: yes)
var accepts: Callable
## Callable(item) -> String: what dropping does, shown as "Drop here: <text>".
var describe: Callable
## Callable(item): do it.
var on_drop: Callable
var color := Color.WHITE:
	set(v):
		color = v
		_style()

var _label: Label
var _hot := false


func _init() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_STOP
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override(&"font_size", 12)
	add_child(_label)
	_style()


## Drag payload of `item`.
static func payload(drag_type: StringName, item: Variant) -> Dictionary:
	return {"tweak_drag": drag_type, "item": item}


## ⠿ grip starting a drag of `item` (preview: a pill with `text` in `col`).
static func handle(drag_type: StringName, item: Variant, text: String, col := Color(0.6, 0.7, 1.0), tip := "") -> Control:
	var grip := Label.new()
	grip.text = "⠿"
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.55))
	grip.tooltip_text = tip if tip != "" else "Drag to move " + text
	grip.set_drag_forwarding(func(_at: Vector2) -> Variant:
		var pv := Label.new()
		pv.text = "  ⠿ %s  " % text
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col, 0.85)
		sb.set_corner_radius_all(6)
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		pv.add_theme_stylebox_override(&"normal", sb)
		pv.add_theme_color_override(&"font_color", Color.BLACK)
		grip.set_drag_preview(pv)
		return payload(drag_type, item), Callable(), Callable())
	return grip


## The dragged item when `data` is one of ours, else null.
func item_of(data: Variant) -> Variant:
	if data is Dictionary and data.get("tweak_drag", &"") == type:
		return data.get("item")
	return null


## True when `item` may be dropped here.
func takes(item: Variant) -> bool:
	if item == null:
		return false
	return accepts.call(item) if accepts.is_valid() else true


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_DRAG_BEGIN:
			var it: Variant = item_of(get_viewport().gui_get_drag_data())
			visible = takes(it)
			if visible:
				_label.text = "Drop here: " + (describe.call(it) if describe.is_valid() else "move it here")
		NOTIFICATION_DRAG_END:
			visible = false
			_set_hot(false)
		NOTIFICATION_MOUSE_EXIT:
			_set_hot(false)


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	var ok := takes(item_of(data))
	_set_hot(ok)
	return ok


func _drop_data(_at: Vector2, data: Variant) -> void:
	var it: Variant = item_of(data)
	_set_hot(false)
	if takes(it) and on_drop.is_valid():
		on_drop.call(it)


func _set_hot(on: bool) -> void:
	if on == _hot:
		return
	_hot = on
	_style()


func _style() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color, 0.35 if _hot else 0.08)
	sb.border_color = Color(color, 1.0 if _hot else 0.6)
	sb.set_border_width_all(2 if _hot else 1)
	sb.set_corner_radius_all(6)
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	add_theme_stylebox_override(&"panel", sb)
	if _label:
		_label.add_theme_color_override(&"font_color", Color.WHITE if _hot else Color(color, 0.9))
