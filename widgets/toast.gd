@tool
class_name TwkToast
extends RefCounted
## A short message at the bottom of a control that fades out ("Saved", warnings).
##
##   TwkToast.show(self, "Saved")
##   TwkToast.show(self, "3 fields out of range", &"warning", 4.0)
##
## Levels: &"info", &"success", &"warning", &"error". Several toasts stack upwards.
## The toast is a PanelContainer with the meta META = its level.

## level -> accent colour.
const COLORS := {
	&"info": Color(0.55, 0.7, 1.0),
	&"success": Color(0.45, 0.85, 0.5),
	&"warning": Color(1.0, 0.75, 0.3),
	&"error": Color(1.0, 0.45, 0.4),
}

## Meta on the toast panel: its level.
const META := &"twk_toast"


## Shows `text` over `parent` for `seconds`, then fades it out. Returns the toast.
static func show(parent: Control, text: String, lvl: StringName = &"info", seconds := 2.0) -> PanelContainer:
	if parent == null or not parent.is_inside_tree():
		push_warning("Tweakbench: TwkToast.show needs a parent inside the tree (%s)" % text)
		return null
	var t := PanelContainer.new()
	t.set_meta(META, lvl)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col: Color = COLORS.get(lvl, COLORS[&"info"])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.09, 0.12, 0.92)
	sb.border_color = col
	sb.border_width_left = 3
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	t.add_theme_stylebox_override(&"panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_color_override(&"font_color", Color.WHITE)
	t.add_child(l)
	var stacked := 0
	for c in parent.get_children():
		if c.has_meta(META) and not c.is_queued_for_deletion():
			stacked += 1
	parent.add_child(t)
	t.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16 + stacked * 40)
	t.grow_horizontal = Control.GROW_DIRECTION_BOTH
	t.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var tw := t.create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(t, ^"modulate:a", 0.0, 0.4)
	tw.tween_callback(t.queue_free)
	return t
