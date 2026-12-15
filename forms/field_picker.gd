@tool
class_name TwkFieldPicker
extends PopupPanel
## A searchable popup listing fields grouped by section; picking one calls back.
## TwkParamForm's "+ Add field" (only_changed mode) uses it.
##
##   TwkFieldPicker.open(button, [{"id": 3, "title": "Speed", "section": "Movement"}, …],
##       func(id: Variant) -> void: reveal(id))

## A field was picked (its id).
signal picked(id: Variant)

var search: LineEdit
var tree: Tree

var _entries: Array = []


## Opens under `anchor` (a Control). Returns the popup (freed when closed).
static func open(anchor: Control, entries: Array, on_pick: Callable) -> TwkFieldPicker:
	if anchor == null or not anchor.is_inside_tree():
		push_warning("Tweakbench: TwkFieldPicker.open needs an anchor inside the tree")
		return null
	var fp := TwkFieldPicker.new()
	fp.set_entries(entries)
	fp.picked.connect(on_pick)
	anchor.add_child(fp)
	fp.popup_hide.connect(fp.queue_free, CONNECT_DEFERRED)
	fp.popup(Rect2i(Vector2i(anchor.get_screen_position() + Vector2(0, anchor.size.y)), Vector2i(280, 340)))
	(func() -> void:
		if is_instance_valid(fp) and fp.search.is_inside_tree():
			fp.search.grab_focus()).call_deferred()
	return fp


func _init() -> void:
	var v := VBoxContainer.new()
	add_child(v)
	search = LineEdit.new()
	search.placeholder_text = "Search fields…"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_t: String) -> void: _fill())
	search.text_submitted.connect(func(_t: String) -> void:
		var first := _first_leaf(tree.get_root())
		if first:
			_pick(first))
	v.add_child(search)
	tree = Tree.new()
	tree.hide_root = true
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.custom_minimum_size = Vector2(260, 280)
	tree.item_activated.connect(func() -> void: _pick(tree.get_selected()))
	tree.item_mouse_selected.connect(func(_at: Vector2, _b: int) -> void: _pick(tree.get_selected()))
	v.add_child(tree)


## entries: [{id, title, section}] (section "" = no group).
func set_entries(entries: Array) -> void:
	_entries = entries
	_fill()


## Titles currently listed (after the search filter).
func shown_titles() -> PackedStringArray:
	var out := PackedStringArray()
	var it := tree.get_root().get_first_child() if tree.get_root() else null
	while it:
		if it.has_meta(&"id"):
			out.append(it.get_text(0))
		it = it.get_next_in_tree()
	return out


func _fill() -> void:
	tree.clear()
	var root := tree.create_item()
	var groups := {}
	var q := search.text.strip_edges().to_lower()
	for e: Dictionary in _entries:
		var title: String = e.get("title", str(e.get("id")))
		var section: String = e.get("section", "")
		if q != "" and not (title.to_lower().contains(q) or section.to_lower().contains(q)):
			continue
		var parent := root
		if section != "":
			if not groups.has(section):
				var g := tree.create_item(root)
				g.set_text(0, section)
				g.set_selectable(0, false)
				g.set_custom_color(0, TwkFormStyle.ACCENT)
				groups[section] = g
			parent = groups[section]
		var it := tree.create_item(parent)
		it.set_text(0, title)
		it.set_meta(&"id", e.get("id"))


func _first_leaf(it: TreeItem) -> TreeItem:
	while it:
		if it.has_meta(&"id"):
			return it
		it = it.get_next_in_tree()
	return null


func _pick(it: TreeItem) -> void:
	if it == null or not it.has_meta(&"id"):
		return
	picked.emit(it.get_meta(&"id"))
	hide()
