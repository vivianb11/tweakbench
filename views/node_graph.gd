@tool
class_name TwkNodeGraph
extends GraphEdit
## Node editor (Blender style): nodes with typed sockets, wires, zones that hold
## nodes, an add menu, drag and drop from lists, save / load as a Dictionary.
## Tweakbench only draws and edits; what a node or a zone means is up to you.
##
##   var g := TwkNodeGraph.new()
##   g.add_port_type(&"float", Color.GRAY)
##   g.register_type(&"speed", {"title": "Speed", "color": Color.ORANGE,
##       "inputs": {"Base": &"float"}, "outputs": {"Speed": &"float"},
##       "build": func(n: GraphNode, data: Dictionary) -> void: ...})   # optional body
##   var a := g.add_node(&"speed", Vector2(0, 0))
##   var z := g.add_zone(Rect2(-40, -60, 400, 260), "Tide", Color.CORNFLOWER_BLUE)
##   g.link(a, 0, b, 0)
##   g.changed.connect(func() -> void: save(g.to_dict()))
##   # Drag a TwkDropZone.handle(&"cycle", c, ...) grip onto the canvas:
##   g.accept_drop(&"cycle", func(c, at: Vector2, zone: StringName) -> void: ...)
##
## Mouse / keys: right-click or Shift+A adds a node or a zone; drag a socket to link
## (drop a wire on empty space to add a node already linked); drag an input wire
## off to unlink; Del deletes; Ctrl+D duplicates; box-select with a left drag.
## A node dropped inside a zone belongs to it; moving the zone moves its nodes;
## zones resize from their bottom-right corner. Wheel zooms, middle-drag pans.

## Anything the user edited (add, delete, move, link, resize, rename, zone change).
signal changed
signal node_added(id: StringName)
signal node_removed(id: StringName)
signal linked(from_id: StringName, from_port: int, to_id: StringName, to_port: int)
signal unlinked(from_id: StringName, from_port: int, to_id: StringName, to_port: int)
## A node went into a zone (zone = &"" when it left every zone).
signal zone_changed(node_id: StringName, zone: StringName)

const ANY := &"any"
const ZONE_COLOR := Color(0.45, 0.55, 0.75)

## An input socket takes one wire: a new one replaces it (Blender style).
var single_input := true
## Callable(from_id, from_port, to_id, to_port) -> bool: extra link rule.
var can_link: Callable
## Callable(id) -> bool: may this node / zone be deleted?
var can_delete: Callable

## type → {title, color, inputs: {name: port type}, outputs, build}
var _types := {}
## Port types: index = GraphEdit slot type; [0] = any.
var _port_names: Array[StringName] = [ANY]
var _port_colors: Array[Color] = [Color(0.7, 0.7, 0.7)]
## node id → {type, data}
var _nodes := {}
## drag type → {accepts, on_drop}
var _drops := {}
var _menu: PopupMenu
var _menu_at := Vector2.ZERO
var _menu_link := []  # [from_id, from_port] when the menu came from a wire dropped on empty space
var _drop_hot: StringName = &""
var _ids := 0


func _init() -> void:
	minimap_enabled = false
	right_disconnects = true
	show_arrange_button = false
	snapping_distance = 20
	focus_mode = FOCUS_ALL
	tooltip_text = "Right-click / Shift+A: add · drag a socket: link · Del: delete · Ctrl+D: duplicate"
	connection_request.connect(_on_connection_request)
	disconnection_request.connect(unlink)
	delete_nodes_request.connect(_on_delete_request)
	duplicate_nodes_request.connect(duplicate_selected)
	end_node_move.connect(func() -> void:
		refresh_zones()
		changed.emit())
	popup_request.connect(func(at: Vector2) -> void: open_add_menu(at))
	connection_to_empty.connect(func(from: StringName, port: int, at: Vector2) -> void:
		open_add_menu(at, [from, port]))
	_menu = PopupMenu.new()
	_menu.id_pressed.connect(_on_menu)
	add_child(_menu, false, INTERNAL_MODE_FRONT)


# ------------------------------------------------------------------ types

## Adds a socket type; sockets link only to their own type (or `any`). Returns its index.
func add_port_type(type_name: StringName, col: Color) -> int:
	var i := _port_names.find(type_name)
	if i >= 0:
		_port_colors[i] = col
		return i
	_port_names.append(type_name)
	_port_colors.append(col)
	i = _port_names.size() - 1
	add_valid_connection_type(0, i)
	add_valid_connection_type(i, 0)
	return i


## Node type: {title, color, inputs: {name: port type}, outputs: {...},
## build: Callable(node: GraphNode, data: Dictionary) for extra controls, menu: false to hide}.
func register_type(type: StringName, def: Dictionary) -> void:
	_types[type] = def


func types() -> Array:
	return _types.keys()


