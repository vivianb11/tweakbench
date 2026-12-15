@tool
class_name TwkParamForm
extends VBoxContainer
## Builds an editable form from a schema: Callable() -> Array[TwkParam].
## Works in the editor (undo/redo, EditorSpinSlider) and at runtime (plain widgets).
##
##   var form := TwkParamForm.new()
##   form.undo_redo = plugin.get_undo_redo()       # optional
##   form.style = TwkFormStyle.cards()              # optional look (default: flat)
##   form.schema = func() -> Array: return [TwkParam.auto(cfg, &"gain_per_second")]
##   form.edited.connect(func(_o, _p): cfg.emit_changed())
##   add_child(form)
##
## New widget kinds: TwkParamForm.register_widget(&"vec2", func(form, p, slot): ...)
## A builder adds its controls to `slot` (use form.row / form.add_hint / form.add_reset /
## form.commit) and registers a refresh Callable with form.on_refresh().

## A value was changed by the user (also fires on undo / redo).
signal edited(target: Object, prop: StringName)

const ACCENT := TwkFormStyle.ACCENT
const HINT_COLOR := TwkFormStyle.HINT

## kind -> Callable(form: TwkParamForm, p: TwkParam, slot: VBoxContainer)
static var _builders: Dictionary = {}

var schema := Callable()
var undo_redo: Object
var style: TwkFormStyle = TwkFormStyle.new()
## Prefix of undo action names.
var action_prefix := "Edit"
## Tool id under which UI state (folded sections / items) is kept across sessions
## (TwkLayoutState). Empty: remembered while the form lives.
var state_key := ""
## "Changes only": hide rows still at their neutral value; "+ Add field" shows one,
## ✕ on a row resets it to neutral and hides it. Toggling it is not an edit.
var only_changed := false:
	set(v):
		if v == only_changed:
			return
		only_changed = v
		if is_inside_tree():
			rebuild()
## Several objects of one class edited at once (TwkMultiTarget): rows of targets[0]
## write them all in one undo step, differing values show "—". No schema: every
## export of targets[0]. [] = off.
var targets: Array = []:
	set(v):
		targets = TwkMultiTarget.checked(v)
		if is_inside_tree():
			rebuild()
## Callable(target, prop) -> neutral value (default: the property's script default).
var neutral_fn := Callable()
## only_changed: show "N fields changed" above the form.
var show_changed_count := true
## Callable(target) -> [{prop, level: &"error" | &"warning", msg}], run on every target
## of the form after each edit: rows get a marker, sections a count (TwkValidation).
var validate_fn := Callable()

var _refreshers: Array[Callable] = []
var _updating := false
## fold id -> open
var _folds := {}
var _fold_arrow: Button
## "<target id>:<prop>" -> last value before "Keep" was ticked (optional rows)
var _kept := {}
## only_changed: "<target id>:<prop>" of rows shown although neutral
var _revealed := {}
## [{p, slot, section}] value rows of the last build
var _rows: Array = []
## [{title, slot, body}] sections of the last build
var _sections: Array = []
var _count_label: Label
## [{target, prop, level, msg}] of the last validation
var _issues: Array = []


static func register_widget(kind: StringName, builder: Callable) -> void:
	_builders[kind] = builder


static func _ensure_builtins() -> void:
	if _builders.has(&"num"):
		return
	register_widget(&"num", TwkFormWidgets.build_num)
	register_widget(&"bool", TwkFormWidgets.build_bool)
	register_widget(&"enum", TwkFormWidgets.build_enum)
	register_widget(&"pick", TwkFormWidgets.build_pick)
	register_widget(&"flags", TwkFormWidgets.build_flags)
	register_widget(&"color", TwkFormWidgets.build_color)
	register_widget(&"text", TwkFormWidgets.build_text)
	register_widget(&"text_multi", TwkFormWidgets.build_text_multi)
	register_widget(&"resource", TwkResourceField.build)
	register_widget(&"vec3", TwkFormWidgets.build_vec3)
	register_widget(&"section", TwkFormWidgets.build_section)
	register_widget(&"sub", TwkFormWidgets.build_sub)
	register_widget(&"note", TwkFormWidgets.build_note)
	register_widget(&"info", TwkFormWidgets.build_info)
	register_widget(&"button", TwkFormWidgets.build_button)
	register_widget(&"list", TwkListField.build)


func _ready() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	if get_child_count() == 0:
		rebuild()


# ------------------------------------------------------------------ public API

