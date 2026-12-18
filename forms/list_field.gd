@tool
class_name TwkListField
extends RefCounted
## The list field of TwkParamForm (kind &"list"): an editable Array of Resources.
##
##   TwkParam.list(res, &"tiers", "Tiers", func(item, i) -> Array: return TwkParam.auto_all(item),
##           func() -> Resource: return Tier.new()) \
##       .reorderable().duplicable().max_items(5).min_items(1).foldable() \
##       .item_badge(func(item, i) -> String: return str(i + 1))
##
## Each item has a header (⠿ drag grip, fold arrow, badge, title, ⋯ menu, ✕) and its
## fields. The ⋯ menu (or a right-click on the header) moves, inserts, duplicates,
## saves an item to its own file or embeds it back, and removes. "+" between items
## inserts there. Every change is one undo step (the array is committed whole).
## Several item classes: pass {label: factory} (e.g. TwkParam.subclass_factories("Effect"))
## and "+ Add" / insert open a menu of them.

## Item headers' title colour.
const TITLE_COLOR := Color(0.95, 0.85, 0.7)


static func build(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	if p.target == null:
		push_warning("Tweakbench: list '%s' has no target" % p.label)
		return
	var arr: Array = p.get_value() if p.get_value() is Array else []
	var body: Control = slot
	if p.label != "":
		var c := form.style.build_section(form, TwkParam.section(p.label, p.subtitle), slot)  # foldable() folds the items
		if c:
			body = c
	var drag_type := StringName("twk_list:%d:%s" % [p.target.get_instance_id(), p.prop])
	var has_factory := not factories(p).is_empty()
	for i in arr.size():
		if p.data.get("reorderable", false):
			body.add_child(_drop_strip(form, p, drag_type, i))
		elif has_factory and i > 0:
			body.add_child(_insert_gap(form, p, i))
		var item: Variant = arr[i]
		if item == null:
			continue
		var fields := VBoxContainer.new()
		var head := _header(form, p, item, i, drag_type, fields)
		body.add_child(head)
		body.add_child(fields)
		var schema_fn: Callable = p.data.item_schema
		form.add_params(fields, schema_fn.call(item, i))
	if p.data.get("reorderable", false):
		body.add_child(_drop_strip(form, p, drag_type, arr.size()))
	if has_factory:
		var add := Button.new()
		add.text = "+ " + (p.data.get("add_label", "Add") as String) + ("…" if factories(p).size() > 1 else "")
		var full := not can_add(p)
		add.disabled = full
		add.tooltip_text = "Limit reached (%d)" % p.data.max_items if full else ""
		add.pressed.connect(func() -> void: _insert_at(form, p, size_of(p), add))
		body.add_child(add)


# ------------------------------------------------------------------ actions (all undoable)

static func size_of(p: TwkParam) -> int:
	return (p.get_value() as Array).size() if p.get_value() is Array else 0


static func can_add(p: TwkParam) -> bool:
	return not factories(p).is_empty() and size_of(p) < int(p.data.get("max_items", 1 << 30))


## {label: Callable() -> item}: the list's factories (one, several or none).
static func factories(p: TwkParam) -> Dictionary:
	var many: Dictionary = p.data.get("factories", {})
	if not many.is_empty():
		return many
	var one: Callable = p.data.get("factory", Callable())
	return {p.data.get("add_label", "Add"): one} if one.is_valid() else {}


static func can_remove(p: TwkParam) -> bool:
	return size_of(p) > int(p.data.get("min_items", 0))


## New item at `index` from the factory named `kind` (a key of factories(); "" = the first).
static func insert(form: TwkParamForm, p: TwkParam, index: int, kind := "") -> void:
	if not can_add(p):
		return
	var fs := factories(p)
	if kind != "" and not fs.has(kind):
		push_warning("Tweakbench: list '%s' has no factory '%s'" % [p.label, kind])
		return
	var key: String = kind if kind != "" else fs.keys()[0]
	var a: Array = (p.get_value() as Array).duplicate()
	a.insert(clampi(index, 0, a.size()), (fs[key] as Callable).call())
	var what: String = key if fs.size() > 1 else p.data.get("add_label", p.label)
	form.commit(p.target, p.prop, a, "Add " + what, true)


## Menu entries inserting each kind at `index` (TwkMenu format).
static func insert_menu(form: TwkParamForm, p: TwkParam, index: int) -> Array:
	var m: Array = []
	for k: String in factories(p):
		m.append({"label": k, "action": func() -> void: insert(form, p, index, k)})
	return m


## Inserts at once with one factory, else opens the menu of kinds under `near`.
static func _insert_at(form: TwkParamForm, p: TwkParam, index: int, near: Control) -> void:
	if factories(p).size() <= 1:
		insert(form, p, index)
	else:
		TwkMenu.popup(near, near.get_screen_position() + Vector2(0, near.size.y), insert_menu(form, p, index))


static func remove(form: TwkParamForm, p: TwkParam, index: int) -> void:
	if not can_remove(p):
		return
	var a: Array = (p.get_value() as Array).duplicate()
	if index < 0 or index >= a.size():
		return
	var title := item_title(p, a[index], index)
	a.remove_at(index)
	form.commit(p.target, p.prop, a, "Remove " + title, true)


## Moves an item so it ends up at index `to` (in the final array).
static func move(form: TwkParamForm, p: TwkParam, from: int, to: int) -> void:
	var a: Array = (p.get_value() as Array).duplicate()
	if from < 0 or from >= a.size():
		return
	to = clampi(to, 0, a.size() - 1)
	if to == from:
		return
	var item: Variant = a[from]
	a.remove_at(from)
	a.insert(to, item)
	form.commit(p.target, p.prop, a, "Move " + item_title(p, item, from), true)


## Deep copy (embedded sub-resources included) inserted after the item.
static func duplicate_item(form: TwkParamForm, p: TwkParam, index: int) -> void:
	var a: Array = (p.get_value() as Array).duplicate()
	if index < 0 or index >= a.size() or not (a[index] is Resource) or size_of(p) >= int(p.data.get("max_items", 1 << 30)):
		return
	a.insert(index + 1, deep_copy(a[index]))
	form.commit(p.target, p.prop, a, "Duplicate " + item_title(p, a[index], index), true)


## Inserts a copy of the clipboard's resource at `index`.
static func paste_new(form: TwkParamForm, p: TwkParam, index: int) -> void:
	var r := TwkClipboard.resource()
	if r == null or size_of(p) >= int(p.data.get("max_items", 1 << 30)):
		return
	var a: Array = (p.get_value() as Array).duplicate()
	a.insert(clampi(index, 0, a.size()), r)
	form.commit(p.target, p.prop, a, "Paste item", true)


## Saves the item to its own file and puts that file in the list (it is no longer embedded).
static func save_as_file(form: TwkParamForm, p: TwkParam, index: int, path: String) -> void:
	var a: Array = (p.get_value() as Array).duplicate()
	if index < 0 or index >= a.size() or not (a[index] is Resource):
		return
	var err := ResourceSaver.save(deep_copy(a[index]), path)
	if err != OK:
		push_warning("Tweakbench: couldn't save %s (error %d)" % [path, err])
		return
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		Engine.get_singleton(&"EditorInterface").get_resource_filesystem().update_file(path)
	a[index] = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	form.commit(p.target, p.prop, a, "Save %s as %s" % [item_title(p, a[index], index), path.get_file()], true)


## Copies a file item back into the list (embedded); the file stays on disk.
static func make_embedded(form: TwkParamForm, p: TwkParam, index: int) -> void:
	var a: Array = (p.get_value() as Array).duplicate()
	if index < 0 or index >= a.size() or not is_external(a[index]):
		return
	a[index] = deep_copy(a[index])
	form.commit(p.target, p.prop, a, "Embed " + item_title(p, a[index], index), true)


## Stored in its own file (not embedded in its owner).
static func is_external(r: Variant) -> bool:
	return r is Resource and (r as Resource).resource_path != "" and not (r as Resource).resource_path.contains("::")


## A copy without a path; embedded sub-resources are copied too (external ones are shared).
static func deep_copy(r: Resource) -> Resource:
	var c: Resource
	if r.has_method(&"duplicate_deep"):
		c = r.call(&"duplicate_deep", 1)  # DEEP_DUPLICATE_INTERNAL
	else:
		c = r.duplicate(true)
	return c


static func item_title(p: TwkParam, item: Variant, index: int) -> String:
	var title_fn: Callable = p.data.get("title_fn", Callable())
	var t := ""
	if title_fn.is_valid():
		t = str(title_fn.call(item))
	elif item is Object and "display_name" in item:
		t = str(item.display_name)
	elif item is Resource and (item as Resource).resource_name != "":
		t = (item as Resource).resource_name
	return t if t != "" else "#%d" % index


# ------------------------------------------------------------------ pieces

static func _header(form: TwkParamForm, p: TwkParam, item: Variant, i: int, drag_type: StringName, fields: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	var title := item_title(p, item, i)
	if p.data.get("reorderable", false):
		h.add_child(TwkDropZone.handle(drag_type, i, title))
	if p.data.get("foldable", false):
		var arrow := Button.new()
		arrow.flat = true
		arrow.toggle_mode = true
		arrow.focus_mode = Control.FOCUS_NONE
		var fold_id := "list:%s:%d" % [p.label, i]
		arrow.button_pressed = form.fold_open(fold_id, p.data.get("fold_default", true))
		arrow.text = "▾" if arrow.button_pressed else "▸"
		h.add_child(arrow)
		form.bind_fold(arrow, fields, fold_id)
	var badge_fn: Callable = p.data.get("item_badge_fn", Callable())
	if badge_fn.is_valid():
		var b := str(badge_fn.call(item, i))
		if b != "":
			h.add_child(_badge(b))
	if p.data.has("rename_prop") and item is Object:
		var n := TwkInlineName.make(form, item, p.data.rename_prop, {"font_size": 14, "color": TITLE_COLOR})
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
	else:
		var l := Label.new()
		l.text = "  " + title
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override(&"font_color", TITLE_COLOR)
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(l)
	if is_external(item):
		var f := Label.new()
		f.text = "🗎"
		f.tooltip_text = "Stored in " + (item as Resource).resource_path
		h.add_child(f)
	var menu := Button.new()
	menu.text = "⋯"
	menu.flat = true
	menu.tooltip_text = "More (or right-click the header)"
	menu.pressed.connect(func() -> void:
		TwkMenu.popup(menu, menu.get_screen_position() + Vector2(0, menu.size.y), item_menu(form, p, i)))
	h.add_child(menu)
	var rm := Button.new()
	rm.text = "✕"
	rm.tooltip_text = "Remove" if can_remove(p) else "At least %d" % p.data.get("min_items", 0)
	rm.disabled = not can_remove(p)
	rm.pressed.connect(func() -> void: remove(form, p, i))
	h.add_child(rm)
	h.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			TwkMenu.popup(h, h.get_screen_position() + mb.position, item_menu(form, p, i))
			h.accept_event())
	return h


## The entries of an item's ⋯ menu (TwkMenu format); `extra_menu_fn(item, i) -> Array`
## in the param's data adds the caller's own.
static func item_menu(form: TwkParamForm, p: TwkParam, i: int) -> Array:
	var a: Array = p.get_value()
	var item: Variant = a[i]
	var n := a.size()
	var m: Array = []
	if p.data.get("reorderable", false):
		m.append({"label": "Move up", "action": func() -> void: move(form, p, i, i - 1), "disabled": i == 0})
		m.append({"label": "Move down", "action": func() -> void: move(form, p, i, i + 1), "disabled": i >= n - 1})
	if factories(p).size() == 1:
		m.append({"label": "Insert above", "action": func() -> void: insert(form, p, i), "disabled": not can_add(p)})
		m.append({"label": "Insert below", "action": func() -> void: insert(form, p, i + 1), "disabled": not can_add(p)})
	elif factories(p).size() > 1:
		m.append({"label": "Insert above", "submenu": insert_menu(form, p, i), "disabled": not can_add(p)})
		m.append({"label": "Insert below", "submenu": insert_menu(form, p, i + 1), "disabled": not can_add(p)})
	if p.data.get("duplicable", false):
		m.append({"label": "Duplicate", "action": func() -> void: duplicate_item(form, p, i),
				"disabled": n >= int(p.data.get("max_items", 1 << 30))})
	if item is Resource:
		m.append({"separator": true})
		m.append({"label": "Copy", "action": func() -> void: TwkClipboard.copy_resource(item)})
		m.append({"label": "Paste values", "action": func() -> void: TwkClipboard.paste_resource(form, item),
				"disabled": not TwkClipboard.has_resource_for(item)})
		m.append({"label": "Paste changed fields only", "action": func() -> void:
				TwkClipboard.paste_resource(form, item, true, form.neutral_fn),
				"disabled": not TwkClipboard.has_resource_for(item)})
		m.append({"label": "Paste as new item", "action": func() -> void: paste_new(form, p, i + 1),
				"disabled": not TwkClipboard.has_resource_for(item) or n >= int(p.data.get("max_items", 1 << 30))})
	var extra: Callable = p.data.get("extra_menu_fn", Callable())
	if extra.is_valid():
		m.append({"separator": true})
		m.append_array(extra.call(item, i))
	if item is Resource:
		m.append({"separator": true})
		if is_external(item):
			m.append({"label": "Make embedded", "action": func() -> void: make_embedded(form, p, i),
					"tip": "Copy it back into this list (the file stays)"})
		else:
			m.append({"label": "Save as file…", "action": func() -> void: _ask_path(form, p, i)})
	m.append({"separator": true})
	m.append({"label": "Remove", "action": func() -> void: remove(form, p, i), "disabled": not can_remove(p)})
	return m


static func _ask_path(form: TwkParamForm, p: TwkParam, i: int) -> void:
	var d: FileDialog
	if Engine.is_editor_hint() and ClassDB.class_exists(&"EditorFileDialog"):
		d = ClassDB.instantiate(&"EditorFileDialog")
	else:
		d = FileDialog.new()
		d.access = FileDialog.ACCESS_RESOURCES
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.add_filter("*.tres", "Resource")
	d.title = "Save item as"
	form.add_child(d)
	d.file_selected.connect(func(path: String) -> void: save_as_file(form, p, i, path))
	d.visibility_changed.connect(func() -> void:
		if not d.visible:
			d.queue_free.call_deferred())
	d.popup_centered_ratio(0.5)


static func _drop_strip(form: TwkParamForm, p: TwkParam, drag_type: StringName, at: int) -> TwkDropZone:
	var z := TwkDropZone.new()
	z.type = drag_type
	z.target = at
	z.accepts = func(from: int) -> bool: return from != at and from != at - 1
	z.describe = func(from: int) -> String: return "move %s here" % item_title(p, (p.get_value() as Array)[from], from)
	z.on_drop = func(from: int) -> void: move(form, p, from, at if at < from else at - 1)
	z.color = TwkFormStyle.ACCENT
	return z


static func _insert_gap(form: TwkParamForm, p: TwkParam, at: int) -> Control:
	var b := Button.new()
	b.text = "+"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Insert here"
	b.custom_minimum_size.y = 14
	b.add_theme_font_size_override(&"font_size", 10)
	b.modulate.a = 0.35
	b.disabled = not can_add(p)
	b.mouse_entered.connect(func() -> void: b.modulate.a = 1.0)
	b.mouse_exited.connect(func() -> void: b.modulate.a = 0.35)
	b.pressed.connect(func() -> void: _insert_at(form, p, at, b))
	return b


static func _badge(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 11)
	l.add_theme_color_override(&"font_color", Color.BLACK)
	var sb := StyleBoxFlat.new()
	sb.bg_color = TwkFormStyle.ACCENT
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	l.add_theme_stylebox_override(&"normal", sb)
	return l
