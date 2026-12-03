@tool
class_name KitTagList
extends HFlowContainer
## A row of tags (chips) that wraps, each with a ✕ that shows on hover to remove it.
##
##   var tags := KitTagList.new()
##   tags.set_tags([
##       {"text": "E", "color": Color.WHITE, "tip": "Key", "on_remove": func() -> void: …},
##       {"text": "Mouse Left", "color": Color(0.5, 0.7, 1), "warn": true},   # red frame
##       {"text": "A", "icon": some_texture, "prefix": "P"},   # icon (or prefix text) before the text
##   ])
##   tags.empty_text = "none – use + Press"
## Tags without on_remove have no ✕. set_tags() again to refresh.

## Shown (greyed) when there is no tag.
var empty_text := "none"


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override(&"h_separation", 4)
	add_theme_constant_override(&"v_separation", 4)


func set_tags(tags: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if tags.is_empty():
		var l := Label.new()
		l.text = empty_text
		l.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.35))
		l.add_theme_font_size_override(&"font_size", 13)
		add_child(l)
		return
	for t in tags:
		add_child(make_tag(t))


## One chip (also usable on its own).
static func make_tag(t: Dictionary) -> Control:
	var col: Color = t.get("color", Color(0.85, 0.85, 0.9))
	var warn: bool = t.get("warn", false)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.tooltip_text = t.get("tip", "")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col, 0.16)
	sb.border_color = Color(1, 0.4, 0.35) if warn else Color(col, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 6
	sb.content_margin_right = 0
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	chip.add_theme_stylebox_override(&"panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override(&"separation", 0)
	chip.add_child(h)
	var icon: Texture2D = t.get("icon")
	if icon:
		var ir := TextureRect.new()
		ir.texture = icon
		ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ir.custom_minimum_size = Vector2(16, 16)
		ir.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(ir)
		h.add_theme_constant_override(&"separation", 4)
	elif t.get("prefix", "") != "":
		var pl := Label.new()
		pl.text = t.prefix
		pl.add_theme_font_size_override(&"font_size", 11)
		pl.add_theme_color_override(&"font_color", Color(col, 0.8))
		pl.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(pl)
		h.add_theme_constant_override(&"separation", 4)
	var l := Label.new()
	l.text = t.get("text", "")
	l.add_theme_font_size_override(&"font_size", 13)
	l.add_theme_color_override(&"font_color", Color(1, 0.55, 0.5) if warn else col.lerp(Color.WHITE, 0.35))
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(l)
	var rm: Callable = t.get("on_remove", Callable())
	if rm.is_valid():
		var x := Button.new()
		x.text = "✕"
		x.flat = true
		x.add_theme_constant_override(&"h_separation", 0)
		for st in [&"normal", &"hover", &"pressed", &"focus"]:
			var e := StyleBoxEmpty.new()
			e.content_margin_left = 3
			e.content_margin_right = 5
			x.add_theme_stylebox_override(st, e)
		x.focus_mode = Control.FOCUS_NONE
		x.tooltip_text = "Remove " + l.text
		x.add_theme_font_size_override(&"font_size", 11)
		x.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.7))
		x.add_theme_color_override(&"font_hover_color", Color(1, 0.45, 0.4))
		x.custom_minimum_size = Vector2(14, 0)
		x.modulate.a = 0.0  # keeps its room: no jump when it shows
		x.pressed.connect(rm)
		h.add_child(x)
		chip.mouse_entered.connect(func() -> void:
			x.modulate.a = 1.0
			sb.bg_color = Color(col, 0.26))
		chip.mouse_exited.connect(func() -> void:
			x.modulate.a = 0.0
			sb.bg_color = Color(col, 0.16))
	else:
		sb.content_margin_right = 8
	return chip
