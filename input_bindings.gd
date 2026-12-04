@tool
class_name TweakInputBindings
extends Resource
## A game's input actions as a data file (.tres): edit it in a tool screen with
## TweakBindingsWidget, then at boot:
##   bindings.apply()                          # fills Godot's InputMap
## and read input the normal Godot way anywhere in the game:
##   Input.is_action_just_pressed(&"jump")
## Helpers for the rest:
##   TweakInputBindings.current                  # the last applied set
##   TweakInputBindings.prompt(&"interact")      # "E / pad X" for UI prompts
##   TweakInputBindings.current.find(&"jump")    # the TweakActionBinding itself
## Mouse movement isn't an InputMap event in Godot: map a motion event through the
## bindings with
##   var v := TweakInputBindings.mouse_vector(event, &"look_left", &"look_right", &"look_up", &"look_down")
## Rebinding at runtime = edit an action's fields, then apply() again.

## Set by apply(): the bindings the game runs with.
static var current: TweakInputBindings

@export var actions: Array[TweakActionBinding] = []


func find(action: StringName) -> TweakActionBinding:
	for b in actions:
		if b and b.action == action:
			return b
	return null


## Prompt text of an action in the current bindings ("" if unknown).
static func prompt(action: StringName, with_pad := true) -> String:
	var b := current.find(action) if current else null
	return b.prompt(with_pad) if b else ""


## How much of a mouse motion goes to `action` (pixels, >= 0).
func mouse_amount(m: InputEventMouseMotion, action: StringName) -> float:
	var b := find(action)
	if b == null or b.mouse_axis < 0 or b.mouse_axis > 1:
		return 0.0
	return maxf(m.relative[b.mouse_axis] * signf(b.mouse_axis_sign), 0.0)


## Mouse motion mapped through the bindings, like Input.get_vector for the mouse:
## x = right - left, y = down - up, in pixels. Without bindings applied it is the
## raw motion.
static func mouse_vector(m: InputEventMouseMotion, left: StringName, right: StringName, up: StringName, down: StringName) -> Vector2:
	if current == null:
		return m.relative
	return Vector2(current.mouse_amount(m, right) - current.mouse_amount(m, left),
			current.mouse_amount(m, down) - current.mouse_amount(m, up))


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
				push_warning("TweakInputBindings: unknown key '%s' for %s" % [key_name, b.action])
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
