@tool
class_name TweakToolbar
extends HBoxContainer
## A screen's buttons, each with an optional keyboard shortcut the user can change:
## right-click a button → Change shortcut… / Remove shortcut / Reset.
## Put it in the editor's top bar with place() (falls back to `fallback_parent`).
##
##   var bar := TweakToolbar.new()
##   bar.add(&"cycles_reload", "", reload, "Reload from disk", "", &"Reload")
##   bar.add(&"cycles_save", "Save", save, "Save the design", "Ctrl+S", &"Save")
##   bar.add_toggle(&"cycles_views", "Views", func(on): …, "Pop the views out", "", &"MakeFloating")
##   bar.place(self, root)        # editor top bar, or root if not found
##   bar.button(&"cycles_save").disabled = true
##
## Ids are global (the user's keys are saved per id): prefix them with the screen.

var shortcuts: TweakShortcuts
var _buttons := {}  # id -> Button
var _tips := {}  # id -> tooltip text (without the key)


func _init() -> void:
	shortcuts = TweakShortcuts.new()
	add_child(shortcuts)
	shortcuts.keys_changed.connect(_update_tips)


## Adds a button. `keys` = default shortcut ("" = none until the user sets one).
## `icon` = editor icon name (text is kept as a fallback when the icon is missing).
func add(id: StringName, text: String, fn: Callable, tip := "", keys := "", icon := &"") -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(fn)
	_setup(id, b, tip, keys, icon, func() -> void:
		if not b.disabled:
			fn.call())
	return b


## Adds a toggle button; its shortcut flips it.
func add_toggle(id: StringName, text: String, fn: Callable, tip := "", keys := "", icon := &"") -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.toggled.connect(fn)
	_setup(id, b, tip, keys, icon, func() -> void:
		if not b.disabled:
			b.button_pressed = not b.button_pressed)
	return b


func button(id: StringName) -> Button:
	return _buttons.get(id)


## In the editor's top bar while `screen` is shown; else added to `fallback_parent`.
func place(screen: Control, fallback_parent: Control = null) -> bool:
	if TweakEditorBar.place(self, screen):
		return true
	if fallback_parent:
		fallback_parent.add_child(self)
	return false


func _setup(id: StringName, b: Button, tip: String, keys: String, icon: StringName, run: Callable) -> void:
	b.focus_mode = Control.FOCUS_NONE
	if icon != &"":
		TweakEditorBar.set_icon(b, icon)
	if b.text == "" and b.icon == null:
		b.text = String(id).get_slice("_", String(id).get_slice_count("_") - 1).capitalize()
	_buttons[id] = b
	_tips[id] = tip
	shortcuts.add(id, keys, run, tip.get_slice("\n", 0) if tip != "" else (b.text if b.text != "" else String(id)))
	b.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			_menu(id, b)
			b.accept_event())
	add_child(b)
	_update_tip(id)


func _update_tips() -> void:
	for id in _buttons:
		_update_tip(id)


func _update_tip(id: StringName) -> void:
	var b: Button = _buttons.get(id)
	if b == null or not is_instance_valid(b):
		return
	var k := shortcuts.text(id)
	var t: String = _tips.get(id, "")
	b.tooltip_text = "%s%s\nRight-click: change the shortcut" % [t, ("  (%s)" % k) if k != "" else ""]


func _menu(id: StringName, b: Button) -> void:
	var pm := PopupMenu.new()
	var k := shortcuts.text(id)
	pm.add_item("Shortcut: " + (k if k != "" else "none"), 0)
	pm.set_item_disabled(0, true)
	pm.add_separator()
	pm.add_item("Change shortcut…", 1)
	pm.add_item("Remove shortcut", 2)
	pm.set_item_disabled(pm.get_item_index(2), k == "")
	var d := shortcuts.default_text(id)
	pm.add_item("Reset to default (%s)" % (d if d != "" else "none"), 3)
	pm.set_item_disabled(pm.get_item_index(3), not shortcuts.is_custom(id))
	pm.id_pressed.connect(func(choice: int) -> void:
		if choice == 1:
			TweakShortcutCapture.ask(b, id, shortcuts.label(id))
		elif choice == 2:
			TweakShortcuts.set_key(id, "")
		elif choice == 3:
			TweakShortcuts.reset_key(id))
	pm.popup_hide.connect(pm.queue_free)
	b.add_child(pm)
	pm.popup(Rect2i(Vector2i(b.get_screen_position() + Vector2(0, b.size.y)), Vector2i.ZERO))
