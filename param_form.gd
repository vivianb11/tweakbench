@tool
class_name KitParamForm
extends VBoxContainer
## Builds an editable form from a schema: Callable() -> Array[KitParam].
## Works in the editor (undo/redo, EditorSpinSlider) and at runtime (plain widgets).
##
##   var form := KitParamForm.new()
##   form.undo_redo = plugin.get_undo_redo()       # optional
##   form.style = KitFormStyle.cards()              # optional look (default: flat)
##   form.schema = func() -> Array: return [KitParam.auto(cfg, &"gain_per_second")]
##   form.edited.connect(func(_o, _p): cfg.emit_changed())
##   add_child(form)
##
## New widget kinds: KitParamForm.register_widget(&"vec2", func(form, p, slot): ...)
## A builder adds its controls to `slot` (use form.row / form.add_hint / form.add_reset /
## form.commit) and registers a refresh Callable with form.on_refresh().

## A value was changed by the user (also fires on undo / redo).
signal edited(target: Object, prop: StringName)

const ACCENT := KitFormStyle.ACCENT
const HINT_COLOR := KitFormStyle.HINT

## kind -> Callable(form: KitParamForm, p: KitParam, slot: VBoxContainer)
static var _builders: Dictionary = {}

var schema := Callable()
var undo_redo: Object
var style: KitFormStyle = KitFormStyle.new()
## Prefix of undo action names.
var action_prefix := "Edit"

var _refreshers: Array[Callable] = []
var _updating := false


static func register_widget(kind: StringName, builder: Callable) -> void:
	_builders[kind] = builder


static func _ensure_builtins() -> void:
	if _builders.has(&"num"):
		return
	register_widget(&"num", _build_num)
	register_widget(&"bool", _build_bool)
	register_widget(&"enum", _build_enum)
	register_widget(&"pick", _build_pick)
	register_widget(&"flags", _build_flags)
	register_widget(&"color", _build_color)
	register_widget(&"text", _build_text)
	register_widget(&"vec3", _build_vec3)
	register_widget(&"section", _build_section)
	register_widget(&"sub", _build_sub)
	register_widget(&"note", _build_note)
	register_widget(&"info", _build_info)
	register_widget(&"button", _build_button)
	register_widget(&"list", _build_list)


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
	if schema.is_valid():
		add_params(self, schema.call())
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
			var c := style.build_section(self, p, slot)
			into = c if c else parent
		else:
			var b: Callable = _builders.get(p.kind, Callable())
			if b.is_valid():
				b.call(self, p, slot)
			else:
				var l := Label.new()
				l.text = "[no widget for kind '%s']" % p.kind
				slot.add_child(l)
		if p.visible_fn.is_valid():
			var fn: Callable = p.visible_fn
			on_refresh(func() -> void:
				if is_instance_valid(slot):
					slot.visible = fn.call())


func on_refresh(fn: Callable) -> void:
	_refreshers.append(fn)


## Labelled row (label column + widget area). Returns the row to add the widget to.
func row(slot: Control, p: KitParam) -> HBoxContainer:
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
	return h