func rebuild() -> void:
	_ensure_builtins()
	if style.separation >= 0:
		add_theme_constant_override(&"separation", style.separation)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_refreshers.clear()
	_rows.clear()
	_sections.clear()
	_count_label = null
	if only_changed:
		_add_changed_header()
	add_params(self, TwkMultiTarget.schema_of(self))
	TwkMultiTarget.decorate(self)
	if only_changed:
		on_refresh(_update_sections)
	_issues = TwkValidation.run(self, _rows)
	refresh()


## Re-reads every value and hint (call after the data changed elsewhere).
func refresh() -> void:
	_updating = true
	for r in _refreshers:
		r.call()
	_updating = false


## True while refresh() runs (widgets must not commit then).
func is_updating() -> bool:
	return _updating


func add_params(parent: Control, params: Array) -> void:
	var into := parent
	for p in params:
		if p == null:
			continue
		var slot := VBoxContainer.new()
		slot.size_flags_horizontal = SIZE_EXPAND_FILL
		# A section starts at the top level again, and may open a container (card).
		(parent if p.kind == &"section" else into).add_child(slot)
		if p.kind == &"section":
			_fold_arrow = null
			var c := style.build_section(self, p, slot)
			into = c if c else parent
			if p.data.get("foldable", false):
				into = _make_fold_body(p, slot, into)
			_sections.append({"title": p.label, "slot": slot, "body": into if into != parent else null,
					"fold": _fold_id(p) if p.data.get("foldable", false) else ""})
			if validate_fn.is_valid():
				TwkValidation.add_section_marker(self, slot, _sections.size() - 1)
		else:
			var b: Callable = _builders.get(p.kind, Callable())
			if b.is_valid():
				b.call(self, p, slot)
			else:
				var l := Label.new()
				l.text = "[no widget for kind '%s']" % p.kind
				slot.add_child(l)
		var tracked := only_changed and is_value_param(p)
		if is_value_param(p):
			_rows.append({"p": p, "slot": slot, "section": _sections.size() - 1})
		if p.visible_fn.is_valid() or tracked:
			var fn: Callable = p.visible_fn
			on_refresh(func() -> void:
				if is_instance_valid(slot):
					slot.visible = (not fn.is_valid() or fn.call()) and (not tracked or _row_shown(p)))


# ------------------------------------------------------------------ validation

## Issues of the last validation: [{target, prop, level, msg}].
func issues() -> Array:
	return _issues


func issues_for(target: Object, prop: StringName) -> Array:
	return _issues.filter(func(i: Dictionary) -> bool: return i.target == target and StringName(i.get("prop", &"")) == prop)


## Issues of the rows in section `index` (in build order).
func section_issues(index: int) -> Array:
	var out: Array = []
	for r: Dictionary in _rows:
		if r.section == index:
			out.append_array(issues_for(r.p.target, r.p.prop))
	return out


## Runs validate_fn again and refreshes the markers.
func validate() -> void:
	_issues = TwkValidation.run(self, _rows)
	refresh()


# ------------------------------------------------------------------ changes only

## A row editing a value (not a section, note, button…).
static func is_value_param(p: TwkParam) -> bool:
	return p.target != null and p.prop != &"" and not p.kind in [&"section", &"sub", &"note", &"info", &"button"]


## The neutral value of a field (neutral_fn, else the script default).
func neutral_value(target: Object, prop: StringName) -> Variant:
	if neutral_fn.is_valid():
		return neutral_fn.call(target, prop)
	var sc := target.get_script() as Script if target else null
	return sc.get_property_default_value(prop) if sc else null


func is_neutral(p: TwkParam) -> bool:
	return same(p.get_value(), neutral_value(p.target, p.prop))


## Number of rows away from their neutral value (only_changed mode).
func changed_count() -> int:
	return _rows.filter(func(r: Dictionary) -> bool: return not is_neutral(r.p)).size()


## Fields hidden because neutral: [{id, title, section}] (id for reveal()).
func hidden_fields() -> Array:
	var out := []
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		if not _row_shown(r.p) and (not r.p.visible_fn.is_valid() or r.p.visible_fn.call()):
			out.append({"id": i, "title": r.p.label, "section": _sections[r.section].title if r.section >= 0 else ""})
	return out


## Shows a hidden neutral row (from hidden_fields()) and focuses it.
func reveal(id: int) -> void:
	if id < 0 or id >= _rows.size():
		return
	var r: Dictionary = _rows[id]
	_revealed[_row_key(r.p)] = true
	refresh()
	var focus := _first_focusable(r.slot)
	if focus:
		(func() -> void:
			if is_instance_valid(focus) and focus.is_inside_tree():
				focus.grab_focus()).call_deferred()


