@tool
class_name TwkResourceField
extends RefCounted
## The resource picker field of TwkParamForm (kind &"resource"):
##   TwkParam.resource(item, &"icon", "Icon", "Texture2D")
## In the editor it is an EditorResourcePicker (drag from the FileSystem dock, Quick
## Load, Clear…). At runtime: a thumbnail, a path field, a browse button (TwkAssetGrid;
## folder from data "browse_dir", default res://) and a Clear button.

## Thumbnail size at runtime.
const THUMB := 24


## True when `obj` is `cls`: an engine class (subclasses included) or a script
## class_name (scripts extending it included).
static func matches_class(obj: Object, cls: String) -> bool:
	if obj == null:
		return false
	if cls == "" or obj.is_class(cls):
		return true
	var sc := obj.get_script() as Script
	while sc:
		if String(sc.get_global_name()) == cls:
			return true
		sc = sc.get_base_script()
	return false


static func build(form: TwkParamForm, p: TwkParam, slot: VBoxContainer) -> void:
	var base: String = p.data.get("base_class", "Resource")
	var h := form.row(slot, p)
	if Engine.is_editor_hint() and ClassDB.class_exists(&"EditorResourcePicker"):
		var rp: Control = ClassDB.instantiate(&"EditorResourcePicker")
		rp.set(&"base_type", base)
		rp.set(&"edited_resource", p.get_value())
		rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rp.tooltip_text = p.tooltip
		rp.connect(&"resource_changed", func(r: Resource) -> void:
			form.commit(p.target, p.prop, r, p.label, p.rebuild_on_change))
		h.add_child(rp)
		form.on_refresh(func() -> void:
			if is_instance_valid(rp) and rp.get(&"edited_resource") != p.get_value():
				rp.set(&"edited_resource", p.get_value()))
	else:
		_build_runtime(form, p, h, base)
	form.add_reset(h, p)
	form.add_hint(slot, p)


static func _build_runtime(form: TwkParamForm, p: TwkParam, h: HBoxContainer, base: String) -> void:
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(THUMB, THUMB)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(thumb)
	var e := LineEdit.new()
	e.placeholder_text = "<empty %s>" % base
	e.tooltip_text = p.tooltip if p.tooltip != "" else "Path of a %s (Enter to load)" % base
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(e)
	var set_res := func(r: Resource) -> void:
		form.commit(p.target, p.prop, r, p.label, p.rebuild_on_change)
	e.text_submitted.connect(func(path: String) -> void:
		if path.strip_edges() == "":
			set_res.call(null)
			return
		var r := load(path) if ResourceLoader.exists(path) else null
		if r == null or not matches_class(r, base):
			push_warning("Tweakbench: '%s' is not a %s" % [path, base])
			form.refresh()
			return
		set_res.call(r))
	var browse := Button.new()
	browse.text = "…"
	browse.tooltip_text = "Pick a file"
	browse.pressed.connect(func() -> void:
		TwkAssetGrid.popup(h, {"dirs": [p.data.get("browse_dir", "res://")], "cls": base},
				func(path: String) -> void: set_res.call(ResourceLoader.load(path))))
	h.add_child(browse)
	var clear := Button.new()
	clear.text = "✕"
	clear.tooltip_text = "Clear"
	clear.pressed.connect(func() -> void: set_res.call(null))
	h.add_child(clear)
	form.on_refresh(func() -> void:
		if not is_instance_valid(e):
			return
		var r: Resource = p.get_value()
		if not e.has_focus():
			e.text = r.resource_path if r else ""
		thumb.texture = r as Texture2D
		thumb.visible = thumb.texture != null
		clear.disabled = r == null)
