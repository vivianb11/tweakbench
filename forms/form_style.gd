@tool
class_name TwkFormStyle
extends RefCounted
## Look of an TwkParamForm: how sections, notes and rows are drawn. Swap the style
## to re-skin a whole form without touching its schema:
##   form.style = TwkFormStyle.cards()       # framed cards
##   form.style = TwkFormStyle.new()         # flat look
## Subclass and override build_section() / style_note() for a new look.

const ACCENT := Color(1.0, 0.62, 0.42)
const HINT := Color(0.62, 0.64, 0.7)

var label_width := 150.0
## Space between rows (-1 = theme default).
var separation := -1
## Notes in grey instead of the default text colour.
var grey_notes := false
## Rows get a "reset to default" arrow (TwkParam.no_reset() opts a row out).
var reset_buttons := false


static func cards() -> TwkFormStyle:
	var s := TwkCardStyle.new()
	s.separation = 6
	s.grey_notes = true
	s.reset_buttons = true
	return s


## Draws a section header into `slot`. Returns the container the following
## parameters go into (a card), or null to keep adding them after the header.
func build_section(_form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> Container:
	slot.add_child(HSeparator.new())
	var head := HBoxContainer.new()
	if p.data.get("foldable", false):
		head.add_child(_form.fold_button(p))
	var l := Label.new()
	l.text = p.label
	l.add_theme_font_size_override(&"font_size", 16)
	l.add_theme_color_override(&"font_color", ACCENT)
	head.add_child(l)
	slot.add_child(head)
	if p.subtitle != "":
		var st := Label.new()
		st.text = p.subtitle
		st.add_theme_font_size_override(&"font_size", 12)
		st.add_theme_color_override(&"font_color", HINT)
		slot.add_child(st)
	return null


## Page title (large, accent) + a short description, above a form.
func page_header(title: String, info := "") -> VBoxContainer:
	var box := VBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override(&"font_size", 18)
	l.add_theme_color_override(&"font_color", ACCENT)
	box.add_child(l)
	if info != "":
		var i := Label.new()
		i.text = info
		i.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		style_note(i)
		box.add_child(i)
	return box


func style_note(l: Label) -> void:
	if grey_notes:
		l.add_theme_color_override(&"font_color", HINT)
