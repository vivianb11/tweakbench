@tool
class_name TwkValueFields
extends RefCounted
## Form widgets for list values and sub-resources (kinds &"values", &"num_at",
## &"subform", &"refs"), built from TwkParam:
##
##   TwkParam.values(cfg, &"weights")                 # Array[float] as "1, 2.5, 4"
##   TwkParam.num_at(item, &"per_level", 2, "Level 3")  # one entry of a list
##   TwkParam.subform(item, &"upgrade", "Upgrade")     # the sub-resource's own fields, changes only
##   TwkParam.refs(team, &"members", "Members")        # existing files picked into an array
##
## Each edit commits the whole value (one undo step).


# ------------------------------------------------------------------ values

## Array[float] / Array[int] / Array[String] / Packed*Array as comma-separated text
## (Enter or clicking away applies; a text can't hold a comma).
static func build_values(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var e := LineEdit.new()
	e.placeholder_text = "a, b, c"
	e.tooltip_text = p.tooltip if p.tooltip != "" else "Comma-separated values"
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var apply := func() -> void:
		var v: Variant = parse_values(e.text, p.get_value())
		if v == null:
			form.refresh.call_deferred()
		elif v != p.get_value():  # lists always count as changed in commit()
			form.commit(p.target, p.prop, v, p.label, p.rebuild_on_change)
	e.text_submitted.connect(func(_t: String) -> void: apply.call())
	e.focus_exited.connect(apply)
	var h := form.row(slot, p)
	h.add_child(e)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(e) and not e.has_focus():
			e.text = values_text(p.get_value()))


## Element type of a list value (TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME).
static func element_type(like: Variant) -> int:
	match typeof(like):
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY:
			return TYPE_INT
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			return TYPE_FLOAT
		TYPE_ARRAY:
			var t := (like as Array).get_typed_builtin()
			if t != TYPE_NIL:
				return t
			return typeof(like[0]) if not (like as Array).is_empty() else TYPE_STRING
	return TYPE_STRING


## "1, 2, 3" → a value of the same type as `like` (typed Array or Packed*Array),
## or null (with a warning) when an entry isn't a number.
static func parse_values(text: String, like: Variant) -> Variant:
	var t := element_type(like)
	var items: Array = []
	for part in text.split(",", false):
		var s := part.strip_edges()
		if s == "":
			continue
		match t:
			TYPE_INT, TYPE_FLOAT:
				if not s.is_valid_float():
					push_warning("Tweakbench: '%s' is not a number" % s)
					return null
				items.append(int(round(s.to_float())) if t == TYPE_INT else s.to_float())
			TYPE_STRING_NAME:
				items.append(StringName(s))
			_:
				items.append(s)
	if like is Array:
		var out: Array = (like as Array).duplicate()
		out.clear()
		out.append_array(items)
		return out
	return type_convert(items, typeof(like))


static func values_text(v: Variant) -> String:
	if v == null:
		return ""
	return ", ".join(PackedStringArray(Array(v).map(func(x: Variant) -> String: return str(x))))


# ------------------------------------------------------------------ one entry

## A number bound to list[index]; editing past the end lengthens the list with its
## last value first.
static func build_num_at(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var index: int = p.data.index
	var s := form.make_spin(p)
	s.tooltip_text = p.tooltip
	s.value = value_at(p.get_value(), index)
	s.value_changed.connect(func(v: float) -> void:
		form.commit(p.target, p.prop, with_value_at(p.get_value(), index, v), p.label, p.rebuild_on_change))
	var h := form.row(slot, p)
	h.add_child(s)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if is_instance_valid(s):
			s.set_value_no_signal(value_at(p.get_value(), index)))


## list[index], else its last value (lists are read "the last one holds"), else 0.
static func value_at(list: Variant, index: int) -> float:
	if list == null or Array(list).is_empty():
		return 0.0
	return float(list[mini(index, list.size() - 1)])


## A copy of `list` with list[index] = v, lengthened with its last value as needed.
static func with_value_at(list: Variant, index: int, v: float) -> Variant:
	var out: Variant = list.duplicate()
	var as_int := element_type(list) == TYPE_INT
	var val: Variant = int(round(v)) if as_int else v
	while out.size() <= index:
		out.append(out[out.size() - 1] if out.size() > 0 else val)
	out[index] = val
	return out


# ------------------------------------------------------------------ sub-resource

