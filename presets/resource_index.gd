@tool
class_name TwkResourceIndex
extends RefCounted
## Every resource file of a class in some folders, grouped and searchable.
##
##   var index := TwkResourceIndex.new({"cls": "MyRes", "dirs": ["res://data/"],
##       "recursive": true,                                         # default true
##       "group_fn": func(res, path) -> String: return path.get_base_dir().get_file(),
##       "filter_fn": func(res, path, text) -> bool: return path.contains(text),
##       "title_fn": func(res, path) -> String: return res.display_name,
##       "icon_fn": func(res, path) -> Texture2D: return res.icon})
##   index.changed.connect(func() -> void: index.fill(page_list))
##   index.get_items("spe")         # [{path, res, group, title}]
##
## The class check takes subclasses and script classes (TwkResourceField.matches_class).
## In the editor it rescans when the FileSystem changes; at runtime call rescan().

## The list of files changed (after a rescan).
signal changed

## Class name the files must be (engine or script class; "" = any resource).
var cls := ""
var dirs: Array = []
var recursive := true
## Callable(res, path) -> String (group title, "" = none).
var group_fn := Callable()
## Callable(res, path, text) -> bool (default: file name and title contain text).
var filter_fn := Callable()
## Callable(res, path) -> String (default: display_name, resource_name or file name).
var title_fn := Callable()
## Callable(res, path) -> Texture2D shown in lists.
var icon_fn := Callable()

var _items: Array = []


func _init(opts := {}) -> void:
	cls = opts.get("cls", "")
	dirs = opts.get("dirs", [])
	recursive = opts.get("recursive", true)
	group_fn = opts.get("group_fn", Callable())
	filter_fn = opts.get("filter_fn", Callable())
	title_fn = opts.get("title_fn", Callable())
	icon_fn = opts.get("icon_fn", Callable())
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		var fs: Object = Engine.get_singleton(&"EditorInterface").get_resource_filesystem()
		fs.connect(&"filesystem_changed", rescan)
	rescan()


## Re-lists the files and emits `changed` if the list differs.
func rescan() -> void:
	var paths := PackedStringArray()
	for d in dirs:
		_collect(String(d), paths)
	paths.sort()
	var items: Array = []
	for path in paths:
		var res := ResourceLoader.load(path)
		if res == null or not TwkResourceField.matches_class(res, cls):
			continue
		items.append({"path": path, "res": res,
				"group": str(group_fn.call(res, path)) if group_fn.is_valid() else "",
				"title": _title(res, path),
				"icon": icon_fn.call(res, path) if icon_fn.is_valid() else null})
	var before := _items.map(func(i: Dictionary) -> String: return i.path + "|" + i.title)
	_items = items
	if before != _items.map(func(i: Dictionary) -> String: return i.path + "|" + i.title):
		changed.emit()


## [{path, res, group, title, icon}], filtered by `text`, sorted by group then title.
func get_items(text := "") -> Array:
	var q := text.strip_edges().to_lower()
	var out := _items.filter(func(i: Dictionary) -> bool:
		if q == "":
			return true
		if filter_fn.is_valid():
			return filter_fn.call(i.res, i.path, q)
		return i.path.get_file().to_lower().contains(q) or (i.title as String).to_lower().contains(q))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.title.naturalnocasecmp_to(b.title) < 0 if a.group == b.group else a.group.naturalnocasecmp_to(b.group) < 0)
	return out


## Fills a TwkPageList (page id = file path) and keeps its selection.
func fill(list: TwkPageList, text := "") -> void:
	var sel: StringName = &""
	for id in list.page_ids():
		if list.button(id).button_pressed:
			sel = id
	list.clear()
	var group := "\u0000"
	for i: Dictionary in get_items(text):
		if i.group != group:
			group = i.group
			if group != "":
				list.add_group(group)
		list.add_page(StringName(i.path), i.title, i.path, i.icon)
	if sel != &"":
		list.select(sel)


func _title(res: Resource, path: String) -> String:
	if title_fn.is_valid():
		return str(title_fn.call(res, path))
	if "display_name" in res and str(res.get(&"display_name")) != "":
		return str(res.get(&"display_name"))
	if res.resource_name != "":
		return res.resource_name
	return path.get_file().get_basename()


func _collect(dir: String, out: PackedStringArray) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		push_warning("Tweakbench: TwkResourceIndex can't open %s" % dir)
		return
	if not dir.ends_with("/"):
		dir += "/"
	for f in da.get_files():
		f = f.trim_suffix(".remap")  # exported projects
		if f.ends_with(".tres") or f.ends_with(".res"):
			if not out.has(dir + f):
				out.append(dir + f)
	if recursive:
		for sub in da.get_directories():
			if not sub.begins_with("."):
				_collect(dir + sub, out)
