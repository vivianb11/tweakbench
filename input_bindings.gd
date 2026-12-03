@tool
class_name KitInputBindings
extends Resource
## A game's input actions as a data file (.tres): edit it in a tool screen with
## KitBindingsWidget, then at boot:
##   bindings.apply()                          # fills Godot's InputMap
## and read input the normal Godot way anywhere in the game:
##   Input.is_action_just_pressed(&"jump")
## Helpers for the rest:
##   KitInputBindings.current                  # the last applied set
##   KitInputBindings.prompt(&"interact")      # "E / pad X" for UI prompts
##   KitInputBindings.current.find(&"jump")    # the KitActionBinding itself
## Rebinding at runtime = edit an action's fields, then apply() again.

## Set by apply(): the bindings the game runs with.
static var current: KitInputBindings

@export var actions: Array[KitActionBinding] = []


func find(action: StringName) -> KitActionBinding:
	for b in actions:
		if b and b.action == action:
			return b
	return null


## Prompt text of an action in the current bindings ("" if unknown).
static func prompt(action: StringName, with_pad := true) -> String:
	var b := current.find(action) if current else null
	return b.prompt(with_pad) if b else ""


func apply() -> void:
	current = self
	for b in actions:
		if b == null or b.action == &"":
			continue
		if InputMap.has_action(b.action):
			InputMap.action_erase_events(b.action)
			InputMap.action_set_deadzone(b.action, b.deadzone)
		else:
			InputMap.add_action(b.action, b.deadzone)
		for key_name in b.keys:
			var code := OS.find_keycode_from_string(key_name)
			if code == KEY_NONE:
				push_warning("KitInputBindings: unknown key '%s' for %s" % [key_name, b.action])
				continue
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(b.action, ev)
		for mb in b.mouse_buttons:
			var mev := InputEventMouseButton.new()
			mev.button_index = mb as MouseButton
			InputMap.action_add_event(b.action, mev)
		for jb in b.joy_buttons:
			var jev := InputEventJoypadButton.new()
			jev.button_index = jb as JoyButton
			InputMap.action_add_event(b.action, jev)
		if b.joy_axis >= 0:
			var aev := InputEventJoypadMotion.new()
			aev.axis = b.joy_axis as JoyAxis
			aev.axis_value = signf(b.joy_axis_sign)
			InputMap.action_add_event(b.action, aev)
