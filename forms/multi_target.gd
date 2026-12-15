@tool
class_name TwkMultiTarget
extends RefCounted
## One TwkParamForm over several objects of the same class (form.targets):
##
##   form.targets = [a, b, c]       # no schema: TwkParam.auto_all(a)
##   # or a schema written for the first one: form.schema = func(): return [TwkParam.num(a, &"speed")]
##
## Rows of targets[0] edit every target: a row whose values differ shows "—" (click it
## to edit anyway), and an edit writes all of them in one undo step. Lists of the
## first target are left out (edit them one object at a time).

## Shown in place of the widgets while the targets' values differ.
const MIXED := "—"


## `objs` cleaned up for form.targets: objects of the first one's class (and script),
## each once. Others are dropped with a warning.
static func checked(objs: Array) -> Array:
	var out: Array = []
	for o in objs:
		if not (o is Object and is_instance_valid(o)):
			push_warning("Tweakbench: form.targets: %s is not an object" % [o])
		elif out.has(o):
			continue
		elif not out.is_empty() and not same_class(out[0], o):
			push_warning("Tweakbench: form.targets: %s is not of the class of %s, left out" % [o, out[0]])
		else:
			out.append(o)
	return out


## Same engine class and same script.
static func same_class(a: Object, b: Object) -> bool:
	return a.get_class() == b.get_class() and a.get_script() == b.get_script()


## True when the form edits several objects through `target` (its first target).
static func fans_out(form: TwkParamForm, target: Object) -> bool:
	return form.targets.size() > 1 and target != null and target == form.targets[0]


## The objects an edit of `target` writes: every form target, or just `target`.
static func fan(form: TwkParamForm, target: Object) -> Array:
	return form.targets if fans_out(form, target) else [target]


## `v` for the i-th written object: arrays / dictionaries copied so targets don't share them.
static func value_for(v: Variant, i: int) -> Variant:
	return v.duplicate() if i > 0 and (v is Array or v is Dictionary) else v


## Do the targets hold different values for p.prop?
static func is_mixed(form: TwkParamForm, p: TwkParam) -> bool:
	if not fans_out(form, p.target):
		return false
	var first: Variant = p.target.get(p.prop)
	return form.targets.any(func(o: Object) -> bool: return not TwkParamForm.same(o.get(p.prop), first))


## The form's params: its schema, else every export of the first target; with several
## targets, lists of the first target become a note.
static func schema_of(form: TwkParamForm) -> Array:
	var params: Array = []
	if form.schema.is_valid():
		params = form.schema.call()
	elif not form.targets.is_empty():
		params = TwkParam.auto_all(form.targets[0])
	if form.targets.size() < 2:
		return params
	return params.map(func(p: TwkParam) -> TwkParam:
		if p == null or p.kind != &"list" or not fans_out(form, p.target):
			return p
		var shown := p.label if p.label != "" else String(p.prop).capitalize()
		return TwkParam.note("%s: edit one object at a time (%d selected)" % [shown, form.targets.size()]))


## After a build: a "—" button on every row of the first target, shown while mixed.
static func decorate(form: TwkParamForm) -> void:
	if form.targets.size() < 2:
		return
	for r: Dictionary in form._rows:
		var p: TwkParam = r.p
		if not fans_out(form, p.target):
			continue
		var h: HBoxContainer = null
		for c in r.slot.get_children():
			if c is HBoxContainer:
				h = c
				break
		if h == null or h.get_child_count() == 0:
			continue
		_add_mixed(form, p, h)


static func _add_mixed(form: TwkParamForm, p: TwkParam, h: HBoxContainer) -> void:
	var has_label := h.get_child(0) is Label
	var b := Button.new()
	b.text = MIXED if has_label else "%s  %s" % [MIXED, p.label]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	h.add_child(b)
	h.move_child(b, 1 if has_label else 0)
	var state := {"open": false, "hidden": []}
	var close := func() -> void:  # hide the widgets, remember which were shown
		for i in h.get_child_count():
			var c := h.get_child(i) as Control
			if c and c != b and not (has_label and i == 0) and c.visible:
				c.visible = false
				state.hidden.append(c)
	var show_widgets := func() -> void:
		for c: Control in state.hidden:
			if is_instance_valid(c):
				c.visible = true
		state.hidden = []
	b.pressed.connect(func() -> void:
		state.open = true
		b.visible = false
		show_widgets.call())
	form.on_refresh(func() -> void:
		if not is_instance_valid(b):
			return
		var mixed := is_mixed(form, p)
		if not mixed:
			state.open = false
		var hide_widgets: bool = mixed and not state.open
		b.visible = hide_widgets
		b.tooltip_text = "Values differ, click to set them all:\n" + values_text(form, p) if mixed else ""
		if hide_widgets:
			close.call()
		elif not hide_widgets and not state.hidden.is_empty():
			show_widgets.call())


## "name: value" per target (at most 8 lines), for the mixed tooltip.
static func values_text(form: TwkParamForm, p: TwkParam) -> String:
	var lines := PackedStringArray()
	for i in mini(form.targets.size(), 8):
		var o: Object = form.targets[i]
		var n := "#%d" % (i + 1)
		if o is Node:
			n = String(o.name)
		elif o is Resource and o.resource_name != "":
			n = o.resource_name
		elif o is Resource and o.resource_path != "":
			n = o.resource_path.get_file()
		lines.append("%s: %s" % [n, TwkParamForm.fmt_value(o.get(p.prop))])
	if form.targets.size() > 8:
		lines.append("… %d more" % (form.targets.size() - 8))
	return "\n".join(lines)