## ✕ of a row: back to neutral (undoable) and hidden.
func remove_field(p: TwkParam) -> void:
	_revealed.erase(_row_key(p))
	var nv: Variant = neutral_value(p.target, p.prop)
	if same(p.get_value(), nv):
		refresh()
	else:
		commit_many(p.target, {p.prop: nv}, "Remove " + p.label)


func _row_key(p: TwkParam) -> String:
	return "%d:%s" % [p.target.get_instance_id(), p.prop]


func _row_shown(p: TwkParam) -> bool:
	return not only_changed or _revealed.has(_row_key(p)) or not is_neutral(p)


func _add_changed_header() -> void:
	var h := HBoxContainer.new()
	_count_label = Label.new()
	_count_label.add_theme_color_override(&"font_color", HINT_COLOR)
	_count_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_count_label.visible = show_changed_count
	h.add_child(_count_label)
	var add := Button.new()
	add.text = "+ Add field"
	add.tooltip_text = "Show a field still at its neutral value"
	add.pressed.connect(func() -> void:
		TwkFieldPicker.open(add, hidden_fields(), func(id: Variant) -> void: reveal(int(id))))
	h.add_child(add)
	add_child(h)


func _update_sections() -> void:
	for i in _sections.size():
		var rows := _rows.filter(func(r: Dictionary) -> bool: return r.section == i)
		var any := rows.is_empty() or rows.any(func(r: Dictionary) -> bool: return is_instance_valid(r.slot) and r.slot.visible)
		var s: Dictionary = _sections[i]
		if is_instance_valid(s.slot):
			s.slot.visible = any
		var body: Control = s.body
		if body and is_instance_valid(body) and not s.slot.is_ancestor_of(body):
			body.visible = any and (s.fold == "" or fold_open(s.fold))
	if _count_label:
		var n := changed_count()
		_count_label.text = "%d field%s changed" % [n, "" if n == 1 else "s"]


func _first_focusable(n: Node) -> Control:
	for c in n.find_children("*", "Control", true, false):
		if (c as Control).focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree():
			return c
	return null


# ------------------------------------------------------------------ folding

## Is the fold `id` open? (`default_open` until the user toggles it.)
func fold_open(id: String, default_open := true) -> bool:
	if _folds.has(id):
		return _folds[id]
	return bool(TwkLayoutState.get_value(state_key, "fold:" + id, default_open))


func set_fold_open(id: String, open: bool) -> void:
	_folds[id] = open
	TwkLayoutState.set_value(state_key, "fold:" + id, open)


## The ▾ / ▸ arrow of a foldable section; styles put it in their header.
func fold_button(p: TwkParam) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.tooltip_text = "Fold / unfold"
	b.button_pressed = fold_open(_fold_id(p), p.data.get("fold_default", true))
	b.text = "▾" if b.button_pressed else "▸"
	_fold_arrow = b
	return b


## Links an arrow to a body that shows / hides with it.
func bind_fold(arrow: Button, body: Control, id: String) -> void:
	body.visible = arrow.button_pressed
	arrow.toggled.connect(func(on: bool) -> void:
		arrow.text = "▾" if on else "▸"
		body.visible = on
		set_fold_open(id, on))


func _fold_id(p: TwkParam) -> String:
	return "%s:%s" % [p.kind, p.label]


func _make_fold_body(p: TwkParam, slot: Control, into: Control) -> Control:
	if _fold_arrow == null:  # a style that doesn't place the arrow: put it above
		slot.add_child(fold_button(p))
		slot.move_child(_fold_arrow, 0)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	into.add_child(body)
	bind_fold(_fold_arrow, body, _fold_id(p))
	_fold_arrow = null
	return body


func on_refresh(fn: Callable) -> void:
	_refreshers.append(fn)


## Labelled row (label column + widget area). Returns the row to add the widget to.
func row(slot: Control, p: TwkParam) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = p.label
	l.tooltip_text = p.tooltip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.custom_minimum_size.x = style.label_width
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(l)
	slot.add_child(h)
	if p.data.has("optional"):
		_add_keep_toggle(h, p)
	if is_value_param(p):
		h.gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				TwkMenu.popup(h, h.get_screen_position() + mb.position, row_menu(p))
				h.accept_event())
	return h


