@tool
class_name TwkDirtyTracker
extends RefCounted
## Unsaved state of any resources, compared with their file on disk (so undoing back
## to the saved values clears it). TwkPresets uses it.
##
##   var dirty := TwkDirtyTracker.new()
##   dirty.watch(res)
##   form.edited.connect(func(target, _p): dirty.check(target))   # or dirty.track_form(form)
##   dirty.dirty_changed.connect(func(r, on): list.set_badge(id_of(r), "●" if on else ""))
##   dirty.save(res) / dirty.save_all() / dirty.revert(res)
##   dirty.confirm_discard(self, func() -> void: open_other())     # Save / Discard / Cancel
##
## Embedded sub-resources count as part of their owner (an edit on one marks the
## owner); external ones (their own .tres) are watched as their own file.

## A watched resource became dirty or clean.
signal dirty_changed(res: Resource, dirty: bool)

## External sub-resources are watched as their own file (false: they count as part
## of their owner, like embedded ones; TwkPresets uses that).
var external_as_own_file := true

## res -> snapshot of the file on disk
var _disk := {}
## res -> dirty
var _dirty := {}
## embedded sub-resource -> owner
var _owner := {}


## Starts tracking `res` (and its external sub-resources). Re-reads the disk state.
func watch(res: Resource) -> void:
	if res == null:
		push_warning("Tweakbench: TwkDirtyTracker.watch(null)")
		return
	_disk[res] = snapshot(_load_disk(res), external_as_own_file)
	_map_subs(res, res)
	_set_dirty(res, snapshot(res, external_as_own_file) != _disk[res])


func unwatch(res: Resource) -> void:
	_disk.erase(res)
	if _dirty.get(res, false):
		dirty_changed.emit(res, false)
	_dirty.erase(res)
	for k in _owner.keys():
		if _owner[k] == res:
			_owner.erase(k)


## Every watched resource (external sub-resources included).
func watched() -> Array[Resource]:
	var out: Array[Resource] = []
	out.assign(_disk.keys())
	return out


func is_watched(res: Resource) -> bool:
	return _disk.has(res)


## Recomputes the dirty state after `obj` was edited (a watched resource or an
## embedded sub-resource of one). Returns the owner's state.
func check(obj: Object) -> bool:
	var res := owner_of(obj)
	if res == null:
		return false
	_map_subs(res, res)  # new sub-resources may have been added
	_set_dirty(res, snapshot(res, external_as_own_file) != _disk[res])
	return _dirty[res]


## Calls check() on every edit of a form.
func track_form(form: TwkParamForm) -> void:
	form.edited.connect(func(target: Object, _p: StringName) -> void: check(target))


## The watched resource `obj` belongs to (itself, or the owner of an embedded one).
func owner_of(obj: Object) -> Resource:
	if obj is Resource and _disk.has(obj):
		return obj
	return _owner.get(obj)


func is_dirty(res: Resource) -> bool:
	return _dirty.get(owner_of(res), false)


func any_dirty() -> bool:
	return _dirty.values().has(true)


func dirty_list() -> Array[Resource]:
	var out: Array[Resource] = []
	for r in _dirty:
		if _dirty[r]:
			out.append(r)
	return out


## Writes the file and marks it clean.
func save(res: Resource) -> Error:
	res = owner_of(res)
	if res == null or res.resource_path == "" or res.resource_path.contains("::"):
		push_warning("Tweakbench: can't save %s (not watched or no file)" % res)
		return ERR_FILE_BAD_PATH
	var err := ResourceSaver.save(res, res.resource_path)
	if err != OK:
		push_warning("Tweakbench: saving %s failed (error %d)" % [res.resource_path, err])
		return err
	watch(res)
	return OK


func save_all() -> void:
	for r in dirty_list():
		save(r)


## Puts the values of the file back into `res` (same instance: references stay valid;
## sub-resources in their own files are left as they are).
func revert(res: Resource) -> void:
	res = owner_of(res)
	var disk := _load_disk(res)
	if res == null or disk == null:
		return
	for p in _storage_props(res):
		res.set(p, disk.get(p))
	res.emit_changed()
	watch(res)