## The resource slot (pick / create / clear) and, under it, a nested form of the
## sub-resource's own fields (only the changed ones by default). Its edits are
## undoable in the parent form's history and re-emitted as the parent's `edited`.
static func build_subform(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	TwkResourceField.build(form, p, slot)
	var holder := MarginContainer.new()
	holder.add_theme_constant_override(&"margin_left", 14)
	slot.add_child(holder)
	var shown := [null, null]  # [resource, nested form]
	form.on_refresh(func() -> void:
		if not is_instance_valid(holder):
			return
		var sub: Variant = p.get_value()
		if sub == shown[0] and is_instance_valid(shown[1]):
			(shown[1] as TwkParamForm).refresh()
			return
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()
		shown[0] = sub
		shown[1] = null
		if sub is Object:
			shown[1] = nested_form(form, sub, p)
			holder.add_child(shown[1]))


## The nested form of build_subform (same undo, style and neutral rule as `parent`).
static func nested_form(parent: TwkParamForm, sub: Object, p: TwkParam) -> TwkParamForm:
	var f := TwkParamForm.new()
	f.undo_redo = parent.undo_redo
	f.style = parent.style
	f.action_prefix = parent.action_prefix
	f.neutral_fn = parent.neutral_fn
	f.validate_fn = parent.validate_fn
	f.state_key = parent.state_key
	f.widgets = parent.widgets
	f.only_changed = p.data.get("only_changed", true)
	var schema_fn: Callable = p.data.get("schema", Callable())
	f.schema = (func() -> Array: return schema_fn.call(sub)) if schema_fn.is_valid() \
			else (func() -> Array: return TwkParam.auto_all(sub))
	f.edited.connect(func(o: Object, prop: StringName) -> void:
		parent.edited.emit(o, prop)
		parent.refresh())
	return f


# ------------------------------------------------------------------ references

## Tags of the resources in an array (✕ removes one) and "+" opening a menu of the
## candidates not in it yet: data.candidates() -> Array[Resource], default every
## file of the array's class under data.dirs (TwkResourceIndex).
static func build_refs(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var h := form.row(slot, p)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(flow)
	var add := Button.new()
	add.text = "+"
	add.tooltip_text = "Add…"
	add.pressed.connect(func() -> void:
		TwkMenu.popup(add, add.get_screen_position() + Vector2(0, add.size.y), refs_menu(form, p)))
	flow.add_child(add)
	form.add_reset(h, p)
	form.add_hint(slot, p)
	form.on_refresh(func() -> void:
		if not is_instance_valid(flow):
			return
		for c in flow.get_children():
			if c != add:
				flow.remove_child(c)
				c.queue_free()
		var arr: Array = p.get_value() if p.get_value() is Array else []
		for i in arr.size():
			var tag := _tag(ref_title(arr[i]), func() -> void: remove_ref(form, p, i))
			flow.add_child(tag)
			flow.move_child(tag, flow.get_child_count() - 2))


## The "+" menu entries (TwkMenu format): candidates not in the array yet.
static func refs_menu(form: TwkParamForm, p: TwkParam) -> Array:
	var arr: Array = p.get_value() if p.get_value() is Array else []
	var m: Array = []
	for r: Resource in candidates(p):
		if r in arr:
			continue
		m.append({"label": ref_title(r), "tip": r.resource_path, "action": func() -> void:
			var a: Array = (p.get_value() as Array).duplicate()
			a.append(r)
			form.commit(p.target, p.prop, a, "Add " + ref_title(r))})
	if m.is_empty():
		m.append({"label": "(nothing to add)", "disabled": true})
	return m


static func remove_ref(form: TwkParamForm, p: TwkParam, index: int) -> void:
	var a: Array = (p.get_value() as Array).duplicate()
	if index < 0 or index >= a.size():
		return
	var title := ref_title(a[index])
	a.remove_at(index)
	form.commit(p.target, p.prop, a, "Remove " + title)


static func candidates(p: TwkParam) -> Array:
	var fn: Callable = p.data.get("candidates", Callable())
	if fn.is_valid():
		return fn.call()
	var cls: String = p.data.get("cls", "")
	if cls == "":
		for info in p.target.get_property_list():
			if info.name == String(p.prop) and String(info.hint_string).contains(":"):
				cls = String(info.hint_string).get_slice(":", 1)
	var index := TwkResourceIndex.new({"cls": cls if cls != "" else "Resource", "dirs": p.data.get("dirs", ["res://"])})
	return index.get_items().map(func(i: Dictionary) -> Resource: return i.res)


## display_name, resource_name or file name.
static func ref_title(r: Variant) -> String:
	if not (r is Resource):
		return "(none)"
	if "display_name" in r and str(r.get(&"display_name")) != "":
		return str(r.get(&"display_name"))
	if (r as Resource).resource_name != "":
		return (r as Resource).resource_name
	return (r as Resource).resource_path.get_file().get_basename()


static func _tag(text: String, on_remove: Callable) -> Control:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(TwkFormStyle.ACCENT, 0.25)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8
	sb.content_margin_right = 2
	pc.add_theme_stylebox_override(&"panel", sb)
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	h.add_child(l)
	var x := Button.new()
	x.text = "✕"
	x.flat = true
	x.focus_mode = Control.FOCUS_NONE
	x.tooltip_text = "Remove " + text
	x.pressed.connect(on_remove)
	h.add_child(x)
	pc.add_child(h)
	return pc