func _port(type_name: Variant) -> int:
	var i := _port_names.find(StringName(type_name))
	return i if i >= 0 else add_port_type(StringName(type_name), Color(0.7, 0.7, 0.7))


# ------------------------------------------------------------------ nodes

## Adds a node of a registered type at `pos` (graph units). Returns its id.
func add_node(type: StringName, pos: Vector2, data := {}, id: StringName = &"") -> StringName:
	assert(_types.has(type), "TwkNodeGraph: unknown node type " + type)
	var def: Dictionary = _types[type]
	id = id if id != &"" and not has_node(NodePath(id)) else _new_id("n")
	var gn := GraphNode.new()
	gn.name = id
	gn.title = data.get("title", def.get("title", String(type)))
	gn.position_offset = pos
	gn.resizable = false
	_style_node(gn, def.get("color", Color(0.35, 0.38, 0.45)))
	var ins: Dictionary = def.get("inputs", {})
	var outs: Dictionary = def.get("outputs", {})
	var in_names := ins.keys()
	var out_names := outs.keys()
	for i in maxi(in_names.size(), out_names.size()):
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(140, 22)
		row.add_theme_constant_override(&"separation", 24)
		var l := Label.new()
		l.text = String(in_names[i]) if i < in_names.size() else ""
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		var r := Label.new()
		r.text = String(out_names[i]) if i < out_names.size() else ""
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(r)
		gn.add_child(row)
		var ti := _port(ins[in_names[i]]) if i < in_names.size() else 0
		var to := _port(outs[out_names[i]]) if i < out_names.size() else 0
		gn.set_slot(i, i < in_names.size(), ti, _port_colors[ti], i < out_names.size(), to, _port_colors[to])
	var build: Callable = def.get("build", Callable())
	if build.is_valid():
		build.call(gn, data)
	_nodes[id] = {"type": type, "data": data}
	add_child(gn)
	node_added.emit(id)
	changed.emit()
	return id


## Removes a node and its wires.
func remove_node(id: StringName) -> void:
	var gn := _element(id) as GraphNode
	if gn == null:
		return
	for c in links():
		if c[0] == id or c[2] == id:
			unlink(c[0], c[1], c[2], c[3])
	if get_element_frame(id):
		detach_graph_element_from_frame(id)
	_nodes.erase(id)
	_free(gn)
	node_removed.emit(id)
	changed.emit()


func nodes() -> Array:
	return _nodes.keys()


func node_type(id: StringName) -> StringName:
	return _nodes[id].type if _nodes.has(id) else &""


## The node's own data (edit it in place; it is saved with to_dict()).
func node_data(id: StringName) -> Dictionary:
	return _nodes[id].data if _nodes.has(id) else {}


func node_position(id: StringName) -> Vector2:
	var e := _element(id)
	return e.position_offset if e else Vector2.ZERO


func move_node(id: StringName, pos: Vector2) -> void:
	var e := _element(id)
	if e:
		e.position_offset = pos
		refresh_zones()
		changed.emit()


func set_title(id: StringName, t: String) -> void:
	var e := _element(id)
	if e is GraphNode:
		e.title = t
		node_data(id)["title"] = t
	elif e is GraphFrame:
		e.title = t
	changed.emit()


func selected_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for c in get_children():
		if _live(c) and c.selected:
			out.append(c.name)
	return out


func select(ids: Array, only := true) -> void:
	for c in get_children():
		if _live(c):
			if c.name in ids:
				c.selected = true
			elif only:
				c.selected = false


## Copies the selected nodes (and the wires between them) next to them.
func duplicate_selected() -> void:
	var map := {}
	for id in selected_ids():
		if _nodes.has(id):
			map[id] = add_node(_nodes[id].type, node_position(id) + Vector2(snapping_distance, snapping_distance) * 2,
					_nodes[id].data.duplicate(true))
	for c in links():
		if map.has(c[0]) and map.has(c[2]):
			link(map[c[0]], c[1], map[c[2]], c[3])
	if not map.is_empty():
		select(map.values())
		refresh_zones()


# ------------------------------------------------------------------ links

## Links an output to an input. False when the types or `can_link` refuse.
func link(from_id: StringName, from_port: int, to_id: StringName, to_port: int) -> bool:
	var a := _element(from_id) as GraphNode
	var b := _element(to_id) as GraphNode
	if a == null or b == null or from_id == to_id:
		return false
	if from_port >= a.get_output_port_count() or to_port >= b.get_input_port_count():
		return false
	if not is_valid_connection_type(a.get_output_port_type(from_port), b.get_input_port_type(to_port)) \
			and a.get_output_port_type(from_port) != b.get_input_port_type(to_port):
		return false
	if can_link.is_valid() and not can_link.call(from_id, from_port, to_id, to_port):
		return false
	if is_node_connected(from_id, from_port, to_id, to_port):
		return true
	if single_input:
		for c in links():
			if c[2] == to_id and c[3] == to_port:
				unlink(c[0], c[1], c[2], c[3])
	connect_node(from_id, from_port, to_id, to_port)
	linked.emit(from_id, from_port, to_id, to_port)
	changed.emit()
	return true


