@tool
extends GraphEdit
## Base of TwkNodeGraph (use that class): its signals, quiet building, user actions,
## per-element options, renaming in place, node colours and id helpers.

## Anything edited, by the user or by code (not while building, see begin_build()).
signal changed
## Something the user did changed the graph (once per action; never for code-only changes).
signal user_changed
signal node_added(id: StringName)
signal node_removed(id: StringName)
signal linked(from_id: StringName, from_port: int, to_id: StringName, to_port: int)
signal unlinked(from_id: StringName, from_port: int, to_id: StringName, to_port: int)
## A node went into a zone (zone = &"" when it left every zone).
signal zone_changed(node_id: StringName, zone: StringName)
signal zone_added(id: StringName)
signal zone_removed(id: StringName)
signal zone_renamed(id: StringName, title: String)
signal node_renamed(id: StringName, title: String)

## Options of an element (add_node / add_zone / set_options). Zones: all true.
## Nodes: renamable and resizable default to false.
const ZONE_OPTIONS := {"deletable": true, "renamable": true, "movable": true, "resizable": true}
const NODE_OPTIONS := {"deletable": true, "renamable": false, "movable": true, "resizable": false}

var _build_depth := 0
var _user_depth := 0
var _user_dirty := false
## id -> options given (only the keys set)
var _opts := {}
var _ids := 0


# ------------------------------------------------------------------ quiet building

## Starts building from code: until the matching end_build(), no signal is emitted
## (changed, linked, zone_changed, node_added…) and can_link is not asked. Calls nest.
##   g.begin_build()
##   g.from_dict(saved)
##   g.end_build()
func begin_build() -> void:
	_build_depth += 1


func end_build() -> void:
	if _build_depth == 0:
		push_warning("Tweakbench: TwkNodeGraph.end_build() without begin_build()")
	_build_depth = maxi(0, _build_depth - 1)


func is_building() -> bool:
	return _build_depth > 0


func _emit(sig: StringName, args := []) -> void:
	if _build_depth > 0:
		return
	if sig == &"changed" and _user_depth > 0:
		_user_dirty = true
	emit_signal.callv([sig] + args)


## Runs fn as a user action: user_changed fires once at the end if anything changed.
func _as_user(fn: Callable) -> Variant:
	_user_depth += 1
	var r: Variant = fn.call()
	_user_depth -= 1
	if _user_depth == 0 and _user_dirty:
		_user_dirty = false
		if _build_depth == 0:
			user_changed.emit()
	return r


# ------------------------------------------------------------------ options

## The options of a node or zone: {deletable, renamable, movable, resizable}.
func options(id: StringName) -> Dictionary:
	var e := _element(id)
	if e == null:
		return {}
	var o: Dictionary = (ZONE_OPTIONS if e is GraphFrame else NODE_OPTIONS).duplicate()
	o.merge(_opts.get(id, {}), true)
	return o


## Changes some options of a node or zone, e.g. {"deletable": false, "movable": false}.
func set_options(id: StringName, opts: Dictionary) -> void:
	var e := _element(id)
	if e == null:
		push_warning("Tweakbench: TwkNodeGraph.set_options: no element '%s'" % id)
		return
	var cur: Dictionary = _opts.get(id, {})
	for k in opts:
		if not ZONE_OPTIONS.has(k):
			push_warning("Tweakbench: TwkNodeGraph: unknown option '%s'" % k)
		else:
			cur[k] = bool(opts[k])
	_opts[id] = cur
	var o := options(id)
	e.draggable = o.movable
	e.resizable = o.resizable


## May the user do `what` (an option name) to this element?
func allows(id: StringName, what: String) -> bool:
	return bool(options(id).get(what, false))


# ------------------------------------------------------------------ renaming