## Grey derived-value line under a widget, fed by p.hint_fn.
func add_hint(slot: Control, p: KitParam) -> void:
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
func add_reset(h: HBoxContainer, p: KitParam, get_default := Callable(), what := "default", describe := Callable()) -> void:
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
	var suffix := KitFormat.suffix(p.unit_id)
	on_refresh(func() -> void:
		if not is_instance_valid(b):
			return
		var d: Dictionary = get_default.call()
		var differs := false
		var shown := PackedStringArray()
		for k in props:
			if d.has(k):
				if not same(p.target.get(k), d[k]):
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
	if typeof(old) == typeof(v) and old == v and not (v is Array):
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
		for k in values:
			undo_redo.add_do_property(target, k, values[k])
			undo_redo.add_undo_property(target, k, target.get(k))
		undo_redo.add_do_method(self, &"_after_change", target, first, rebuild_after)
		undo_redo.add_undo_method(self, &"_after_change", target, first, rebuild_after)
		undo_redo.commit_action()
	else:
		for k in values:
			target.set(k, values[k])
		_after_change(target, first, rebuild_after)


func _after_change(target: Object, prop: StringName, rebuild_after: bool) -> void:
	edited.emit(target, prop)
	if not is_inside_tree():
		return
	if rebuild_after:
		rebuild.call_deferred()
	else:
		refresh()


## Spin slider: EditorSpinSlider in the editor, SpinBox at runtime.
func make_spin(p: KitParam) -> Range:
	var s: Range
	if Engine.is_editor_hint() and ClassDB.class_exists(&"EditorSpinSlider"):
		s = ClassDB.instantiate(&"EditorSpinSlider")
		s.set(&"suffix", KitFormat.suffix(p.unit_id))
	else:
		s = SpinBox.new()
		(s as SpinBox).suffix = KitFormat.suffix(p.unit_id).strip_edges()
	s.min_value = p.min_value
	s.max_value = p.max_value
	s.step = p.step_value
	s.allow_greater = p.allow_greater
	s.allow_lesser = p.allow_lesser
	s.size_flags_horizontal = SIZE_EXPAND_FILL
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
		return KitFormat.n(v)
	if v is bool:
		return "on" if v else "off"
	if v is Vector3:
		return "(%s, %s, %s)" % [KitFormat.n(v.x), KitFormat.n(v.y), KitFormat.n(v.z)]
	if v is PackedStringArray or v is Array:
		return "[%s]" % ", ".join(PackedStringArray(Array(v).map(func(x): return str(x)))) if not v.is_empty() else "none"
	if v is StringName or v is String:
		return "\"%s\"" % v if str(v) != "" else "none"
	return str(v)


# ------------------------------------------------------------------ built-in widgets

static func _build_num(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var s := form.make_spin(p)
	s.tooltip_text = p.tooltip
	s.value = float(p.get_value())
	s.value_changed.connect(func(v: float) -> void: form.commit(p.target, p.prop, v, p.label, p.rebuild_on_change))
	var h := form.row(slot, p)
	h.add_child(s)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(s):
			s.set_value_no_signal(float(p.get_value())))


static func _build_bool(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var c := CheckBox.new()
	c.text = p.label
	c.tooltip_text = p.tooltip
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.button_pressed = bool(p.get_value())
	c.toggled.connect(func(on: bool) -> void: form.commit(p.target, p.prop, on, p.label, p.rebuild_on_change))
	var h := HBoxContainer.new()
	h.add_child(c)
	slot.add_child(h)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(c):
			c.set_pressed_no_signal(bool(p.get_value())))


static func _build_enum(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var o := OptionButton.new()
	for it in p.choices:
		o.add_item(str(it))
	o.tooltip_text = p.tooltip
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	o.select(int(p.get_value()))
	o.item_selected.connect(func(i: int) -> void: form.commit(p.target, p.prop, i, p.label, p.rebuild_on_change))
	var h := form.row(slot, p)
	h.add_child(o)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(o):
			o.select(int(p.get_value())))


static func _build_pick(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var o := OptionButton.new()
	var empty: String = p.data.get("empty_label", "none")
	var labels: Array = p.data.get("labels", [])
	for i in p.choices.size():
		var v: Variant = p.choices[i]
		o.add_item(labels[i] if i < labels.size() else (empty if str(v) == "" else str(v).capitalize()))
	o.tooltip_text = p.tooltip
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	var as_name: bool = p.get_value() is StringName
	o.item_selected.connect(func(i: int) -> void:
		var v: Variant = p.choices[i]
		form.commit(p.target, p.prop, StringName(str(v)) if as_name else v, p.label, p.rebuild_on_change))
	var h := form.row(slot, p)
	h.add_child(o)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(o):
			var cur := str(p.get_value())
			var idx := -1
			for i in p.choices.size():
				if str(p.choices[i]) == cur:
					idx = i
			o.select(idx))


static func _build_flags(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var h := form.row(slot, p)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(flow)
	var boxes: Array[CheckBox] = []
	for v in p.choices:
		var c := CheckBox.new()
		c.text = str(v).capitalize()
		c.toggled.connect(func(_on: bool) -> void:
			var arr: Array = (p.get_value() as Array).duplicate()
			arr.clear()
			for i in p.choices.size():
				if boxes[i].button_pressed:
					arr.append(StringName(str(p.choices[i])))
			form.commit(p.target, p.prop, arr, p.label, p.rebuild_on_change))
		flow.add_child(c)
		boxes.append(c)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		var cur: Array = p.get_value()
		for i in p.choices.size():
			if is_instance_valid(boxes[i]):
				boxes[i].set_pressed_no_signal(cur.has(StringName(str(p.choices[i])))))


static func _build_color(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var c := ColorPickerButton.new()
	c.color = p.get_value()
	c.tooltip_text = p.tooltip
	c.custom_minimum_size = Vector2(60, 22)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.color_changed.connect(func(col: Color) -> void: form.commit(p.target, p.prop, col, p.label))
	var h := form.row(slot, p)
	h.add_child(c)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(c):
			c.color = p.get_value())


static func _build_text(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var e := LineEdit.new()
	e.text = str(p.get_value())
	e.tooltip_text = p.tooltip
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	var is_name: bool = p.get_value() is StringName
	e.text_submitted.connect(func(s: String) -> void:
		form.commit(p.target, p.prop, StringName(s) if is_name else s, p.label, p.rebuild_on_change))
	e.focus_exited.connect(func() -> void:
		form.commit(p.target, p.prop, StringName(e.text) if is_name else e.text, p.label, p.rebuild_on_change))
	var h := form.row(slot, p)
	h.add_child(e)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(e) and not e.has_focus():
			e.text = str(p.get_value()))


static func _build_vec3(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var h := form.row(slot, p)
	var spins: Array[Range] = []
	for i in 3:
		var s := form.make_spin(p)
		s.set(&"label", ["x", "y", "z"][i])
		s.value = (p.get_value() as Vector3)[i]
		var axis := i
		s.value_changed.connect(func(v: float) -> void:
			var vec: Vector3 = p.get_value()
			vec[axis] = v
			form.commit(p.target, p.prop, vec, p.label))
		h.add_child(s)
		spins.append(s)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		for i in 3:
			if is_instance_valid(spins[i]):
				spins[i].set_value_no_signal((p.get_value() as Vector3)[i]))


static func _build_section(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	form.style.build_section(form, p, slot)


static func _build_sub(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = "  " + p.label
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.add_theme_color_override(&"font_color", Color(0.95, 0.85, 0.7))
	h.add_child(l)
	if p.target and p.prop != &"":
		_make_renamable(form, p, h, l)
	var rm: Callable = p.data.get("on_remove", Callable())
	if rm.is_valid():
		var b := Button.new()
		b.text = "✕"
		b.tooltip_text = "Remove"
		b.pressed.connect(rm)
		h.add_child(b)
	slot.add_child(h)



## Double-click the title to edit it in place: Enter / click away commits (undoable),
## Escape cancels.
static func _make_renamable(form: KitParamForm, p: KitParam, h: HBoxContainer, l: Label) -> void:
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.tooltip_text = "Double-click to rename"
	l.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb == null or not mb.double_click or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var edit := LineEdit.new()
		edit.text = str(p.target.get(p.prop))
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.visible = false
		h.add_child(edit)
		h.move_child(edit, l.get_index())
		edit.grab_focus()
		edit.select_all()
		var done := [false]
		var finish := func(apply: bool) -> void:
			if done[0]:
				return
			done[0] = true
			var v := edit.text.strip_edges()
			edit.queue_free()
			l.visible = true
			if apply and v != "" and v != str(p.target.get(p.prop)):
				form.commit(p.target, p.prop, v, "Rename " + v, true)
		edit.text_submitted.connect(func(_t: String) -> void: finish.call(true))
		edit.focus_exited.connect(func() -> void: finish.call(true))
		edit.gui_input.connect(func(ke: InputEvent) -> void:
			if ke is InputEventKey and ke.pressed and ke.keycode == KEY_ESCAPE:
				edit.accept_event()
				finish.call(false)))

static func _build_note(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var l := Label.new()
	l.text = p.label
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.style.style_note(l)
	slot.add_child(l)


static func _build_info(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.selection_enabled = true
	slot.add_child(r)
	var fn := p.hint_fn
	form.on_refresh(func() -> void:
		if is_instance_valid(r):
			r.text = str(fn.call()))


static func _build_button(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var b := Button.new()
	b.text = p.label
	b.tooltip_text = p.tooltip
	b.pressed.connect(p.data.action)
	slot.add_child(b)


static func _build_list(form: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
	var arr: Array = p.get_value()
	var schema_fn: Callable = p.data.item_schema
	var title_fn: Callable = p.data.get("title_fn", Callable())
	var body := slot
	if p.label != "":
		var c := form.style.build_section(form, p, slot)
		if c:
			body = c
	for i in arr.size():
		var item = arr[i]
		if item == null:
			continue
		var title := ""
		if title_fn.is_valid():
			title = title_fn.call(item)
		elif item is Object and "display_name" in item:
			title = str(item.display_name)
		if title == "":
			title = "#%d" % i
		var idx := i
		var head := KitParam.sub(title, func() -> void:
			var a: Array = p.get_value().duplicate()
			a.remove_at(idx)
			form.commit(p.target, p.prop, a, "Remove " + title, true))
		if p.data.has("rename_prop") and item is Object:
			head.target = item
			head.prop = p.data.rename_prop
		form.add_params(body, [head])
		form.add_params(body, schema_fn.call(item, i))
	var factory: Callable = p.data.get("factory", Callable())
	if factory.is_valid():
		var add := Button.new()
		add.text = "+ " + (p.data.get("add_label", "Add") as String)
		add.pressed.connect(func() -> void:
			var a: Array = p.get_value().duplicate()
			a.append(factory.call())
			form.commit(p.target, p.prop, a, "Add " + (p.data.get("add_label", p.label) as String), true))
		body.add_child(add)
