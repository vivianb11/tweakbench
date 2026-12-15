@tool
class_name TwkClipboard
extends RefCounted
## Copy / paste of one value or a whole resource, undoable through a form.
## Form rows offer it on right-click, list() items in their ⋯ menu.
##
##   TwkClipboard.copy_value(item, &"speed")
##   TwkClipboard.paste_value(form, other_item, &"speed")
##   TwkClipboard.copy_resource(tier)                    # deep copy
##   TwkClipboard.paste_resource(form, other_tier, true)  # only the fields away from neutral
##
## A resource pastes only onto the same class; a value onto a property of the same type.

static var _data := {}


static func clear() -> void:
	_data = {}


static func copy_value(target: Object, prop: StringName) -> void:
	if target == null:
		push_warning("Tweakbench: TwkClipboard.copy_value(null)")
		return
	var v: Variant = target.get(prop)
	_data = {"kind": &"value", "prop": prop, "type": typeof(v), "value": _dup(v)}


## A value is on the clipboard that fits target.prop.
static func has_value_for(target: Object, prop: StringName) -> bool:
	if _data.get("kind") != &"value" or target == null or not prop in target:
		return false
	var t := typeof(target.get(prop))
	return t == _data.type or (t == TYPE_OBJECT or t == TYPE_NIL) and _data.type in [TYPE_OBJECT, TYPE_NIL]


static func paste_value(form: TwkParamForm, target: Object, prop: StringName) -> bool:
	if not has_value_for(target, prop):
		return false
	var v: Variant = _dup(_data.value)
	if form:
		form.commit_many(target, {prop: v}, "Paste " + String(prop).capitalize())
	else:
		target.set(prop, v)
	return true


static func copy_resource(res: Resource) -> void:
	if res == null:
		push_warning("Tweakbench: TwkClipboard.copy_resource(null)")
		return
	_data = {"kind": &"resource", "cls": class_key(res), "res": TwkListField.deep_copy(res)}


static func has_resource() -> bool:
	return _data.get("kind") == &"resource"


static func has_resource_for(target: Object) -> bool:
	return has_resource() and target != null and class_key(target) == _data.cls


## A fresh copy of the copied resource (for "paste as new item"), or null.
static func resource() -> Resource:
	return TwkListField.deep_copy(_data.res) if has_resource() else null


## Writes the copied resource's fields onto `target` (same class) in one undo step.
## changed_only: only the fields that differ from neutral (neutral_fn(src, prop), else
## the script default).
static func paste_resource(form: TwkParamForm, target: Object, changed_only := false, neutral_fn := Callable()) -> bool:
	if not has_resource_for(target):
		return false
	var src: Resource = _data.res
	var values := {}
	for p in TwkDirtyTracker._storage_props(src):
		var v: Variant = src.get(p)
		if changed_only:
			var nv: Variant
			if neutral_fn.is_valid():
				nv = neutral_fn.call(src, p)
			else:
				var sc := src.get_script() as Script
				nv = sc.get_property_default_value(p) if sc else null
			if TwkParamForm.same(v, nv):
				continue
		values[p] = _dup(v)
	if values.is_empty():
		return true
	if form:
		form.commit_many(target, values, "Paste %d field%s" % [values.size(), "" if values.size() == 1 else "s"], true)
	else:
		for k in values:
			target.set(k, values[k])
	return true


## Same class = same script (or same engine class when there is none).
static func class_key(obj: Object) -> String:
	var sc := obj.get_script() as Script
	return sc.resource_path if sc else obj.get_class()


static func _dup(v: Variant) -> Variant:
	if v is Resource and not TwkListField.is_external(v):
		return TwkListField.deep_copy(v)
	if v is Array or v is Dictionary:
		return v.duplicate(true)
	return v
