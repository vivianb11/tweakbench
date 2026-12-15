extends Control
## Tweakbench demo: every v1.3 building block on dummy data (examples/data/*.tres).
## Run examples/demo.tscn (F6). Screenshot of a page from the command line:
##   godot --path <project> res://addons/tweakbench/examples/demo.tscn -- \
##       --twk-shot=tweakbench_demo:steps --twk-shot-out=/tmp/steps.png
## Pages: form, steps, compare, chart, preview, assets, table, edit all.

const DIR := "res://addons/tweakbench/examples/"
const STATE := "tweakbench_demo"
const Step := preload("res://addons/tweakbench/examples/demo_step.gd")

var index: TwkResourceIndex
var dirty := TwkDirtyTracker.new()
var undo := UndoRedo.new()
var item: Resource

var pages: TwkPageList
var tabs: TabContainer
var form: TwkParamForm
var tracks: TwkTrackView
var compare: TwkCompareTable
var chart: TwkChart
var view: TwkViewport3D
var assets: TwkAssetGrid
var table: TwkTable
var multi: TwkParamForm
var status: Label
var _steps_param: TwkParam


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.14, 0.17)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	add_child(root)
	root.add_child(_top_bar())
	var split := HSplitContainer.new()
	split.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(split)
	split.add_child(_sidebar())
	tabs = TabContainer.new()
	tabs.size_flags_horizontal = SIZE_EXPAND_FILL
	split.add_child(tabs)
	split.split_offset = 210
	TwkLayoutState.bind_split(split, STATE, "sidebar")
	_build_pages()
	dirty.dirty_changed.connect(func(r: Resource, on: bool) -> void:
		pages.set_badge(StringName(r.resource_path), "●" if on else "")
		_update_status())
	index.fill(pages)
	var first := pages.saved_page()
	if not pages.has_page(first) and not pages.page_ids().is_empty():
		first = pages.page_ids()[0]
	_open(first)
	TwkShot.register("tweakbench_demo", func(page: String) -> Control:
		for i in tabs.get_tab_count():
			if tabs.get_tab_title(i).to_lower() == page.to_lower():
				tabs.current_tab = i
		return self)


func _exit_tree() -> void:
	undo.free()


func _unhandled_key_input(e: InputEvent) -> void:
	if TwkShortcuts.matches(e, "Ctrl+Z"):
		undo.undo()
	elif TwkShortcuts.matches(e, "Ctrl+Y") or TwkShortcuts.matches(e, "Ctrl+Shift+Z"):
		undo.redo()
	elif TwkShortcuts.matches(e, "Ctrl+S"):
		_save()
	else:
		return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ layout

