@tool
class_name TweakGraph
extends Control
## Base of a drawn graph / schema: draw in _draw() with the helpers, get navigation
## for free.
##
##   class SpeedGraph extends TweakGraph:
##       func _ready() -> void: navigable = true
##       func _draw() -> void:
##           fit(area(), Rect2(0, 0, 10, 8))          # world rect shown in the plot area
##           grid(1.0, 2.0, " s", " m/s")
##           poly(points, Color.ORANGE)
##           text(Vector2(5, 7), "max speed")
##
## Navigation (navigable = true): wheel zooms at the cursor, drag (left / middle /
## right) pans, double-click or Home resets, and a "⟲ Reset view" chip shows up while
## the view is moved. The content can't be dragged out of sight (zoomed out it stays
## inside the view, zoomed in the view stays inside it).
## World y goes up (map() flips it). Screen-space drawing works as usual.
## Graphs that do their own mouse handling keep navigable = false.

## View moved (zoom / pan) or reset.
signal view_changed

const C_GRID := Color(1, 1, 1, 0.07)
const C_AXIS := Color(1, 1, 1, 0.3)
const C_TEXT := Color(0.72, 0.74, 0.8)

## Wheel zoom / drag pan / double-click reset.
var navigable := false:
	set(v):
		navigable = v
		_update_tip()
var zoom_min := 0.5
var zoom_max := 20.0
## Plot area and the world rect it shows (set by fit()).
var rect := Rect2()
var world := Rect2()
## Navigation state (screen space): screen = centre + pan + (unzoomed - centre) * zoom.
var zoom := 1.0
var pan := Vector2.ZERO

var _dragging := false
var _drag_moved := false
var _chip := Rect2()
var _chip_layer: Control
var _base_tip := ""


func _init() -> void:
	focus_mode = FOCUS_CLICK
	# The reset chip lives on a child so it is drawn over the graph.
	_chip_layer = Control.new()
	_chip_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_chip_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_chip_layer.draw.connect(_draw_chip)
	add_child(_chip_layer, false, INTERNAL_MODE_FRONT)
	view_changed.connect(_chip_layer.queue_redraw)


## Back to the full view.
func reset_view() -> void:
	if zoom == 1.0 and pan == Vector2.ZERO:
		return
	zoom = 1.0
	pan = Vector2.ZERO
	view_changed.emit()
	queue_redraw()


func is_view_moved() -> bool:
	return zoom != 1.0 or pan != Vector2.ZERO


## Tooltip shown with the navigation help line.
func set_tip(t: String) -> void:
	_base_tip = t
	_update_tip()


func _update_tip() -> void:
	var parts := PackedStringArray()
	if _base_tip != "":
		parts.append(_base_tip)
	if navigable:
		parts.append("Wheel: zoom · drag: pan · double-click / Home: reset")
	tooltip_text = "
".join(parts)


func _gui_input(event: InputEvent) -> void:
	if not navigable:
		return
	var mb := event as InputEventMouseButton
	if mb:
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and is_view_moved() and _chip.has_point(mb.position):
			reset_view()
		elif mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
			reset_view()
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
			zoom_at(mb.position, f)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_dragging = mb.pressed
			_drag_moved = false
			mouse_default_cursor_shape = CURSOR_DRAG if _dragging else CURSOR_ARROW
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		pan += (event as InputEventMouseMotion).relative
		_drag_moved = true
		view_changed.emit()
		queue_redraw()
		accept_event()
	elif event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_HOME:
		reset_view()
		accept_event()


## Zooms by `factor` keeping the point under `at` (screen) in place.
func zoom_at(at: Vector2, factor: float) -> void:
	var f := clampf(zoom * factor, zoom_min, zoom_max) / zoom
	var c := size * 0.5
	pan = (at - c) - (at - c - pan) * f
	zoom *= f
	view_changed.emit()
	queue_redraw()


## Screen position of an unzoomed screen point (for graphs drawing in screen space).
func nav(p: Vector2) -> Vector2:
	var c := size * 0.5
	return c + pan + (p - c) * zoom


# ------------------------------------------------------------------ world mapping

## Fit `w` into `r`. uniform = same units per pixel on both axes (centred).
## Applies the navigation: `world` becomes the part of `w` that is shown.
func fit(r: Rect2, w: Rect2, uniform := false) -> void:
	rect = r
	world = w
	if uniform:
		var s := minf(r.size.x / w.size.x, r.size.y / w.size.y)
		var ws := r.size / s
		world = Rect2(w.get_center() - ws * 0.5, ws)
	_clamp_nav(r, Rect2(r.get_center() - w.size * (r.size.x / world.size.x) * 0.5, w.size * (r.size.x / world.size.x)) if uniform else r)
	if is_view_moved():
		var c := size * 0.5
		var p0: Vector2 = c + (r.position - c - pan) / zoom
		var p1: Vector2 = c + (r.end - c - pan) / zoom
		var w0 := Vector2(world.position.x + (p0.x - r.position.x) / r.size.x * world.size.x,
				world.end.y - (p0.y - r.position.y) / r.size.y * world.size.y)
		var w1 := Vector2(world.position.x + (p1.x - r.position.x) / r.size.x * world.size.x,
				world.end.y - (p1.y - r.position.y) / r.size.y * world.size.y)
		world = Rect2(Vector2(w0.x, w1.y), Vector2(w1.x - w0.x, w0.y - w1.y))


