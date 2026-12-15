@tool
class_name TwkChart
extends TwkGraph
## Line, step and bar charts on a TwkGraph (zoom / pan / reset come with it).
##
##   var c := TwkChart.new()
##   c.y_unit = &"m/s"
##   c.add_series("Speed", [5.0, 5.5, 6.0, 7.2], Color.ORANGE)              # x = 0, 1, 2…
##   c.add_series("Cap", [Vector2(0, 6), Vector2(3, 6)], Color.GRAY, &"step")
##   c.set_categories(["Base", "T1", "T2", "T3"])                         # optional x labels
##   c.add_series("Cost", [0, 100, 250, 400], Color.CORNFLOWER_BLUE, &"bar")
##
## The view fits the data with round grid steps. Click a legend entry to hide its
## series. Hovering shows a vertical line and each series' value there. Values are
## formatted with TwkFormat (x_unit / y_unit).

## A series was shown / hidden from the legend.
signal series_toggled(series_name: String, shown: bool)

var x_unit: StringName = &""
var y_unit: StringName = &""
## Start the y axis at 0 when every value is positive.
var y_from_zero := true
## Tool id for TwkLayoutState (hidden series are remembered).
var state_key := ""

## [{name, points: PackedVector2Array, color, kind, hidden}]
var _series: Array = []
var _categories: Array = []
var _legend: Array = []  # [{rect, index}]
var _hover := Vector2.INF


func _init() -> void:
	super()
	navigable = true
	mouse_exited.connect(func() -> void:
		_hover = Vector2.INF
		queue_redraw())


## data: Array of numbers (x = index) or of Vector2. kind: &"line", &"step" or &"bar".
func add_series(series_name: String, data: Array, col: Color, kind: StringName = &"line") -> void:
	var pts := PackedVector2Array()
	for i in data.size():
		var v: Variant = data[i]
		if v is Vector2:
			pts.append(v)
		elif v is float or v is int:
			pts.append(Vector2(i, float(v)))
	var hidden := bool(TwkLayoutState.get_value(state_key, "hide:" + series_name, false))
	_series.append({"name": series_name, "points": pts, "color": col, "kind": kind, "hidden": hidden})
	queue_redraw()


func clear_series() -> void:
	_series.clear()
	queue_redraw()


## Category labels for x = 0, 1, 2… (instead of numbers).
func set_categories(cats: Array) -> void:
	_categories = cats.duplicate()
	queue_redraw()


func series_names() -> PackedStringArray:
	return PackedStringArray(_series.map(func(s: Dictionary) -> String: return s.name))


func set_series_shown(series_name: String, shown: bool) -> void:
	for s in _series:
		if s.name == series_name:
			s.hidden = not shown
			TwkLayoutState.set_value(state_key, "hide:" + series_name, not shown)
			series_toggled.emit(series_name, shown)
	queue_redraw()


func is_series_shown(series_name: String) -> bool:
	for s in _series:
		if s.name == series_name:
			return not s.hidden
	return false


## Value of a series at x (line: interpolated, step: last point at or before x,
## bar: the bar at round(x)); NAN outside its range.
func value_at(series_name: String, x: float) -> float:
	for s in _series:
		if s.name != series_name:
			continue
		var pts: PackedVector2Array = s.points
		if pts.is_empty() or x < pts[0].x - 0.5 or x > pts[pts.size() - 1].x + 0.5:
			return NAN
		if s.kind == &"bar":
			for p in pts:
				if is_equal_approx(p.x, roundf(x)):
					return p.y
			return NAN
		if x <= pts[0].x:
			return pts[0].y if s.kind == &"step" or is_equal_approx(x, pts[0].x) else NAN
		for i in range(1, pts.size()):
			if x <= pts[i].x:
				if s.kind == &"step":
					return pts[i].y if is_equal_approx(x, pts[i].x) else pts[i - 1].y
				return lerpf(pts[i - 1].y, pts[i].y, (x - pts[i - 1].x) / maxf(pts[i].x - pts[i - 1].x, 1e-9))
		return pts[pts.size() - 1].y if s.kind == &"step" else NAN
	return NAN


## World rect holding every shown series.
func data_rect() -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s in _series:
		if s.hidden:
			continue
		for p in s.points:
			lo = lo.min(p)
			hi = hi.max(p)
	if lo.x == INF:
		return Rect2(0, 0, 1, 1)
	if _has_bars() or not _categories.is_empty():
		lo.x -= 0.5
		hi.x += 0.5
	if y_from_zero and lo.y > 0.0:
		lo.y = 0.0
	var h := maxf(hi.y - lo.y, 1e-6)
	return Rect2(lo.x, lo.y, maxf(hi.x - lo.x, 1e-6), h * 1.1)


## A round grid step (1, 2 or 5 × 10^n) giving about `count` lines over `span`.
static func nice_step(span: float, count := 5) -> float:
	if span <= 0.0:
		return 1.0
	var raw := span / count
	var mag := pow(10.0, floorf(log(raw) / log(10.0)))
	for m in [1.0, 2.0, 5.0, 10.0]:
		if raw <= m * mag:
			return m * mag
	return 10.0 * mag


