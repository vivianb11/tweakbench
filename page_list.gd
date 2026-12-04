@tool
class_name TweakPageList
extends VBoxContainer
## Sidebar list of pages grouped under accent headings (the card look).
##   var list := TweakPageList.new()
##   list.add_group("Bodies")
##   list.add_page(&"star", "Red dwarf", "tooltip")
##   list.page_selected.connect(show_page)
##   list.select(&"star")          # highlights without emitting

signal page_selected(id: StringName)

## Share one group between several lists (e.g. one list per tab) so only one
## button is highlighted overall.
var group := ButtonGroup.new()
var _buttons := {}


func add_group(title: String) -> void:
	add_child(HSeparator.new())
	var h := Label.new()
	h.text = title.to_upper()
	h.add_theme_font_size_override(&"font_size", 12)
	h.add_theme_color_override(&"font_color", TweakFormStyle.ACCENT)
	add_child(h)


func add_page(id: StringName, title: String, tip := "") -> Button:
	var b := Button.new()
	b.text = title
	b.toggle_mode = true
	b.button_group = group
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text = tip
	b.pressed.connect(func() -> void: page_selected.emit(id))
	add_child(b)
	_buttons[id] = b
	return b


func button(id: StringName) -> Button:
	return _buttons.get(id)


func has_page(id: StringName) -> bool:
	return _buttons.has(id)


func select(id: StringName) -> void:
	if _buttons.has(id):
		(_buttons[id] as Button).set_pressed_no_signal(true)
