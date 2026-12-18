@tool
extends "node_graph_core.gd"
## Zones of TwkNodeGraph (use that class): frames that hold the nodes dropped inside
## them, moved by their title or an empty spot of their body.

const ZONE_COLOR := Color(0.45, 0.55, 0.75)

## node id → {type, data}
var _nodes := {}
## node id → zone it was in when a move began (detached from it meanwhile)
var _move_from := {}
## zone dragged by its body: {id, mouse, pos, nodes: {id: start position}}
var _zone_drag := {}


# ------------------------------------------------------------------ zones

## Adds a zone (a frame that holds the nodes dropped inside it). Returns its id.
## opts: see set_options() ({"deletable": false, "renamable": false, "resizable": true…}).
func add_zone(r: Rect2, title := "Zone", col := ZONE_COLOR, id: StringName = &"", opts := {}) -> StringName:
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
		_as_user(func() -> void:
			refresh_zones()
			_emit(&"changed")))
	add_child(f)
	_watch_title(f)
	if not opts.is_empty():
		set_options(id, opts)
	refresh_zones()
	_emit(&"zone_added", [id])
	_emit(&"changed")
	return id


## Removes a zone; its nodes stay where they are.
func remove_zone(id: StringName) -> void:
	var f := _element(id) as GraphFrame
	if f == null:
		return
	for n in get_attached_nodes_of_frame(id):
		detach_graph_element_from_frame(n)
		_emit(&"zone_changed", [n, &""])
	_free(f)
	_emit(&"zone_removed", [id])
	_emit(&"changed")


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
		_emit(&"changed")


func zone_color(id: StringName) -> Color:
	var f := _element(id) as GraphFrame
	return Color(f.tint_color, 1.0) if f else Color()


func set_zone_color(id: StringName, col: Color) -> void:
	var f := _element(id) as GraphFrame
	if f:
		f.tint_color = Color(col, 0.35)
		_emit(&"changed")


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
		var was: StringName = _move_from.get(id, cur)
		if z != cur:
			if cur != &"":
				detach_graph_element_from_frame(id)
			if z != &"":
				attach_graph_element_to_frame(id, z)
		if z != was:
			_emit(&"zone_changed", [id, z])
	_move_from.clear()


# ------------------------------------------------------------------ moving

## A node dragged out of its zone must not stretch it (GraphEdit grows a frame to keep
## its attached nodes): detach moving nodes whose zone isn't moving with them;
## refresh_zones() on end_node_move attaches them where they land.
func _on_begin_move() -> void:
	_move_from.clear()
	for c in get_children():
		if c is GraphNode and _live(c) and c.selected:
			var z := zone_of(c.name)
			if z != &"" and not _element(z).selected:
				detach_graph_element_from_frame(c.name)
				_move_from[c.name] = z


## A left press on an empty spot of a zone selects it and drags it with its nodes
## (Shift / Ctrl + drag box-selects as usual). True when it took the event.
func _zone_input(event: InputEvent) -> bool:
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed and not (mb.shift_pressed or mb.ctrl_pressed or mb.meta_pressed):
			var at := to_graph(mb.position)
			var z := zone_at(at)
			if z == &"" or _near_node(at):
				return false
			for c in get_children():
				if _live(c):
					c.selected = c.name == z
			grab_focus()
			if allows(z, "movable"):
				_zone_drag = {"id": z, "mouse": mb.position, "pos": _element(z).position_offset, "nodes": {}}
				for n in nodes_in(z):
					_zone_drag.nodes[n] = _element(n).position_offset
				begin_node_move.emit()
			return true
		if not mb.pressed and not _zone_drag.is_empty():
			_zone_drag = {}
			end_node_move.emit()
			return true
	var mm := event as InputEventMouseMotion
	if mm and not _zone_drag.is_empty():
		var d: Dictionary = _zone_drag
		var f := _element(d.id)
		if f == null:
			_zone_drag = {}
			return false
		var pos: Vector2 = d.pos + (mm.position - d.mouse) / zoom
		if snapping_enabled:
			pos = pos.snapped(Vector2.ONE * snapping_distance)
		f.position_offset = pos
		for n in d.nodes:
			var e := _element(n)
			if e:
				e.position_offset = d.nodes[n] + pos - d.pos
		return true
	return false


## A point on or next to a node: its ports stick out of it, and a click there starts
## a wire (GraphEdit handles it), not a zone drag.
func _near_node(at: Vector2) -> bool:
	var margin := maxf(get_theme_constant(&"port_hotzone_outer_extent"), 26.0) + 8.0
	for id in _nodes:
		var e := _element(id)
		if e and Rect2(e.position_offset, e.size).grow(margin).has_point(at):
			return true
	return false