## Right-click menu of a row: copy / paste its value.
func row_menu(p: TwkParam) -> Array:
	return [
		{"label": "Copy %s" % p.label, "action": func() -> void: TwkClipboard.copy_value(p.target, p.prop)},
		{"label": "Paste", "action": func() -> void: TwkClipboard.paste_value(self, p.target, p.prop),
				"disabled": not TwkClipboard.has_value_for(p.target, p.prop)},
	]


## optional(): the "Keep" toggle; while ticked, the row's widgets are hidden.
func _add_keep_toggle(h: HBoxContainer, p: TwkParam) -> void:
	var opt: Dictionary = p.data.optional
	var sentinel: Variant = opt.sentinel
	var key := "%d:%s" % [p.target.get_instance_id() if p.target else 0, p.prop]
	var keep := CheckBox.new()
	keep.text = opt.keep_label
	keep.tooltip_text = "Ticked: not set here (%s)" % fmt_value(sentinel)
	keep.focus_mode = Control.FOCUS_NONE
	h.add_child(keep)
	keep.toggled.connect(func(on: bool) -> void:
		if on:
			_kept[key] = p.get_value()
			commit(p.target, p.prop, sentinel, p.label)
			return
		var v: Variant = _kept.get(key)
		for candidate in [opt.initial, p.default_value(), type_convert(0, typeof(sentinel))]:
			if v != null and not same(v, sentinel):
				break
			v = candidate
		commit(p.target, p.prop, v, p.label))
	on_refresh(func() -> void:
		if not is_instance_valid(keep):
			return
		var kept := same(p.get_value(), sentinel)
		keep.set_pressed_no_signal(kept)
		for i in range(1, h.get_child_count()):
			var c := h.get_child(i) as Control
			if c and c != keep:
				c.visible = not kept)


