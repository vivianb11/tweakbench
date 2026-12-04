@tool
class_name TweakShortcuts
extends Node
## Keyboard shortcuts of a screen or window, rebindable by the user.
## Add it as a child of the screen; a shortcut only fires while that screen is
## visible, never while typing in a text field, and before the GUI (so a focused
## button is not pressed instead).
##
##   var keys := TweakShortcuts.new()
##   add_child(keys)
##   keys.add(&"play", "Space", ctx.toggle_play, "Play / pause")
##   keys.add(&"save", "Ctrl+S", save, "Save")
##   keys.text(&"play")   # "Space" (current key, for tooltips)
##
## Key text: "Space", "Ctrl+Shift+S", "F5", "Home"… (OS.get_keycode_string names).
## A user choice (TweakShortcuts.set_key / TweakToolbar's right-click menu) is kept per
## project in the editor settings and shared by every TweakShortcuts with that id.

## A shortcut's key changed (any id, any instance).
signal keys_changed

const META_SECTION := "tweakbench_shortcuts"
const OLD_META_SECTION := "screen_kit_shortcuts"

## id -> key text chosen by the user ("" = no key), shared by all instances.
static var _custom := {}
static var _loaded := false
static var _instances: Array = []

## id -> {"keys": default text, "fn": Callable, "label": String}
var _defs := {}
var _order: Array[StringName] = []


func _enter_tree() -> void:
	_load()
	if not _instances.has(self):
		_instances.append(self)


func _exit_tree() -> void:
	_instances.erase(self)


## Registers (or replaces) a shortcut. `default_keys` may be "" (none until set).
func add(id: StringName, default_keys: String, fn: Callable, label := "") -> void:
	if not _defs.has(id):
		_order.append(id)
	_defs[id] = {"keys": default_keys, "fn": fn, "label": label if label != "" else String(id).capitalize()}


func remove(id: StringName) -> void:
	_defs.erase(id)
	_order.erase(id)


func has(id: StringName) -> bool:
	return _defs.has(id)


func ids() -> Array[StringName]:
	return _order


func label(id: StringName) -> String:
	return _defs[id].label if _defs.has(id) else String(id)


## Current key text of `id` ("" = none).
func text(id: StringName) -> String:
	_load()
	if _custom.has(id):
		return _custom[id]
	return _defs[id].keys if _defs.has(id) else ""


func default_text(id: StringName) -> String:
	return _defs[id].keys if _defs.has(id) else ""


func is_custom(id: StringName) -> bool:
	_load()
	return _custom.has(id) and _custom[id] != default_text(id)


## "Play / pause (Space)"
func describe(id: StringName) -> String:
	var k := text(id)
	return label(id) + (" (%s)" % k if k != "" else "")


## Sets the user's key for `id` ("" = no key). Saved per project.
static func set_key(id: StringName, keys: String) -> void:
	_load()
	_custom[id] = keys
	_save()
	_notify()


## Back to the key given in add().
static func reset_key(id: StringName) -> void:
	_load()
	_custom.erase(id)
	_save()
	_notify()


## Runs `id` as if its key was pressed (false if unknown).
func trigger(id: StringName) -> bool:
	if not _defs.has(id) or not (_defs[id].fn as Callable).is_valid():
		return false
	(_defs[id].fn as Callable).call()
	return true


# ------------------------------------------------------------------ key text

## Key text of a key event: "Ctrl+Shift+S".
static func event_text(k: InputEventKey) -> String:
	var code := k.keycode if k.keycode != KEY_NONE else k.physical_keycode
	return OS.get_keycode_string(k.get_modifiers_mask() | code)


## True when `k` is the key described by `keys` (exact modifiers).
static func matches(k: InputEventKey, keys: String) -> bool:
	if keys == "":
		return false
	var want := OS.find_keycode_from_string(keys)
	if want == KEY_NONE:
		return false
	var code := k.keycode if k.keycode != KEY_NONE else k.physical_keycode
	var mods := k.get_modifiers_mask()
	if (mods | code) == want:
		return true
	# Physical position too (AZERTY / QWERTY), same modifiers.
	return k.physical_keycode != KEY_NONE and (mods | k.physical_keycode) == want


static func is_valid_text(keys: String) -> bool:
	return keys == "" or OS.find_keycode_from_string(keys) != KEY_NONE


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or _defs.is_empty():
		return
	if TweakShortcutCapture.active:
		return
	var parent := get_parent()
	if parent is CanvasItem and not (parent as CanvasItem).is_visible_in_tree():
		return
	# Typing keeps its keys. Any other focus, even outside the screen (e.g. the
	# screen's button just clicked in the editor's top bar), is overridden.
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	for id in _order:
		if matches(k, text(id)) and trigger(id):
			get_viewport().set_input_as_handled()
			return


# ------------------------------------------------------------------ storage

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not Engine.is_editor_hint():
		return
	var es := EditorInterface.get_editor_settings()
	if es:
		var d: Variant = es.get_project_metadata(META_SECTION, "keys", {})
		if d is Dictionary and d.is_empty():  # saved before the Screen Kit → Tweakbench rename
			d = es.get_project_metadata(OLD_META_SECTION, "keys", {})
		if d is Dictionary:
			for k in d:
				_custom[StringName(k)] = str(d[k])


static func _save() -> void:
	if not Engine.is_editor_hint():
		return
	var es := EditorInterface.get_editor_settings()
	if es:
		var d := {}
		for k in _custom:
			d[String(k)] = _custom[k]
		es.set_project_metadata(META_SECTION, "keys", d)
		es.set_project_metadata(OLD_META_SECTION, "keys", {})  # old copy must not come back


static func _notify() -> void:
	for inst in _instances:
		if is_instance_valid(inst):
			(inst as TweakShortcuts).keys_changed.emit()