## If something is unsaved, asks Save / Discard / Cancel, then calls on_continue
## (not on Cancel). Nothing unsaved: calls it right away. Returns the dialog (or null).
func confirm_discard(parent: Node, on_continue: Callable) -> AcceptDialog:
	if not any_dirty():
		on_continue.call()
		return null
	var names := PackedStringArray(dirty_list().map(func(r: Resource) -> String: return r.resource_path.get_file()))
	var d := AcceptDialog.new()
	d.title = "Unsaved changes"
	d.dialog_text = "Unsaved changes in:\n%s" % "\n".join(names)
	d.ok_button_text = "Save"
	d.add_button("Discard", true, "discard")
	d.add_cancel_button("Cancel")
	d.confirmed.connect(func() -> void:
		save_all()
		on_continue.call())
	d.custom_action.connect(func(action: StringName) -> void:
		if action == &"discard":
			for r in dirty_list():
				revert(r)
			d.hide()
			on_continue.call())
	d.visibility_changed.connect(func() -> void:
		if not d.visible:
			d.queue_free.call_deferred())
	parent.add_child(d)
	d.popup_centered()
	return d


# ------------------------------------------------------------------ snapshots

## Comparable copy of a resource's saved properties (embedded sub-resources included).
## Floats are rounded so 4.5 typed back counts as unchanged. With external_by_path,
## a sub-resource stored in its own file is compared by path only.
static func snapshot(v: Variant, external_by_path := false, _depth := 0) -> Variant:
	if v is Resource:
		var r := v as Resource
		if external_by_path and _depth > 0 and _is_external(r):
			return "ext:" + r.resource_path
		var d := {}
		for p in _storage_props(r):
			d[p] = snapshot(r.get(p), external_by_path, _depth + 1)
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return snapshot(x, external_by_path, _depth + 1))
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = snapshot(v[k], external_by_path, _depth + 1)
		return out
	if v is float:
		return snappedf(v, 0.00001)
	if v is Vector3:
		return (v as Vector3).snappedf(0.00001)
	if v is Vector2:
		return (v as Vector2).snappedf(0.00001)
	return v


## Saved properties, asked from the script (non-@tool resources don't flag their
## vars in get_property_list()), else from the object.
static func _storage_props(r: Resource) -> Array[StringName]:
	var out: Array[StringName] = []
	var sc := r.get_script() as Script
	var props := sc.get_script_property_list() if sc else r.get_property_list()
	for p in props:
		if p.usage & PROPERTY_USAGE_STORAGE and not String(p.name).begins_with("resource_") and p.name != "script":
			out.append(StringName(p.name))
	return out


static func _is_external(r: Resource) -> bool:
	return r.resource_path != "" and not r.resource_path.contains("::")


func _load_disk(res: Resource) -> Resource:
	if res == null or not _is_external(res) or not ResourceLoader.exists(res.resource_path):
		return null
	# Own-file sub-resources come from the cache (the same instances, tracked apart);
	# otherwise everything is re-read.
	var mode := ResourceLoader.CACHE_MODE_IGNORE if external_as_own_file else ResourceLoader.CACHE_MODE_IGNORE_DEEP
	return ResourceLoader.load(res.resource_path, "", mode)


## Maps embedded sub-resources to `owner`; watches external ones on their own.
func _map_subs(v: Variant, owner: Resource, depth := 0) -> void:
	if depth > 16:
		return
	if v is Resource:
		if depth > 0:
			if _is_external(v) and external_as_own_file:
				if not _disk.has(v):
					watch(v)
				return
			_owner[v] = owner
		for p in _storage_props(v):
			_map_subs((v as Resource).get(p), owner, depth + 1)
	elif v is Array:
		for x in v:
			_map_subs(x, owner, depth + 1)
	elif v is Dictionary:
		for x in (v as Dictionary).values():
			_map_subs(x, owner, depth + 1)


func _set_dirty(res: Resource, on: bool) -> void:
	if _dirty.get(res, null) == on:
		return
	_dirty[res] = on
	dirty_changed.emit(res, on)
