@tool
class_name TwkMenu
extends RefCounted
## A context menu from a list of entries, freed when it closes.
##
##   TwkMenu.popup(self, get_screen_position() + at, [
##       {"label": "Duplicate", "shortcut": "Ctrl+D", "action": duplicate_it},
##       {"label": "Move up", "action": up, "disabled": index == 0},
##       {"separator": true},
##       {"label": "Insert", "submenu": [{"label": "Above", "action": above}, {"label": "Below", "action": below}]},
##       {"label": "Remove", "icon": remove_icon, "action": remove_it, "tip": "Can be undone"},
##   ])
##
## Entry keys (all optional): label, icon (Texture2D), shortcut (text shown, like
## "Ctrl+D"), action (Callable()), disabled, checked (adds a check box), tip,
## separator (true; its label, if any, titles the group), submenu (Array of entries).

## Entry metadata key holding its action.
const ACTION := &"twk_action"


## Opens the menu at a screen position (Vector2.INF = at the mouse). Returns it.
static func popup(parent: Node, at: Vector2, items: Array) -> PopupMenu:
	if parent == null or not parent.is_inside_tree():
		push_warning("Tweakbench: TwkMenu.popup needs a parent inside the tree")
		return null
	var m := build(items)
	parent.add_child(m)
	m.popup_hide.connect(m.queue_free, CONNECT_DEFERRED)
	if at == Vector2.INF:
		at = Vector2(DisplayServer.mouse_get_position())
	m.reset_size()
	m.popup(Rect2i(Vector2i(at), Vector2i.ZERO))
	return m


## Builds the PopupMenu without showing it (for tests or a custom placement).
static func build(items: Array) -> PopupMenu:
	var m := PopupMenu.new()
	for it: Dictionary in items:
		if it.get("separator", false):
			m.add_separator(it.get("label", ""))
			continue
		var label: String = it.get("label", "")
		var sub: Array = it.get("submenu", [])
		if not sub.is_empty():
			var sm := build(sub)
			m.add_submenu_node_item(label, sm)
		elif it.has("checked"):
			m.add_check_item(label)
			m.set_item_checked(m.item_count - 1, it.checked)
		else:
			m.add_item(label)
		var i := m.item_count - 1
		if it.get("icon") is Texture2D:
			m.set_item_icon(i, it.icon)
		if it.get("disabled", false):
			m.set_item_disabled(i, true)
		if it.get("tip", "") != "":
			m.set_item_tooltip(i, it.tip)
		var sc: String = it.get("shortcut", "")
		if sc != "":
			m.set_item_shortcut(i, shortcut(sc), false)
		m.set_item_metadata(i, {ACTION: it.get("action", Callable())})
	m.index_pressed.connect(func(i: int) -> void: activate(m, i))
	return m


## Runs the action of entry `i` (what a click does).
static func activate(m: PopupMenu, i: int) -> void:
	if i < 0 or i >= m.item_count or m.is_item_disabled(i):
		return
	var meta: Variant = m.get_item_metadata(i)
	if meta is Dictionary and (meta.get(ACTION) as Callable).is_valid():
		(meta[ACTION] as Callable).call()


## Index of the entry labelled `label` (-1 if none).
static func find(m: PopupMenu, label: String) -> int:
	for i in m.item_count:
		if m.get_item_text(i) == label:
			return i
	return -1


## A Shortcut from text like "Ctrl+Shift+D" (shown next to a menu entry).
static func shortcut(text: String) -> Shortcut:
	var k := InputEventKey.new()
	for part in text.split("+"):
		match part.strip_edges().to_lower():
			"ctrl", "cmd": k.ctrl_pressed = true
			"shift": k.shift_pressed = true
			"alt": k.alt_pressed = true
			var key: k.keycode = OS.find_keycode_from_string(key)
	var s := Shortcut.new()
	s.events = [k]
	return s
