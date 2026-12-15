@tool
class_name TwkCardStyle
extends TwkFormStyle
## Each section is a framed card (accent bar on the left, upper-case title and a
## short subtitle); the section's parameters go inside it. The kit's card look.

var card_color := Color(1, 1, 1, 0.035)
var bar_color := Color(1.0, 0.62, 0.42, 0.75)
var title_color := Color(1.0, 0.75, 0.55)
var subtitle_color := Color(0.55, 0.57, 0.62)


func build_section(_form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> Container:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = card_color
	sb.border_color = bar_color
	sb.border_width_left = 3
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override(&"panel", sb)
	slot.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 4)
	card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	if p.data.get("foldable", false):
		head.add_child(_form.fold_button(p))
	var l := Label.new()
	l.text = p.label.to_upper()
	l.add_theme_font_size_override(&"font_size", 13)
	l.add_theme_color_override(&"font_color", title_color)
	head.add_child(l)
	if p.subtitle != "":
		var st := Label.new()
		st.text = p.subtitle
		st.add_theme_font_size_override(&"font_size", 12)
		st.add_theme_color_override(&"font_color", subtitle_color)
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st.clip_text = true
		head.add_child(st)
	v.add_child(head)
	var sep := HSeparator.new()
	sep.add_theme_constant_override(&"separation", 6)
	sep.modulate.a = 0.5
	v.add_child(sep)
	return v
