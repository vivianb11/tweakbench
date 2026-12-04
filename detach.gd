@tool
class_name TweakDetach
extends RefCounted
## Moves a control out of its screen into its own window, and back:
##   TweakDetach.detach(panel, "Views", Vector2i(1200, 800), on_back, setup)
## The space it leaves goes to its neighbours; closing the window (or reattach())
## puts it back in its original slot, whatever order several panels come back in.
## `setup(window)` lets the caller add its own nodes to the window (shortcuts...).
## Containers marked with meta LAYOUT_META are hidden while they have nothing to show.

const LAYOUT_META := &"tweak_layout"

static var _open: Array[Window] = []


static func detach(node: Control, title := "", size := Vector2i(720, 480), on_back := Callable(), setup := Callable()) -> Window:
	if is_detached(node):
		return node.get_meta(&"tweak_window")
	var parent := node.get_parent()
	# Remember every sibling's original slot, so panels come back in their order.
	for sib in parent.get_children():
		if not sib.has_meta(&"tweak_slot"):
			sib.set_meta(&"tweak_slot", sib.get_index())
	var slot: int = node.get_meta(&"tweak_slot")
	var host_tree := node.get_tree()
	var w := _window(title, size)
	if setup.is_valid():
		setup.call(w)
	parent.remove_child(node)
	(w.get_meta(&"tweak_inner") as Control).add_child(node)
	node.set_meta(&"tweak_window", w)
	_hide_if_empty(parent)
	var back := func() -> void:
		if not is_instance_valid(w) or not is_instance_valid(node):
			return
		node.remove_meta(&"tweak_window")
		node.get_parent().remove_child(node)
		if is_instance_valid(parent) and parent.is_inside_tree():
			parent.add_child(node)
			var at := parent.get_child_count() - 1
			for sib in parent.get_children():
				if sib != node and int(sib.get_meta(&"tweak_slot", -1)) > slot:
					at = mini(at, sib.get_index())
			parent.move_child(node, at)
			_hide_if_empty(parent)
		else:
			node.queue_free()
		w.queue_free()
		if on_back.is_valid():
			on_back.call()
	w.set_meta(&"tweak_back", back)
	w.close_requested.connect(back)
	_open.append(w)
	w.tree_exiting.connect(func() -> void: _open.erase(w))
	host_tree.root.add_child(w)
	w.popup_centered()
	return w


static func is_detached(node: Node) -> bool:
	return node.has_meta(&"tweak_window") and is_instance_valid(node.get_meta(&"tweak_window"))


static func window_of(node: Node) -> Window:
	return node.get_meta(&"tweak_window") if is_detached(node) else null


## Puts a detached node back (closes its window).
static func reattach(node: Node) -> void:
	if is_detached(node):
		(node.get_meta(&"tweak_window") as Window).get_meta(&"tweak_back").call()


static func toggle(node: Control, title := "", size := Vector2i(720, 480), on_back := Callable(), setup := Callable()) -> void:
	if is_detached(node):
		reattach(node)
	else:
		detach(node, title, size, on_back, setup)


## Puts every detached node back (e.g. when the screen that owns them closes).
static func close_all() -> void:
	for w in _open.duplicate():
		if is_instance_valid(w) and w.has_meta(&"tweak_back"):
			w.get_meta(&"tweak_back").call()
	_open.clear()


static func _hide_if_empty(c: Node) -> void:
	while c is Control and c.has_meta(LAYOUT_META):
		var any := false
		for ch in c.get_children():
			if ch is Control and (ch as Control).visible:
				any = true
		(c as Control).visible = any
		c = c.get_parent()


static func _window(title: String, size: Vector2i) -> Window:
	var w := Window.new()
	w.title = title
	w.size = size
	w.wrap_controls = false
	w.transient = true
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	w.add_child(bg)
	var inner := MarginContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, 6)
	w.add_child(inner)
	w.set_meta(&"tweak_inner", inner)
	return w