## Edits a zone's (or a renamable node's) title in place, as a double-click on the
## title does: Enter or clicking away applies, Escape cancels. Returns the LineEdit
## (null when the element can't be renamed).
func begin_rename(id: StringName) -> LineEdit:
	var e := _element(id)
	if e == null or not allows(id, "renamable"):
		return null
	var bar: HBoxContainer = e.call(&"get_titlebar_hbox")
	var label: Label = null
	for c in bar.get_children(true):
		if c is Label:
			label = c
			break
	var old := String(e.get(&"title"))
	var ed := LineEdit.new()
	ed.text = old
	ed.size_flags_horizontal = SIZE_EXPAND_FILL
	ed.custom_minimum_size.x = 80
	if label:
		label.hide()
	bar.add_child(ed)
	bar.move_child(ed, 0)
	var done := func(apply: bool) -> void:
		if not is_instance_valid(ed) or ed.has_meta(&"twk_done"):
			return
		ed.set_meta(&"twk_done", true)
		var t := ed.text.strip_edges()
		if is_instance_valid(label):
			label.show()
		ed.queue_free()
		if apply and t != "" and t != old and _element(id):
			_as_user(func() -> void: set_title(id, t))
	ed.text_submitted.connect(func(_t: String) -> void: done.call(true))
	ed.focus_exited.connect(func() -> void: done.call(true))
	ed.gui_input.connect(func(ev: InputEvent) -> void:
		var k := ev as InputEventKey
		if k and k.pressed and k.keycode == KEY_ESCAPE:
			ed.accept_event()
			done.call(false))
	if ed.is_inside_tree() and ed.is_visible_in_tree():
		ed.grab_focus()
		ed.select_all()
	return ed


func set_title(id: StringName, t: String) -> void:
	var e := _element(id)
	if e == null:
		return
	e.set(&"title", t)
	if e is GraphNode:
		e.set_meta(&"twk_title", t)
		_on_node_title(id, t)
		_emit(&"node_renamed", [id, t])
	else:
		_emit(&"zone_renamed", [id, t])
	_emit(&"changed")


## Hook for TwkNodeGraph (keeps the title in the node's data).
func _on_node_title(_id: StringName, _t: String) -> void:
	pass


## Double-click on an element's title bar → begin_rename().
func _watch_title(e: GraphElement) -> void:
	e.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if not (mb and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT):
			return
		var bar: Control = e.call(&"get_titlebar_hbox")
		var at := bar.get_global_transform().affine_inverse() * (e.get_global_transform() * mb.position)
		if Rect2(Vector2.ZERO, bar.size).has_point(at) and begin_rename(e.name):
			e.accept_event())


# ------------------------------------------------------------------ node colour

## Colours a node's title bar (overrides its type's colour).
func set_node_color(id: StringName, col: Color) -> void:
	var gn := _element(id) as GraphNode
	if gn == null:
		push_warning("Tweakbench: TwkNodeGraph.set_node_color: no node '%s'" % id)
		return
	_style_node(gn, col)


func node_color(id: StringName) -> Color:
	var gn := _element(id) as GraphNode
	return gn.get_meta(&"twk_color", Color()) if gn else Color()


func _style_node(gn: GraphNode, col: Color) -> void:
	gn.set_meta(&"twk_color", col)
	for sel in [false, true]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col.darkened(0.25) if not sel else col
		sb.set_corner_radius(CORNER_TOP_LEFT, 6)
		sb.set_corner_radius(CORNER_TOP_RIGHT, 6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		gn.add_theme_stylebox_override(&"titlebar_selected" if sel else &"titlebar", sb)


# ------------------------------------------------------------------ helpers

## Local (screen) point → graph point.
func to_graph(at: Vector2) -> Vector2:
	return (at + scroll_offset) / zoom


## Frees an element at the end of the frame: GraphEdit may still have deferred calls
## on it, so it stays a child until then, renamed (its id is free again) and hidden.
func _free(e: GraphElement) -> void:
	_opts.erase(e.name)
	e.set_meta(&"twk_gone", true)
	e.name = "_gone_%d" % e.get_instance_id()
	e.hide()
	e.queue_free()


func _live(c: Node) -> bool:
	return c is GraphElement and not c.has_meta(&"twk_gone")


func _element(id: StringName) -> GraphElement:
	if id == &"":
		return null
	var e := get_node_or_null(NodePath(id)) as GraphElement
	return e if e and _live(e) else null


func _new_id(prefix: String) -> StringName:
	while true:
		_ids += 1
		var id := StringName("%s%d" % [prefix, _ids])
		if not has_node(NodePath(id)):
			return id
	return &""
