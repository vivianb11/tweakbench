@tool
class_name TweakShortcutCapture
extends PopupPanel
## "Press the new key" popup used to rebind a TweakShortcuts id:
##   TweakShortcutCapture.ask(anchor_control, &"save", "Save")
## Esc cancels, Backspace / Delete = no key. While it is open no shortcut fires.

static var active := false

var id: StringName
var _label: Label


static func ask(anchor: Control, shortcut_id: StringName, what: String) -> TweakShortcutCapture:
	var p := TweakShortcutCapture.new()
	p.id = shortcut_id
	p._label.text = "Press the new key for \"%s\"\nEsc: cancel · Backspace: no key" % what
	anchor.add_child(p)
	p.popup(Rect2i(Vector2i(anchor.get_screen_position() + Vector2(0, anchor.size.y + 4)), Vector2i(10, 10)))
	return p


func _init() -> void:
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	popup_hide.connect(func() -> void:
		active = false
		queue_free())
	about_to_popup.connect(func() -> void: active = true)


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	set_input_as_handled()
	if k.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return  # wait for the key that goes with the modifiers
	if k.keycode == KEY_ESCAPE:
		hide()
	elif k.keycode in [KEY_BACKSPACE, KEY_DELETE] and k.get_modifiers_mask() == 0:
		TweakShortcuts.set_key(id, "")
		hide()
	else:
		TweakShortcuts.set_key(id, TweakShortcuts.event_text(k))
		hide()