func unlink(from_id: StringName, from_port: int, to_id: StringName, to_port: int) -> void:
	if not is_node_connected(from_id, from_port, to_id, to_port):
		return
	disconnect_node(from_id, from_port, to_id, to_port)
	unlinked.emit(from_id, from_port, to_id, to_port)
	changed.emit()


## [[from_id, from_port, to_id, to_port], ...]
func links() -> Array:
	var out := []
	for c in get_connection_list():
		out.append([StringName(c.from_node), int(c.from_port), StringName(c.to_node), int(c.to_port)])
	return out


func _on_connection_request(from_id: StringName, from_port: int, to_id: StringName, to_port: int) -> void:
	link(from_id, from_port, to_id, to_port)


# ------------------------------------------------------------------ zones

## Adds a zone (a frame that holds the nodes dropped inside it). Returns its id.
func add_zone(r: Rect2, title := "Zone", col := ZONE_COLOR, id: StringName = &"") -> StringName:
	id = id if id != &"" and not has_node(NodePath(id)) else _new_id("z")
	var f := GraphFrame.new()
	f.name = id
	f.title = title
	f.position_offset = r.position
	f.size = r.size
	f.resizable = true
	f.autoshrink_enabled = false
	f.tint_color_enabled = true
	f.tint_color = Color(col, 0.35)
	f.resize_request.connect(func(s: Vector2) -> void: f.size = s)
	f.resize_end.connect(func(_s: Vector2) -> void:
		refresh_zones()
		changed.emit())
	add_child(f)
	refresh_zones()
	changed.emit()
	return id


## Removes a zone; its nodes stay where they are.
func remove_zone(id: StringName) -> void:
	var f := _element(id) as GraphFrame
	if f == null:
		return
	for n in get_attached_nodes_of_frame(id):
		detach_graph_element_from_frame(n)
		zone_changed.emit(n, &"")
	_free(f)
	changed.emit()


func zones() -> Array[StringName]:
	var out: Array[StringName] = []
	for c in get_children():
		if c is GraphFrame and _live(c):
			out.append(c.name)
	return out


func zone_rect(id: StringName) -> Rect2:
	var f := _element(id) as GraphFrame
	return Rect2(f.position_offset, f.size) if f else Rect2()


func set_zone_rect(id: StringName, r: Rect2) -> void:
	var f := _element(id) as GraphFrame
	if f:
		f.position_offset = r.position
		f.size = r.size
		refresh_zones()
		changed.emit()


func zone_color(id: StringName) -> Color:
	var f := _element(id) as GraphFrame
	return Color(f.tint_color, 1.0) if f else Color()


func set_zone_color(id: StringName, col: Color) -> void:
	var f := _element(id) as GraphFrame
	if f:
		f.tint_color = Color(col, 0.35)
		changed.emit()


## The zone holding a node (&"" if none).
func zone_of(id: StringName) -> StringName:
	var f := get_element_frame(id)
	return f.name if f else &""


func nodes_in(zone: StringName) -> Array[StringName]:
	return get_attached_nodes_of_frame(zone) if _element(zone) is GraphFrame else [] as Array[StringName]


## The smallest zone under a graph point (&"" if none).
func zone_at(p: Vector2) -> StringName:
	var best: StringName = &""
	var area := INF
	for z in zones():
		var r := zone_rect(z)
		if r.has_point(p) and r.get_area() < area:
			best = z
			area = r.get_area()
	return best


## Puts every node in the zone its centre is in (called after moves / resizes).
func refresh_zones() -> void:
	for id in _nodes:
		var e := _element(id)
		var sz := e.size if e.size != Vector2.ZERO else e.get_combined_minimum_size()
		var z := zone_at(e.position_offset + sz * 0.5)
		var cur := zone_of(id)
		if z == cur:
			continue
		if cur != &"":
			detach_graph_element_from_frame(id)
		if z != &"":
			attach_graph_element_to_frame(id, z)
		zone_changed.emit(id, z)


# ------------------------------------------------------------------ delete

func _on_delete_request(names: Array[StringName]) -> void:
	for id in names:
		if can_delete.is_valid() and not can_delete.call(id):
			continue
		if _element(id) is GraphFrame:
			remove_zone(id)
		else:
			remove_node(id)


# ------------------------------------------------------------------ add menu