func _top_bar() -> Control:
	var h := HBoxContainer.new()
	var title := Label.new()
	title.text = "Tweakbench demo"
	title.add_theme_color_override(&"font_color", TwkFormStyle.ACCENT)
	title.add_theme_font_size_override(&"font_size", 16)
	h.add_child(title)
	var only := CheckButton.new()
	only.text = "Changes only"
	only.tooltip_text = "Hide fields still at their neutral value"
	only.toggled.connect(func(on: bool) -> void: form.only_changed = on)
	h.add_child(only)
	status = Label.new()
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.add_theme_color_override(&"font_color", TwkFormStyle.HINT)
	h.add_child(status)
	for b in [["Save", _save, "Ctrl+S"], ["Save all", _save_all, ""], ["Revert", _revert, ""]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.tooltip_text = b[2]
		btn.pressed.connect(b[1])
		h.add_child(btn)
	return h


func _sidebar() -> Control:
	pages = TwkPageList.new()
	pages.show_search = true
	pages.foldable_groups = true
	pages.state_key = STATE
	pages.custom_minimum_size.x = 180
	pages.page_selected.connect(func(id: StringName) -> void:
		var back := StringName(item.resource_path) if item else &""
		dirty.confirm_discard(self, func() -> void: _open(id))
		if dirty.any_dirty():
			pages.select(back))
	index = TwkResourceIndex.new({"dirs": [DIR + "data/"],
		"group_fn": func(r: Resource, _p: String) -> String: return "One step" if r.steps.size() == 1 else "Several steps",
		"icon_fn": func(r: Resource, _p: String) -> Texture2D: return r.icon})
	index.changed.connect(func() -> void: index.fill(pages))
	var scroll := ScrollContainer.new()
	scroll.add_child(pages)
	pages.size_flags_horizontal = SIZE_EXPAND_FILL
	return scroll


func _build_pages() -> void:
	# Form: the whole item in one line (auto_all), the steps as a rich list.
	var scroll := ScrollContainer.new()
	scroll.name = "Form"
	form = TwkParamForm.new()
	form.undo_redo = undo
	form.style = TwkFormStyle.cards()
	form.state_key = STATE
	form.schema = _schema
	form.validate_fn = _validate
	form.edited.connect(func(target: Object, _p: StringName) -> void:
		dirty.check(target)
		_refresh_views())
	scroll.add_child(form)
	tabs.add_child(scroll)

	tracks = TwkTrackView.new()
	tracks.name = "Steps"
	tracks.state_key = STATE
	tracks.item_selected.connect(func(row: StringName, _it: StringName) -> void:
		if row != StringName(item.resource_path):
			pages.select(row)
			_open(row))
	tracks.item_activated.connect(func(_r: StringName, _i: StringName) -> void: tabs.current_tab = 0)
	tracks.add_requested.connect(func(row: StringName, at: int) -> void:
		if row == StringName(item.resource_path):
			TwkListField.insert(form, _steps_param, at)
			TwkToast.show(self, "Step added (Ctrl+Z to undo)", &"success"))
	tracks.item_moved.connect(func(_r: StringName, from: int, to: int, _tr: StringName) -> void:
		TwkListField.move(form, _steps_param, from, to))
	tracks.context_requested.connect(func(_r: StringName, it: StringName, at: Vector2) -> void:
		var i := int(String(it).trim_prefix("s"))
		TwkMenu.popup(self, at, TwkListField.item_menu(form, _steps_param, i)))
	tabs.add_child(tracks)

	compare = TwkCompareTable.new()
	compare.name = "Compare"
	tabs.add_child(compare)

	chart = TwkChart.new()
	chart.name = "Chart"
	chart.state_key = STATE
	tabs.add_child(chart)

	view = TwkViewport3D.new()
	view.name = "Preview"
	view.mode = TwkViewport3D.Mode.ORBIT
	var spin := view.add_button("Turntable", func() -> void: view.turntable = not view.turntable)
	spin.toggle_mode = true
	tabs.add_child(view)

	assets = TwkAssetGrid.new({"dirs": [DIR + "icons/"], "state_key": STATE})
	assets.name = "Assets"
	assets.asset_activated.connect(func(path: String) -> void:
		form.commit(item, &"icon", load(path), "Icon")
		TwkToast.show(self, "Icon set to " + path.get_file(), &"success"))
	tabs.add_child(assets)

	# Table: every item side by side; sort by a header, hide columns with "Columns".
	table = TwkTable.new()
	table.name = "Table"
	table.undo_redo = undo
	table.state_key = STATE
	table.edited.connect(func(target: Object, _p: StringName) -> void:
		dirty.check(target)
		if target == item:
			form.refresh()
		_refresh_views())
	tabs.add_child(table)

	# Edit all: one form over every item; differing values show "—".
	var multi_scroll := ScrollContainer.new()
	multi_scroll.name = "Edit all"
	multi = TwkParamForm.new()
	multi.undo_redo = undo
	multi.style = TwkFormStyle.cards()
	multi.edited.connect(func(target: Object, _p: StringName) -> void:
		dirty.check(target)
		if target == item:
			form.refresh()
		_refresh_views())
	multi_scroll.add_child(multi)
	tabs.add_child(multi_scroll)


# ------------------------------------------------------------------ item

func _open(id: StringName) -> void:
	if not ResourceLoader.exists(String(id)):
		return
	item = load(String(id))
	pages.select(id)
	dirty.watch(item)
	form.rebuild()
	_refresh_views()
	_update_status()


func _schema() -> Array:
	if item == null:
		return [TwkParam.note("Pick an item on the left.")]
	var ps := TwkParam.auto_all(item, {"skip": [&"steps"]})
	ps.insert(0, TwkParam.section("General").foldable())
	_steps_param = TwkParam.list(item, &"steps", "Steps",
			func(st: Resource, _i: int) -> Array: return [
				TwkParam.num(st, &"amount").limits(0, 100, 0.5),
				TwkParam.num(st, &"cost").limits(0, 10000, 10).optional(-1, "Free", 100),
				TwkParam.resource(st, &"icon", "Icon", "Texture2D"),
				TwkParam.resource(st, &"model", "Model", "PackedScene")],
			func() -> Resource: return Step.new()) \
		.reorderable().duplicable().max_items(6).min_items(1).foldable() \
		.item_badge(func(_st: Resource, i: int) -> String: return str(i + 1)).renamable()
	_steps_param.label = ""  # the section above is its header
	ps.append(TwkParam.section("Steps", "drag ⠿ to reorder · ⋯ or right-click for more"))
	ps.append(_steps_param)
	return ps


func _validate(target: Object) -> Array:
	var out: Array = []
	if target == item:
		if item.max_value != 0.0 and item.max_value < item.min_value:
			out.append({"prop": &"max_value", "level": &"error", "msg": "Max is below min"})
		if item.delay > 5.0:
			out.append({"prop": &"delay", "level": &"warning", "msg": "Long delay"})
	elif target.get_script() == Step and target.amount <= 0.0:
		out.append({"prop": &"amount", "level": &"warning", "msg": "A step should add something"})
	return out


func _refresh_views() -> void:
	if item == null:
		return
	var rows: Array = []
	for it: Dictionary in index.get_items():
		var r: Resource = it.res
		var steps: Array = []
		for i in r.steps.size():
			var st: Resource = r.steps[i]
			steps.append({"id": StringName("s%d" % i), "title": st.display_name, "icon": st.icon,
					"state": &"normal" if r == item else &"locked", "tip": "%s: +%s" % [st.display_name, TwkFormat.n(st.amount)]})
		rows.append({"id": StringName(it.path), "title": r.display_name, "items": steps,
				"color": TwkFormStyle.ACCENT if r == item else Color(0.55, 0.62, 0.8)})
	tracks.set_rows(rows)
	var all := index.get_items().map(func(it: Dictionary) -> Resource: return it.res)
	if table.get_rows() != all:
		table.set_rows(all)
		if table.columns().is_empty():
			table.auto_columns({"skip": [&"notes"]})
	else:
		table.refresh()
	if multi.targets != all:
		multi.targets = all
	else:
		multi.refresh()
	for i in item.steps.size():
		tracks.set_validation(StringName(item.resource_path), StringName("s%d" % i), _validate(item.steps[i]))
	var cols := ["Base"]
	var amount := [0.0]
	var cost := [0]
	var total := 0.0
	for st: Resource in item.steps:
		cols.append(st.display_name)
		total += st.amount
		amount.append(total)
		cost.append(maxi(st.cost, 0))
	compare.set_columns(cols)
	compare.set_rows([
		{"label": "Amount (total)", "values": amount, "better": &"higher"},
		{"label": "Cost", "values": cost, "better": &"lower"},
		{"label": "Scale", "values": cols.map(func(_c: String) -> float: return item.scale_mult), "unit": &"x"},
	])
	chart.clear_series()
	chart.set_categories(cols)
	chart.add_series("Amount", amount, TwkFormStyle.ACCENT)
	chart.add_series("Cost / 10", cost.map(func(c: int) -> float: return c / 10.0), Color(0.45, 0.6, 1.0), &"bar")
	_show_model()
	for id in pages.page_ids():
		pages.set_validation(id, _validate(item) if id == StringName(item.resource_path) else [])


func _show_model() -> void:
	var st: Resource = item.steps.back() if not item.steps.is_empty() else null
	if st and st.model:
		view.show_scene(st.model)
	else:
		var mi := MeshInstance3D.new()
		var m := CapsuleMesh.new()
		m.height = 1.0 + (st.amount if st else 0.0) * 0.05
		mi.mesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = item.tint
		mi.material_override = mat
		mi.scale = Vector3.ONE * item.scale_mult
		view.show_scene(mi)
	view.frame()


# ------------------------------------------------------------------ save

func _save() -> void:
	if item and dirty.save(item) == OK:
		TwkToast.show(self, "Saved " + item.resource_path.get_file(), &"success")


func _save_all() -> void:
	var n := dirty.dirty_list().size()
	dirty.save_all()
	TwkToast.show(self, "Saved %d file%s" % [n, "" if n == 1 else "s"], &"success")


func _revert() -> void:
	if item:
		dirty.revert(item)
		form.rebuild()
		_refresh_views()
		TwkToast.show(self, "Reverted", &"warning")


func _update_status() -> void:
	var n := dirty.dirty_list().size()
	status.text = "%d unsaved" % n if n else "all saved"
