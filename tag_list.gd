@tool
class_name TweakTagList
extends PanelContainer
## A dark field (like a text box) listing items as plain inline tags, that wraps.
## A tag gets a light frame and its ✕ (to remove it) only while hovered; the ✕
## keeps its room when hidden, so nothing moves and the items stay evenly spaced.
##
##   var tags := TweakTagList.new()
##   tags.set_tags([
##       {"text": "E", "icon": tex, "tip": "Key", "on_remove": func() -> void: …},
##       {"text": "Mouse Left", "prefix": "M", "warn": true},   # warn = soft red text
##   ])
##   tags.empty_text = "none – use + Press"
## Optional per tag: icon (Texture2D) or prefix (short text) before the name, and
## icon_color (tint of the icon / prefix). Tags without on_remove have no ✕.

const TEXT := Color(0.88, 0.88, 0.9)
const WARN := Color(1.0, 0.6, 0.55)

## Shown (greyed) when there is no tag.
var empty_text := "none"

var _flow: HFlowContainer


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.28)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	add_theme_stylebox_override(&"panel", sb)
	_flow = HFlowContainer.new()
	_flow.add_theme_constant_override(&"h_separation", 2)
	_flow.add_theme_constant_override(&"v_separation", 2)
	_flow.mouse_filter = MOUSE_FILTER_PASS
	_flow.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(_flow)


func set_tags(tags: Array) -> void:
	for c in _flow.get_children():
		_flow.remove_child(c)
		c.queue_free()
	if tags.is_empty():
		var l := Label.new()
		l.text = empty_text
		l.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.3))
		_flow.add_child(l)
		return
	for t in tags:
		_flow.add_child(make_tag(t))


## One tag (also usable on its own).
static func make_tag(t: Dictionary) -> Control:
	var warn: bool = t.get("warn", false)
	var tint: Color = t.get("icon_color", Color(1, 1, 1, 0.7))
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.tooltip_text = t.get("tip", "")
	var idle := StyleBoxFlat.new()
	idle.bg_color = Color(0, 0, 0, 0)
	idle.border_color = Color(0, 0, 0, 0)
	idle.set_border_width_all(1)
	idle.set_corner_radius_all(4)
	idle.content_margin_left = 4
	idle.content_margin_right = 1
	idle.content_margin_top = 1
	idle.content_margin_bottom = 1
	var hover := idle.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1, 1, 1, 0.07)
	hover.border_color = Color(1, 1, 1, 0.22)
	chip.add_theme_stylebox_override(&"panel", idle)
	var h := HBoxContainer.new()
	h.add_theme_constant_override(&"separation", 4)
	chip.add_child(h)
	var icon: Texture2D = t.get("icon")
	if icon:
		var ir := TextureRect.new()
		ir.texture = icon
		ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ir.custom_minimum_size = Vector2(14, 14)
		ir.modulate = tint
		ir.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(ir)
	elif t.get("prefix", "") != "":
		var pl := Label.new()
		pl.text = t.prefix
		pl.add_theme_font_size_override(&"font_size", 11)
		pl.add_theme_color_override(&"font_color", tint)
		pl.mouse_filter = Control.MOUSE_FILTER_PASS
		_bare(pl)
		h.add_child(pl)
	var l := Label.new()
	l.text = t.get("text", "")
	l.add_theme_color_override(&"font_color", WARN if warn else TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	_bare(l)
	h.add_child(l)
	# ✕: plain text (a Button carries theme padding), clickable, only seen on hover.
	var x: Label = null
	var rm: Callable = t.get("on_remove", Callable())
	if rm.is_valid():
		x = Label.new()
		x.text = "✕"
		x.tooltip_text = "Remove " + l.text
		x.mouse_filter = Control.MOUSE_FILTER_STOP
		x.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		x.add_theme_font_size_override(&"font_size", 10)
		x.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.6))
		x.modulate.a = 0.0  # hidden but keeps its (small) room: hovering moves nothing
		x.gui_input.connect(func(e: InputEvent) -> void:
			var mb := e as InputEventMouseButton
			if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and Rect2(Vector2.ZERO, x.size).has_point(mb.position):
				rm.call()
			if mb and mb.button_index == MOUSE_BUTTON_LEFT:
				x.accept_event())
		x.mouse_entered.connect(func() -> void: x.add_theme_color_override(&"font_color", WARN))
		x.mouse_exited.connect(func() -> void: x.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.6)))
		_bare(x)
		h.add_child(x)
	# Hover = the mouse is over the chip's rect, ✕ included (moving onto the ✕
	# must not count as leaving the chip).
	var show := func(on: bool) -> void:
		chip.add_theme_stylebox_override(&"panel", hover if on else idle)
		if x:
			x.modulate.a = 1.0 if on else 0.0
	var leave := func() -> void:
		if not chip.get_global_rect().has_point(chip.get_global_mouse_position()):
			show.call(false)
	chip.mouse_entered.connect(show.bind(true))
	chip.mouse_exited.connect(leave)
	if x:
		x.mouse_entered.connect(show.bind(true))
		x.mouse_exited.connect(leave)
	return chip


## No theme padding around a label (the editor theme pads every Label).
static func _bare(l: Label) -> void:
	l.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