## Opens the add menu at a local point. `from` = [node, port] to link the new node to.
func open_add_menu(at: Vector2, from := []) -> void:
	_menu.clear()
	_menu_at = to_graph(at)
	_menu_link = from
	var ts := _types.keys().filter(func(t: StringName) -> bool: return _types[t].get("menu", true))
	ts.sort_custom(func(a: StringName, b: StringName) -> bool: return _type_title(a) < _type_title(b))
	for i in ts.size():
		_menu.add_item(_type_title(ts[i]), i)
		_menu.set_item_metadata(i, ts[i])
	if from.is_empty():
		_menu.add_separator()
		_menu.add_item("Zone", 100000)
	if _menu.item_count == 0:
		return
	_menu.position = Vector2i(get_screen_position() + at)
	_menu.reset_size()
	_menu.popup()


func _on_menu(menu_id: int) -> void:
	if menu_id == 100000:
		add_zone(Rect2(_menu_at, Vector2(320, 200)))
		return
	var type: StringName = _menu.get_item_metadata(_menu.get_item_index(menu_id))
	var id := add_node(type, _menu_at)
	if _menu_link.size() == 2:
		var gn := _element(id) as GraphNode
		for p in gn.get_input_port_count():
			if link(_menu_link[0], _menu_link[1], id, p):
				break
	refresh_zones()


func _type_title(t: StringName) -> String:
	return _types[t].get("title", String(t))


func _gui_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_A and k.shift_pressed and not k.ctrl_pressed:
		open_add_menu(get_local_mouse_position())
		accept_event()


# ------------------------------------------------------------------ drag and drop

## Lets TwkDropZone.handle(type, ...) grips be dropped on the canvas.
## on_drop: Callable(item, at: Vector2 graph point, zone: StringName under it).
## accepts: Callable(item, zone) -> bool (default: yes).
func accept_drop(type: StringName, on_drop: Callable, accepts := Callable()) -> void:
	_drops[type] = {"on_drop": on_drop, "accepts": accepts}


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	var ok := _takes(at, data)
	_set_drop_hot(zone_at(to_graph(at)) if ok else &"")
	return ok


func _drop_data(at: Vector2, data: Variant) -> void:
	_set_drop_hot(&"")
	if _takes(at, data):
		var p := to_graph(at)
		_drops[data.twk_drag].on_drop.call(data.item, p, zone_at(p))
		refresh_zones()


func _takes(at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("twk_drag") and _drops.has(data.twk_drag)):
		return false
	var acc: Callable = _drops[data.twk_drag].accepts
	return acc.call(data.item, zone_at(to_graph(at))) if acc.is_valid() else true


func _set_drop_hot(z: StringName) -> void:
	if z == _drop_hot:
		return
	var old := _element(_drop_hot)
	if old:
		old.modulate = Color.WHITE
	_drop_hot = z
	var e := _element(z)
	if e:
		e.modulate = Color(1.5, 1.5, 1.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END or what == NOTIFICATION_MOUSE_EXIT:
		_set_drop_hot(&"")


# ------------------------------------------------------------------ save / load

## Everything as plain data: {nodes: [{id, type, pos, zone, data}], zones: [{id, title,
## color, rect}], links: [[from, port, to, port]]}. Save it with var_to_str or in a Resource.
func to_dict() -> Dictionary:
	var ns := []
	for id in _nodes:
		ns.append({"id": id, "type": _nodes[id].type, "pos": node_position(id), "zone": zone_of(id),
				"data": _nodes[id].data.duplicate(true)})
	var zs := []
	for z in zones():
		zs.append({"id": z, "title": (_element(z) as GraphFrame).title, "color": zone_color(z), "rect": zone_rect(z)})
	return {"nodes": ns, "zones": zs, "links": links()}


## Replaces the graph with saved data. Unknown node types are skipped.
func from_dict(d: Dictionary) -> void:
	clear()
	for z in d.get("zones", []):
		add_zone(z.rect, z.get("title", "Zone"), z.get("color", ZONE_COLOR), StringName(z.id))
	for n in d.get("nodes", []):
		if _types.has(StringName(n.type)):
			add_node(StringName(n.type), n.pos, n.get("data", {}).duplicate(true), StringName(n.id))
	refresh_zones()
	for c in d.get("links", []):
		link(c[0], c[1], c[2], c[3])


func clear() -> void:
	clear_connections()
	for id in _nodes:
		if get_element_frame(id):
			detach_graph_element_from_frame(id)
	for c in get_children():
		if _live(c):
			_free(c)
	_nodes.clear()
	changed.emit()


# ------------------------------------------------------------------ helpers

## Local (screen) point → graph point.
func to_graph(at: Vector2) -> Vector2:
	return (at + scroll_offset) / zoom


## Frees an element at the end of the frame: GraphEdit may still have deferred calls
## on it, so it stays a child until then, renamed (its id is free again) and hidden.
func _free(e: GraphElement) -> void:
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


func _style_node(gn: GraphNode, col: Color) -> void:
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
