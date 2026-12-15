@tool
class_name TwkAssetGrid
extends VBoxContainer
## Thumbnails of the files in some folders, with search and an adjustable size.
##
##   var grid := TwkAssetGrid.new({"dirs": ["res://icons/"], "extensions": ["png", "svg"]})
##   grid.asset_activated.connect(func(path: String) -> void: item.icon = load(path))
##   # or as a picker:
##   TwkAssetGrid.popup(self, {"dirs": ["res://models/"], "cls": "PackedScene"},
##       func(path: String) -> void: item.model = load(path))
##
## Options: dirs, recursive (true), extensions (without the dot), cls (engine or script
## class the file must load as), thumb_size (64), state_key (remembers the size).
## Thumbnails come from EditorResourcePreview in the editor, from the texture itself
## at runtime. Double-click (or Enter) activates.

signal asset_selected(path: String)
signal asset_activated(path: String)

## Default file types when neither extensions nor cls is given.
const DEFAULT_EXT := ["png", "svg", "jpg", "jpeg", "webp", "tres", "res", "tscn", "glb", "gltf"]
const IMAGE_EXT := ["png", "svg", "jpg", "jpeg", "webp", "bmp", "tga"]

var dirs: Array = []
var recursive := true
var extensions: Array = []
var cls := ""
var thumb_size := 64:
	set(v):
		thumb_size = clampi(v, 32, 256)
		_resize_tiles()
var state_key := ""

var search: LineEdit
var size_slider: HSlider
var flow: HFlowContainer
var selected_path := ""

var _paths := PackedStringArray()
var _tiles := {}  # path -> Button
var _group := ButtonGroup.new()


func _init(opts := {}) -> void:
	dirs = opts.get("dirs", ["res://"])
	recursive = opts.get("recursive", true)
	extensions = opts.get("extensions", [])
	cls = opts.get("cls", "")
	state_key = opts.get("state_key", "")
	var bar := HBoxContainer.new()
	search = LineEdit.new()
	search.placeholder_text = "Search…"
	search.clear_button_enabled = true
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.text_changed.connect(func(_t: String) -> void: _apply_filter())
	search.text_submitted.connect(func(_t: String) -> void:
		var shown := shown_paths()
		if not shown.is_empty():
			asset_activated.emit(shown[0]))
	bar.add_child(search)
	size_slider = HSlider.new()
	size_slider.min_value = 32
	size_slider.max_value = 192
	size_slider.custom_minimum_size.x = 90
	size_slider.tooltip_text = "Thumbnail size"
	size_slider.value_changed.connect(func(v: float) -> void:
		thumb_size = int(v)
		TwkLayoutState.set_value(state_key, "thumb", thumb_size))
	bar.add_child(size_slider)
	add_child(bar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	flow = HFlowContainer.new()
	flow.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(flow)
	add_child(scroll)
	thumb_size = int(TwkLayoutState.get_value(state_key, "thumb", opts.get("thumb_size", 64)))
	size_slider.set_value_no_signal(thumb_size)
	refresh()


## Opens the grid in a popup; picking a file (double-click / Enter / Pick) calls
## on_pick(path) and closes it.
static func popup(parent: Node, opts: Dictionary, on_pick: Callable) -> PopupPanel:
	if parent == null or not parent.is_inside_tree():
		push_warning("Tweakbench: TwkAssetGrid.popup needs a parent inside the tree")
		return null
	var p := PopupPanel.new()
	var v := VBoxContainer.new()
	var grid := TwkAssetGrid.new(opts)
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(grid)
	var pick := Button.new()
	pick.text = "Pick"
	pick.disabled = true
	pick.size_flags_horizontal = SIZE_SHRINK_END
	v.add_child(pick)
	p.add_child(v)
	var done := func(path: String) -> void:
		on_pick.call(path)
		p.hide()
	grid.asset_selected.connect(func(_path: String) -> void: pick.disabled = false)
	grid.asset_activated.connect(done)
	pick.pressed.connect(func() -> void: done.call(grid.selected_path))
	parent.add_child(p)
	p.popup_hide.connect(p.queue_free, CONNECT_DEFERRED)
	p.popup_centered(Vector2i(640, 440))
	return p


## Re-lists the files.
func refresh() -> void:
	_paths = PackedStringArray()
	for d in dirs:
		_collect(String(d), _paths)
	_paths.sort()
	for c in flow.get_children():
		flow.remove_child(c)
		c.queue_free()
	_tiles.clear()
	for path in _paths:
		_add_tile(path)
	_apply_filter()


func all_paths() -> PackedStringArray:
	return _paths


## Paths matching the search.
func shown_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for path in _paths:
		if (_tiles[path] as Control).visible:
			out.append(path)
	return out


func select(path: String) -> void:
	if not _tiles.has(path):
		return
	selected_path = path
	(_tiles[path] as Button).set_pressed_no_signal(true)
	asset_selected.emit(path)


func _add_tile(path: String) -> void:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _group
	b.text = path.get_file().get_basename()
	b.tooltip_text = path
	b.clip_text = true
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_font_size_override(&"font_size", 11)
	b.pressed.connect(func() -> void: select(path))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
			asset_activated.emit(path))
	flow.add_child(b)
	_tiles[path] = b
	_size_tile(b)
	_request_thumb(path, b)


func _request_thumb(path: String, b: Button) -> void:
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		var prev: Object = Engine.get_singleton(&"EditorInterface").get_resource_previewer()
		prev.queue_resource_preview(path, self, &"_on_preview", path)
	elif ResourceLoader.exists(path) and (path.get_extension().to_lower() in IMAGE_EXT or path.get_extension() in ["tres", "res"]):
		var r := ResourceLoader.load(path)
		if r is Texture2D:
			b.icon = r
	elif path.get_extension().to_lower() in IMAGE_EXT:  # a plain image file (not imported)
		var img := Image.load_from_file(path)
		if img:
			b.icon = ImageTexture.create_from_image(img)


func _on_preview(_path: String, preview: Texture2D, _thumb: Texture2D, userdata: Variant) -> void:
	var b: Button = _tiles.get(str(userdata))
	if b and is_instance_valid(b) and preview:
		b.icon = preview


func _size_tile(b: Button) -> void:
	b.custom_minimum_size = Vector2(thumb_size + 12, thumb_size + 28)


func _resize_tiles() -> void:
	for b in _tiles.values():
		_size_tile(b)


func _apply_filter() -> void:
	var q := search.text.strip_edges().to_lower()
	for path in _tiles:
		(_tiles[path] as Control).visible = q == "" or path.get_file().to_lower().contains(q)


func _accepts(path: String) -> bool:
	var ext := path.get_extension().to_lower()
	if not extensions.is_empty():
		if not (ext in extensions):
			return false
	elif cls == "" and not (ext in DEFAULT_EXT):
		return false
	if cls != "":
		if not ResourceLoader.exists(path):
			return false
		var r := ResourceLoader.load(path)
		return TwkResourceField.matches_class(r, cls)
	return true


func _collect(dir: String, out: PackedStringArray) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		push_warning("Tweakbench: TwkAssetGrid can't open %s" % dir)
		return
	if not dir.ends_with("/"):
		dir += "/"
	for f in da.get_files():
		if f.ends_with(".import") or f.ends_with(".uid"):
			continue
		f = f.trim_suffix(".remap")
		if _accepts(dir + f) and not out.has(dir + f):
			out.append(dir + f)
	if recursive:
		for sub in da.get_directories():
			if not sub.begins_with("."):
				_collect(dir + sub, out)