## For graphs drawing through nav(): keeps `content` (its screen rect when not
## zoomed) from being dragged out of sight. Call at the start of _draw().
func keep_in_view(content: Rect2) -> void:
	_clamp_nav(Rect2(Vector2.ZERO, size), content)


## Keeps the content on screen. `content` = where it sits on screen when not zoomed.
func _clamp_nav(view: Rect2, content: Rect2) -> void:
	if not is_view_moved():
		return
	var c := size * 0.5
	for i in 2:
		var a: float = c[i] + (content.position[i] - c[i]) * zoom
		var lo: float = view.position[i] - a
		var hi: float = view.end[i] - content.size[i] * zoom - a
		pan[i] = clampf(pan[i], minf(lo, hi), maxf(lo, hi))


## World → screen.
func map(p: Vector2) -> Vector2:
	return Vector2(rect.position.x + (p.x - world.position.x) / world.size.x * rect.size.x,
			rect.end.y - (p.y - world.position.y) / world.size.y * rect.size.y)


## Screen → world.
func unmap(s: Vector2) -> Vector2:
	return Vector2(world.position.x + (s.x - rect.position.x) / rect.size.x * world.size.x,
			world.position.y + (rect.end.y - s.y) / rect.size.y * world.size.y)


## Standard plot area: room for y labels on the left, x labels + an info line below.
func area() -> Rect2:
	return Rect2(44, 10, size.x - 56, size.y - 48)


func px_per_unit() -> float:
	return rect.size.x / world.size.x


# ------------------------------------------------------------------ drawing helpers

func font() -> Font:
	return get_theme_font(&"font", &"Label")


## Grid lines every step (world units), with optional unit labels on the axes.
func grid(step_x: float, step_y: float, label_x := "", label_y := "") -> void:
	var f := font()
	var x := ceilf(world.position.x / step_x) * step_x
	while x <= world.end.x:
		var a := map(Vector2(x, world.position.y))
		draw_line(a, Vector2(a.x, rect.position.y), C_GRID)
		if label_x != "":
			draw_string(f, a + Vector2(-8, 13), TweakFormat.n(x) + label_x, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT * Color(1, 1, 1, 0.7))
		x += step_x
	var y := ceilf(world.position.y / step_y) * step_y
	while y <= world.end.y:
		var b := map(Vector2(world.position.x, y))
		draw_line(b, Vector2(rect.end.x, b.y), C_GRID)
		if label_y != "":
			draw_string(f, b + Vector2(-34, 4), TweakFormat.n(y) + label_y, HORIZONTAL_ALIGNMENT_RIGHT, 30, 10, C_TEXT * Color(1, 1, 1, 0.7))
		y += step_y


func line(a: Vector2, b: Vector2, col: Color, w := 1.5, dashed := false) -> void:
	if dashed:
		draw_dashed_line(map(a), map(b), col, w, 5.0)
	else:
		draw_line(map(a), map(b), col, w, true)


func poly(pts: PackedVector2Array, col: Color, w := 2.0) -> void:
	var s := PackedVector2Array()
	for p in pts:
		s.append(map(p))
	if s.size() >= 2:
		draw_polyline(s, col, w, true)


## Text at a world point (or a screen point with screen = true).
func text(p: Vector2, s: String, col := C_TEXT, fs := 11, screen := false) -> void:
	draw_string(font(), p if screen else map(p), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Distance from `o` along unit `d` to the border of the visible world.
func to_edge(o: Vector2, d: Vector2) -> float:
	var t := INF
	if d.x > 1e-6: t = minf(t, (world.end.x - o.x) / d.x)
	elif d.x < -1e-6: t = minf(t, (world.position.x - o.x) / d.x)
	if d.y > 1e-6: t = minf(t, (world.end.y - o.y) / d.y)
	elif d.y < -1e-6: t = minf(t, (world.position.y - o.y) / d.y)
	return maxf(t, 0.0) if t < INF else 1.0


# ------------------------------------------------------------------ reset chip

func _draw_chip() -> void:
	if not navigable or not is_view_moved():
		_chip = Rect2()
		return
	var f := font()
	var label := "⟲ Reset view  ×%s" % TweakFormat.n(snappedf(zoom, 0.1))
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12.0
	_chip = Rect2(size.x - w - 6.0, 6.0, w, 18.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.1, 0.14, 0.85)
	sb.border_color = Color(1, 1, 1, 0.3)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	_chip_layer.draw_style_box(sb, _chip)
	_chip_layer.draw_string(f, _chip.position + Vector2(6, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