## Grey derived-value line under a widget, fed by p.hint_fn.
func add_hint(slot: Control, p: TwkParam) -> void:
	if not p.hint_fn.is_valid():
		return
	var hint := Label.new()
	hint.add_theme_color_override(&"font_color", HINT_COLOR)
	hint.add_theme_font_size_override(&"font_size", 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 200
	slot.add_child(hint)
	var fn := p.hint_fn
	on_refresh(func() -> void:
		if is_instance_valid(hint):
			hint.text = str(fn.call())
			hint.visible = hint.text != "")


## "Reset" arrow at the end of a row, visible only while the value differs.
## `get_default` () -> {prop: value} (default: the script default of p.prop).
## `describe` (defaults: Dictionary) -> String customises the tooltip.
func add_reset(h: HBoxContainer, p: TwkParam, get_default := Callable(), what := "default", describe := Callable()) -> void:
	if validate_fn.is_valid() and is_value_param(p):
		TwkValidation.add_row_marker(self, h, p)
	if only_changed and is_value_param(p):
		var x := Button.new()
		x.text = "✕"
		x.flat = true
		x.focus_mode = Control.FOCUS_NONE
		x.tooltip_text = "Remove: back to its neutral value"
		x.pressed.connect(remove_field.bind(p))
		h.add_child(x)
	if not style.reset_buttons or not p.resettable or p.target == null:
		return
	var props: Array = [p.prop]
	if not get_default.is_valid():
		get_default = func() -> Dictionary:
			var dv: Variant = p.default_value()
			return {} if dv == null else {p.prop: dv}
	else:
		props = get_default.call().keys()
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		b.icon = Engine.get_singleton(&"EditorInterface").get_editor_theme().get_icon(&"Reload", &"EditorIcons")
	else:
		b.text = "↺"
	b.custom_minimum_size = Vector2(24, 0)
	b.pressed.connect(func() -> void:
		var d: Dictionary = get_default.call()
		if not d.is_empty():
			commit_many(p.target, d, "Reset " + p.label))
	h.add_child(b)
	var suffix := TwkFormat.suffix(p.unit_id)
	on_refresh(func() -> void:
		if not is_instance_valid(b):
			return
		var d: Dictionary = get_default.call()
		var differs := false
		var shown := PackedStringArray()
		for k in props:
			if d.has(k):
				if TwkMultiTarget.fan(self, p.target).any(func(o: Object) -> bool: return not same(o.get(k), d[k])):
					differs = true
				shown.append(fmt_value(d[k]) + (suffix if d[k] is float or d[k] is int else ""))
		b.modulate.a = 1.0 if differs else 0.0  # keeps its slot: no layout jump
		b.disabled = not differs
		b.tooltip_text = "Reset to %s: %s" % [what, describe.call(d) if describe.is_valid() else ", ".join(shown)])


## Writes a value with undo/redo (when available) and notifies.
func commit(target: Object, prop: StringName, v: Variant, label: String, rebuild_after := false) -> void:
	if _updating or target == null:
		return
	var old: Variant = target.get(prop)
	if typeof(old) == TYPE_INT and typeof(v) == TYPE_FLOAT:
		v = int(round(v))
	if TwkMultiTarget.fan(self, target).all(func(o: Object) -> bool:
			return typeof(o.get(prop)) == typeof(v) and o.get(prop) == v and not (v is Array)):
		return
	_commit(target, {prop: v}, label, rebuild_after, UndoRedo.MERGE_DISABLE if rebuild_after else UndoRedo.MERGE_ENDS)


## Several properties in one undo step (used by reset).
func commit_many(target: Object, values: Dictionary, label: String, rebuild_after := false) -> void:
	if _updating or target == null or values.is_empty():
		return
	_commit(target, values, label, rebuild_after, UndoRedo.MERGE_DISABLE)


func _commit(target: Object, values: Dictionary, label: String, rebuild_after: bool, mode: int) -> void:
	var first: StringName = values.keys()[0]
	if undo_redo:
		if undo_redo.get_class() == "EditorUndoRedoManager":  # (class absent at runtime)
			undo_redo.create_action("%s: %s" % [action_prefix, label], mode, target)
		else:
			undo_redo.create_action("%s: %s" % [action_prefix, label], mode)
		var objs := TwkMultiTarget.fan(self, target)
		for i in objs.size():
			for k in values:
				undo_redo.add_do_property(objs[i], k, TwkMultiTarget.value_for(values[k], i))
				undo_redo.add_undo_property(objs[i], k, objs[i].get(k))
		if undo_redo.get_class() == "EditorUndoRedoManager":
			undo_redo.add_do_method(self, &"_after_change", target, first, rebuild_after)
			undo_redo.add_undo_method(self, &"_after_change", target, first, rebuild_after)
		else:  # runtime UndoRedo takes a single Callable
			undo_redo.add_do_method(_after_change.bind(target, first, rebuild_after))
			undo_redo.add_undo_method(_after_change.bind(target, first, rebuild_after))
		undo_redo.commit_action()
	else:
		var objs := TwkMultiTarget.fan(self, target)
		for i in objs.size():
			for k in values:
				objs[i].set(k, TwkMultiTarget.value_for(values[k], i))
		_after_change(target, first, rebuild_after)


func _after_change(target: Object, prop: StringName, rebuild_after: bool) -> void:
	for o in TwkMultiTarget.fan(self, target):
		edited.emit(o, prop)
	_issues = TwkValidation.run(self, _rows)
	if not is_inside_tree():
		return
	if rebuild_after:
		rebuild.call_deferred()
	else:
		refresh()


## Spin slider: EditorSpinSlider in the editor, SpinBox at runtime.
func make_spin(p: TwkParam) -> Range:
	var s: Range
	if Engine.is_editor_hint() and ClassDB.class_exists(&"EditorSpinSlider"):
		s = ClassDB.instantiate(&"EditorSpinSlider")
		s.set(&"suffix", TwkFormat.suffix(p.unit_id))
	else:
		s = SpinBox.new()
		(s as SpinBox).suffix = TwkFormat.suffix(p.unit_id).strip_edges()
	s.min_value = p.min_value
	s.max_value = p.max_value
	s.step = p.step_value
	s.allow_greater = p.allow_greater
	s.allow_lesser = p.allow_lesser
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	# Right-click / Escape while dragging puts the value back (Blender style).
	TwkDragCancel.attach(s)
	return s


static func same(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT or typeof(b) == TYPE_FLOAT:
		return (typeof(a) in [TYPE_FLOAT, TYPE_INT]) and (typeof(b) in [TYPE_FLOAT, TYPE_INT]) and is_equal_approx(float(a), float(b))
	if a is Vector3 and b is Vector3:
		return (a as Vector3).is_equal_approx(b)
	if a is Color and b is Color:
		return (a as Color).is_equal_approx(b)
	return a == b


static func fmt_value(v: Variant) -> String:
	if v is float:
		return TwkFormat.n(v)
	if v is bool:
		return "on" if v else "off"
	if v is Vector3:
		return "(%s, %s, %s)" % [TwkFormat.n(v.x), TwkFormat.n(v.y), TwkFormat.n(v.z)]
	if v is PackedStringArray or v is Array:
		return "[%s]" % ", ".join(PackedStringArray(Array(v).map(func(x): return str(x)))) if not v.is_empty() else "none"
	if v is StringName or v is String:
		return "\"%s\"" % v if str(v) != "" else "none"
	return str(v)
