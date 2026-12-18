@tool
class_name TwkPageList
extends VBoxContainer
## Sidebar list of pages grouped under accent headings (the card look).
##   var list := TwkPageList.new()
##   list.show_search = true                    # optional filter field on top
##   list.foldable_groups = true                # optional: click a heading to fold it
##   list.state_key = "my_tool"                 # optional: remember folds + selected page
##   list.add_group("Bodies")
##   list.add_page(&"star", "Red dwarf", "tooltip", icon)
##   list.set_badge(&"star", "●", Color.ORANGE)  # unsaved dot, a count…
##   list.page_selected.connect(show_page)
##   list.select(&"star")          # highlights without emitting
## TwkResourceIndex.fill(list) fills it from resource files.

signal page_selected(id: StringName)

## Share one group between several lists (e.g. one list per tab) so only one
## button is highlighted overall.
var group := ButtonGroup.new()
## A search field on top filtering pages by title.
var show_search := false:
	set(v):
		show_search = v
		if _search:
			_search.visible = v
## Group headings fold their pages when clicked.
var foldable_groups := false
## Tool id for TwkLayoutState (folded groups, last selected page). Empty: not kept.
var state_key := ""

## id -> {row, button, badge, group}
var _pages := {}
## title -> {header, open}
var _groups := {}
var _group := ""
var _search: LineEdit


func _init() -> void:
	_search = LineEdit.new()
	_search.placeholder_text = "Search…"
	_search.clear_button_enabled = true
	_search.visible = show_search
	_search.text_changed.connect(func(_t: String) -> void: _apply_filter())
	add_child(_search, false, INTERNAL_MODE_FRONT)


func add_group(title: String) -> void:
	var sep := HSeparator.new()
	add_child(sep)
	_group = title
	var open := bool(TwkLayoutState.get_value(state_key, "group:" + title, true))
	var h: Control
	if foldable_groups:
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = FOCUS_NONE
		b.add_theme_color_override(&"font_color", TwkFormStyle.ACCENT)
		b.add_theme_font_size_override(&"font_size", 12)
		b.pressed.connect(func() -> void: set_group_open(title, not _groups[title].open))
		h = b
	else:
		var l := Label.new()
		l.add_theme_font_size_override(&"font_size", 12)
		l.add_theme_color_override(&"font_color", TwkFormStyle.ACCENT)
		h = l
	add_child(h)
	_groups[title] = {"header": h, "open": open, "sep": sep}
	_update_header(title)


func add_page(id: StringName, title: String, tip := "", icon: Texture2D = null) -> Button:
	var row := HBoxContainer.new()
	var b := Button.new()
	b.text = title
	b.icon = icon
	b.add_theme_constant_override(&"icon_max_width", 18)
	b.toggle_mode = true
	b.button_group = group
	_style_row(b)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text = tip
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_text = true
	b.pressed.connect(func() -> void:
		TwkLayoutState.set_value(state_key, "page", String(id))
		page_selected.emit(id))
	row.add_child(b)
	var badge := Label.new()
	badge.visible = false
	badge.add_theme_font_size_override(&"font_size", 11)
	row.add_child(badge)
	var issue := Label.new()
	issue.visible = false
	issue.mouse_filter = MOUSE_FILTER_STOP
	issue.add_theme_font_size_override(&"font_size", 11)
	row.add_child(issue)
	add_child(row)
	_pages[id] = {"row": row, "button": b, "badge": badge, "issue": issue, "group": _group}
	_apply_filter()
	return b


## Icons keep their own colours (no theme tint); the selected row shows by its text
## colour and background.
func _style_row(b: Button) -> void:
	for c in [&"icon_normal_color", &"icon_pressed_color", &"icon_hover_color", &"icon_hover_pressed_color",
			&"icon_focus_color", &"icon_disabled_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override(&"font_pressed_color", TwkFormStyle.ACCENT)
	b.add_theme_color_override(&"font_hover_pressed_color", TwkFormStyle.ACCENT)
	for st in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(TwkFormStyle.ACCENT, {&"hover": 0.08, &"pressed": 0.18, &"hover_pressed": 0.22}.get(st, 0.0))
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		b.add_theme_stylebox_override(st, sb)


## A small text after a page's title ("" hides it).
func set_badge(id: StringName, text: String, col := TwkFormStyle.ACCENT) -> void:
	if not _pages.has(id):
		return
	var l: Label = _pages[id].badge
	l.text = text
	l.visible = text != ""
	l.add_theme_color_override(&"font_color", col)


## Validation issues of a page ([{level, msg}], see TwkValidation): "⚠ 2" after it.
func set_validation(id: StringName, issues: Array) -> void:
	if not _pages.has(id):
		return
	var l: Label = _pages[id].issue
	l.text = TwkValidation.summary(issues)
	l.visible = l.text != ""
	if l.visible:
		l.add_theme_color_override(&"font_color", TwkValidation.COLORS[TwkValidation.worst(issues)])
		l.tooltip_text = TwkValidation.messages(issues)


func validation_text(id: StringName) -> String:
	return (_pages[id].issue as Label).text if _pages.has(id) else ""


func badge_text(id: StringName) -> String:
	return (_pages[id].badge as Label).text if _pages.has(id) else ""


func button(id: StringName) -> Button:
	return _pages[id].button if _pages.has(id) else null


func has_page(id: StringName) -> bool:
	return _pages.has(id)


func page_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_pages.keys())
	return out


## Highlights a page without emitting page_selected; the row selected before (in
## this list or another sharing `group`) is unpressed.
func select(id: StringName) -> void:
	if not _pages.has(id):
		return
	var b: Button = _pages[id].button
	for other in group.get_buttons():
		if other != b and other.button_pressed:
			other.set_pressed_no_signal(false)
	b.set_pressed_no_signal(true)


## The page selected last time (state_key), or &"" — select() it to restore.
func saved_page() -> StringName:
	return StringName(str(TwkLayoutState.get_value(state_key, "page", "")))


## Removes every page and group (the search text stays).
func clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_pages.clear()
	_groups.clear()
	_group = ""


## Filters pages by title (what the search field does).
func filter(text: String) -> void:
	_search.text = text
	_apply_filter()


func set_group_open(title: String, open: bool) -> void:
	if not _groups.has(title):
		return
	_groups[title].open = open
	TwkLayoutState.set_value(state_key, "group:" + title, open)
	_update_header(title)
	_apply_filter()


func is_page_shown(id: StringName) -> bool:
	return _pages.has(id) and (_pages[id].row as Control).visible


func _update_header(title: String) -> void:
	var g: Dictionary = _groups[title]
	var text := title.to_upper()
	if foldable_groups:
		text = ("▾ " if g.open else "▸ ") + text
	g.header.set(&"text", text)


## While searching, a group with no match is hidden, heading included.
func _apply_filter() -> void:
	var q := _search.text.strip_edges().to_lower()
	var hits := {}
	for id in _pages:
		var pg: Dictionary = _pages[id]
		var open: bool = _groups[pg.group].open if _groups.has(pg.group) else true
		var match_q := q == "" or (pg.button as Button).text.to_lower().contains(q)
		(pg.row as Control).visible = match_q and (open or q != "")
		if match_q:
			hits[pg.group] = true
	for title in _groups:
		var g: Dictionary = _groups[title]
		var shown := q == "" or hits.has(title)
		(g.header as Control).visible = shown
		(g.sep as Control).visible = shown


## Is a group's heading shown (false while a search matches none of its pages)?
func is_group_shown(title: String) -> bool:
	return _groups.has(title) and (_groups[title].header as Control).visible
