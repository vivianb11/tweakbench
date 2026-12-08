@tool
class_name TwkFormat
extends RefCounted
## Number / unit formatting shared by every tool window, form and graph.
## Units are StringNames ( &"s", &"km", &"deg"… ). Add one with `register_unit`.

## unit id -> [suffix shown in spin boxes, formatter Callable(float) -> String]
static var _units: Dictionary = {}


static func _ensure() -> void:
	if not _units.is_empty():
		return
	register_unit(&"", "", func(v: float) -> String: return n(v))
	register_unit(&"s", " s", dur)
	register_unit(&"days", " days", func(v: float) -> String: return "%s days" % n(v))
	register_unit(&"km", " km", km)
	register_unit(&"deg", "°", func(v: float) -> String: return "%s°" % n(v))
	register_unit(&"x", " ×", func(v: float) -> String: return "× %s" % n(v))
	register_unit(&"pct", " %", func(v: float) -> String: return "%s %%" % n(v))
	register_unit(&"m", " m", func(v: float) -> String: return "%s m" % n(v))


## Adds (or replaces) a unit usable by TwkParam.unit() and TwkFormat.value().
static func register_unit(id: StringName, suffix: String, formatter: Callable) -> void:
	_units[id] = [suffix, formatter]
	_hook_exit()


## A formatter may be a lambda of another script. Still held in this static var when
## scripts unload at exit, it crashes Godot: drop every unit when the tree closes
## (the built-in ones come back on next use).
static func _hook_exit() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null or tree.root.tree_exiting.is_connected(_on_tree_exit):
		return
	tree.root.tree_exiting.connect(_on_tree_exit)


static func _on_tree_exit() -> void:
	_units.clear()


static func suffix(unit: StringName) -> String:
	_ensure()
	return _units[unit][0] if _units.has(unit) else " " + String(unit)


static func value(v: float, unit: StringName) -> String:
	_ensure()
	return _units[unit][1].call(v) if _units.has(unit) else "%s %s" % [n(v), unit]


## Short number: 3 significant-ish digits, no trailing zeros.
static func n(v: float) -> String:
	if is_nan(v) or is_inf(v):
		return "?"
	if absf(v) < 1e-9:
		v = 0.0
	var a := absf(v)
	var s := "%.0f" % v if a >= 100.0 else ("%.1f" % v if a >= 10.0 else "%.2f" % v)
	if s.contains("."):
		s = s.rstrip("0").trim_suffix(".")
	return s


## Real-time duration with a readable unit.
static func dur(s: float) -> String:
	if is_nan(s):
		return "?"
	var a := absf(s)
	if a < 90.0:
		return "%s s" % n(s)
	if a < 5400.0:
		return "%s min" % n(s / 60.0)
	if a < 172800.0:
		return "%s h" % n(s / 3600.0)
	return "%s days" % n(s / 86400.0)


## Short duration for tuning values: "350 ms", "2.5 s", "3 min".
static func sec(s: float) -> String:
	if is_nan(s) or is_inf(s):
		return "?"
	if s >= 90.0:
		return "%s min" % n(s / 60.0)
	return "%d ms" % int(round(s * 1000.0)) if s < 1.0 else "%s s" % n(s)


## Fraction of a day as a duration on the 24 h local clock.
static func local(frac: float) -> String:
	var m := int(round(frac * 1440.0))
	return "%d h %02d" % [m / 60, m % 60] if m >= 60 else "%d min" % m


## Day progress (0..1) as a 24 h clock "HH:MM".
static func clock(progress: float) -> String:
	var m := int(floor(fposmod(progress, 1.0) * 1440.0)) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


static func km(v: float) -> String:
	if is_nan(v):
		return "?"
	if v >= 1.0e7:
		return "%s M km (%s AU)" % [n(v / 1.0e6), n(v / 1.496e8)]
	if v >= 1.0e4:
		return "%s k km" % n(v / 1000.0)
	return "%s km" % n(v)
