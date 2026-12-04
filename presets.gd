@tool
class_name TweakPresets
extends RefCounted
## Data assets edited as presets: the .tres files of a class in a folder, which one
## is edited, which one the game uses, saving / duplicating / "use in game", and the
## unsaved state (compared with the file on disk, so undoing an edit clears it).
## Show one with TweakPresetBar.new(presets, key).
##
##   var presets := TweakPresets.new()
##   presets.add({"key": "heat", "title": "Heat", "cls": "HeatConfig", "dir": "res://data/heat/",
##       "get_used": func(def) -> String: return game_cfg.heat.resource_path,   # optional
##       "set_used": func(def, res) -> void: game_cfg.heat = res; ResourceSaver.save(game_cfg),
##       "where": "game_config.tres › heat",            # optional, for tooltips
##       "also_save": func(res) -> Array: return [res.curve]})   # optional: sub-files saved with it
##   presets.reload()
##   presets.res["heat"]            # the edited resource
##   form.edited.connect(func(_o, _p): presets.edited("heat"))
##
## Without get_used / set_used there is no "Use in game".

## Values edited, preset switched, saved or reloaded.
signal changed
## A file was written.
signal saved(key: String)
## Another resource is now edited for `key` (picked, duplicated or reloaded).
signal opened(key: String)

## key -> edited resource
var res := {}
## key -> PackedStringArray of preset paths
var paths := {}
## key -> path the game uses ("" = unknown / none)
var used := {}
## key -> bool: current values differ from the file on disk
var unsaved := {}

var _list: Array = []
var _disk_state := {}


func add(def: Dictionary) -> void:
	for i in _list.size():
		if _list[i].key == def.key:
			_list[i] = def
			return
	_list.append(def)


func all_defs() -> Array:
	return _list


func get_def(key: String) -> Dictionary:
	for a in _list:
		if a.key == key:
			return a
	return {}


func has_use(key: String) -> bool:
	var a := get_def(key)
	return a.has("set_used") and (a.set_used as Callable).is_valid()


func where(key: String) -> String:
	return get_def(key).get("where", "")


# ------------------------------------------------------------------ load

## Loads every asset from disk (drops unsaved edits): the one the game uses, else the first.
func reload() -> void:
	for a in _list:
		scan(a)
		var key: String = a.key
		var found: PackedStringArray = paths[key]
		var pick: String = used.get(key, "")
		if pick == "" or not found.has(pick):
			pick = found[0] if not found.is_empty() else ""
		res[key] = fresh_load(pick) if pick != "" else null
		_mark_disk_state(key)
		opened.emit(key)
	changed.emit()


## Re-reads the edited file of `key` from disk (drops its unsaved edits).
func reload_one(key: String) -> void:
	var r: Resource = res.get(key)
	if r == null or r.resource_path == "":
		return
	scan(get_def(key))
	res[key] = fresh_load(r.resource_path, r)
	_mark_disk_state(key)
	opened.emit(key)
	changed.emit()


## Edit another preset of `key`.
func select(key: String, path: String) -> void:
	res[key] = load(path)
	_mark_disk_state(key)
	opened.emit(key)
	changed.emit()


## Edit `r` for `key` (opened by the caller itself: no `opened` signal).
func adopt(key: String, r: Resource) -> void:
	var a := get_def(key)
	if not a.is_empty() and not paths.has(key):
		scan(a)
	res[key] = r
	_mark_disk_state(key)
	changed.emit()


func scan(a: Dictionary) -> void:
	if a.is_empty():
		return
	var found := PackedStringArray()
	var dir := DirAccess.open(a.dir)
	if dir:
		for f in dir.get_files():
			if not f.ends_with(".tres"):
				continue
			var r := load(a.dir + f)
			if r and (a.get("cls", "") == "" or (r.get_script() and (r.get_script() as Script).get_global_name() == StringName(a.cls))):
				found.append(a.dir + f)
	paths[a.key] = found
	var getter: Callable = a.get("get_used", Callable())
	used[a.key] = getter.call(a) if getter.is_valid() else ""


func is_used(key: String) -> bool:
	var r: Resource = res.get(key)
	return r != null and r.resource_path != "" and r.resource_path == used.get(key, "")


