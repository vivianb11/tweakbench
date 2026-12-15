@tool
class_name TwkValidation
extends RefCounted
## Validation results shown on forms, page lists and track views.
## A result is an Array of issues: [{prop, level: &"error" | &"warning", msg}].
##
##   form.validate_fn = func(target) -> Array:
##       return [{"prop": &"speed", "level": &"error", "msg": "Must be > 0"}] if target.speed <= 0 else []
##   # rows get an icon + the message as tooltip, sections a count; rerun after each edit.
##   page_list.set_validation(&"tier_3", issues)        # badge "⚠ 2"
##   track_view.set_validation(&"speed", &"s2", issues)  # warning / error look on the step

const ERROR := &"error"
const WARNING := &"warning"
const COLORS := {&"error": Color(1.0, 0.42, 0.38), &"warning": Color(1.0, 0.75, 0.3)}
const ICONS := {&"error": "⛔", &"warning": "⚠"}


## The worst level among issues (&"error", &"warning" or &"" when none).
static func worst(issues: Array) -> StringName:
	var w: StringName = &""
	for i: Dictionary in issues:
		var l: StringName = i.get("level", WARNING)
		if l == ERROR:
			return ERROR
		w = WARNING
	return w


## "⚠ 2"-style summary ("" when no issue).
static func summary(issues: Array) -> String:
	var w := worst(issues)
	return "" if w == &"" else "%s %d" % [ICONS[w], issues.size()]


static func messages(issues: Array) -> String:
	return "\n".join(PackedStringArray(issues.map(func(i: Dictionary) -> String:
		return "%s %s" % [ICONS.get(i.get("level", WARNING), "⚠"), i.get("msg", "")])))


## Runs form.validate_fn on every target of the form's rows: [{target, prop, level, msg}].
static func run(form: TwkParamForm, rows: Array) -> Array:
	var out: Array = []
	if not form.validate_fn.is_valid():
		return out
	var seen := {}
	for r: Dictionary in rows:
		var target: Object = r.p.target
		if target == null or seen.has(target):
			continue
		seen[target] = true
		var res: Variant = form.validate_fn.call(target)
		if not res is Array:
			push_warning("Tweakbench: validate_fn must return an Array (got %s)" % res)
			continue
		for i in res:
			if i is Dictionary:
				var issue: Dictionary = (i as Dictionary).duplicate()
				issue.target = target
				out.append(issue)
	return out


## The ⚠ / ⛔ marker at the end of a row (refreshed with the form).
static func add_row_marker(form: TwkParamForm, h: HBoxContainer, p: TwkParam) -> void:
	var l := Label.new()
	l.visible = false
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	h.add_child(l)
	form.on_refresh(func() -> void:
		if not is_instance_valid(l):
			return
		var issues := form.issues_for(p.target, p.prop)
		var w := worst(issues)
		l.visible = w != &""
		if l.visible:
			l.text = ICONS[w]
			l.add_theme_color_override(&"font_color", COLORS[w])
			l.tooltip_text = messages(issues))


## The issue count of a section, after its title.
static func add_section_marker(form: TwkParamForm, slot: Control, section_index: int) -> void:
	var head: Control = null
	for c in slot.find_children("*", "HBoxContainer", true, false):
		head = c
		break
	var l := Label.new()
	l.visible = false
	l.add_theme_font_size_override(&"font_size", 12)
	(head if head else slot).add_child(l)
	form.on_refresh(func() -> void:
		if not is_instance_valid(l):
			return
		var issues := form.section_issues(section_index)
		l.visible = not issues.is_empty()
		if l.visible:
			l.text = summary(issues)
			l.add_theme_color_override(&"font_color", COLORS[worst(issues)])
			l.tooltip_text = messages(issues))
