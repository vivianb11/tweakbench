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

var _refreshers: Array[Callable] = []
var _updating := false
## fold id -> open
var _folds := {}
var _fold_arrow: Button
## "<target id>:<prop>" -> last value before "Keep" was ticked (optional rows)
var _kept := {}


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
	register_widget(&"list", TwkFormWidgets.build_list)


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
			_fold_arrow = null
			var c := style.build_section(self, p, slot)
			into = c if c else parent
			if p.data.get("foldable", false):
				into = _make_fold_body(p, slot, into)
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
	return h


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
		if undo_redo.get_class() == "EditorUndoRedoManager":
			undo_redo.add_do_method(self, &"_after_change", target, first, rebuild_after)
			undo_redo.add_undo_method(self, &"_after_change", target, first, rebuild_after)
		else:  # runtime UndoRedo takes a single Callable
			undo_redo.add_do_method(_after_change.bind(target, first, rebuild_after))
			undo_redo.add_undo_method(_after_change.bind(target, first, rebuild_after))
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
