@tool
class_name TwkFormWidgets
extends RefCounted
## The built-in widget builders of TwkParamForm, one static function per kind.
## Each builder adds its controls to `slot` and registers a refresh with
## form.on_refresh(). Register your own kinds with TwkParamForm.register_widget().

static func build_num(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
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


static func build_bool(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var c := CheckBox.new()
	c.text = p.label
	c.tooltip_text = p.tooltip
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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


static func build_enum(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var o := OptionButton.new()
	for it in p.choices:
		o.add_item(str(it))
	o.tooltip_text = p.tooltip
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.select(int(p.get_value()))
	o.item_selected.connect(func(i: int) -> void: form.commit(p.target, p.prop, i, p.label, p.rebuild_on_change))
	var h := form.row(slot, p)
	h.add_child(o)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(o):
			o.select(int(p.get_value())))


static func build_pick(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var o := OptionButton.new()
	var empty: String = p.data.get("empty_label", "none")
	var labels: Array = p.data.get("labels", [])
	for i in p.choices.size():
		var v: Variant = p.choices[i]
		o.add_item(labels[i] if i < labels.size() else (empty if str(v) == "" else str(v).capitalize()))
	o.tooltip_text = p.tooltip
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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


static func build_flags(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var h := form.row(slot, p)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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


static func build_color(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var c := ColorPickerButton.new()
	c.color = p.get_value()
	c.tooltip_text = p.tooltip
	c.custom_minimum_size = Vector2(60, 22)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.color_changed.connect(func(col: Color) -> void: form.commit(p.target, p.prop, col, p.label))
	var h := form.row(slot, p)
	h.add_child(c)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(c):
			c.color = p.get_value())


static func build_text(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var e := LineEdit.new()
	e.text = str(p.get_value())
	e.tooltip_text = p.tooltip
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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


static func build_text_multi(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var e := TextEdit.new()
	e.text = str(p.get_value())
	e.tooltip_text = p.tooltip if p.tooltip != "" else "Ctrl+Enter or click away to apply"
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	e.scroll_fit_content_height = true
	e.custom_minimum_size.y = 32
	var is_name: bool = p.get_value() is StringName
	var apply := func() -> void:
		form.commit(p.target, p.prop, StringName(e.text) if is_name else e.text, p.label, p.rebuild_on_change)
	e.focus_exited.connect(apply)
	e.gui_input.connect(func(ev: InputEvent) -> void:
		var k := ev as InputEventKey
		if k and k.pressed and k.ctrl_pressed and k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			apply.call()
			e.accept_event())
	var h := form.row(slot, p)
	h.add_child(e)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(e) and not e.has_focus():
			e.text = str(p.get_value()))


static func build_vec3(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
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


static func build_section(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	form.style.build_section(form, p, slot)


static func build_sub(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var h := HBoxContainer.new()
	if p.target and p.prop != &"":
		# Editable title: click and type (TwkInlineName).
		var name := TwkInlineName.make(form, p.target, p.prop, {"font_size": 14, "color": Color(0.95, 0.85, 0.7)})
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name)
	else:
		var l := Label.new()
		l.text = "  " + p.label
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override(&"font_color", Color(0.95, 0.85, 0.7))
		h.add_child(l)
	var rm: Callable = p.data.get("on_remove", Callable())
	if rm.is_valid():
		var b := Button.new()
		b.text = "✕"
		b.tooltip_text = "Remove"
		b.pressed.connect(rm)
		h.add_child(b)
	slot.add_child(h)


static func build_note(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var l := Label.new()
	l.text = p.label
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.style.style_note(l)
	slot.add_child(l)


static func build_info(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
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


static func build_button(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var b := Button.new()
	b.text = p.label
	b.tooltip_text = p.tooltip
	b.pressed.connect(p.data.action)
	slot.add_child(b)


static func build_list(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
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
		var head := TwkParam.sub(title, func() -> void:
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