## Re-reads a file from disk as a brand-new instance. Plain load() returns the cached,
## edited instance, and CACHE_MODE_REPLACE only re-applies values written in the file,
## so edited defaults (not stored in the .tres) would survive. Sub-resources stored in
## their own files keep their path (so saving still writes them there): pass the old
## instance as `was` to take them over.
static func fresh_load(path: String, was: Resource = null) -> Resource:
	if was == null and ResourceLoader.has_cached(path):
		was = ResourceLoader.load(path)
	var r := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if r == null:
		return null
	r.take_over_path(path)
	if was and was != r:
		for p in r.get_property_list():
			if not (p.usage & PROPERTY_USAGE_STORAGE):
				continue
			var old: Variant = was.get(p.name)
			var new: Variant = r.get(p.name)
			if old is Resource and new is Resource and new.resource_path == "":
				var op := (old as Resource).resource_path
				if op != "" and not op.contains("::"):
					(new as Resource).take_over_path(op)
	return r


# ------------------------------------------------------------------ unsaved state

## Call after any edit of res[key]: recomputes its unsaved state and notifies.
func edited(key: String) -> void:
	unsaved[key] = _snapshot(res.get(key)) != _disk_state.get(key)
	changed.emit()


## Any unsaved edit among `keys` (all keys when empty).
func any_unsaved(keys: Array = []) -> bool:
	for k in (keys if not keys.is_empty() else unsaved.keys()):
		if unsaved.get(k, false):
			return true
	return false


func _mark_disk_state(key: String) -> void:
	var r: Resource = res.get(key)
	var disk: Resource = null
	if r and r.resource_path != "" and ResourceLoader.exists(r.resource_path):
		disk = ResourceLoader.load(r.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	_disk_state[key] = _snapshot(disk)
	unsaved[key] = _snapshot(r) != _disk_state[key]


## Comparable copy of a resource's saved properties (sub-resources included).
## Floats are rounded so 4.5 typed back counts as unchanged.
static func _snapshot(v: Variant) -> Variant:
	if v is Resource:
		# Ask the script (non-@tool resources don't flag their vars in get_property_list()).
		var d := {}
		var sc := (v as Resource).get_script() as Script
		if sc:
			for p in sc.get_script_property_list():
				if p.usage & PROPERTY_USAGE_STORAGE:
					d[p.name] = _snapshot((v as Resource).get(p.name))
		return d
	if v is Array:
		return (v as Array).map(func(x): return _snapshot(x))
	if v is float:
		return snappedf(v, 0.00001)
	if v is Vector3:
		return (v as Vector3).snappedf(0.00001)
	return v


# ------------------------------------------------------------------ write

func save(key: String) -> void:
	var r: Resource = res.get(key)
	if r == null or r.resource_path == "":
		return
	var extra: Callable = get_def(key).get("also_save", Callable())
	if extra.is_valid():
		for sub in extra.call(r):
			if sub is Resource and (sub as Resource).resource_path.ends_with(".tres"):
				ResourceSaver.save(sub, sub.resource_path)
	ResourceSaver.save(r, r.resource_path)
	_mark_disk_state(key)
	saved.emit(key)
	changed.emit()


func save_all() -> void:
	for a in _list:
		if unsaved.get(a.key, false):
			save(a.key)


## Saves a copy as a new preset ("<name>_vN.tres") and edits it.
func duplicate_preset(key: String) -> void:
	var a := get_def(key)
	var r: Resource = res.get(key)
	if r == null:
		return
	var base := r.resource_path.get_file().get_basename() if r.resource_path != "" else key
	var path := ""
	var n := 1
	while true:
		path = "%s%s_v%d.tres" % [a.dir, base, n]
		if not FileAccess.file_exists(path):
			break
		n += 1
	ResourceSaver.save(r.duplicate(true), path)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(path)
	scan(a)
	res[key] = load(path)
	_mark_disk_state(key)
	opened.emit(key)
	changed.emit()


## Saves the asset and makes the game use it (def's set_used).
func use_in_game(key: String) -> void:
	var a := get_def(key)
	var r: Resource = res.get(key)
	if r == null or r.resource_path == "" or not has_use(key):
		return
	save(key)
	(a.set_used as Callable).call(a, r)
	used[key] = r.resource_path
	changed.emit()