func _draw() -> void:
	var w := data_rect()
	fit(area(), w)
	var sx := 1.0 if not _categories.is_empty() else nice_step(world.size.x)
	_grid_lines(sx, nice_step(world.size.y))
	var bars := _series.filter(func(s: Dictionary) -> bool: return s.kind == &"bar" and not s.hidden)
	# bars first, lines on top
	var order := _series.filter(func(x: Dictionary) -> bool: return x.kind == &"bar") \
			+ _series.filter(func(x: Dictionary) -> bool: return x.kind != &"bar")
	for s in order:
		if s.hidden:
			continue
		match s.kind:
			&"bar":
				var n := bars.size()
				var k := bars.find(s)
				var bw := 0.8 / maxi(n, 1)
				for p in s.points:
					var x0: float = p.x - 0.4 + bw * k
					var a := map(Vector2(x0, 0.0))
					var b := map(Vector2(x0 + bw, p.y))
					draw_rect(Rect2(a, b - a).abs(), Color(s.color, 0.8))
			&"step":
				var pts := PackedVector2Array()
				for i in s.points.size():
					if i > 0:
						pts.append(Vector2(s.points[i].x, s.points[i - 1].y))
					pts.append(s.points[i])
				poly(pts, s.color)
			_:
				poly(s.points, s.color)
				for p in s.points:
					draw_circle(map(p), 3.0, s.color, true, -1.0, true)
	_draw_legend()
	_draw_hover()


func _grid_lines(sx: float, sy: float) -> void:
	var f := font()
	var x := ceilf(world.position.x / sx) * sx
	while x <= world.end.x:
		var a := map(Vector2(x, world.position.y))
		draw_line(a, Vector2(a.x, rect.position.y), C_GRID)
		var label := TwkFormat.value(x, x_unit)
		if not _categories.is_empty():
			var i := int(roundf(x))
			label = str(_categories[i]) if i >= 0 and i < _categories.size() and is_equal_approx(x, i) else ""
		draw_string(f, a + Vector2(-10, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXT * Color(1, 1, 1, 0.7))
		x += sx
	var y := ceilf(world.position.y / sy) * sy
	while y <= world.end.y:
		var b := map(Vector2(world.position.x, y))
		draw_line(b, Vector2(rect.end.x, b.y), C_GRID)
		draw_string(f, b + Vector2(-42, 4), TwkFormat.value(y, y_unit), HORIZONTAL_ALIGNMENT_RIGHT, 38, 10, C_TEXT * Color(1, 1, 1, 0.7))
		y += sy
	draw_line(map(Vector2(world.position.x, maxf(world.position.y, 0.0))), map(Vector2(world.end.x, maxf(world.position.y, 0.0))), C_AXIS)


func _draw_legend() -> void:
	_legend.clear()
	var f := font()
	var at := Vector2(rect.position.x + 8, rect.position.y + 6)
	for i in _series.size():
		var s: Dictionary = _series[i]
		var w := f.get_string_size(s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 22.0
		var r := Rect2(at, Vector2(w, 16))
		var a := 0.35 if s.hidden else 1.0
		draw_rect(Rect2(at + Vector2(2, 4), Vector2(10, 8)), Color(s.color, a))
		draw_string(f, at + Vector2(16, 12), s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_TEXT, a))
		_legend.append({"rect": r, "index": i})
		at.x += w + 8.0


func _draw_hover() -> void:
	if _hover == Vector2.INF or not rect.has_point(_hover):
		return
	var x := unmap(_hover).x
	if _has_bars() or not _categories.is_empty():
		x = roundf(x)
	var top := map(Vector2(x, world.end.y))
	var bottom := map(Vector2(x, world.position.y))
	draw_line(top, bottom, Color(1, 1, 1, 0.35), 1.0)
	var lines := PackedStringArray()
	var head := TwkFormat.value(x, x_unit)
	if not _categories.is_empty() and int(x) >= 0 and int(x) < _categories.size():
		head = str(_categories[int(x)])
	lines.append(head)
	for s in _series:
		if s.hidden:
			continue
		var v := value_at(s.name, x)
		if not is_nan(v):
			lines.append("%s: %s" % [s.name, TwkFormat.value(v, y_unit)])
	var f := font()
	var box := Vector2(0, 4 + lines.size() * 14)
	for l in lines:
		box.x = maxf(box.x, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12)
	var pos := Vector2(top.x + 8, rect.position.y + 24)
	if pos.x + box.x > rect.end.x:
		pos.x = top.x - 8 - box.x
	draw_rect(Rect2(pos, box), Color(0.08, 0.08, 0.11, 0.9))
	for i in lines.size():
		draw_string(f, pos + Vector2(6, 14 + i * 14), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE if i == 0 else C_TEXT)


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm:
		_hover = mm.position
		queue_redraw()
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		for e in _legend:
			if (e.rect as Rect2).has_point(mb.position):
				var s: Dictionary = _series[e.index]
				set_series_shown(s.name, s.hidden)
				accept_event()
				return
	super(event)


func _has_bars() -> bool:
	return _series.any(func(s: Dictionary) -> bool: return s.kind == &"bar")
