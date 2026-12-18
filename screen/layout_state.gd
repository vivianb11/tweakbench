@tool
class_name TwkLayoutState
extends RefCounted
## Remembers UI state per tool: split sizes, the selected page, folded sections…
## In the editor it goes to the project's editor metadata (not in the project
## files); at runtime to user://twk_layout.cfg.
##
##   TwkLayoutState.set_value("my_tool", "page", "speed")
##   var page: String = TwkLayoutState.get_value("my_tool", "page", "general")
##   TwkLayoutState.bind_split(hsplit, "my_tool", "sidebar")   # restore + keep
##
## Classes with UI state (TwkParamForm, TwkPageList, TwkTrackView, TwkAssetGrid,
## TwkChart) take an optional `state_key` (the tool id) and use this.

## Runtime storage.
const PATH := "user://twk_layout.cfg"
const SECTION_PREFIX := "twk_layout:"
## Stands for "no default" (EditorSettings logs an error for a missing key without one).
const _MISSING := "\u0001twk_missing"

static var _cfg: ConfigFile


## The stored value, or `default`.
static func get_value(tool_id: String, key: String, default: Variant = null) -> Variant:
	if tool_id == "":
		return default
	var es := _editor_settings()
	if es:
		var v: Variant = es.get_project_metadata(SECTION_PREFIX + tool_id, key, _MISSING if default == null else default)
		return null if v is String and v == _MISSING else v
	var f := _file()
	return f.get_value(tool_id, key, default) if f.has_section_key(tool_id, key) else default


static func set_value(tool_id: String, key: String, value: Variant) -> void:
	if tool_id == "":
		return
	var es := _editor_settings()
	if es:
		es.set_project_metadata(SECTION_PREFIX + tool_id, key, value)
		return
	_file().set_value(tool_id, key, value)  # null erases the key
	_cfg.save(PATH)


## Restores a split's offset and saves it whenever the user drags it.
static func bind_split(split: SplitContainer, tool_id: String, key: String) -> void:
	if split == null:
		push_warning("Tweakbench: TwkLayoutState.bind_split got no split")
		return
	var v: Variant = get_value(tool_id, key)
	if v is int or v is float:
		split.split_offset = int(v)
	split.dragged.connect(func(off: int) -> void: set_value(tool_id, key, off))


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg


static func _editor_settings() -> Object:
	if not Engine.is_editor_hint() or not Engine.has_singleton(&"EditorInterface"):
		return null
	return Engine.get_singleton(&"EditorInterface").get_editor_settings()
